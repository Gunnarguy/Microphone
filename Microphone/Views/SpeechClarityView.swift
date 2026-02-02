//
//  SpeechClarityView.swift
//  Microphone
//
//  UI for the speech recognition clarity test
//

import SwiftUI

struct SpeechClarityView: View {
    @StateObject private var speechTest = SpeechClarityTest()
    @State private var showPhraseSelector = false
    @State private var testMode: TestMode = .standard
    @State private var beforeResult: SpeechClarityResult?
    @State private var afterResult: SpeechClarityResult?

    enum TestMode {
        case standard
        case sibilant
    }

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Speech Clarity Test")
                        .font(.headline)
                        .foregroundColor(.white)

                    Text("Uses AI speech recognition to measure clarity")
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                Spacer()

                Image(systemName: "waveform.and.mic")
                    .font(.title2)
                    .foregroundColor(.purple)
            }

            if !speechTest.isAuthorized {
                // Permission request
                unauthorizedView
            } else {
                // Main test UI
                testView
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var unauthorizedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "mic.slash.circle")
                .font(.system(size: 40))
                .foregroundColor(.orange)

            Text("Speech Recognition Required")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundColor(.white)

            if let error = speechTest.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }

            Button("Enable Speech Recognition") {
                Task {
                    await speechTest.checkAuthorization()
                }
            }
            .font(.subheadline)
            .foregroundColor(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color.purple)
            .clipShape(Capsule())
        }
        .padding()
    }

    private var testView: some View {
        VStack(spacing: 16) {
            // Test mode selector
            Picker("Test Type", selection: $testMode) {
                Text("Standard").tag(TestMode.standard)
                Text("Sibilant (High Freq)").tag(TestMode.sibilant)
            }
            .pickerStyle(.segmented)

            // Phrase display
            VStack(spacing: 8) {
                Text("SAY THIS PHRASE:")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                    .foregroundColor(.gray)

                Text(speechTest.currentPhrase.isEmpty ? "Tap Start to begin" : speechTest.currentPhrase)
                    .font(.title3)
                    .fontWeight(.medium)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            // Recognition result
            if speechTest.isListening || !speechTest.recognizedText.isEmpty {
                VStack(spacing: 8) {
                    HStack {
                        if speechTest.isListening {
                            PulsatingMicIndicator()
                        }

                        Text("RECOGNIZED:")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(2)
                            .foregroundColor(.cyan)
                    }

                    Text(speechTest.recognizedText.isEmpty ? "Listening..." : speechTest.recognizedText)
                        .font(.subheadline)
                        .foregroundColor(.cyan)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.cyan.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            // Accuracy meter
            if speechTest.accuracy > 0 {
                AccuracyMeter(accuracy: speechTest.accuracy)
            }

            // Controls
            HStack(spacing: 16) {
                Button(action: startTest) {
                    HStack {
                        Image(systemName: speechTest.isListening ? "stop.fill" : "play.fill")
                        Text(speechTest.isListening ? "Stop" : "Start Test")
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(speechTest.isListening ? Color.red : Color.purple)
                    .clipShape(Capsule())
                }

                Button(action: { showPhraseSelector = true }) {
                    Image(systemName: "text.quote")
                        .font(.headline)
                        .foregroundColor(.purple)
                        .padding()
                        .background(Color.purple.opacity(0.2))
                        .clipShape(Circle())
                }
            }

            // Before/After comparison
            if beforeResult != nil || afterResult != nil {
                comparisonSection
            }
        }
        .sheet(isPresented: $showPhraseSelector) {
            PhraseSelectorView(onSelect: { phrase in
                speechTest.startTest(phrase: phrase)
                showPhraseSelector = false
            })
        }
    }

    private var comparisonSection: some View {
        VStack(spacing: 12) {
            Text("BEFORE/AFTER COMPARISON")
                .font(.system(size: 10, weight: .bold))
                .tracking(2)
                .foregroundColor(.gray)

            HStack(spacing: 20) {
                // Before
                VStack(spacing: 4) {
                    Text("Before")
                        .font(.caption)
                        .foregroundColor(.orange)

                    Text(beforeResult.map { String(format: "%.0f%%", $0.accuracy) } ?? "—")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Button("Record") {
                        if speechTest.accuracy > 0 {
                            beforeResult = speechTest.generateResult()
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.orange)
                    .disabled(speechTest.accuracy == 0)
                }
                .frame(maxWidth: .infinity)

                // Improvement
                if let before = beforeResult, let after = afterResult {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.right")
                            .foregroundColor(.gray)

                        let improvement = after.accuracy - before.accuracy
                        Text(String(format: "%+.0f%%", improvement))
                            .font(.headline)
                            .foregroundColor(improvement >= 0 ? .green : .red)
                    }
                }

                // After
                VStack(spacing: 4) {
                    Text("After")
                        .font(.caption)
                        .foregroundColor(.cyan)

                    Text(afterResult.map { String(format: "%.0f%%", $0.accuracy) } ?? "—")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Button("Record") {
                        if speechTest.accuracy > 0 {
                            afterResult = speechTest.generateResult()
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.cyan)
                    .disabled(speechTest.accuracy == 0)
                }
                .frame(maxWidth: .infinity)
            }
            .padding()
            .background(Color.black.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func startTest() {
        if speechTest.isListening {
            speechTest.stopListening()
        } else {
            switch testMode {
            case .standard:
                speechTest.startTest()
            case .sibilant:
                speechTest.startSibilantTest()
            }
        }
    }
}

/// Pulsating microphone indicator
struct PulsatingMicIndicator: View {
    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.red.opacity(0.3))
                .frame(width: 24, height: 24)
                .scaleEffect(isPulsing ? 1.5 : 1.0)
                .opacity(isPulsing ? 0 : 0.6)

            Circle()
                .fill(Color.red)
                .frame(width: 12, height: 12)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }
}

/// Accuracy visualization meter
struct AccuracyMeter: View {
    let accuracy: Float

    private var color: Color {
        if accuracy >= 80 { return .green }
        if accuracy >= 60 { return .yellow }
        if accuracy >= 40 { return .orange }
        return .red
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Accuracy")
                    .font(.caption)
                    .foregroundColor(.gray)

                Spacer()

                Text(String(format: "%.0f%%", accuracy))
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(color)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.3))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(width: geometry.size.width * CGFloat(accuracy / 100))
                }
            }
            .frame(height: 8)
        }
        .padding()
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Phrase selection sheet
struct PhraseSelectorView: View {
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Standard Phrases") {
                    ForEach(SpeechClarityTest.testPhrases, id: \.self) { phrase in
                        Button(action: { onSelect(phrase) }) {
                            Text(phrase)
                                .foregroundColor(.primary)
                        }
                    }
                }

                Section("High Frequency (Sibilant) Phrases") {
                    ForEach(SpeechClarityTest.sibilantPhrases, id: \.self) { phrase in
                        Button(action: { onSelect(phrase) }) {
                            VStack(alignment: .leading) {
                                Text(phrase)
                                Text("Tests S, SH, CH sounds")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Select Phrase")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        SpeechClarityView()
            .padding()
    }
}
