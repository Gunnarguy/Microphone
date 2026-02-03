//
//  ProfileComparisonView.swift
//  Microphone
//
//  Side-by-side comparison of multiple microphone profiles
//

import SwiftUI
import Charts

struct ProfileComparisonView: View {
    @ObservedObject var profileManager: ProfileManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProfile1: MicrophoneProfile?
    @State private var selectedProfile2: MicrophoneProfile?
    @State private var comparisonMode: ComparisonMode = .overview

    enum ComparisonMode: String, CaseIterable {
        case overview = "Overview"
        case frequency = "Frequency"
        case noise = "Noise"
        case detailed = "Detailed"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Profile Selectors
                profileSelectors
                    .padding()
                    .background(Color(.systemGray6))

                // Comparison Mode Picker
                Picker("Mode", selection: $comparisonMode) {
                    ForEach(ComparisonMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                // Comparison Content
                ScrollView {
                    if let p1 = selectedProfile1, let p2 = selectedProfile2 {
                        comparisonContent(p1, p2)
                    } else {
                        selectProfilesPrompt
                    }
                }
            }
            .navigationTitle("Compare Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                // Auto-select first two profiles
                if profileManager.profiles.count >= 2 {
                    selectedProfile1 = profileManager.profiles[0]
                    selectedProfile2 = profileManager.profiles[1]
                }
            }
        }
    }

    private var profileSelectors: some View {
        HStack(spacing: 16) {
            // Profile 1 Selector
            Menu {
                ForEach(profileManager.profiles.filter { $0.id != selectedProfile2?.id }) { profile in
                    Button(profile.name) {
                        selectedProfile1 = profile
                    }
                }
            } label: {
                ProfileSelectorButton(
                    profile: selectedProfile1,
                    label: "Profile A",
                    color: .blue
                )
            }

            Image(systemName: "arrow.left.arrow.right")
                .font(.title3)
                .foregroundColor(.secondary)

            // Profile 2 Selector
            Menu {
                ForEach(profileManager.profiles.filter { $0.id != selectedProfile1?.id }) { profile in
                    Button(profile.name) {
                        selectedProfile2 = profile
                    }
                }
            } label: {
                ProfileSelectorButton(
                    profile: selectedProfile2,
                    label: "Profile B",
                    color: .orange
                )
            }
        }
    }

    private var selectProfilesPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.triangle.swap")
                .font(.system(size: 50))
                .foregroundColor(.secondary)

            Text("Select Two Profiles to Compare")
                .font(.headline)

