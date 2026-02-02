//
//  DynamicRangeTestView.swift
//  Microphone
//
//  Dynamic range and headroom testing for microphone profiling
//

import SwiftUI

struct DynamicRangeTestView: View {
    @ObservedObject var profileManager: ProfileManager
    @ObservedObject var audioManager: AudioManager

    @State private var testState: TestState = .ready
    @State private var phase: TestPhase = .quiet
    @State private var progress: Float = 0
    @State private var quietLevel: Float = -60
    @State private var loudLevel: Float = -60
    @State private var peakLevel: Float = -60
    @State private var result: DynamicRangeProfile?

    enum TestState {
        case ready
        case testing
        case analyzing
        case complete
    }

    enum TestPhase: String {
        case quiet = "Quiet Phase"
        case loud = "Loud Phase"
        case peak = "Peak Detection"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                instructionsCard

                if testState == .testing {
                    testingCard
                }

                if testState == .complete, let result = result {
                    resultsCard(result)
                }

                actionButton
            }
            .padding()
        }
        .navigationTitle("Dynamic Range")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.blue)
                Text("Dynamic Range Test")
                    .font(.headline)
            }

            Text("This test measures the range between the quietest and loudest sounds your microphone can capture without distortion. Higher dynamic range means the mic can handle both whispers and shouts.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Label("Start with complete silence", systemImage: "speaker.slash")
                Label("Then speak/clap at normal volume", systemImage: "speaker.wave.2")
                Label("Finally, make a loud sound (don't damage anything!)", systemImage: "speaker.wave.3")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var testingCard: some View {
        VStack(spacing: 20) {
            // Phase indicator
            Text(phase.rawValue)
                .font(.title2.bold())

            // Phase instructions
            Text(phaseInstructions)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            // Level meter
            VStack(spacing: 8) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // Background
                        Rectangle()
                            .fill(Color(.systemGray5))

                        // Level
                        Rectangle()
                            .fill(levelGradient)
                            .frame(width: levelWidth(in: geometry.size.width))

                        // Peak marker
                        if peakLevel > -60 {
                            Rectangle()
                                .fill(Color.red)
                                .frame(width: 3)
                                .offset(x: peakWidth(in: geometry.size.width))
                        }
                    }
                }
                .frame(height: 40)
                .cornerRadius(8)

                // Level labels
                HStack {
                    Text("-60 dB")
                    Spacer()
                    Text("-40 dB")
                    Spacer()
                    Text("-20 dB")
                    Spacer()
                    Text("0 dB")
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }

            // Current readings
            HStack(spacing: 20) {
                VStack {
                    Text("Current")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f dB", audioManager.inputLevel))
                        .font(.headline.monospacedDigit())
                }

                VStack {
                    Text("Peak")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f dB", peakLevel))
                        .font(.headline.monospacedDigit())
                        .foregroundColor(.red)
                }
            }

            // Progress
            ProgressView(value: progress)
                .tint(.accentColor)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var phaseInstructions: String {
        switch phase {
        case .quiet:
            return "Stay completely quiet. We're measuring the noise floor."
        case .loud:
            return "Now speak normally or clap your hands."
        case .peak:
            return "Make a loud sound - clap hard or speak loudly!"
        }
    }

    private var levelGradient: LinearGradient {
        LinearGradient(
            colors: [.green, .yellow, .orange, .red],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func levelWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (audioManager.inputLevel + 60) / 60
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }

    private func peakWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (peakLevel + 60) / 60
        return max(0, min(totalWidth - 3, CGFloat(normalized) * totalWidth))
    }

    private func resultsCard(_ result: DynamicRangeProfile) -> some View {
        VStack(spacing: 20) {
            // Main Metric
            VStack {
                Text("Dynamic Range")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(String(format: "%.1f dB", result.dynamicRangeDB))
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundColor(dynamicRangeColor(result.dynamicRangeDB))

                Text(result.summary)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Divider()

            // Visual Range
            VStack(alignment: .leading, spacing: 8) {
                Text("MEASURED RANGE")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color(.systemGray5))

                        // Range bar
                        Rectangle()
                            .fill(LinearGradient(colors: [.blue, .cyan], startPoint: .leading, endPoint: .trailing))
                            .frame(width: rangeWidth(in: geometry.size.width, result: result))
                            .offset(x: rangeStart(in: geometry.size.width, result: result))
                    }
                }
                .frame(height: 30)
                .cornerRadius(6)

                HStack {
                    VStack(alignment: .leading) {
                        Text("Noise Floor")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(String(format: "%.1f dB", result.rmsLevelDB - result.dynamicRangeDB))
                            .font(.caption.monospacedDigit())
                    }

                    Spacer()

                    VStack(alignment: .trailing) {
                        Text("Peak Level")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(String(format: "%.1f dB", result.peakLevelDB))
                            .font(.caption.monospacedDigit())
                    }
                }
            }

            Divider()

            // Additional Metrics
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                MetricBox(
                    title: "Headroom",
                    value: String(format: "%.1f dB", result.headroomDB),
                    icon: "arrow.up",
                    color: .green
                )

                MetricBox(
                    title: "RMS Level",
                    value: String(format: "%.1f dB", result.rmsLevelDB),
                    icon: "waveform",
                    color: .blue
                )

                MetricBox(
                    title: "Crest Factor",
                    value: String(format: "%.1f dB", result.crestFactor),
                    icon: "chart.line.uptrend.xyaxis",
                    color: .purple
                )

                MetricBox(
                    title: "Quality Score",
                    value: String(format: "%.0f/100", result.qualityScore),
                    icon: "star.fill",
                    color: .yellow
                )
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private func rangeWidth(in totalWidth: CGFloat, result: DynamicRangeProfile) -> CGFloat {
        CGFloat(result.dynamicRangeDB / 80) * totalWidth
    }

    private func rangeStart(in totalWidth: CGFloat, result: DynamicRangeProfile) -> CGFloat {
        let noiseFloor = result.rmsLevelDB - result.dynamicRangeDB
        let normalized = (noiseFloor + 80) / 80
        return CGFloat(normalized) * totalWidth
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

        case .testing:
            Button {
                // Continue test
            } label: {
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
                    peakLevel = -60
                } label: {
                    Text("Run Again")
                        .font(.subheadline)
                }
            }
        }
    }

    private func dynamicRangeColor(_ range: Float) -> Color {
        if range >= 70 { return .green }
        if range >= 50 { return .cyan }
        if range >= 30 { return .yellow }
        return .orange
    }

    // MARK: - Test Logic

    private func startTest() {
        testState = .testing
        phase = .quiet
        progress = 0
        quietLevel = -60
        loudLevel = -60
        peakLevel = -60

        Task {
            // Phase 1: Quiet (5 seconds)
            phase = .quiet
            HapticsManager.shared.tap()

            var quietSamples: [Float] = []
            for i in 1...50 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                progress = Float(i) / 150.0
                quietSamples.append(audioManager.inputLevel)
                updatePeak()
            }
            quietLevel = quietSamples.reduce(0, +) / Float(quietSamples.count)

            // Phase 2: Normal (5 seconds)
            phase = .loud
            HapticsManager.shared.mediumTap()

            var loudSamples: [Float] = []
            for i in 51...100 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                progress = Float(i) / 150.0
                loudSamples.append(audioManager.inputLevel)
                updatePeak()
            }
            loudLevel = loudSamples.reduce(0, +) / Float(loudSamples.count)

            // Phase 3: Peak (5 seconds)
            phase = .peak
            HapticsManager.shared.heavyThud()

            for i in 101...150 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                progress = Float(i) / 150.0
                updatePeak()
            }

            testState = .analyzing
            await analyzeResults()
        }
    }

    private func updatePeak() {
        if audioManager.inputLevel > peakLevel {
            peakLevel = audioManager.inputLevel
        }
    }

    private func analyzeResults() async {
        let dynamicRange = peakLevel - quietLevel
        let headroom = -peakLevel // How much room before 0dB
        let crestFactor = peakLevel - loudLevel

        result = DynamicRangeProfile(
            timestamp: Date(),
            dynamicRangeDB: max(0, dynamicRange),
            headroomDB: max(0, headroom),
            peakLevelDB: peakLevel,
            rmsLevelDB: loudLevel,
            crestFactor: crestFactor
        )

        testState = .complete
        HapticsManager.shared.success()
    }

    private func saveToProfile() {
        guard let result = result else { return }
        profileManager.updateDynamicRange(result)
        HapticsManager.shared.success()
    }
}

#Preview {
    NavigationView {
        DynamicRangeTestView(
            profileManager: ProfileManager.shared,
            audioManager: AudioManager()
        )
    }
}
