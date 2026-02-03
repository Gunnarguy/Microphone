//
//  ImpulseResponseTestView.swift
//  Microphone
//
//  Enhanced impulse response test with ProfileManager integration
//

import SwiftUI

struct ImpulseResponseTestView: View {
    @StateObject private var impulseTest = ImpulseResponseTest()
    @ObservedObject var profileManager: ProfileManager

    @Environment(\.dismiss) private var dismiss

    @State private var showInfo = false
    @State private var hasCompletedTest = false
    @State private var showSaveConfirmation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Instructions
                    instructionsCard

                    // Test Area
                    testAreaCard

                    // Results
                    if let result = impulseTest.lastResult, result.latencyMs >= 0 {
                        resultsCard(result)

                        // Save to Profile Button
                        if let profile = profileManager.currentProfile {
                            Button {
                                saveToProfile(result, profile: profile)
                            } label: {
                                HStack {
                                    Image(systemName: "square.and.arrow.down")
                                    Text("Save to \(profile.name)")
                                }
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.green)
                                .cornerRadius(12)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Impulse Response")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showInfo = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
            }
            .alert("Impulse Response Test", isPresented: $showInfo) {
                Button("OK") {}
            } message: {
                Text("This test plays a quick 'click' sound and measures how fast it's picked up by the microphone.\n\nLower latency means faster response. Higher peak amplitude indicates better sensitivity.\n\nRise time shows how quickly the mic captures transients - crucial for percussion and vocal plosives.")
            }
            .alert("Saved!", isPresented: $showSaveConfirmation) {
                Button("OK") {}
            } message: {
                Text("Impulse response results saved to your profile.")
            }
        }
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "bolt.fill")
                    .font(.title2)
                    .foregroundColor(.yellow)

                Text("Latency & Transient Test")
                    .font(.headline)
            }

            VStack(alignment: .leading, spacing: 8) {
                ImpulseInstructionRow(
                    icon: "speaker.slash.fill",
                    text: "Find a quiet environment"
                )
                ImpulseInstructionRow(
                    icon: "iphone.gen3",
                    text: "Hold device steady, mic unobstructed"
                )
                ImpulseInstructionRow(
                    icon: "speaker.wave.3.fill",
                    text: "Test will play a click and measure response"
                )
            }
            .font(.subheadline)
            .foregroundColor(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var testAreaCard: some View {
        VStack(spacing: 20) {
            // Countdown or Status
            ZStack {
                if impulseTest.countdown > 0 {
                    // Countdown
                    VStack {
                        Text("\(impulseTest.countdown)")
                            .font(.system(size: 72, weight: .bold, design: .rounded))
                            .foregroundColor(.yellow)

                        Text("Get ready...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else if impulseTest.isRunning {
                    // Running
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(2)
                            .tint(.yellow)

                        Text("Listening...")
                            .font(.headline)
                            .foregroundColor(.yellow)

                        // Input Level
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(.systemGray4))

                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.yellow)
                                    .frame(width: max(0, geometry.size.width * CGFloat((impulseTest.inputLevel + 60) / 60)))
                            }
                        }
                        .frame(height: 8)
                        .padding(.horizontal, 40)
                    }
                } else if impulseTest.lastResult != nil {
                    // Completed
                    VStack {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.green)

                        Text("Test Complete")
                            .font(.headline)
                            .foregroundColor(.primary)
                    }
                } else {
                    // Ready
                    VStack {
                        Image(systemName: "bolt.circle")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)

                        Text("Ready to Test")
                            .font(.headline)
                            .foregroundColor(.primary)
                    }
                }
            }
            .frame(height: 150)

            // Test Button
            Button {
                if impulseTest.isRunning {
                    impulseTest.cancel()
                } else {
                    impulseTest.runTest()
                }
            } label: {
                HStack {
                    Image(systemName: impulseTest.isRunning ? "xmark" : "play.fill")
                    Text(impulseTest.isRunning ? "Cancel" : "Run Test")
                }
                .font(.headline)
                .foregroundColor(impulseTest.isRunning ? .white : .black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(impulseTest.isRunning ? Color.red : Color.yellow)
                .cornerRadius(12)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private func resultsCard(_ result: ImpulseTestResult) -> some View {
        VStack(spacing: 16) {
            HStack {
                Text("RESULTS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Spacer()

                // Quality Score
                let score = calculateQualityScore(result)
                HStack(spacing: 4) {
                    Image(systemName: scoreIcon(score))
                        .foregroundColor(scoreColor(score))
                    Text("\(Int(score))%")
                        .font(.subheadline.bold())
                        .foregroundColor(scoreColor(score))
                }
            }

            // Main Metrics
            HStack(spacing: 20) {
                ImpulseMetricBox(
                    title: "Latency",
                    value: String(format: "%.1f", result.latencyMs),
                    unit: "ms",
                    color: result.latencyMs < 15 ? .green : (result.latencyMs < 30 ? .yellow : .red)
                )

                ImpulseMetricBox(
                    title: "Peak",
                    value: String(format: "%.1f", result.peakAmplitude),
                    unit: "dB",
                    color: result.peakAmplitude > -15 ? .green : (result.peakAmplitude > -25 ? .yellow : .orange)
                )
            }

            // Secondary Metrics
            HStack(spacing: 16) {
                SecondaryMetric(label: "Rise Time", value: String(format: "%.1f ms", result.riseTimeMs))
                SecondaryMetric(label: "Decay Time", value: String(format: "%.0f ms", result.decayTimeMs))
                SecondaryMetric(label: "Frequency", value: String(format: "%.0f Hz", result.frequency))
            }

            Divider()

            // Summary
            Text(result.summary)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    // MARK: - Helpers

    private func calculateQualityScore(_ result: ImpulseTestResult) -> Float {
        // Score based on latency and peak
        var score: Float = 100

        // Latency scoring (lower is better)
        if result.latencyMs < 10 {
            score -= 0
        } else if result.latencyMs < 20 {
            score -= 10
        } else if result.latencyMs < 30 {
            score -= 25
        } else if result.latencyMs < 50 {
            score -= 40
        } else {
            score -= 60
        }

        // Peak scoring (higher is better)
        if result.peakAmplitude > -10 {
            score -= 0
        } else if result.peakAmplitude > -20 {
            score -= 10
        } else if result.peakAmplitude > -30 {
            score -= 20
        } else {
            score -= 30
        }

        return max(0, min(100, score))
    }

    private func scoreColor(_ score: Float) -> Color {
        if score >= 80 { return .green }
        if score >= 60 { return .yellow }
        if score >= 40 { return .orange }
        return .red
    }

    private func scoreIcon(_ score: Float) -> String {
        if score >= 80 { return "star.fill" }
        if score >= 60 { return "hand.thumbsup.fill" }
        if score >= 40 { return "exclamationmark.triangle.fill" }
        return "xmark.circle.fill"
    }

    private func saveToProfile(_ result: ImpulseTestResult, profile: MicrophoneProfile) {
        let impulseProfile = ImpulseProfile(
            timestamp: Date(),
            latencyMs: result.latencyMs,
            riseTimeMs: result.riseTimeMs,
            decayTimeMs: result.decayTimeMs,
            peakAmplitude: result.peakAmplitude,
            transientResponse: determineTransientResponse(result)
        )

        profileManager.updateImpulseResponse(for: profile.id, impulse: impulseProfile)
        showSaveConfirmation = true
    }

    private func determineTransientResponse(_ result: ImpulseTestResult) -> String {
        if result.riseTimeMs < 2 {
            return "fast"
        } else if result.riseTimeMs < 5 {
            return "moderate"
        }
        return "slow"
    }
}

// MARK: - Supporting Views

private struct ImpulseInstructionRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 20)
                .foregroundColor(.yellow)
            Text(text)
        }
    }
}

private struct ImpulseMetricBox: View {
    let title: String
    let value: String
    let unit: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(color)

                Text(unit)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.tertiarySystemGroupedBackground))
        .cornerRadius(12)
    }
}

private struct SecondaryMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.bold().monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    ImpulseResponseTestView(profileManager: ProfileManager.shared)
}
