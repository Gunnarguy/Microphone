//
//  TestHistoryView.swift
//  Microphone
//
//  View for browsing test history with timeline and trends
//

import SwiftUI
import Charts

/// Main history view with timeline and statistics
struct TestHistoryView: View {
    @ObservedObject var historyManager: TestHistoryManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedResult: TestResult?
    @State private var showDeleteConfirmation = false

    private var statistics: HistoryStatistics {
        HistoryStatistics.calculate(from: historyManager.recentResults)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Statistics cards
                    statisticsSection

                    // Trend chart
                    if historyManager.recentResults.count > 1 {
                        trendChartSection
                    }

                    // Results list
                    resultsListSection
                }
                .padding()
            }
            .background(Color.black.opacity(0.95))
            .navigationTitle("Test History")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if !historyManager.recentResults.isEmpty {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                }
            }
            .confirmationDialog("Delete All History?", isPresented: $showDeleteConfirmation) {
                Button("Delete All", role: .destructive) {
                    historyManager.deleteAllResults()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will permanently delete all test history. This cannot be undone.")
            }
            .sheet(item: $selectedResult) { result in
                TestResultDetailView(result: result)
            }
        }
    }

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("OVERVIEW")
                .font(.system(size: 12, weight: .bold))
                .tracking(2)
                .foregroundColor(.gray)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                StatCard(
                    title: "Total Tests",
                    value: "\(statistics.totalTests)",
                    icon: "checkmark.circle.fill",
                    color: .cyan
                )

                StatCard(
                    title: "Average Grade",
                    value: statistics.averageGrade,
                    icon: "star.fill",
                    color: gradeColor(statistics.averageGrade)
                )

                StatCard(
                    title: "Best Result",
                    value: statistics.bestGrade,
                    icon: "trophy.fill",
                    color: .yellow
                )

                StatCard(
                    title: "Trend",
                    value: trendText(statistics.improvementTrend),
                    icon: trendIcon(statistics.improvementTrend),
                    color: trendColor(statistics.improvementTrend)
                )
            }
        }
    }

    private var trendChartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("IMPROVEMENT TREND")
                .font(.system(size: 12, weight: .bold))
                .tracking(2)
                .foregroundColor(.gray)

            Chart {
                ForEach(Array(historyManager.recentResults.reversed().enumerated()), id: \.offset) { index, result in
                    LineMark(
                        x: .value("Test", index),
                        y: .value("Improvement", result.clarityImprovement)
                    )
                    .foregroundStyle(Color.cyan)
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("Test", index),
                        y: .value("Improvement", result.clarityImprovement)
                    )
                    .foregroundStyle(gradeColor(result.grade))
                    .symbolSize(30)
                }

                // Zero line
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(.gray.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let v = value.as(Float.self) {
                            Text("\(Int(v))%")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                    }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 150)
            .padding()
            .background(Color.black.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var resultsListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RECENT TESTS")
                .font(.system(size: 12, weight: .bold))
                .tracking(2)
                .foregroundColor(.gray)

            if historyManager.recentResults.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 50))
                        .foregroundColor(.gray.opacity(0.5))

                    Text("No tests yet")
                        .font(.headline)
                        .foregroundColor(.gray)

                    Text("Complete a before & after test to start tracking your microphone health.")
                        .font(.caption)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(40)
                .background(Color.black.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(historyManager.recentResults) { result in
                    HistoryResultRow(result: result)
                        .onTapGesture {
                            selectedResult = result
                        }
                }
            }
        }
    }

    private func gradeColor(_ grade: String) -> Color {
        switch grade {
        case "A+": return .green
        case "A": return .green.opacity(0.9)
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        case "N/A": return .gray
        default: return .red
        }
    }

    private func trendText(_ trend: HistoryStatistics.TrendDirection) -> String {
        switch trend {
        case .improving: return "Improving"
        case .stable: return "Stable"
        case .declining: return "Declining"
        case .unknown: return "N/A"
        }
    }

    private func trendIcon(_ trend: HistoryStatistics.TrendDirection) -> String {
        switch trend {
        case .improving: return "arrow.up.right"
        case .stable: return "arrow.right"
        case .declining: return "arrow.down.right"
        case .unknown: return "questionmark"
        }
    }

    private func trendColor(_ trend: HistoryStatistics.TrendDirection) -> Color {
        switch trend {
        case .improving: return .green
        case .stable: return .cyan
        case .declining: return .orange
        case .unknown: return .gray
        }
    }
}

/// Card for displaying a statistic
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(color)
                Spacer()
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(.white)

            Text(title)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding()
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Row for a single result in the history list
struct HistoryResultRow: View {
    let result: TestResult

    private var gradeColor: Color {
        switch result.grade {
        case "A+": return .green
        case "A": return .green.opacity(0.9)
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            // Grade badge
            ZStack {
                Circle()
                    .fill(gradeColor.opacity(0.2))
                    .frame(width: 50, height: 50)

                Text(result.grade)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(gradeColor)
            }

            // Details
            VStack(alignment: .leading, spacing: 4) {
                Text(result.deviceName)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.white)

                HStack(spacing: 8) {
                    Text(result.timestamp, style: .date)
                    Text("•")
                    Text(result.timestamp, style: .time)
                }
                .font(.caption)
                .foregroundColor(.gray)
            }

            Spacer()

            // Improvement
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%+.0f%%", result.clarityImprovement))
                    .font(.system(.subheadline, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundColor(result.clarityImprovement >= 0 ? .green : .red)

                Text("clarity")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.5))
        }
        .padding()
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Detail view for a single test result
struct TestResultDetailView: View {
    let result: TestResult
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Grade header
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(gradeColor.opacity(0.2))
                                .frame(width: 100, height: 100)

                            Circle()
                                .stroke(gradeColor, lineWidth: 4)
                                .frame(width: 100, height: 100)

                            Text(result.grade)
                                .font(.system(size: 50, weight: .bold, design: .rounded))
                                .foregroundColor(gradeColor)
                        }

                        Text(result.deviceName)
                            .font(.headline)
                            .foregroundColor(.white)

                        Text(result.timestamp, style: .date)
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .padding()

                    // Stats grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        DetailStatCard(title: "Clarity Change", value: String(format: "%+.1f%%", result.clarityImprovement))
                        DetailStatCard(title: "Brilliance Change", value: String(format: "%+.1f%%", result.brillianceImprovement))
                        DetailStatCard(title: "High Freq Change", value: String(format: "%+.1f%%", result.highFrequencyImprovement))
                        DetailStatCard(title: "Blockage Score", value: String(format: "%.0f%%", result.blockageScore))
                    }

                    // Blockage info
                    if !result.blockageRecommendation.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("BLOCKAGE ANALYSIS")
                                .font(.system(size: 12, weight: .bold))
                                .tracking(2)
                                .foregroundColor(.gray)

                            HStack {
                                Text("Severity:")
                                    .foregroundColor(.gray)
                                Text(result.blockageSeverity)
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                            }

                            Text(result.blockageRecommendation)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.black.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Notes
                    if let notes = result.userNotes, !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("NOTES")
                                .font(.system(size: 12, weight: .bold))
                                .tracking(2)
                                .foregroundColor(.gray)

                            Text(notes)
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.black.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding()
            }
            .background(Color.black.opacity(0.95))
            .navigationTitle("Test Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var gradeColor: Color {
        switch result.grade {
        case "A+": return .green
        case "A": return .green.opacity(0.9)
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }
}

struct DetailStatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .foregroundColor(.cyan)

            Text(title)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    TestHistoryView(historyManager: TestHistoryManager.shared)
}
