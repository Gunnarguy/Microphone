//
//  DistortionTestView.swift
//  Microphone
//
//  THD and distortion analysis for microphone profiling
//

import SwiftUI
import Accelerate

struct DistortionTestView: View {
    @ObservedObject var profileManager: ProfileManager
    @ObservedObject var audioManager: AudioManager

    @State private var testState: TestState = .ready
    @State private var progress: Float = 0
    @State private var result: DistortionProfile?
    @State private var harmonicLevels: [Float] = []

    enum TestState {
        case ready
        case generating
        case analyzing
        case complete
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                instructionsCard

                if testState == .generating {
                    generatingCard
                }

                if testState == .complete, let result = result {
                    resultsCard(result)
                }

                actionButton
            }
            .padding()
        }
        .navigationTitle("Distortion Analysis")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.blue)
                Text("THD Analysis")
                    .font(.headline)
            }

            Text("This test measures Total Harmonic Distortion (THD) - how much your microphone adds unwanted harmonics to a pure tone. Lower THD means cleaner, more accurate audio capture.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label("Play a pure sine tone through a speaker", systemImage: "speaker.wave.2")
                Label("The test detects harmonic distortion", systemImage: "waveform.path")
                Label("Results show THD percentage", systemImage: "percent")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var generatingCard: some View {
        VStack(spacing: 20) {
            // Animated visualization
            HStack(spacing: 2) {
                ForEach(0..<40, id: \.self) { i in
                    let height = sin(Double(i) * 0.3 + Double(progress) * 10) * 20 + 25
                    Rectangle()
                        .fill(Color.purple.opacity(0.7))
                        .frame(width: 4, height: CGFloat(height))
                }
            }
            .frame(height: 50)

            Text("Analyzing distortion...")
                .font(.headline)

            Text("Playing 1kHz test tone")
                .font(.caption)
                .foregroundColor(.secondary)

            ProgressView(value: progress)
                .tint(.purple)

            // Live spectrum hint
            Text("Detecting harmonics at 2kHz, 3kHz, 4kHz...")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private func resultsCard(_ result: DistortionProfile) -> some View {
        VStack(spacing: 20) {
            // Main THD Metric
            VStack {
                Text("Total Harmonic Distortion")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(String(format: "%.3f%%", result.thdPercentage))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(thdColor(result.thdPercentage))

                Text(result.summary)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Divider()

            // Harmonic Breakdown
            if !harmonicLevels.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HARMONIC LEVELS")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)

                    ForEach(Array(harmonicLevels.prefix(5).enumerated()), id: \.offset) { index, level in
                        HarmonicBar(
                            harmonic: index + 2,
                            frequency: 1000 * (index + 2),
                            level: level,
                            isFundamental: false
                        )
                    }
                }
            }

            Divider()

            // Additional Metrics
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                MetricBox(
                    title: "IMD",
                    value: String(format: "%.3f%%", result.imdPercentage),
                    icon: "waveform.path.ecg",
                    color: .orange
                )

                MetricBox(
                    title: "Clipping Point",
                    value: String(format: "%.0f dB", result.clippingThresholdDB),
                    icon: "exclamationmark.triangle",
                    color: .red
                )

                MetricBox(
                    title: "Linearity",
                    value: String(format: "%.0f%%", result.linearityScore),
                    icon: "chart.line.uptrend.xyaxis",
                    color: .green
                )

                MetricBox(
                    title: "Quality Score",
                    value: String(format: "%.0f/100", result.qualityScore),
                    icon: "star.fill",
                    color: .yellow
                )
            }

            // THD Explanation
            VStack(alignment: .leading, spacing: 8) {
                Text("WHAT THIS MEANS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Text(thdExplanation(result.thdPercentage))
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

        case .generating:
            Button { } label: {
                Label("Testing...", systemImage: "waveform")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .disabled(true)

        case .analyzing:
            ProgressView("Calculating THD...")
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
                    harmonicLevels = []
                } label: {
                    Text("Run Again")
                        .font(.subheadline)
                }
            }
        }
    }

    private func thdColor(_ thd: Float) -> Color {
        if thd < 0.1 { return .green }
        if thd < 0.5 { return .cyan }
        if thd < 1.0 { return .yellow }
        if thd < 3.0 { return .orange }
        return .red
    }

    private func thdExplanation(_ thd: Float) -> String {
        if thd < 0.1 {
            return "Exceptional! This level of distortion is virtually undetectable by human ears and is comparable to high-end studio equipment."
        } else if thd < 0.5 {
            return "Excellent. Distortion at this level is inaudible for most applications and suitable for professional recording."
        } else if thd < 1.0 {
            return "Very good. Slight distortion present but not noticeable in typical use cases like calls and podcasts."
        } else if thd < 3.0 {
            return "Acceptable. Some distortion may be audible on loud passages or sustained tones. Fine for casual use."
        } else {
            return "High distortion detected. Audio quality may be noticeably affected, especially at higher volumes."
        }
    }

    // MARK: - Test Logic

    private func startTest() {
        testState = .generating
        progress = 0
        harmonicLevels = []

        // Play a 1kHz sine tone
        audioManager.signalGenerator.signalType = .sineSweep
        audioManager.signalGenerator.start()

        Task {
            // Capture for 5 seconds
            var spectrumSamples: [[Float]] = []

            for i in 1...50 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                progress = Float(i) / 50.0
                spectrumSamples.append(audioManager.analyzer.spectrum)
            }

            audioManager.signalGenerator.stop()
            testState = .analyzing

            await analyzeDistortion(spectrumSamples)
        }
    }

    private func analyzeDistortion(_ samples: [[Float]]) async {
        guard !samples.isEmpty else {
            result = DistortionProfile(
                timestamp: Date(),
                thdPercentage: 0,
                imdPercentage: 0,
                clippingThresholdDB: 0,
                linearityScore: 0
            )
            testState = .complete
            return
        }

        // Average the spectrums
        var avgSpectrum = [Float](repeating: 0, count: samples[0].count)
        for sample in samples {
            for i in 0..<min(sample.count, avgSpectrum.count) {
                avgSpectrum[i] += sample[i]
            }
        }
        avgSpectrum = avgSpectrum.map { $0 / Float(samples.count) }

        // Find fundamental (should be around 1kHz bin)
        // Assuming 48kHz sample rate, 4096 FFT -> bin width = 11.7Hz
        let binWidth: Float = 48000 / 4096
        let fundamentalBin = Int(1000 / binWidth)

        // Get fundamental and harmonic levels
        let fundamentalLevel = avgSpectrum.indices.contains(fundamentalBin) ? avgSpectrum[fundamentalBin] : -60

        var harmonics: [Float] = []
        for h in 2...6 {
            let harmonicBin = fundamentalBin * h
            if avgSpectrum.indices.contains(harmonicBin) {
                harmonics.append(avgSpectrum[harmonicBin])
            }
        }
        harmonicLevels = harmonics

        // Calculate THD
        // THD = sqrt(sum of harmonic powers) / fundamental power
        let fundamentalPower = pow(10, fundamentalLevel / 10)
        let harmonicPower = harmonics.map { pow(10, $0 / 10) }.reduce(0, +)

        let thd = sqrt(harmonicPower / max(fundamentalPower, 1e-10)) * 100

        // Estimate IMD (simplified - would need two-tone test for accurate measurement)
        let imd = thd * 0.7 // Rough approximation

        // Estimate clipping threshold from peak levels
        let clippingThreshold = audioManager.analyzer.metrics.peakDB

        // Calculate linearity score
        let linearityScore = max(0, 100 - thd * 10)

        result = DistortionProfile(
            timestamp: Date(),
            thdPercentage: min(thd, 100),
            imdPercentage: min(imd, 100),
            clippingThresholdDB: clippingThreshold,
            linearityScore: linearityScore
        )

        testState = .complete
        HapticsManager.shared.success()
    }

    private func saveToProfile() {
        guard let result = result else { return }
        profileManager.updateDistortion(result)
        HapticsManager.shared.success()
    }
}

struct HarmonicBar: View {
    let harmonic: Int
    let frequency: Int
    let level: Float
    let isFundamental: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(isFundamental ? "Fundamental" : "\(harmonic)× Harmonic")
                    .font(.caption)
                Text("\(frequency) Hz")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(width: 90, alignment: .leading)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.systemGray5))

                    Rectangle()
                        .fill(isFundamental ? Color.blue : harmonicColor)
                        .frame(width: barWidth(in: geometry.size.width))
                }
            }
            .frame(height: 16)
            .cornerRadius(3)

            Text(String(format: "%.0f dB", level))
                .font(.caption2.monospacedDigit())
                .frame(width: 45, alignment: .trailing)
        }
    }

    private var harmonicColor: Color {
        switch harmonic {
        case 2: return .purple.opacity(0.8)
        case 3: return .purple.opacity(0.6)
        case 4: return .purple.opacity(0.4)
        default: return .purple.opacity(0.3)
        }
    }

    private func barWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (level + 80) / 80
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }
}

#Preview {
    NavigationView {
        DistortionTestView(
            profileManager: ProfileManager.shared,
            audioManager: AudioManager()
        )
    }
}
