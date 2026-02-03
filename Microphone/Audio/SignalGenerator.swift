//
//  SignalGenerator.swift
//  Microphone
//
//  Test signal generator for audio analysis calibration
//

import Foundation
import AVFoundation
import Accelerate
import Combine

/// Types of test signals that can be generated
enum SignalType: String, CaseIterable, Identifiable {
    case pinkNoise = "Pink Noise"
    case whiteNoise = "White Noise"
    case sineSweep = "Sine Sweep"
    case sine1kHz = "1kHz Tone"
    case speech = "Speech Simulation"
    case silence = "Silence"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .pinkNoise:
            return "Equal energy per octave - natural sounding"
        case .whiteNoise:
            return "Equal energy per frequency - tests all frequencies"
        case .sineSweep:
            return "20Hz to 20kHz sweep - tests frequency response"
        case .sine1kHz:
            return "Standard reference tone for sensitivity testing"
        case .speech:
            return "Simulated speech frequencies"
        case .silence:
            return "No signal output"
        }
    }

    var iconName: String {
        switch self {
        case .pinkNoise: return "waveform"
        case .whiteNoise: return "waveform.path"
        case .sineSweep: return "arrow.right"
        case .sine1kHz: return "dot.radiowaves.left.and.right"
        case .speech: return "waveform.and.mic"
        case .silence: return "speaker.slash"
        }
    }
}

/// Generates test signals for audio analysis
@MainActor
class SignalGenerator: ObservableObject {
    // MARK: - Published Properties
    @Published var isPlaying: Bool = false
    @Published var signalType: SignalType = .pinkNoise
    @Published var volume: Float = 0.5
    @Published var sweepProgress: Float = 0  // 0-1 for sine sweep

    // MARK: - Audio Engine
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var mixerNode: AVAudioMixerNode?

    // MARK: - Signal Generation State
    private var sampleRate: Double = 48000
    private var phase: Double = 0
    private var sweepFrequency: Double = 20
    private let sweepStartFreq: Double = 20
    private let sweepEndFreq: Double = 20000
    private let sweepDuration: Double = 5.0  // 5 second sweep

    // Pink noise state (using Voss-McCartney algorithm)
    private var pinkNoiseRows: [Float] = Array(repeating: 0, count: 16)
    private var pinkNoiseRunningSum: Float = 0
    private var pinkNoiseIndex: Int = 0

    init() {
        setupAudioEngine()
    }

    // MARK: - Setup

    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()
        playerNode = AVAudioPlayerNode()
        mixerNode = AVAudioMixerNode()

        guard let engine = audioEngine,
              let player = playerNode,
              let mixer = mixerNode else { return }

        engine.attach(player)
        engine.attach(mixer)

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!

        engine.connect(player, to: mixer, format: format)
        engine.connect(mixer, to: engine.mainMixerNode, format: format)

