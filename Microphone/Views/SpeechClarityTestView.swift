//
//  SpeechClarityTestView.swift
//  Microphone
//
//  Speech recognition clarity test with ProfileManager integration
//

import SwiftUI
import Speech

struct SpeechClarityTestView: View {
    @StateObject private var speechTest = SpeechClarityTest()
    @ObservedObject var profileManager: ProfileManager

    @Environment(\.dismiss) private var dismiss

    @State private var testResults: [SpeechClarityTestResult] = []
    @State private var showInfo = false
    @State private var showSaveConfirmation = false
    @State private var selectedTestType: TestType = .standard

    enum TestType: String, CaseIterable {
        case standard = "Standard"
        case sibilant = "Sibilant (High Freq)"
        case custom = "Custom"
    }

    struct SpeechClarityTestResult: Identifiable {
        let id = UUID()
        let phrase: String
        let recognized: String
        let accuracy: Float
        let isSibilant: Bool
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Authorization Status
                    if !speechTest.isAuthorized {
                        authorizationCard
                    } else {
                        // Test Type Selection
                        testTypeSelector

                        // Current Test Card
                        currentTestCard

                        // Results History
                        if !testResults.isEmpty {
                            resultsHistoryCard
                        }

                        // Summary & Save
                        if testResults.count >= 2 {
                            summaryCard
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Speech Clarity")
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
            .alert("Speech Clarity Test", isPresented: $showInfo) {
                Button("OK") {}
            } message: {
                Text("This test measures how accurately your microphone captures speech.\n\nRead the displayed phrase aloud. The speech recognition accuracy indicates how well the microphone preserves vocal frequencies.\n\nSibilant tests focus on high-frequency sounds (S, SH, TH) which are often lost with poor mics.")
            }
            .alert("Saved!", isPresented: $showSaveConfirmation) {
                Button("OK") {}
            } message: {
                Text("Speech clarity results saved to your profile.")
            }
        }
    }

    // MARK: - Views

