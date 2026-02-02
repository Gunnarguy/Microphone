//
//  FrequencyResponseTest.swift
//  Microphone
//
//  Tests microphone frequency response at specific frequencies
//

import Foundation
import AVFoundation
import Accelerate
import Combine

/// A single frequency test result
struct FrequencyTestPoint: Identifiable {
    let id = UUID()
    let frequency: Float
    let inputLevel: Float   // dB level at input
    let expectedLevel: Float // Expected based on output
    let deviation: Float     // Difference from expected

    var isWithinSpec: Bool {
        abs(deviation) < 3.0  // Within ±3dB is considered flat
    }
}

/// Complete frequency response test result
struct FrequencyResponseResult {
    let testPoints: [FrequencyTestPoint]
    let timestamp: Date

    var averageDeviation: Float {
        guard !testPoints.isEmpty else { return 0 }
        return testPoints.map { abs($0.deviation) }.reduce(0, +) / Float(testPoints.count)
    }

    var maxDeviation: Float {
        testPoints.map { abs($0.deviation) }.max() ?? 0
    }

    var isFlat: Bool {
        maxDeviation < 6.0  // All points within ±6dB
    }

    var problemFrequencies: [FrequencyTestPoint] {
        testPoints.filter { abs($0.deviation) > 3.0 }
    }

    var summary: String {
        if averageDeviation < 2 {
            return "Excellent frequency response - very flat"
        } else if averageDeviation < 4 {
            return "Good frequency response - minor variations"
        } else if averageDeviation < 8 {
            return "Fair frequency response - some frequencies affected"
        } else {
            return "Poor frequency response - significant issues"
        }
    }
}

/// Tests microphone frequency response using tone sweeps
@MainActor
class FrequencyResponseTest: ObservableObject {
    // MARK: - Published Properties
    @Published var isRunning = false
    @Published var progress: Float = 0
    @Published var currentFrequency: Float = 0
    @Published var currentLevel: Float = -60
    @Published var result: FrequencyResponseResult?
    @Published var testPoints: [FrequencyTestPoint] = []

    // MARK: - Audio
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var sampleRate: Double = 48000

    // MARK: - Test Configuration
    let testFrequencies: [Float] = [
        63, 125, 250, 500, 1000, 2000, 4000, 8000, 12000, 16000
    ]

    private let toneDuration: TimeInterval = 0.5
    private let measurementDelay: TimeInterval = 0.2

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
        testPoints = []
        result = nil

        Task {
            await executeFullTest()
        }
    }

    private func executeFullTest() async {
        guard let engine = audioEngine else {
            isRunning = false
            return
        }

        // Setup input tap
        let inputNode = engine.inputNode
        let recordFormat = inputNode.outputFormat(forBus: 0)
        sampleRate = recordFormat.sampleRate

        var measuredLevels: [Float] = []

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: recordFormat) { [weak self] buffer, _ in
            guard let self = self else { return }

            if let channelData = buffer.floatChannelData?[0] {
                let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)))

                // Measure RMS level
                var rms: Float = 0
                vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
                let level = 20 * log10(max(rms, 1e-10))

                Task { @MainActor in
                    self.currentLevel = level
                }
            }
        }

        do {
            try engine.start()

            // Test each frequency
            for (index, frequency) in testFrequencies.enumerated() {
                currentFrequency = frequency

                // Play tone
                playTone(frequency: Double(frequency), duration: toneDuration)

                // Wait for tone to play
                try await Task.sleep(nanoseconds: UInt64((toneDuration + measurementDelay) * 1_000_000_000))

                // Capture level
                let measuredLevel = currentLevel
                measuredLevels.append(measuredLevel)

                // Create test point (deviation calculated relative to 1kHz reference)
                let expectedLevel: Float = -20  // Expected level at this output
                let deviation = measuredLevel - expectedLevel

                let point = FrequencyTestPoint(
                    frequency: frequency,
                    inputLevel: measuredLevel,
                    expectedLevel: expectedLevel,
                    deviation: deviation
                )
                testPoints.append(point)

                // Update progress
                progress = Float(index + 1) / Float(testFrequencies.count)

                HapticsManager.shared.tap()
            }

            // Stop
            inputNode.removeTap(onBus: 0)
            playerNode?.stop()
            engine.stop()

            // Calculate result with 1kHz as reference
            normalizeToReference()

            result = FrequencyResponseResult(
                testPoints: testPoints,
                timestamp: Date()
            )

            HapticsManager.shared.success()

        } catch {
            print("Frequency response test failed: \(error)")
        }

        isRunning = false
    }

    private func playTone(frequency: Double, duration: TimeInterval) {
        guard let player = playerNode else { return }

        let frameCount = AVAudioFrameCount(sampleRate * duration)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData?[0] else { return }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate

            // Sine wave with envelope
            let envelope: Float
            let rampTime = 0.01  // 10ms ramp
            if t < rampTime {
                envelope = Float(t / rampTime)
            } else if t > duration - rampTime {
                envelope = Float((duration - t) / rampTime)
            } else {
                envelope = 1.0
            }

            channelData[i] = sin(Float(2.0 * .pi * frequency * t)) * 0.5 * envelope
        }

        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    private func normalizeToReference() {
        // Find 1kHz point as reference
        guard let referencePoint = testPoints.first(where: { $0.frequency == 1000 }) else { return }

        let referenceLevel = referencePoint.inputLevel

        // Recalculate deviations relative to 1kHz
        testPoints = testPoints.map { point in
            FrequencyTestPoint(
                frequency: point.frequency,
                inputLevel: point.inputLevel,
                expectedLevel: referenceLevel,
                deviation: point.inputLevel - referenceLevel
            )
        }
    }

    func cancel() {
        playerNode?.stop()
        audioEngine?.stop()
        isRunning = false
    }
}
