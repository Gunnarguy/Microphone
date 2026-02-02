//
//  BandComparisonView.swift
//  Microphone
//
//  Frequency band comparison chart for before/after analysis
//

import SwiftUI
import Charts

/// Displays before/after comparison for frequency bands
struct BandComparisonView: View {
    let beforeBands: [String: Float]
    let afterBands: [String: Float]
    let showImprovement: Bool

    private let bandOrder = ["subBass", "bass", "lowMids", "mids", "highMids", "presence", "brilliance"]
    private let bandLabels = ["Sub", "Bass", "Low", "Mid", "High", "Pres", "Bril"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Frequency Bands")
                .font(.headline)
                .foregroundColor(.white)

            HStack(spacing: 8) {
                ForEach(Array(bandOrder.enumerated()), id: \.offset) { index, band in
                    BandBar(
                        label: bandLabels[index],
                        beforeValue: beforeBands[band] ?? -80,
                        afterValue: afterBands[band] ?? -80,
                        isKeyBand: band == "brilliance" || band == "presence",
                        showImprovement: showImprovement
                    )
                }
            }
            .frame(height: 150)

            // Legend
            HStack(spacing: 20) {
                LegendItem(color: .orange, label: "Before")
                LegendItem(color: .cyan, label: "After")
            }
            .font(.caption)
            .foregroundColor(.gray)
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Individual band comparison bar
struct BandBar: View {
    let label: String
    let beforeValue: Float
    let afterValue: Float
    let isKeyBand: Bool
    let showImprovement: Bool

    private var improvement: Float {
        afterValue - beforeValue
    }

    private var improvementPercent: Float {
        (improvement / 10.0) * 100.0  // ±10dB = ±100%
    }

    var body: some View {
        VStack(spacing: 4) {
            // Improvement indicator
            if showImprovement {
                Text(improvementText)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(improvementColor)
            }

            // Bar comparison
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    // Before bar
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.orange.opacity(0.7))
                        .frame(width: geometry.size.width / 2 - 2,
                               height: normalizedHeight(beforeValue, in: geometry.size.height))
                        .frame(maxHeight: .infinity, alignment: .bottom)

                    // After bar
                    RoundedRectangle(cornerRadius: 3)
                        .fill(isKeyBand ? Color.green : Color.cyan)
                        .frame(width: geometry.size.width / 2 - 2,
                               height: normalizedHeight(afterValue, in: geometry.size.height))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }

            // Label
            Text(label)
                .font(.system(size: 10, weight: isKeyBand ? .bold : .regular))
                .foregroundColor(isKeyBand ? .green : .gray)
        }
    }

    private func normalizedHeight(_ value: Float, in maxHeight: CGFloat) -> CGFloat {
        let normalized = CGFloat((value + 80) / 80)  // -80..0 → 0..1
        return max(4, normalized * maxHeight)
    }

    private var improvementText: String {
        if improvement > 0 {
            return "+\(Int(improvementPercent))%"
        } else {
            return "\(Int(improvementPercent))%"
        }
    }

    private var improvementColor: Color {
        if improvement > 2 { return .green }
        if improvement < -2 { return .red }
        return .gray
    }
}

/// Legend item
struct LegendItem: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
        }
    }
}

/// Improvement summary card
struct ImprovementSummaryView: View {
    let comparison: SnapshotComparison

    var body: some View {
        VStack(spacing: 16) {
            // Grade
            HStack {
                Text("Result")
                    .font(.headline)
                    .foregroundColor(.white)
                Spacer()
                Text(comparison.grade)
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(gradeColor)
            }

            // Key metrics
            VStack(spacing: 12) {
                MetricRow(
                    icon: "sparkles",
                    label: "Brilliance",
                    value: comparison.brillianceImprovement,
                    isPercentage: true
                )

                MetricRow(
                    icon: "waveform",
                    label: "High Freq",
                    value: comparison.highFrequencyImprovement,
                    isPercentage: true
                )

                MetricRow(
                    icon: "eye",
                    label: "Clarity",
                    value: comparison.clarityImprovement,
                    isPercentage: false,
                    suffix: " pts"
                )
            }

            // Summary text
            Text(comparison.summaryText)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var gradeColor: Color {
        switch comparison.grade {
        case "A+", "A": return .green
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }
}

/// Single metric row
struct MetricRow: View {
    let icon: String
    let label: String
    let value: Float
    let isPercentage: Bool
    var suffix: String = "%"

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.cyan)
                .frame(width: 24)

            Text(label)
                .foregroundColor(.white)

            Spacer()

            Text(valueText)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(valueColor)
        }
    }

    private var valueText: String {
        let sign = value >= 0 ? "+" : ""
        if isPercentage {
            return "\(sign)\(Int(value))\(suffix)"
        } else {
            return "\(sign)\(String(format: "%.1f", value))\(suffix)"
        }
    }

    private var valueColor: Color {
        if value > 5 { return .green }
        if value < -5 { return .red }
        return .gray
    }
}

#Preview {
    VStack(spacing: 20) {
        BandComparisonView(
            beforeBands: [
                "subBass": -45, "bass": -35, "lowMids": -30,
                "mids": -28, "highMids": -35, "presence": -45, "brilliance": -55
            ],
            afterBands: [
                "subBass": -44, "bass": -34, "lowMids": -29,
                "mids": -27, "highMids": -32, "presence": -38, "brilliance": -42
            ],
            showImprovement: true
        )
    }
    .padding()
    .background(Color(white: 0.1))
}