    private var authorizationCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 50))
                .foregroundColor(.red)

            Text("Speech Recognition Required")
                .font(.headline)

            if let error = speechTest.errorMessage {
                Text(error)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Request Permission") {
                Task {
                    await speechTest.checkAuthorization()
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var testTypeSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TEST TYPE")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            Picker("Test Type", selection: $selectedTestType) {
                ForEach(TestType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)

            Text(testTypeDescription)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var testTypeDescription: String {
        switch selectedTestType {
        case .standard:
            return "Tests overall speech intelligibility with common phrases"
        case .sibilant:
            return "Tests high-frequency capture with S, SH, and TH sounds"
        case .custom:
            return "Uses a variety of phrase types for comprehensive testing"
        }
    }

    private var currentTestCard: some View {
        VStack(spacing: 20) {
            // Phrase to Speak
            VStack(spacing: 8) {
                Text("SAY THIS PHRASE")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Text(speechTest.currentPhrase.isEmpty ? "Press Start to begin" : "\"\(speechTest.currentPhrase)\"")
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                    .foregroundColor(speechTest.currentPhrase.isEmpty ? .secondary : .primary)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color(.tertiarySystemGroupedBackground))
                    .cornerRadius(12)
            }

            // Recognition Status
            if speechTest.isListening {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 12, height: 12)
                            .overlay(
                                Circle()
                                    .stroke(Color.red.opacity(0.5), lineWidth: 4)
                                    .scaleEffect(1.5)
                            )

                        Text("Listening...")
                            .font(.headline)
                            .foregroundColor(.red)
                    }

                    // Recognized Text
                    Text(speechTest.recognizedText.isEmpty ? "..." : speechTest.recognizedText)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color(.tertiarySystemGroupedBackground))
                        .cornerRadius(8)

                    // Live Accuracy
                    HStack {
                        Text("Accuracy:")
                        Text(String(format: "%.0f%%", speechTest.accuracy))
                            .font(.headline)
                            .foregroundColor(accuracyColor(speechTest.accuracy))
                    }
                }
            }

            // Controls
            HStack(spacing: 16) {
                if speechTest.isListening {
                    Button {
                        finishCurrentTest()
                    } label: {
                        HStack {
                            Image(systemName: "stop.fill")
                            Text("Done")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .cornerRadius(12)
                    }
                } else {
                    Button {
                        startTest()
                    } label: {
                        HStack {
                            Image(systemName: "mic.fill")
                            Text("Start Test")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.purple)
                        .cornerRadius(12)
                    }
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var resultsHistoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TEST RESULTS (\(testResults.count))")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Spacer()

                Button("Clear") {
                    testResults.removeAll()
                }
                .font(.caption)
                .foregroundColor(.red)
            }

            ForEach(testResults) { result in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.phrase)
                            .font(.subheadline)
                            .lineLimit(1)

                        Text("→ \(result.recognized)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.0f%%", result.accuracy))
                            .font(.headline.monospacedDigit())
                            .foregroundColor(accuracyColor(result.accuracy))

                        if result.isSibilant {
                            Text("HF")
                                .font(.caption2)
                                .padding(.horizontal, 4)
                                .background(Color.purple.opacity(0.2))
                                .cornerRadius(4)
                        }
                    }
                }
                .padding(.vertical, 8)

                if result.id != testResults.last?.id {
                    Divider()
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var summaryCard: some View {
        VStack(spacing: 16) {
            HStack {
                Text("SUMMARY")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Spacer()
            }

            // Average Scores
            HStack(spacing: 20) {
                VStack {
                    Text(String(format: "%.0f", averageAccuracy))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(accuracyColor(averageAccuracy))
                    Text("Overall")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)

                if sibilantAccuracy > 0 {
                    VStack {
                        Text(String(format: "%.0f", sibilantAccuracy))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundColor(accuracyColor(sibilantAccuracy))
                        Text("High Freq")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            // Interpretation
            Text(interpretResults())
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            // Save Button
            if let profile = profileManager.currentProfile {
                Button {
                    saveToProfile(profile)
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
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    // MARK: - Computed Properties

    private var averageAccuracy: Float {
        guard !testResults.isEmpty else { return 0 }
        return testResults.map { $0.accuracy }.reduce(0, +) / Float(testResults.count)
    }

    private var sibilantAccuracy: Float {
        let sibilantResults = testResults.filter { $0.isSibilant }
        guard !sibilantResults.isEmpty else { return 0 }
        return sibilantResults.map { $0.accuracy }.reduce(0, +) / Float(sibilantResults.count)
    }

    // MARK: - Actions

    private func startTest() {
        switch selectedTestType {
        case .standard:
            speechTest.startTest()
        case .sibilant:
            speechTest.startSibilantTest()
        case .custom:
            // Alternate between types
            if testResults.count % 2 == 0 {
                speechTest.startTest()
            } else {
                speechTest.startSibilantTest()
            }
        }
    }

    private func finishCurrentTest() {
        let result = SpeechClarityTestResult(
            phrase: speechTest.currentPhrase,
            recognized: speechTest.recognizedText,
            accuracy: speechTest.accuracy,
            isSibilant: selectedTestType == .sibilant || SpeechClarityTest.sibilantPhrases.contains(speechTest.currentPhrase)
        )

        testResults.append(result)
        speechTest.stopListening()
    }

    private func saveToProfile(_ profile: MicrophoneProfile) {
        let clarityProfile = SpeechClarityProfile(
            timestamp: Date(),
            clarityScore: averageAccuracy,
            intelligibilityIndex: averageAccuracy / 100.0,
            frequencyBalance: determineFrequencyBalance(),
            sibilanceLevel: determineSibilanceLevel(),
            recognizedSampleText: testResults.last?.recognized
        )

        profileManager.updateSpeechClarity(for: profile.id, clarity: clarityProfile)
        showSaveConfirmation = true
    }

    private func determineFrequencyBalance() -> String {
        // Determine based on sibilant vs standard test performance
        if sibilantAccuracy > averageAccuracy + 10 {
            return "bright"
        } else if sibilantAccuracy < averageAccuracy - 10 {
            return "warm"
        }
        return "neutral"
    }

    private func determineSibilanceLevel() -> String {
        if sibilantAccuracy >= 85 {
            return "normal"
        } else if sibilantAccuracy >= 60 {
            return "muted"
        }
        return "harsh"
    }

    // MARK: - Helpers

    private func accuracyColor(_ accuracy: Float) -> Color {
        if accuracy >= 90 { return .green }
        if accuracy >= 70 { return .yellow }
        if accuracy >= 50 { return .orange }
        return .red
    }

    private func interpretResults() -> String {
        if averageAccuracy >= 90 {
            return "Excellent speech capture - suitable for professional recording and transcription"
        } else if averageAccuracy >= 75 {
            return "Good clarity - suitable for calls and voice memos"
        } else if averageAccuracy >= 60 {
            return "Fair clarity - may struggle with complex speech"
        } else {
            return "Poor clarity - microphone may have issues or environment is too noisy"
        }
    }
}

#Preview {
    SpeechClarityTestView(profileManager: ProfileManager.shared)
}