            Text("Use the selectors above to choose which microphones to compare")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
    }

    @ViewBuilder
    private func comparisonContent(_ p1: MicrophoneProfile, _ p2: MicrophoneProfile) -> some View {
        VStack(spacing: 20) {
            switch comparisonMode {
            case .overview:
                overviewComparison(p1, p2)
            case .frequency:
                frequencyComparison(p1, p2)
            case .noise:
                noiseComparison(p1, p2)
            case .detailed:
                detailedComparison(p1, p2)
            }
        }
        .padding()
    }

    // MARK: - Overview Comparison

    private func overviewComparison(_ p1: MicrophoneProfile, _ p2: MicrophoneProfile) -> some View {
        VStack(spacing: 20) {
            // Overall Score Comparison
            HStack(spacing: 20) {
                ScoreCard(
                    name: p1.name,
                    score: p1.overallScore,
                    grade: p1.grade,
                    color: .blue
                )

                VStack {
                    if let s1 = p1.overallScore, let s2 = p2.overallScore {
                        let diff = s2 - s1
                        Text(diff > 0 ? "+\(diff)" : "\(diff)")
                            .font(.title2.bold())
                            .foregroundColor(diff > 0 ? .green : (diff < 0 ? .red : .secondary))
                    }
                }

                ScoreCard(
                    name: p2.name,
                    score: p2.overallScore,
                    grade: p2.grade,
                    color: .orange
                )
            }

            // Metric Comparison Bars
            VStack(spacing: 16) {
                ComparisonBar(
                    title: "Frequency Response",
                    value1: p1.frequencyResponse?.flatnessScore ?? 0,
                    value2: p2.frequencyResponse?.flatnessScore ?? 0,
                    maxValue: 100
                )

                ComparisonBar(
                    title: "Noise Quality",
                    value1: p1.noiseCharacteristics?.qualityScore ?? 0,
                    value2: p2.noiseCharacteristics?.qualityScore ?? 0,
                    maxValue: 100
                )

                ComparisonBar(
                    title: "Dynamic Range",
                    value1: p1.dynamicRange?.qualityScore ?? 0,
                    value2: p2.dynamicRange?.qualityScore ?? 0,
                    maxValue: 100
                )

                ComparisonBar(
                    title: "Latency Score",
                    value1: p1.impulseResponse?.qualityScore ?? 0,
                    value2: p2.impulseResponse?.qualityScore ?? 0,
                    maxValue: 100
                )

                ComparisonBar(
                    title: "Speech Clarity",
                    value1: p1.speechClarity?.clarityScore ?? 0,
                    value2: p2.speechClarity?.clarityScore ?? 0,
                    maxValue: 100
                )
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)

            // Winner Declaration
            if let winner = ProfileComparison(profile1: p1, profile2: p2).betterProfile {
                HStack {
                    Image(systemName: "crown.fill")
                        .foregroundColor(.yellow)

                    Text("\(winner.name) wins overall!")
                        .font(.headline)
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
            }
        }
    }

    // MARK: - Frequency Comparison

    private func frequencyComparison(_ p1: MicrophoneProfile, _ p2: MicrophoneProfile) -> some View {
        VStack(spacing: 20) {
            // Band Comparison Chart
            if let freq1 = p1.frequencyResponse, let freq2 = p2.frequencyResponse {
                VStack(alignment: .leading, spacing: 12) {
                    Text("FREQUENCY BANDS")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)

                    FrequencyBandChart(
                        bands1: freq1.bandsDictionary,
                        bands2: freq2.bandsDictionary,
                        name1: p1.name,
                        name2: p2.name
                    )
                    .frame(height: 250)
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)

                // Extension Comparison
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("LOW EXTENSION")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)

                        HStack {
                            Circle().fill(Color.blue).frame(width: 8, height: 8)
                            Text(String(format: "%.0f Hz", freq1.lowFrequencyExtension))
                        }
                        HStack {
                            Circle().fill(Color.orange).frame(width: 8, height: 8)
                            Text(String(format: "%.0f Hz", freq2.lowFrequencyExtension))
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 8) {
                        Text("HIGH EXTENSION")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)

                        HStack {
                            Text(String(format: "%.0f Hz", freq1.highFrequencyExtension))
                            Circle().fill(Color.blue).frame(width: 8, height: 8)
                        }
                        HStack {
                            Text(String(format: "%.0f Hz", freq2.highFrequencyExtension))
                            Circle().fill(Color.orange).frame(width: 8, height: 8)
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
            } else {
                Text("Frequency data not available for both profiles")
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Noise Comparison

    private func noiseComparison(_ p1: MicrophoneProfile, _ p2: MicrophoneProfile) -> some View {
        VStack(spacing: 20) {
            if let noise1 = p1.noiseCharacteristics, let noise2 = p2.noiseCharacteristics {
                // Noise Floor Comparison
                HStack(spacing: 20) {
                    NoiseCard(
                        name: p1.name,
                        noise: noise1,
                        color: .blue
                    )

                    NoiseCard(
                        name: p2.name,
                        noise: noise2,
                        color: .orange
                    )
                }

                // SNR Comparison
                VStack(alignment: .leading, spacing: 12) {
                    Text("SIGNAL-TO-NOISE RATIO")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)

                    HStack {
                        VStack(alignment: .leading) {
                            Text(p1.name)
                                .font(.caption)
                            Text(String(format: "%.1f dB", noise1.snrEstimate))
                                .font(.title3.bold())
                                .foregroundColor(.blue)
                        }

                        Spacer()

                        // Difference
                        let diff = noise2.snrEstimate - noise1.snrEstimate
                        Text(diff > 0 ? "+\(String(format: "%.1f", diff))" : String(format: "%.1f", diff))
                            .font(.headline)
                            .foregroundColor(diff > 0 ? .green : (diff < 0 ? .red : .secondary))

                        Spacer()

                        VStack(alignment: .trailing) {
                            Text(p2.name)
                                .font(.caption)
                            Text(String(format: "%.1f dB", noise2.snrEstimate))
                                .font(.title3.bold())
                                .foregroundColor(.orange)
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
            } else {
                Text("Noise data not available for both profiles")
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Detailed Comparison

    private func detailedComparison(_ p1: MicrophoneProfile, _ p2: MicrophoneProfile) -> some View {
        VStack(spacing: 16) {
            // All metrics in a table format
            VStack(spacing: 0) {
                DetailRow(
                    metric: "Overall Score",
                    value1: p1.overallScore.map { "\($0)" } ?? "--",
                    value2: p2.overallScore.map { "\($0)" } ?? "--"
                )

                DetailRow(
                    metric: "Grade",
                    value1: p1.grade ?? "--",
                    value2: p2.grade ?? "--"
                )

                DetailRow(
                    metric: "Noise Floor",
                    value1: p1.noiseCharacteristics.map { String(format: "%.1f dB", $0.noiseFloorDB) } ?? "--",
                    value2: p2.noiseCharacteristics.map { String(format: "%.1f dB", $0.noiseFloorDB) } ?? "--"
                )

                DetailRow(
                    metric: "Dynamic Range",
                    value1: p1.dynamicRange.map { String(format: "%.1f dB", $0.dynamicRangeDB) } ?? "--",
                    value2: p2.dynamicRange.map { String(format: "%.1f dB", $0.dynamicRangeDB) } ?? "--"
                )

                DetailRow(
                    metric: "Latency",
                    value1: p1.impulseResponse.map { String(format: "%.1f ms", $0.latencyMs) } ?? "--",
                    value2: p2.impulseResponse.map { String(format: "%.1f ms", $0.latencyMs) } ?? "--"
                )

                DetailRow(
                    metric: "THD",
                    value1: p1.distortion.map { String(format: "%.3f%%", $0.thdPercentage) } ?? "--",
                    value2: p2.distortion.map { String(format: "%.3f%%", $0.thdPercentage) } ?? "--"
                )

                DetailRow(
                    metric: "Clarity Score",
                    value1: p1.speechClarity.map { String(format: "%.0f", $0.clarityScore) } ?? "--",
                    value2: p2.speechClarity.map { String(format: "%.0f", $0.clarityScore) } ?? "--"
                )

                DetailRow(
                    metric: "Flatness Score",
                    value1: p1.frequencyResponse.map { String(format: "%.0f", $0.flatnessScore) } ?? "--",
                    value2: p2.frequencyResponse.map { String(format: "%.0f", $0.flatnessScore) } ?? "--"
                )
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
    }
}

// MARK: - Supporting Views

struct ProfileSelectorButton: View {
    let profile: MicrophoneProfile?
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)

            Text(profile?.name ?? "Select")
                .font(.subheadline.bold())
                .foregroundColor(.primary)

            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.systemGray5))
        .cornerRadius(12)
    }
}

struct ScoreCard: View {
    let name: String
    let score: Int?
    let grade: String?
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Text(name)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

            if let grade = grade {
                Text(grade)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(color)
            } else {
                Text("--")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
            }

            if let score = score {
                Text("\(score)/100")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

struct ComparisonBar: View {
    let title: String
    let value1: Float
    let value2: Float
    let maxValue: Float

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)

            GeometryReader { geometry in
                HStack(spacing: 4) {
                    // Value 1 bar (blue)
                    ZStack(alignment: .trailing) {
                        Rectangle()
                            .fill(Color(.systemGray5))

                        Rectangle()
                            .fill(Color.blue)
                            .frame(width: barWidth(value1, in: geometry.size.width / 2 - 20))
                    }
                    .frame(width: geometry.size.width / 2 - 20)
                    .cornerRadius(4)

                    // Value labels
                    VStack {
                        Text(String(format: "%.0f", value1))
                            .font(.caption2.bold())
                            .foregroundColor(.blue)
                        Text(String(format: "%.0f", value2))
                            .font(.caption2.bold())
                            .foregroundColor(.orange)
                    }
                    .frame(width: 36)

                    // Value 2 bar (orange)
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color(.systemGray5))

                        Rectangle()
                            .fill(Color.orange)
                            .frame(width: barWidth(value2, in: geometry.size.width / 2 - 20))
                    }
                    .frame(width: geometry.size.width / 2 - 20)
                    .cornerRadius(4)
                }
            }
            .frame(height: 20)
        }
    }

    private func barWidth(_ value: Float, in totalWidth: CGFloat) -> CGFloat {
        CGFloat(value / maxValue) * totalWidth
    }
}

struct NoiseCard: View {
    let name: String
    let noise: NoiseProfile
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Text(name)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

            Text(String(format: "%.1f", noise.noiseFloorDB))
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(color)

            Text("dB floor")
                .font(.caption2)
                .foregroundColor(.secondary)

            Text(noise.noiseType.capitalized)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(color.opacity(0.2))
                .cornerRadius(6)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

struct DetailRow: View {
    let metric: String
    let value1: String
    let value2: String

    var body: some View {
        HStack {
            Text(value1)
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.blue)
                .frame(width: 80, alignment: .trailing)

            Text(metric)
                .font(.subheadline)
                .frame(maxWidth: .infinity)

            Text(value2)
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.orange)
                .frame(width: 80, alignment: .leading)
        }
        .padding(.vertical, 12)
        .padding(.horizontal)
        .background(Color(.systemGray6))
    }
}

struct FrequencyBandChart: View {
    let bands1: [String: Float]
    let bands2: [String: Float]
    let name1: String
    let name2: String

    private let bandOrder = ["subBass", "bass", "lowMids", "mids", "highMids", "presence", "brilliance"]
    private let bandLabels = ["Sub", "Bass", "Low", "Mid", "High", "Pres", "Bril"]

    var body: some View {
        Chart {
            ForEach(Array(bandOrder.enumerated()), id: \.offset) { index, band in
                if let v1 = bands1[band] {
                    BarMark(
                        x: .value("Band", bandLabels[index]),
                        y: .value("Level", v1 + 80) // Offset to positive
                    )
                    .foregroundStyle(Color.blue)
                    .position(by: .value("Profile", name1))
                }

                if let v2 = bands2[band] {
                    BarMark(
                        x: .value("Band", bandLabels[index]),
                        y: .value("Level", v2 + 80)
                    )
                    .foregroundStyle(Color.orange)
                    .position(by: .value("Profile", name2))
                }
            }
        }
        .chartLegend(position: .top)
    }
}

#Preview {
    ProfileComparisonView(profileManager: ProfileManager.shared)
}
