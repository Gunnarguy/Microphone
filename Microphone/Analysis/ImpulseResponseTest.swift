//
//  ImpulseResponseTest.swift
//  Microphone
//
//  Quick impulse (pop/click) test for measuring latency and transient response
//

import Foundation
import AVFoundation
import Accelerate
import Combine

/// Results from an impulse response test
struct ImpulseTestResult {
    let latencyMs: Double           // Round-trip latency
    let peakAmplitude: Float        // Peak level of detected impulse
    let riseTimeMs: Double          // Time to reach peak
    let decayTimeMs: Double         // Time to decay to -60dB
    let frequency: Float            // Dominant frequency of impulse
    let timestamp: Date

    var isGood: Bool {
        // Good latency is under 20ms, good peak is above -20dB
        return latencyMs < 20 && peakAmplitude > -20
    }

    var summary: String {
        if latencyMs < 10 {
            return "Excellent response - very low latency"
        } else if latencyMs < 20 {
            return "Good response - acceptable latency"
        } else if latencyMs < 50 {
            return "Fair response - noticeable latency"
        } else {
            return "Poor response - high latency detected"
        }
    }
}

/// Performs impulse response tests using a click/pop sound
@MainActor
class ImpulseResponseTest: ObservableObject {
    // MARK: - Published Properties
    @Published var isRunning = false
    @Published var lastResult: ImpulseTestResult?
    @Published var detectedImpulse = false
    @Published var inputLevel: Float = -60
    @Published var countdown: Int = 0

    // MARK: - Audio
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var impulseBuffer: AVAudioPCMBuffer?

    // MARK: - Detection
    private var recordedSamples: [Float] = []
    private var impulsePlayTime: Date?
    private var sampleRate: Double = 48000
    private var isRecording = false

    // Detection threshold
    private let detectionThreshold: Float = -30  // dB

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

        // Connect player to output
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)

        // Create impulse sound
        createImpulseBuffer()
    }

    private func createImpulseBuffer() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(sampleRate * 0.01)  // 10ms click

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData?[0] else { return }

        // Create a sharp click with fast attack and decay
        for i in 0..<Int(frameCount) {
            let t = Float(i) / Float(frameCount)

            // Exponential decay envelope
            let envelope = exp(-t * 20)

            // Mix of frequencies for broadband click
            let sample = sin(Float(i) * 0.5) * 0.5 +    // Low
                        sin(Float(i) * 2.0) * 0.3 +     // Mid
                        sin(Float(i) * 8.0) * 0.2       // High

            channelData[i] = sample * envelope * 0.8
        }

        impulseBuffer = buffer
    }

    // MARK: - Test Execution

    func runTest() {
        guard !isRunning else { return }

        isRunning = true
        detectedImpulse = false
        lastResult = nil
        recordedSamples = []

        // Countdown
        countdown = 3

        Task {
            for i in (1...3).reversed() {
                countdown = i
                HapticsManager.shared.countdownTick()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            countdown = 0

            await executeTest()
        }
    }

    private func executeTest() async {
        guard let engine = audioEngine,
              let player = playerNode,
              let impulse = impulseBuffer else {
            isRunning = false
            return
        }

        // Setup recording tap
        let inputNode = engine.inputNode
        let recordFormat = inputNode.outputFormat(forBus: 0)
        sampleRate = recordFormat.sampleRate

        isRecording = true
        recordedSamples = []

        inputNode.installTap(onBus: 0, bufferSize: 256, format: recordFormat) { [weak self] buffer, _ in
            guard let self = self, self.isRecording else { return }

            if let channelData = buffer.floatChannelData?[0] {
                let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)))

                Task { @MainActor in
                    self.recordedSamples.append(contentsOf: samples)

                    // Update level meter
                    var rms: Float = 0
                    vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
                    self.inputLevel = 20 * log10(max(rms, 1e-10))
                }
            }
        }

        do {
            try engine.start()

            // Wait a moment for engine to stabilize
            try await Task.sleep(nanoseconds: 100_000_000)

            // Record impulse play time
            impulsePlayTime = Date()

            // Play the impulse
            await player.scheduleBuffer(impulse, at: nil, options: [])
            player.play()

            HapticsManager.shared.heavyThud()

            // Record for 500ms
            try await Task.sleep(nanoseconds: 500_000_000)

            // Stop recording
            isRecording = false
            inputNode.removeTap(onBus: 0)
            player.stop()
            engine.stop()

            // Analyze the recording
            await analyzeRecording()

        } catch {
            print("Impulse test failed: \(error)")
        }

        isRunning = false
    }

    private func analyzeRecording() async {
        guard !recordedSamples.isEmpty else { return }

        // Find the impulse in the recording
        var peakIndex = 0
        var peakValue: Float = 0

        for (index, sample) in recordedSamples.enumerated() {
            if abs(sample) > abs(peakValue) {
                peakValue = sample
                peakIndex = index
            }
        }

        let peakDB = 20 * log10(max(abs(peakValue), 1e-10))

        // Check if we detected an impulse
        guard peakDB > detectionThreshold else {
            // No impulse detected
            lastResult = ImpulseTestResult(
                latencyMs: -1,
                peakAmplitude: peakDB,
                riseTimeMs: 0,
                decayTimeMs: 0,
                frequency: 0,
                timestamp: Date()
            )
            return
        }

        detectedImpulse = true
        HapticsManager.shared.success()

        // Calculate latency (time from playback to detection)
        let latencyMs = Double(peakIndex) / sampleRate * 1000

        // Calculate rise time (10% to 90% of peak)
        let threshold10 = abs(peakValue) * 0.1
        let threshold90 = abs(peakValue) * 0.9

        var riseStart = peakIndex
        var riseEnd = peakIndex

        for i in stride(from: peakIndex, to: 0, by: -1) {
            if abs(recordedSamples[i]) < threshold90 && riseEnd == peakIndex {
                riseEnd = i
            }
            if abs(recordedSamples[i]) < threshold10 {
                riseStart = i
                break
            }
        }

        let riseTimeMs = Double(riseEnd - riseStart) / sampleRate * 1000

        // Calculate decay time (peak to -60dB)
        let decayThreshold = abs(peakValue) * 0.001  // -60dB
        var decayEnd = peakIndex

        for i in peakIndex..<recordedSamples.count {
            if abs(recordedSamples[i]) < decayThreshold {
                decayEnd = i
                break
            }
        }

        let decayTimeMs = Double(decayEnd - peakIndex) / sampleRate * 1000

        // Estimate dominant frequency using zero crossings around peak
        let windowSize = min(1000, recordedSamples.count - peakIndex)
        let windowStart = peakIndex
        let windowEnd = peakIndex + windowSize

        var zeroCrossings = 0
        for i in windowStart..<(windowEnd - 1) {
            if recordedSamples[i] * recordedSamples[i + 1] < 0 {
                zeroCrossings += 1
            }
        }

        let frequency = Float(zeroCrossings) * Float(sampleRate) / Float(windowSize) / 2

        lastResult = ImpulseTestResult(
            latencyMs: latencyMs,
            peakAmplitude: peakDB,
            riseTimeMs: riseTimeMs,
            decayTimeMs: decayTimeMs,
            frequency: frequency,
            timestamp: Date()
        )
    }

    func cancel() {
        isRecording = false
        isRunning = false
        countdown = 0
        audioEngine?.stop()
    }
}
