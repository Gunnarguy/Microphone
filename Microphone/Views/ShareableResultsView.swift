//
//  ShareableResultsView.swift
//  Microphone
//
//  Beautiful shareable result card with ImageRenderer for export
//

import SwiftUI

/// Shareable results card that can be exported as an image
struct ShareableResultsCard: View {
    let comparison: SnapshotComparison
    let blockageAnalysis: BlockageAnalysis?
    let date: Date

    private var gradeColor: Color {
        switch comparison.grade {
        case "A+": return .green
        case "A": return .green.opacity(0.9)
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerSection

            // Main content
            VStack(spacing: 20) {
                // Grade display
                gradeSection

                Divider()
                    .background(Color.white.opacity(0.2))

                // Band improvements
                bandSection

                // Blockage score if available
                if let blockage = blockageAnalysis {
                    Divider()
                        .background(Color.white.opacity(0.2))

                    blockageSection(blockage)
                }

                // Footer
                footerSection
            }
            .padding(24)
        }
        .background(
            LinearGradient(
                colors: [Color(white: 0.1), Color(white: 0.05)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(
                    LinearGradient(
                        colors: [gradeColor.opacity(0.5), gradeColor.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
        )
        .frame(width: 350)
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("AudioCleanCheck")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                Text("Microphone Test Results")
                    .font(.caption)
                    .foregroundColor(.gray)
            }

            Spacer()

            Image(systemName: "waveform.circle.fill")
                .font(.title)
                .foregroundStyle(
                    LinearGradient(
                        colors: [.cyan, .blue],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .padding(20)
        .background(Color.black.opacity(0.3))
    }

    private var gradeSection: some View {
        VStack(spacing: 12) {
            // Grade
            ZStack {
                Circle()
                    .fill(gradeColor.opacity(0.2))
                    .frame(width: 120, height: 120)

                Circle()
                    .stroke(gradeColor, lineWidth: 4)
                    .frame(width: 120, height: 120)

                Text(comparison.grade)
                    .font(.system(size: 60, weight: .black, design: .rounded))
                    .foregroundColor(gradeColor)
            }

            // Summary
            Text(comparison.summaryText)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            // Key stats
            HStack(spacing: 30) {
                StatBubble(
                    title: "Clarity",
                    value: comparison.clarityImprovement,
                    icon: "sparkles"
                )

                StatBubble(
                    title: "High Freq",
                    value: comparison.highFrequencyImprovement,
                    icon: "waveform.path.ecg"
                )

                StatBubble(
                    title: "Brilliance",
                    value: comparison.brillianceImprovement,
                    icon: "light.max"
                )
            }
        }
    }

    private var bandSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FREQUENCY RESPONSE IMPROVEMENT")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(.gray)

            HStack(spacing: 8) {
                ForEach(Array(comparison.bandImprovements.sorted(by: { $0.key < $1.key })), id: \.key) { key, value in
                    VStack(spacing: 4) {
                        // Bar
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.gray.opacity(0.3))
                                .frame(width: 30, height: 60)

                            RoundedRectangle(cornerRadius: 3)
                                .fill(value >= 0 ? Color.green : Color.red)
                                .frame(width: 30, height: min(60, max(4, abs(CGFloat(value)) * 0.6)))
                        }

                        // Label
                        Text(abbreviateBandName(key))
                            .font(.system(size: 8))
                            .foregroundColor(.gray)
                    }
                }
            }
        }
    }

    private func blockageSection(_ analysis: BlockageAnalysis) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("BLOCKAGE SCORE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(.gray)

                Text(analysis.severity.rawValue)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(blockageColor(for: analysis.severity))
            }

            Spacer()

            // Score ring
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 6)
                    .frame(width: 50, height: 50)

                Circle()
                    .trim(from: 0, to: CGFloat(analysis.blockageScore / 100))
                    .stroke(blockageColor(for: analysis.severity), lineWidth: 6)
                    .frame(width: 50, height: 50)
                    .rotationEffect(.degrees(-90))

                Text("\(Int(analysis.blockageScore))")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
        }
    }

    private var footerSection: some View {
        HStack {
            Text(date, style: .date)
                .font(.caption2)
                .foregroundColor(.gray.opacity(0.7))

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption2)
                Text("Tested with AudioCleanCheck")
                    .font(.caption2)
            }
            .foregroundColor(.cyan.opacity(0.7))
        }
    }

    private func abbreviateBandName(_ name: String) -> String {
        switch name {
        case "subBass": return "Sub"
        case "bass": return "Bass"
        case "lowMids": return "Low"
        case "mids": return "Mid"
        case "highMids": return "High"
        case "presence": return "Pres"
        case "brilliance": return "Bril"
        default: return String(name.prefix(4))
        }
    }

    private func blockageColor(for severity: BlockageAnalysis.BlockageSeverity) -> Color {
        switch severity {
        case .clear: return .green
        case .minimal: return .cyan
        case .moderate: return .yellow
        case .significant: return .orange
        case .severe: return .red
        }
    }
}

/// Small stat bubble for the results card
struct StatBubble: View {
    let title: String
    let value: Float
    let icon: String

    private var color: Color {
        if value >= 10 { return .green }
        if value >= 0 { return .cyan }
        if value >= -5 { return .yellow }
        return .red
    }

    private var formattedValue: String {
        let prefix = value >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.0f", value))%"
    }

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(color.opacity(0.7))

            Text(formattedValue)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(color)

            Text(title)
                .font(.system(size: 9))
                .foregroundColor(.gray)
        }
    }
}

/// Share sheet for exporting results
struct ShareResultsButton: View {
    let comparison: SnapshotComparison
    let blockageAnalysis: BlockageAnalysis?

    @State private var showShareSheet = false
    @State private var renderedImage: UIImage?

    var body: some View {
        Button(action: shareResults) {
            HStack {
                Image(systemName: "square.and.arrow.up")
                Text("Share Results")
            }
            .font(.headline)
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [.blue, .purple],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .sheet(isPresented: $showShareSheet) {
            if let image = renderedImage {
                ShareSheet(items: [image])
            }
        }
        #endif
    }

    private func shareResults() {
        #if os(iOS)
        let card = ShareableResultsCard(
            comparison: comparison,
            blockageAnalysis: blockageAnalysis,
            date: Date()
        )

        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0  // High resolution

        if let image = renderer.uiImage {
            renderedImage = image
            showShareSheet = true
        }
        #endif
    }
}

#if os(iOS)
/// UIKit share sheet wrapper
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        ShareableResultsCard(
            comparison: SnapshotComparison(
                before: AudioSnapshot(
                    type: .before,
                    samples: []
                ),
                after: AudioSnapshot(
                    type: .after,
                    samples: []
                )
            ),
            blockageAnalysis: BlockageAnalysis(
                blockageScore: 25,
                confidence: 85,
                severity: .minimal,
                indicators: [],
                recommendation: "Looking good!"
            ),
            date: Date()
        )
    }
}
