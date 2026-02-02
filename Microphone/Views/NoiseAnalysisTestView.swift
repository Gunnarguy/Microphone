//
//  NoiseAnalysisTestView.swift
//  Microphone
//
//  Noise floor and self-noise analysis for microphone profiling
//

import SwiftUI

struct NoiseAnalysisTestView: View {
    @ObservedObject var profileManager: ProfileManager
    @ObservedObject var audioManager: AudioManager

    @State private var testState: TestState = .ready
    @State private var progress: Float = 0
    @State private var samples: [[Float]] = []
    @State private var result: NoiseProfile?

    enum TestState {
        case ready
        case capturing
        case analyzing
        case complete
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                instructionsCard

                if testState == .capturing {
                    capturingCard
                }

                if testState == .complete, let result = result {
                    resultsCard(result)
                }

                actionButton
            }
            .padding()
        }
        .navigationTitle("Noise Analysis")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.blue)
                Text("Noise Floor Test")
                    .font(.headline)
            }

            Text("This test measures your microphone's self-noise (the noise it produces when there's no sound input). Lower is better - professional mics typically have noise floors below -60dB.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label("Find the quietest room possible", systemImage: "speaker.slash.fill")
                Label("Turn off fans, AC, and other noise sources", systemImage: "wind")
                Label("Keep completely still during the test", systemImage: "figure.stand")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var capturingCard: some View {
        VStack(spacing: 20) {
            // Animated waveform indicator
            HStack(spacing: 4) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(Color.cyan.opacity(0.7))
                        .frame(width: 4, height: CGFloat.random(in: 10...40))
                        .animation(.easeInOut(duration: 0.3).repeatForever(), value: progress)
                }
            }
            .frame(height: 50)

            Text("Listening for silence...")
                .font(.headline)

            ProgressView(value: progress)
                .tint(.cyan)

            // Live level
            HStack {
                Text("Current Level:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(String(format: "%.1f dB", audioManager.inputLevel))
                    .font(.caption.monospacedDigit().bold())
                    .foregroundColor(audioManager.inputLevel < -50 ? .green : .orange)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private func resultsCard(_ result: NoiseProfile) -> some View {
        VStack(spacing: 20) {
            // Main Metric
            VStack {
                Text("Noise Floor")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(String(format: "%.1f dB", result.noiseFloorDB))
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundColor(noiseFloorColor(result.noiseFloorDB))

                Text(result.summary)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Divider()

            // Additional Metrics
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                MetricBox(
                    title: "SNR Estimate",
                    value: String(format: "%.1f dB", result.snrEstimate),
                    icon: "chart.bar.fill",
                    color: .purple
                )

                MetricBox(
                    title: "Spectral Flatness",
                    value: String(format: "%.2f", result.spectralFlatness),
                    icon: "waveform.path",
                    color: .orange
                )

                MetricBox(
                    title: "Noise Type",
                    value: result.noiseType.capitalized,
                    icon: "waveform",
                    color: .cyan
                )

                MetricBox(
                    title: "Quality Score",
                    value: String(format: "%.0f/100", result.qualityScore),
                    icon: "star.fill",
                    color: .yellow
                )
            }

            // Noise Type Explanation
            VStack(alignment: .leading, spacing: 8) {
                Text("NOISE CHARACTERISTICS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Text(noiseTypeExplanation(result.noiseType))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    @ViewBuilder
    private var actionButton: some View {
        switch testState {
        case .ready:
            Button {
                startTest()
            } label: {
                Label("Start Test", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }

        case .capturing:
            Button {
                // Can't stop early - need complete sample
            } label: {
                Label("Capturing...", systemImage: "waveform")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .disabled(true)

        case .analyzing:
            ProgressView("Analyzing...")
                .frame(maxWidth: .infinity)
                .padding()

        case .complete:
            VStack(spacing: 12) {
                Button {
                    saveToProfile()
                } label: {
                    Label("Save to Profile", systemImage: "square.and.arrow.down")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }

                Button {
                    testState = .ready
                    result = nil
                } label: {
                    Text("Run Again")
                        .font(.subheadline)
                }
            }
        }
    }

    private func noiseFloorColor(_ level: Float) -> Color {
        if level < -65 { return .green }
        if level < -55 { return .cyan }
        if level < -45 { return .yellow }
        return .orange
    }

    private func noiseTypeExplanation(_ type: String) -> String {
        switch type.lowercased() {
        case "white":
            return "White noise has equal energy at all frequencies. Often sounds like static or hiss."
        case "pink":
            return "Pink noise has more energy at lower frequencies. Sounds more natural than white noise."
        case "hum":
            return "Hum typically comes from electrical interference (50/60Hz). Check for nearby power cables."
        case "hiss":
            return "Hiss is high-frequency noise, often from preamp circuits or gain staging issues."
        default:
            return "Mixed noise characteristics detected."
        }
    }

    // MARK: - Test Logic

    private func startTest() {
        testState = .capturing
        progress = 0
        samples = []

        Task {
            // Capture for 5 seconds
            for i in 1...50 {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                progress = Float(i) / 50.0
            }

            testState = .analyzing
            await analyzeResults()
        }
    }

    private func analyzeResults() async {
        // Get metrics from analyzer
        _ = audioManager.analyzer.metrics
        let spectrum = audioManager.analyzer.spectrum

        // Calculate spectral flatness
        let flatness = calculateSpectralFlatness(spectrum)

        // Determine noise type
        let noiseType = determineNoiseType(spectrum: spectrum, flatness: flatness)

        // Estimate SNR (compare peaks to floor)
        let snrEstimate = estimateSNR(spectrum: spectrum)

        result = NoiseProfile(
            timestamp: Date(),
            noiseFloorDB: audioManager.inputLevel,
            snrEstimate: snrEstimate,
            spectralFlatness: flatness,
            dominantNoiseFrequency: findDominantFrequency(spectrum),
            noiseType: noiseType
        )

        testState = .complete
    }

    private func calculateSpectralFlatness(_ spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        // Convert from dB to linear
        let linear = spectrum.map { pow(10, $0 / 20) }

        // Geometric mean
        let logSum = linear.map { log(max($0, 1e-10)) }.reduce(0, +)
        let geometricMean = exp(logSum / Float(linear.count))

        // Arithmetic mean
        let arithmeticMean = linear.reduce(0, +) / Float(linear.count)

        // Flatness is ratio of geometric to arithmetic mean
        return geometricMean / max(arithmeticMean, 1e-10)
    }

    private func determineNoiseType(spectrum: [Float], flatness: Float) -> String {
        // High flatness = white noise
        if flatness > 0.7 {
            return "white"
        }

        // Check for hum (energy concentrated at low frequencies)
        let lowEnergy = spectrum.prefix(10).reduce(0, +) / 10
        let highEnergy = spectrum.suffix(100).reduce(0, +) / 100

        if lowEnergy > highEnergy + 10 {
            // Check for specific 50/60Hz peaks
            return "hum"
        }

        if highEnergy > lowEnergy + 5 {
            return "hiss"
        }

        // Default to pink noise
        return "pink"
    }

    private func estimateSNR(spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        let sorted = spectrum.sorted()
        let noiseFloor = sorted.prefix(spectrum.count / 4).reduce(0, +) / Float(spectrum.count / 4)
        let signalPeak = sorted.suffix(10).reduce(0, +) / 10

        return signalPeak - noiseFloor
    }

    private func findDominantFrequency(_ spectrum: [Float]) -> Float? {
        guard let maxIndex = spectrum.indices.max(by: { spectrum[$0] < spectrum[$1] }) else { return nil }

        // Convert bin to frequency (assuming 48kHz sample rate, 4096 FFT)
        let binWidth: Float = 48000 / 4096
        return Float(maxIndex) * binWidth
    }

    private func saveToProfile() {
        guard let result = result else { return }
        profileManager.updateNoiseCharacteristics(result)
        HapticsManager.shared.success()
    }
}

struct MetricBox: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)

            Text(value)
                .font(.headline.monospacedDigit())

            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray5))
        .cornerRadius(12)
    }
}

#Preview {
    NavigationView {
        NoiseAnalysisTestView(
            profileManager: ProfileManager.shared,
            audioManager: AudioManager()
        )
    }
}
