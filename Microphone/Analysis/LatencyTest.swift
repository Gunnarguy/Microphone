//
//  LatencyTest.swift
//  Microphone
//
//  Measures round-trip audio latency through the device's audio system
//

import Foundation
import AVFoundation
import Accelerate
import Combine

/// Result of latency measurement
struct LatencyResult {
    let roundTripMs: Float        // Total round-trip latency
    let inputLatencyMs: Float     // Input buffer latency
    let outputLatencyMs: Float    // Output buffer latency
    let systemLatencyMs: Float    // Additional system processing
    let isReliable: Bool          // Whether the measurement is high-confidence

    var qualityAssessment: String {
        if roundTripMs < 10 {
            return "Excellent - Professional grade (<10ms)"
        } else if roundTripMs < 20 {
            return "Good - Suitable for most applications"
        } else if roundTripMs < 50 {
            return "Fair - Noticeable delay in real-time"
        } else {
            return "Poor - Significant delay"
        }
    }
}

/// Measures audio round-trip latency
@MainActor
class LatencyTest: ObservableObject {
    // MARK: - Published Properties
    @Published var isRunning = false
    @Published var progress: Float = 0
    @Published var result: LatencyResult?
    @Published var statusMessage = "Ready"

    // MARK: - Audio Engine
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?

    // MARK: - Measurement State
    private var pulseStartTime: CFAbsoluteTime = 0
    private var detectedTimes: [CFAbsoluteTime] = []
    private let sampleRate: Double = 48000
    private let pulseFrequency: Float = 1000  // 1kHz click
    private let pulseDuration: Float = 0.005  // 5ms pulse
    private let measurementCount = 5          // Average multiple measurements (reduced for speed)

    init() {
        setupAudio()
    }

    // MARK: - Setup

    private func setupAudio() {
        audioEngine = AVAudioEngine()
        playerNode = AVAudioPlayerNode()

        guard let engine = audioEngine,
              let player = playerNode else { return }

        engine.attach(player)

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    // MARK: - Test Execution

    func runTest() {
        guard !isRunning else { return }

        isRunning = true
        progress = 0
        result = nil
        detectedTimes = []
        statusMessage = "Starting latency test..."

        Task {
            await executeLatencyTest()
        }
    }

    private func executeLatencyTest() async {
        guard let engine = audioEngine,
              let player = playerNode else {
            await MainActor.run {
                isRunning = false
                statusMessage = "Audio setup failed"
            }
            return
        }

        // Setup input tap for pulse detection
        let inputNode = engine.inputNode
        let recordFormat = inputNode.outputFormat(forBus: 0)

        var measurements: [Float] = []
        let currentDetectionThreshold: Float = 0.1

        // Create pulse buffer
        let pulseBuffer = createPulseBuffer()

        inputNode.installTap(onBus: 0, bufferSize: 256, format: recordFormat) { [weak self] buffer, time in
            guard let self = self else { return }

            if let channelData = buffer.floatChannelData?[0] {
                let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)))

                // Detect pulse
                var peak: Float = 0
                vDSP_maxmgv(samples, 1, &peak, vDSP_Length(samples.count))

                if peak > currentDetectionThreshold && self.pulseStartTime > 0 {
                    let detectionTime = CFAbsoluteTimeGetCurrent()

                    Task { @MainActor in
                        self.detectedTimes.append(detectionTime)
                    }
                }
            }
        }

        do {
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            #endif

            try engine.start()

            // Run multiple measurements
            for i in 0..<measurementCount {
                await MainActor.run {
                    self.progress = Float(i) / Float(measurementCount)
                    self.statusMessage = "Measurement \(i + 1) of \(measurementCount)..."
                }

                // Small delay between measurements
                try? await Task.sleep(nanoseconds: 100_000_000)  // 100ms

                // Record pulse start time and play
                let startTime = CFAbsoluteTimeGetCurrent()
                await MainActor.run {
                    self.pulseStartTime = startTime
                    self.detectedTimes = []
                }

                await player.scheduleBuffer(pulseBuffer, at: nil, options: [])
                player.play()

                // Wait for detection (max 50ms - should be plenty)
                try? await Task.sleep(nanoseconds: 50_000_000)
                player.stop()

                // Check if we detected the pulse
                await MainActor.run {
                    if let firstDetection = self.detectedTimes.first {
                        let latency = Float((firstDetection - startTime) * 1000)  // Convert to ms
                        if latency > 0 && latency < 200 {  // Sanity check
                            measurements.append(latency)
                        }
                    }
                    self.pulseStartTime = 0
                }
            }

            engine.stop()
            inputNode.removeTap(onBus: 0)

            // Calculate result
            await MainActor.run {
                if measurements.count >= 3 {
                    // Remove outliers and average
                    let sorted = measurements.sorted()
                    let trimmed = Array(sorted.dropFirst().dropLast())  // Remove min/max
                    let avgLatency = trimmed.reduce(0, +) / Float(trimmed.count)

                    // Estimate components
                    let bufferLatencyMs = Float(256) / Float(sampleRate) * 1000 * 2  // In + out buffers
                    let systemLatency = avgLatency - bufferLatencyMs

                    self.result = LatencyResult(
                        roundTripMs: avgLatency,
                        inputLatencyMs: bufferLatencyMs / 2,
                        outputLatencyMs: bufferLatencyMs / 2,
                        systemLatencyMs: max(0, systemLatency),
                        isReliable: measurements.count >= measurementCount / 2
                    )
                    self.statusMessage = "Complete - \(String(format: "%.1f", avgLatency))ms"
                } else {
                    self.result = LatencyResult(
                        roundTripMs: 0,
                        inputLatencyMs: 0,
                        outputLatencyMs: 0,
                        systemLatencyMs: 0,
                        isReliable: false
                    )
                    self.statusMessage = "Could not measure - ensure quiet environment and speaker output"
                }

                self.progress = 1.0
                self.isRunning = false
            }

        } catch {
            await MainActor.run {
                self.isRunning = false
                self.statusMessage = "Error: \(error.localizedDescription)"
            }
        }
    }

    private func createPulseBuffer() -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(sampleRate * Double(pulseDuration))
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData?[0] else { return buffer }

        // Generate short sine pulse
        for i in 0..<Int(frameCount) {
            let t = Float(i) / Float(sampleRate)
            let envelope = sin(Float.pi * t / pulseDuration)  // Smooth envelope
            channelData[i] = sin(2 * Float.pi * pulseFrequency * t) * envelope * 0.8
        }

        return buffer
    }

    func cancelTest() {
        audioEngine?.stop()
        if let inputNode = audioEngine?.inputNode {
            inputNode.removeTap(onBus: 0)
        }
        isRunning = false
        statusMessage = "Cancelled"
    }
}