        mixer.outputVolume = volume
    }

    // MARK: - Playback Control

    func start() {
        guard let engine = audioEngine, !isPlaying else { return }

        do {
            #if os(iOS)
            // Force output to iPhone speaker so test tones don't play through the device being tested
            forceOutputToSpeaker()
            #endif

            try engine.start()
            scheduleSignalBuffer()
            playerNode?.play()
            isPlaying = true

            // Reset sweep
            sweepFrequency = sweepStartFreq
            sweepProgress = 0
        } catch {
            print("Failed to start audio engine: \(error)")
        }
    }

    func stop() {
        playerNode?.stop()
        audioEngine?.stop()
        isPlaying = false
        sweepProgress = 0

        #if os(iOS)
        // Restore normal audio routing after stopping
        restoreAudioRouting()
        #endif
    }

    #if os(iOS)
    /// Force audio output to the iPhone speaker, not Bluetooth/headphones
    private func forceOutputToSpeaker() {
        let session = AVAudioSession.sharedInstance()
        do {
            // Override to speaker ensures output goes to iPhone speaker
            try session.overrideOutputAudioPort(.speaker)
        } catch {
            print("Failed to override output to speaker: \(error)")
        }
    }

    /// Restore normal audio routing (allows Bluetooth, etc.)
    private func restoreAudioRouting() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.overrideOutputAudioPort(.none)
        } catch {
            print("Failed to restore audio routing: \(error)")
        }
    }
    #endif

    func setVolume(_ newVolume: Float) {
        volume = newVolume
        mixerNode?.outputVolume = newVolume
    }

    // MARK: - Buffer Scheduling

    private func scheduleSignalBuffer() {
        guard let player = playerNode else { return }

        let bufferSize: AVAudioFrameCount = 4096
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: bufferSize) else { return }
        buffer.frameLength = bufferSize

        fillBuffer(buffer)

        player.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor [weak self] in
                guard let self = self, self.isPlaying else { return }
                self.scheduleSignalBuffer()
            }
        }
    }

    private func fillBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let leftChannel = buffer.floatChannelData?[0],
              let rightChannel = buffer.floatChannelData?[1] else { return }

        let frameCount = Int(buffer.frameLength)

        for i in 0..<frameCount {
            let sample: Float

            switch signalType {
            case .pinkNoise:
                sample = generatePinkNoise()
            case .whiteNoise:
                sample = generateWhiteNoise()
            case .sineSweep:
                sample = generateSineSweep()
            case .sine1kHz:
                sample = generateSine1kHz()
            case .speech:
                sample = generateSpeechSimulation()
            case .silence:
                sample = 0
            }

            leftChannel[i] = sample * volume
            rightChannel[i] = sample * volume
        }
    }

    // MARK: - Signal Generation

    private func generateWhiteNoise() -> Float {
        return Float.random(in: -1...1)
    }

    /// Voss-McCartney algorithm for pink noise
    private func generatePinkNoise() -> Float {
        let white = Float.random(in: -1...1)

        // Update running sum using the row contribution method
        pinkNoiseIndex = (pinkNoiseIndex + 1) % 16

        // Count trailing zeros to determine which row to update
        var k = pinkNoiseIndex
        var numZeros = 0
        while k > 0 && (k & 1) == 0 {
            numZeros += 1
            k >>= 1
        }

        if numZeros < pinkNoiseRows.count {
            pinkNoiseRunningSum -= pinkNoiseRows[numZeros]
            pinkNoiseRows[numZeros] = white
            pinkNoiseRunningSum += pinkNoiseRows[numZeros]
        }

        // Normalize and add current white noise
        return (pinkNoiseRunningSum / 5.0 + white) / 2.0
    }

    /// Pure 1kHz sine tone - industry standard reference frequency
    private func generateSine1kHz() -> Float {
        let frequency: Double = 1000.0  // 1kHz reference tone
        let sample = sin(phase * 2 * .pi * frequency / sampleRate)
        phase += 1
        if phase >= sampleRate {
            phase -= sampleRate
        }
        return Float(sample)
    }

    private func generateSineSweep() -> Float {
        // Logarithmic frequency sweep
        let t = phase / sampleRate
        let sweepT = t.truncatingRemainder(dividingBy: sweepDuration) / sweepDuration

        // Exponential sweep for logarithmic frequency perception
        let logStart = log(sweepStartFreq)
        let logEnd = log(sweepEndFreq)
        sweepFrequency = exp(logStart + sweepT * (logEnd - logStart))

        // Update progress
        Task { @MainActor in
            self.sweepProgress = Float(sweepT)
        }

        // Generate sample
        let sample = sin(2.0 * Double.pi * sweepFrequency * t)

        phase += 1
        if phase >= sampleRate * sweepDuration {
            phase = 0
        }

        return Float(sample)
    }

    /// Simulates speech-like frequencies (fundamental + formants)
    private func generateSpeechSimulation() -> Float {
        let t = phase / sampleRate

        // Fundamental frequency (varies like natural speech)
        let f0 = 150 + 50 * sin(2.0 * Double.pi * 3 * t)  // 100-200 Hz, modulating

        // Formants (typical male vowel frequencies)
        let formants: [(freq: Double, amp: Double)] = [
            (500, 1.0),    // F1
            (1500, 0.5),   // F2
            (2500, 0.25),  // F3
            (3500, 0.12),  // F4
        ]

        var sample = sin(2.0 * Double.pi * f0 * t) * 0.3

        for formant in formants {
            sample += sin(2.0 * Double.pi * formant.freq * t) * formant.amp * 0.15
        }

        // Add some noise for fricatives
        let noise = Float.random(in: -0.05...0.05)

        phase += 1

        return Float(sample) + noise
    }

    // MARK: - macOS Device Selection

    #if os(macOS)
    func getOutputDevices() -> [(id: AudioDeviceID, name: String)] {
        var devices: [(id: AudioDeviceID, name: String)] = []

        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        )

        guard status == noErr else { return devices }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)

        status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &deviceIDs
        )

        guard status == noErr else { return devices }

        for deviceID in deviceIDs {
            // Check if device has output
            var outputAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: 0
            )

            var streamSize: UInt32 = 0
            status = AudioObjectGetPropertyDataSize(deviceID, &outputAddress, 0, nil, &streamSize)

            if status == noErr && streamSize > 0 {
                // Get device name
                var nameAddress = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDeviceNameCFString,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )

                var name: CFString = "" as CFString
                var nameSize = UInt32(MemoryLayout<CFString>.size)

                status = AudioObjectGetPropertyData(deviceID, &nameAddress, 0, nil, &nameSize, &name)

                if status == noErr {
                    devices.append((id: deviceID, name: name as String))
                }
            }
        }

        return devices
    }
    #endif
}
