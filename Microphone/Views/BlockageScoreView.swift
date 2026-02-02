//
//  BlockageScoreView.swift
//  Microphone
//
//  Visual display of microphone blockage detection with dramatic reveal
//

import SwiftUI

/// Main blockage score display with animated gauge
struct BlockageScoreView: View {
    let analysis: BlockageAnalysis
    @State private var animatedScore: Float = 0
    @State private var showDetails = false

    private var scoreColor: Color {
        switch analysis.severity {
        case .clear: return .green
        case .minimal: return .cyan
        case .moderate: return .yellow
        case .significant: return .orange
        case .severe: return .red
        }
    }

    private var severityEmoji: String {
        switch analysis.severity {
        case .clear: return "✨"
        case .minimal: return "👌"
        case .moderate: return "🤔"
        case .significant: return "⚠️"
        case .severe: return "🚨"
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                Text("Blockage Detection")
                    .font(.headline)
                    .foregroundColor(.white)

                Spacer()

                // Confidence badge
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.shield")
                        .font(.caption)
                    Text("\(Int(analysis.confidence))% confident")
                        .font(.caption)
                }
                .foregroundColor(.gray)
            }

            // Main gauge
            ZStack {
                // Background arc
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.gray.opacity(0.3), style: StrokeStyle(lineWidth: 20, lineCap: .round))
                    .rotationEffect(.degrees(90))

                // Colored segments
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.7 * CGFloat(animatedScore / 100))
                    .stroke(
                        AngularGradient(
                            colors: [.green, .yellow, .orange, .red],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360)
                        ),
                        style: StrokeStyle(lineWidth: 20, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))

                // Center content
                VStack(spacing: 4) {
                    Text(severityEmoji)
                        .font(.system(size: 32))

                    Text("\(Int(animatedScore))%")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundColor(scoreColor)

                    Text(analysis.severity.rawValue)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(scoreColor)
                }
            }
            .frame(width: 200, height: 200)
            .onAppear {
                withAnimation(.easeOut(duration: 1.5)) {
                    animatedScore = analysis.blockageScore
                }
            }

            // Recommendation
            Text(analysis.recommendation)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            // Details toggle
            Button(action: { showDetails.toggle() }) {
                HStack {
                    Text(showDetails ? "Hide Details" : "Show Details")
                    Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                }
                .font(.caption)
                .foregroundColor(.cyan)
            }

            // Indicator details
            if showDetails {
                VStack(spacing: 8) {
                    ForEach(analysis.indicators) { indicator in
                        BlockageIndicatorRow(indicator: indicator)
                    }
                }
                .padding()
                .background(Color.black.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .animation(.easeInOut, value: showDetails)
    }
}

/// Row showing individual blockage indicator
struct BlockageIndicatorRow: View {
    let indicator: BlockageIndicator

    private var indicatorColor: Color {
        if indicator.value < 25 { return .green }
        if indicator.value < 50 { return .yellow }
        if indicator.value < 75 { return .orange }
        return .red
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                HStack(spacing: 4) {
                    if indicator.isAnomalous {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }

                    Text(indicator.name)
                        .font(.caption)
                        .foregroundColor(.white)
                }

                Spacer()

                Text(indicator.description)
                    .font(.caption2)
                    .foregroundColor(.gray)
            }

            // Mini progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 4)

                    Rectangle()
                        .fill(indicatorColor)
                        .frame(width: geometry.size.width * CGFloat(indicator.value / 100), height: 4)
                }
                .clipShape(Capsule())
            }
            .frame(height: 4)
        }
    }
}

/// Compact blockage score badge
struct BlockageScoreBadge: View {
    let score: Float
    let severity: BlockageAnalysis.BlockageSeverity

    private var color: Color {
        switch severity {
        case .clear: return .green
        case .minimal: return .cyan
        case .moderate: return .yellow
        case .significant: return .orange
        case .severe: return .red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)

            Text("\(Int(score))% Blockage")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.2))
        .clipShape(Capsule())
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        BlockageScoreView(
            analysis: BlockageAnalysis(
                blockageScore: 45,
                confidence: 82,
                severity: .moderate,
                indicators: [
                    BlockageIndicator(name: "HF Attenuation", value: 55, weight: 2.5, description: "18.5 dB loss", isAnomalous: true),
                    BlockageIndicator(name: "Brilliance Response", value: 40, weight: 2.0, description: "-35.2 dB", isAnomalous: false),
                    BlockageIndicator(name: "Spectral Tilt", value: 35, weight: 1.5, description: "-4.2 dB/oct", isAnomalous: false),
                ],
                recommendation: "Noticeable blockage detected. Try cleaning the microphone port with a soft brush or compressed air."
            )
        )
        .padding()
    }
}
