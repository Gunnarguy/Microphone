//
//  FrequencyResponseTestView.swift
//  Microphone
//
//  Comprehensive frequency response test for microphone profiling
//

import SwiftUI
import AVFoundation

struct FrequencyResponseTestView: View {
    @ObservedObject var profileManager: ProfileManager
    @ObservedObject var audioManager: AudioManager

    @State private var testState: TestState = .ready
    @State private var progress: Float = 0
    @State private var capturedSpectrum: [Float] = []
    @State private var bandLevels: [String: Float] = [:]
    @State private var result: FrequencyResponseProfile?

    enum TestState {
        case ready
        case capturing
        case analyzing
        case complete
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Instructions
                instructionsCard

                // Live Spectrum
                if testState == .capturing || testState == .complete {
                    spectrumCard
                }

                // Progress
                if testState == .capturing {
                    progressCard
                }

                // Results
                if testState == .complete, let result = result {
                    resultsCard(result)
                }

                // Action Button
                actionButton
            }
            .padding()
        }
        .navigationTitle("Frequency Response")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.blue)
                Text("How This Test Works")
                    .font(.headline)
            }

            Text("This test analyzes how your microphone responds across the full frequency spectrum (20Hz to 20kHz). A flat response means the mic captures all frequencies equally.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label("Play test tones through an external speaker", systemImage: "speaker.wave.3")
                Label("Keep the phone at a consistent distance", systemImage: "ruler")
                Label("Minimize background noise", systemImage: "speaker.slash")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var spectrumCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FREQUENCY SPECTRUM")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            SpectrumView(
                spectrum: testState == .complete ? capturedSpectrum : audioManager.analyzer.spectrum,
                comparisonSpectrum: nil,
                showComparison: false
            )
            .frame(height: 180)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var progressCard: some View {
        VStack(spacing: 16) {
            Text("Capturing frequency response...")
                .font(.headline)

            ProgressView(value: progress)
                .tint(.accentColor)

            Text("Play sweep tone now")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private func resultsCard(_ result: FrequencyResponseProfile) -> some View {
        VStack(spacing: 20) {
            // Score
            HStack {
                VStack(alignment: .leading) {
                    Text("Flatness Score")
                        .font(.headline)
                    Text(result.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text(String(format: "%.0f", result.flatnessScore))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(scoreColor(result.flatnessScore))
            }

            Divider()

            // Band Breakdown
            VStack(alignment: .leading, spacing: 12) {
                Text("FREQUENCY BANDS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                BandLevelRow(name: "Sub-Bass", range: "20-60Hz", level: result.subBass)
                BandLevelRow(name: "Bass", range: "60-250Hz", level: result.bass)
                BandLevelRow(name: "Low Mids", range: "250-500Hz", level: result.lowMids)
                BandLevelRow(name: "Mids", range: "500-2kHz", level: result.mids)
                BandLevelRow(name: "High Mids", range: "2-4kHz", level: result.highMids)
                BandLevelRow(name: "Presence", range: "4-6kHz", level: result.presence)
                BandLevelRow(name: "Brilliance", range: "6-20kHz", level: result.brilliance)
            }

            Divider()

            // Extension Info
            HStack {
                VStack(alignment: .leading) {
                    Text("Low Extension")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.0f Hz", result.lowFrequencyExtension))
                        .font(.headline.monospacedDigit())
                }

                Spacer()

                VStack(alignment: .trailing) {
                    Text("High Extension")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.0f Hz", result.highFrequencyExtension))
                        .font(.headline.monospacedDigit())
                }
            }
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
                stopTest()
            } label: {
                Label("Stop Capture", systemImage: "stop.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.red)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }

        case .analyzing:
            ProgressView()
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

    private func scoreColor(_ score: Float) -> Color {
        if score >= 85 { return .green }
        if score >= 70 { return .cyan }
        if score >= 55 { return .yellow }
        return .orange
    }

    // MARK: - Test Logic

    private func startTest() {
        testState = .capturing
        progress = 0
        capturedSpectrum = []

        // Start the signal generator with sweep
        audioManager.signalGenerator.signalType = .sineSweep
        audioManager.signalGenerator.start()

        // Capture for 5 seconds
        Task {
            for i in 1...50 {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                progress = Float(i) / 50.0

                // Accumulate spectrum
                if capturedSpectrum.isEmpty {
                    capturedSpectrum = audioManager.analyzer.spectrum
                } else {
                    // Average with existing
                    for j in 0..<min(capturedSpectrum.count, audioManager.analyzer.spectrum.count) {
                        capturedSpectrum[j] = (capturedSpectrum[j] + audioManager.analyzer.spectrum[j]) / 2
                    }
                }
            }

            stopTest()
        }
    }

    private func stopTest() {
        audioManager.signalGenerator.stop()
        testState = .analyzing

        Task {
            await analyzeResults()
        }
    }

    private func analyzeResults() async {
        // Analyze the captured spectrum
        let bands = audioManager.analyzer.metrics.bands

        // Calculate flatness score (how close all bands are to each other)
        let bandValues = [bands.subBass, bands.bass, bands.lowMids, bands.mids, bands.highMids, bands.presence, bands.brilliance]
        let average = bandValues.reduce(0, +) / Float(bandValues.count)
        let variance = bandValues.map { pow($0 - average, 2) }.reduce(0, +) / Float(bandValues.count)
        let stdDev = sqrt(variance)

        // Lower std dev = flatter response = higher score
        let flatnessScore = max(0, min(100, 100 - stdDev * 5))

        // Find -3dB points
        let maxLevel = bandValues.max() ?? 0
        let threshold = maxLevel - 3

        let lowExtension: Float = bands.subBass >= threshold ? 20 : (bands.bass >= threshold ? 60 : 250)
        let highExtension: Float = bands.brilliance >= threshold ? 20000 : (bands.presence >= threshold ? 6000 : 4000)

        result = FrequencyResponseProfile(
            timestamp: Date(),
            subBass: bands.subBass,
            bass: bands.bass,
            lowMids: bands.lowMids,
            mids: bands.mids,
            highMids: bands.highMids,
            presence: bands.presence,
            brilliance: bands.brilliance,
            spectrum: capturedSpectrum,
            lowFrequencyExtension: lowExtension,
            highFrequencyExtension: highExtension,
            spectralTilt: calculateSpectralTilt(bandValues),
            flatnessScore: flatnessScore
        )

        testState = .complete
    }

    private func calculateSpectralTilt(_ bands: [Float]) -> Float {
        // Simple linear regression to find slope
        guard bands.count >= 2 else { return 0 }

        let n = Float(bands.count)
        let indices = (0..<bands.count).map { Float($0) }
        let xSum = indices.reduce(0, +)
        let ySum = bands.reduce(0, +)

        var xySum: Float = 0
        var x2Sum: Float = 0
        for i in 0..<bands.count {
            let x = Float(i)
            xySum += x * bands[i]
            x2Sum += x * x
        }

        let denominator = n * x2Sum - xSum * xSum
        guard denominator != 0 else { return 0 }
        let slope = (n * xySum - xSum * ySum) / denominator
        return slope
    }

    private func saveToProfile() {
        guard let result = result else { return }
        profileManager.updateFrequencyResponse(result)
        HapticsManager.shared.success()
    }
}

struct BandLevelRow: View {
    let name: String
    let range: String
    let level: Float

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(name)
                    .font(.subheadline)
                Text(range)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(width: 80, alignment: .leading)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.systemGray5))

                    Rectangle()
                        .fill(levelColor)
                        .frame(width: barWidth(in: geometry.size.width))
                }
            }
            .frame(height: 20)
            .cornerRadius(4)

            Text(String(format: "%.0f", level))
                .font(.caption.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
        }
    }

    private var levelColor: Color {
        if level > -20 { return .green }
        if level > -40 { return .cyan }
        if level > -60 { return .yellow }
        return .orange
    }

    private func barWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (level + 80) / 80 // -80 to 0 -> 0 to 1
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }
}

#Preview {
    NavigationView {
        FrequencyResponseTestView(
            profileManager: ProfileManager.shared,
            audioManager: AudioManager()
        )
    }
}