// MARK: - Max SPL Test

/// Tests maximum SPL handling before clipping
@MainActor
class MaxSPLTest: ObservableObject {
    @Published var isRunning = false
    @Published var progress: Float = 0
    @Published var maxCleanLevel: Float = 0
    @Published var clippingStartLevel: Float = 0
    @Published var statusMessage = "Ready"

    private let signalGenerator = SignalGenerator()

    func runTest(audioManager: AudioManager) {
        guard !isRunning else { return }

        isRunning = true
        progress = 0
        statusMessage = "Starting max SPL test..."

        Task {
            // Start with low volume
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sine1kHz
                audioManager.signalGenerator.setVolume(0.1)
                audioManager.signalGenerator.start()
            }

            var lastCleanLevel: Float = -60
            var volume: Float = 0.1

            // Gradually increase volume and monitor for clipping
            while volume <= 1.0 && isRunning {
                await MainActor.run {
                    audioManager.signalGenerator.setVolume(volume)
                    self.progress = volume
                    self.statusMessage = "Testing at \(Int(volume * 100))% volume..."
                }

                try? await Task.sleep(nanoseconds: 300_000_000)

                // Check for clipping
                let clipping = audioManager.smoothedMetrics.samplesPeakCount
                let currentLevel = audioManager.smoothedMetrics.peakDB

                if clipping > 10 {  // More than 10 clipped samples
                    await MainActor.run {
                        self.clippingStartLevel = currentLevel
                        self.statusMessage = "Clipping detected at \(String(format: "%.1f", currentLevel)) dBFS"
                    }
                    break
                } else {
                    lastCleanLevel = currentLevel
                }

                volume += 0.05
            }

            await MainActor.run {
                audioManager.signalGenerator.stop()
                self.maxCleanLevel = lastCleanLevel
                self.progress = 1.0
                self.isRunning = false

                if self.clippingStartLevel == 0 {
                    self.statusMessage = "No clipping detected - max tested: \(String(format: "%.1f", lastCleanLevel)) dBFS"
                }
            }
        }
    }

    func cancelTest(audioManager: AudioManager) {
        audioManager.signalGenerator.stop()
        isRunning = false
        statusMessage = "Cancelled"
    }
}
