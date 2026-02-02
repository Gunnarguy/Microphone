//
//  AudioHealthReportView.swift
//  Microphone
//
//  Beautiful comprehensive health report visualization
//

import SwiftUI

struct AudioHealthReportView: View {
    let report: AudioHealthReportData
    @State private var appearAnimation = false
    @State private var showingShare = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header with grade
                headerSection

                // Summary
                summarySection

                // Component breakdown
                componentsSection

                // Top recommendations
                if !report.topRecommendations.isEmpty {
                    recommendationsSection
                }

                // Actions
                actionsSection
            }
            .padding()
        }
        .background(gradientBackground)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) {
                appearAnimation = true
            }
        }
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: [generateReportText()])
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(spacing: 16) {
            Text("Audio Health Report")
                .font(.title.bold())

            Text(report.timestamp, style: .date)
                .font(.caption)
                .foregroundColor(.secondary)

            // Big grade display
            ZStack {
                // Background circles
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .stroke(report.gradeColor.opacity(0.1 + Double(i) * 0.1), lineWidth: 20)
                        .frame(width: 180 - CGFloat(i * 30), height: 180 - CGFloat(i * 30))
                        .scaleEffect(appearAnimation ? 1 : 0.5)
                        .opacity(appearAnimation ? 1 : 0)
                        .animation(.spring(response: 0.6, dampingFraction: 0.6).delay(Double(i) * 0.1), value: appearAnimation)
                }

                VStack {
                    Text(report.overallGrade)
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundColor(report.gradeColor)

                    Text("\(Int(report.overallScore))/100")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
                .scaleEffect(appearAnimation ? 1 : 0.3)
                .opacity(appearAnimation ? 1 : 0)
                .animation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.3), value: appearAnimation)
            }
            .frame(height: 200)
        }
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Summary", systemImage: "doc.text")
                .font(.headline)

            Text(report.summary)
                .font(.body)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 10)
    }

    private var componentsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Detailed Analysis", systemImage: "list.bullet.clipboard")
                .font(.headline)

            ForEach(Array(report.componentResults.enumerated()), id: \.element.id) { index, component in
                componentRow(component)
                    .opacity(appearAnimation ? 1 : 0)
                    .offset(y: appearAnimation ? 0 : 20)
                    .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.1 * Double(index)), value: appearAnimation)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 10)
    }

    private func componentRow(_ component: TestComponentResult) -> some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: component.icon)
                    .font(.title3)
                    .foregroundColor(component.status.color)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(component.name)
                        .font(.subheadline.bold())

                    Text(component.details)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                // Score badge
                Text(component.status.label)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(component.status.color)
                    .cornerRadius(8)
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(.systemGray5))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(component.status.color)
                        .frame(width: geo.size.width * CGFloat(component.score / 100))
                }
            }
            .frame(height: 6)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var recommendationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Recommendations", systemImage: "lightbulb.fill")
                .font(.headline)
                .foregroundColor(.yellow)

            ForEach(Array(report.topRecommendations.enumerated()), id: \.offset) { index, recommendation in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.yellow))

                    Text(recommendation)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.yellow.opacity(0.1))
        .cornerRadius(16)
    }

    private var actionsSection: some View {
        HStack(spacing: 16) {
            Button {
                showingShare = true
            } label: {
                Label("Share Report", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .cornerRadius(12)
            }
        }
    }

    private var gradientBackground: some View {
        LinearGradient(
            colors: [
                report.gradeColor.opacity(0.1),
                Color(.systemBackground)
            ],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }

    private func generateReportText() -> String {
        var text = """
        🎤 Audio Health Report
        Generated: \(report.timestamp.formatted())

        Overall Grade: \(report.overallGrade) (\(Int(report.overallScore))/100)

        \(report.summary)

        📊 Component Scores:
        """

        for component in report.componentResults {
            text += "\n• \(component.name): \(component.status.label) (\(Int(component.score))/100)"
        }

        if !report.topRecommendations.isEmpty {
            text += "\n\n💡 Recommendations:"
            for (index, rec) in report.topRecommendations.enumerated() {
                text += "\n\(index + 1). \(rec)"
            }
        }

        text += "\n\n—Generated with Microphone Check App"

        return text
    }
}

// MARK: - Generating View

struct GeneratingReportView: View {
    let generator: AudioHealthReportGenerator

    var body: some View {
        VStack(spacing: 24) {
            // Animated indicator
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .stroke(Color.accentColor.opacity(0.3), lineWidth: 4)
                        .frame(width: 100 + CGFloat(i * 30), height: 100 + CGFloat(i * 30))
                        .rotationEffect(.degrees(Double(i * 60)))
                        .animation(
                            .linear(duration: 2 + Double(i) * 0.5)
                            .repeatForever(autoreverses: false),
                            value: generator.progress
                        )
                }

                Image(systemName: "waveform.circle")
                    .font(.system(size: 50))
                    .foregroundColor(.accentColor)
            }
            .frame(height: 180)

            // Current step
            Text(generator.currentStep)
                .font(.headline)

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(.systemGray5))

                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * CGFloat(generator.progress))
                }
            }
            .frame(height: 12)
            .padding(.horizontal, 40)

            Text("\(Int(generator.progress * 100))%")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
    }
}

#Preview {
    let sampleReport = AudioHealthReportData(
        timestamp: Date(),
        overallScore: 82,
        overallGrade: "B",
        componentResults: [
            TestComponentResult(
                name: "Noise Floor",
                icon: "waveform",
                score: 85,
                status: .good,
                details: "Average improvement: 8.2 dB",
                recommendations: []
            ),
            TestComponentResult(
                name: "High Frequency",
                icon: "waveform.path.badge.plus",
                score: 62,
                status: .fair,
                details: "HF improvement: 12.5 dB",
                recommendations: ["Clean microphone mesh"]
            )
        ],
        topRecommendations: [
            "Clean microphone mesh with compressed air",
            "Check for environmental noise sources"
        ],
        summary: "Your microphone is in good condition with minor areas for improvement."
    )

    AudioHealthReportView(report: sampleReport)
}
