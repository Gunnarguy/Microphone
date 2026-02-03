//
//  NoiseClassifierView.swift
//  Microphone
//
//  UI for real-time sound classification
//

import SwiftUI

struct NoiseClassifierView: View {
    @StateObject private var classifier = NoiseClassifier()
    @State private var showHistory = false

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading) {
                    Text("Sound Classifier")
                        .font(.headline)

                    Text("AI-powered noise identification")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if !classifier.classificationHistory.isEmpty {
                    Button {
                        showHistory.toggle()
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                }
            }

            if let error = classifier.errorMessage {
                // Error state
                errorView(error)
            } else if classifier.isListening {
                // Active classification view
                activeClassificationView
            } else {
                // Start view
                startView
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.5))
        .cornerRadius(16)
        .sheet(isPresented: $showHistory) {
            classificationHistorySheet
        }
    }

    // MARK: - Views

    private var startView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.purple.opacity(0.1))
                    .frame(width: 100, height: 100)

                Image(systemName: "ear.and.waveform")
                    .font(.system(size: 40))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }

            Text("Uses Apple's Sound Analysis AI to identify\nwhat sounds are in your environment")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button {
                classifier.startListening()
            } label: {
                Label("Start Listening", systemImage: "ear")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
            }
        }
        .padding()
    }

    private var activeClassificationView: some View {
        VStack(spacing: 16) {
            // Dominant sound
            if let dominant = classifier.dominantSound {
                dominantSoundCard(dominant)
            }

            // Classification bars
            VStack(spacing: 8) {
                ForEach(classifier.currentClassifications) { classification in
                    classificationBar(classification)
                }
            }

            // Listening indicator
            HStack {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                    .modifier(PulsingModifier())

                Text("Listening...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Stop button
            Button {
                classifier.stopListening()
            } label: {
                Label("Stop Listening", systemImage: "stop.fill")
                    .foregroundColor(.red)
            }
        }
        .padding()
    }

    private func dominantSoundCard(_ sound: SoundClassification) -> some View {
        VStack(spacing: 8) {
            Image(systemName: sound.icon)
                .font(.system(size: 40))
                .foregroundColor(.purple)

            Text(sound.displayName)
                .font(.title2.bold())

            Text("\(sound.confidencePercentage)% confidence")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.purple.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.purple.opacity(0.3), lineWidth: 1)
                )
        )
    }

    private func classificationBar(_ classification: SoundClassification) -> some View {
        HStack {
            Image(systemName: classification.icon)
                .frame(width: 24)
                .foregroundColor(.secondary)

            Text(classification.displayName)
                .font(.caption)
                .lineLimit(1)

            Spacer()

            // Confidence bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(.systemGray5))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [.purple, .blue],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * classification.confidence)
                }
            }
            .frame(width: 80, height: 8)

            Text("\(classification.confidencePercentage)%")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 35, alignment: .trailing)
        }
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)

            Text(error)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }

    private var classificationHistorySheet: some View {
        NavigationStack {
            List {
                ForEach(classifier.classificationHistory.reversed()) { classification in
                    HStack {
                        Image(systemName: classification.icon)
                            .frame(width: 30)
                            .foregroundColor(.purple)

                        VStack(alignment: .leading) {
                            Text(classification.displayName)
                                .font(.headline)

                            Text(classification.timestamp, style: .time)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Text("\(classification.confidencePercentage)%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Sound History")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Done") {
                        showHistory = false
                    }
                }
            }
        }
    }
}

// MARK: - Pulsing Modifier

private struct PulsingModifier: ViewModifier {
    @State private var isPulsing = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPulsing ? 1.5 : 1.0)
            .opacity(isPulsing ? 0.5 : 1.0)
            .animation(
                .easeInOut(duration: 0.8)
                .repeatForever(autoreverses: true),
                value: isPulsing
            )
            .onAppear {
                isPulsing = true
            }
    }
}

#Preview {
    NoiseClassifierView()
        .padding()
}
