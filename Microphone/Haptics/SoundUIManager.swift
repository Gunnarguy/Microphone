//
//  SoundUIManager.swift
//  Microphone
//
//  Manages UI sound effects using system sounds and AVFoundation
//

import Foundation
import AVFoundation
import AudioToolbox
import Combine

/// Manages UI sound effects throughout the app
@MainActor
class SoundUIManager: ObservableObject {
    static let shared = SoundUIManager()

    @Published var soundsEnabled: Bool = true

    private var audioPlayer: AVAudioPlayer?

    // System sound IDs for various effects
    enum UISound: UInt32 {
        case tap = 1104           // Keyboard tap
        case success = 1025       // Positive acknowledgement
        case error = 1053         // Error/alert
        case notification = 1007  // New message
        case click = 1123         // UI click
        case swipe = 1100         // Swipe
        case photoShutter = 1108  // Camera shutter
        case beginRecording = 1113
        case endRecording = 1114
        case payment = 1407       // Success payment
        case peek = 1519          // Peek
        case pop = 1520           // Pop
        case tock = 1306          // Tock
        case tink = 1103          // Tink
    }

    // MARK: - System Sounds

    func playSystemSound(_ sound: UISound) {
        guard soundsEnabled else { return }

        #if os(iOS)
        AudioServicesPlaySystemSound(sound.rawValue)
        #endif
    }

    // MARK: - Convenience Methods

    func tap() {
        playSystemSound(.tink)
    }

    func success() {
        playSystemSound(.success)
    }

    func error() {
        playSystemSound(.error)
    }

    func startRecording() {
        playSystemSound(.beginRecording)
    }

    func stopRecording() {
        playSystemSound(.endRecording)
    }

    func gradeReveal() {
        // Build-up sequence
        playSystemSound(.peek)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.playSystemSound(.pop)
        }
    }

    func celebration() {
        // Multiple sounds for confetti effect
        playSystemSound(.payment)
    }

    func countdown() {
        playSystemSound(.tock)
    }

    func impulse() {
        playSystemSound(.photoShutter)
    }

    // MARK: - Custom Sound Generation

    /// Generate and play a custom tone
    func playTone(frequency: Double = 880, duration: TimeInterval = 0.1, volume: Float = 0.3) {
        guard soundsEnabled else { return }

        let sampleRate = 44100.0
        let numSamples = Int(sampleRate * duration)

        var audioData = [Float](repeating: 0, count: numSamples)

        for i in 0..<numSamples {
            let t = Double(i) / sampleRate
            // Sine wave with envelope
            let envelope = 1.0 - (t / duration)  // Decay
            audioData[i] = Float(sin(2.0 * .pi * frequency * t) * envelope) * volume
        }

        // Convert to audio buffer and play
        // This would require more setup to actually play
    }

    /// Play a success chime sequence
    func playSuccessChime() {
        guard soundsEnabled else { return }

        playSystemSound(.pop)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.playSystemSound(.peek)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.playSystemSound(.payment)
        }
    }

    /// Play a failure sound
    func playFailureSound() {
        guard soundsEnabled else { return }

        playSystemSound(.error)
    }
}

/// Extension to play sounds in response to certain actions
extension SoundUIManager {
    /// Combined haptic and sound feedback for important actions
    func feedbackForGrade(_ grade: String) {
        switch grade {
        case "A+", "A":
            celebration()
        case "B":
            success()
        case "C":
            tap()
        default:
            error()
        }
    }

    /// Recording feedback
    func recordingStarted() {
        startRecording()
    }

    func recordingEnded() {
        stopRecording()
    }
}
