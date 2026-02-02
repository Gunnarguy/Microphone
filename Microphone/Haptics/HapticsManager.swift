//
//  HapticsManager.swift
//  Microphone
//
//  Core Haptics engine for rich tactile feedback throughout the app
//

import Foundation
import CoreHaptics
import Combine
#if os(iOS)
import UIKit
#endif

/// Manages all haptic feedback patterns in the app
@MainActor
class HapticsManager: ObservableObject {
    static let shared = HapticsManager()

    private var engine: CHHapticEngine?
    private var supportsHaptics: Bool = false

    @Published var hapticsEnabled: Bool = true

    init() {
        setupHapticEngine()
    }

    private func setupHapticEngine() {
        #if os(iOS)
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

        guard supportsHaptics else { return }

        do {
            engine = try CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.isAutoShutdownEnabled = true

            engine?.stoppedHandler = { [weak self] reason in
                Task { @MainActor in
                    self?.restartEngine()
                }
            }

            engine?.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.restartEngine()
                }
            }

            try engine?.start()
        } catch {
            print("Haptic engine setup failed: \(error)")
        }
        #endif
    }

    private func restartEngine() {
        #if os(iOS)
        do {
            try engine?.start()
        } catch {
            print("Failed to restart haptic engine: \(error)")
        }
        #endif
    }

    // MARK: - Haptic Patterns

    /// Light tap for button presses
    func tap() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()
        #endif
    }

    /// Medium tap for important actions
    func mediumTap() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
        #endif
    }

    /// Heavy thud for major events
    func heavyThud() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.impactOccurred()
        #endif
    }

    /// Success notification
    func success() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let notification = UINotificationFeedbackGenerator()
        notification.notificationOccurred(.success)
        #endif
    }

    /// Warning notification
    func warning() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let notification = UINotificationFeedbackGenerator()
        notification.notificationOccurred(.warning)
        #endif
    }

    /// Error notification
    func error() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let notification = UINotificationFeedbackGenerator()
        notification.notificationOccurred(.error)
        #endif
    }

    /// Recording pulse - rhythmic heartbeat during recording
    func recordingPulse() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics, let engine = engine else { return }

        do {
            let pattern = try createRecordingPulsePattern()
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Fallback to simple haptic
            mediumTap()
        }
        #endif
    }

    /// Grade reveal - dramatic build-up and reveal
    func gradeReveal(grade: String) {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics, let engine = engine else { return }

        do {
            let pattern = try createGradeRevealPattern(grade: grade)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Fallback
            if grade.contains("A") {
                success()
            } else {
                mediumTap()
            }
        }
        #endif
    }

    /// Confetti celebration - multiple bursts
    func celebration() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics, let engine = engine else { return }

        do {
            let pattern = try createCelebrationPattern()
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            success()
        }
        #endif
    }

    /// Countdown tick
    func countdownTick() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let impact = UIImpactFeedbackGenerator(style: .rigid)
        impact.impactOccurred(intensity: 0.5)
        #endif
    }

    /// Analyzing pulse - subtle continuous feedback
    func analyzingPulse() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics, let engine = engine else { return }

        do {
            let pattern = try createAnalyzingPattern()
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            tap()
        }
        #endif
    }

    /// Slider feedback - continuous haptic as value changes
    func sliderTick() {
        #if os(iOS)
        guard hapticsEnabled, supportsHaptics else { return }

        let selection = UISelectionFeedbackGenerator()
        selection.selectionChanged()
        #endif
    }

    // MARK: - Pattern Creators

    #if os(iOS)
    private func createRecordingPulsePattern() throws -> CHHapticPattern {
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)
        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.6)

        let event1 = CHHapticEvent(eventType: .hapticTransient, parameters: [sharpness, intensity], relativeTime: 0)
        let event2 = CHHapticEvent(eventType: .hapticTransient, parameters: [sharpness, intensity], relativeTime: 0.3)

        return try CHHapticPattern(events: [event1, event2], parameters: [])
    }

    private func createGradeRevealPattern(grade: String) throws -> CHHapticPattern {
        var events: [CHHapticEvent] = []

        // Build-up rumble
        let rumble = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)
            ],
            relativeTime: 0,
            duration: 0.5
        )
        events.append(rumble)

        // Final impact based on grade
        let finalIntensity: Float = grade.contains("A") ? 1.0 : (grade.contains("B") ? 0.8 : 0.5)
        let finalImpact = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: finalIntensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)
            ],
            relativeTime: 0.5
        )
        events.append(finalImpact)

        return try CHHapticPattern(events: events, parameters: [])
    }

    private func createCelebrationPattern() throws -> CHHapticPattern {
        var events: [CHHapticEvent] = []

        // Multiple bursts like fireworks
        let times: [Double] = [0, 0.1, 0.2, 0.35, 0.5, 0.7, 0.9, 1.1]
        let intensities: [Float] = [1.0, 0.6, 0.8, 0.5, 1.0, 0.7, 0.9, 0.6]

        for (index, time) in times.enumerated() {
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensities[index]),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float.random(in: 0.3...0.9))
                ],
                relativeTime: time
            )
            events.append(event)
        }

        return try CHHapticPattern(events: events, parameters: [])
    }

    private func createAnalyzingPattern() throws -> CHHapticPattern {
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.3),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1)
            ],
            relativeTime: 0,
            duration: 0.2
        )

        return try CHHapticPattern(events: [event], parameters: [])
    }
    #endif
}
