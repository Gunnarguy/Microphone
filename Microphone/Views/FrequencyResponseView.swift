//
//  FrequencyResponseView.swift
//  Microphone
//
//  UI for frequency response testing
//

import SwiftUI
import Charts

struct FrequencyResponseView: View {
    @StateObject private var test = FrequencyResponseTest()
    @State private var showDetails = false

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading) {
                    Text("Frequency Response Test")
                        .font(.headline)

                    Text("Tests mic response at key frequencies")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if let result = test.result {
                    gradeView(for: result)
                }
            }
            .padding(.horizontal)

            if test.isRunning {
                runningView
            } else if let result = test.result {
                resultView(result)
            } else {
                startView
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.5))
        .cornerRadius(16)
    }

    // MARK: - Views

    private var startView: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform.path")
                .font(.system(size: 60))
                .foregroundColor(.accentColor)

            Text("Play test tones through an external speaker\nand measure how well your microphone captures each frequency")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button {
                test.runTest()
            } label: {
                Label("Start Frequency Sweep", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .cornerRadius(12)
            }

            // Frequency list
            Text("Tests: 63Hz, 125Hz, 250Hz, 500Hz, 1kHz, 2kHz, 4kHz, 8kHz, 12kHz, 16kHz")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
    }

    private var runningView: some View {
        VStack(spacing: 20) {
            // Progress
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 8)

                Circle()
                    .trim(from: 0, to: CGFloat(test.progress))
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut, value: test.progress)

                VStack {
                    Text("\(Int(test.currentFrequency)) Hz")
                        .font(.system(size: 28, weight: .bold, design: .rounded))

                    Text("\(test.currentLevel, specifier: "%.1f") dB")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 140, height: 140)

            // Live level meter
            HStack(spacing: 4) {
                ForEach(0..<20, id: \.self) { i in
                    let threshold = Float(-60 + i * 3)
                    Rectangle()
                        .fill(test.currentLevel > threshold ?
                              (i > 15 ? Color.red : i > 12 ? Color.yellow : Color.green) :
                                Color.secondary.opacity(0.2))
                        .frame(width: 8, height: 20)
                        .cornerRadius(2)
                }
            }

            // Progress text
            Text("\(Int(test.progress * 100))% Complete")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Cancel") {
                test.cancel()
            }
            .foregroundColor(.secondary)
        }
        .padding()
    }

    private func resultView(_ result: FrequencyResponseResult) -> some View {
        VStack(spacing: 16) {
            // Response curve
            Chart {
                ForEach(test.testPoints) { point in
                    LineMark(
                        x: .value("Frequency", log10(point.frequency)),
                        y: .value("Level", point.deviation)
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2))

                    PointMark(
                        x: .value("Frequency", log10(point.frequency)),
                        y: .value("Level", point.deviation)
                    )
                    .foregroundStyle(point.isWithinSpec ? Color.green : Color.red)
                    .symbolSize(100)
                }

                // Reference line at 0 dB
                RuleMark(y: .value("Reference", 0))
                    .foregroundStyle(Color.gray.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))

                // ±3dB bands
                RuleMark(y: .value("Upper", 3))
                    .foregroundStyle(Color.green.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3]))

                RuleMark(y: .value("Lower", -3))
                    .foregroundStyle(Color.green.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3]))
            }
            .frame(height: 200)
            .chartXScale(domain: Double(log10(Float(50)))...Double(log10(Float(20000))))
            .chartXAxis {
                AxisMarks(values: [Double(log10(Float(63))), Double(log10(Float(250))), Double(log10(Float(1000))), Double(log10(Float(4000))), Double(log10(Float(16000)))]) { value in
                    let freq = pow(10, value.as(Float.self) ?? 0)
                    AxisValueLabel {
                        Text(frequencyLabel(freq))
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: [-12, -6, -3, 0, 3, 6, 12]) { value in
                    AxisValueLabel("\(value.as(Int.self) ?? 0) dB")
                    AxisGridLine()
                }
            }

            // Summary
            Text(result.summary)
                .font(.subheadline)
                .foregroundColor(.secondary)

            // Stats
            HStack(spacing: 20) {
                statBox(title: "Avg Deviation", value: String(format: "±%.1f dB", result.averageDeviation))
                statBox(title: "Max Deviation", value: String(format: "±%.1f dB", result.maxDeviation))
            }

            // Problem frequencies
            if !result.problemFrequencies.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Problem Frequencies")
                        .font(.caption.bold())
                        .foregroundColor(.orange)

                    ForEach(result.problemFrequencies) { point in
                        HStack {
                            Text(frequencyLabel(point.frequency))
                                .font(.caption.monospaced())
                            Spacer()
                            Text("\(point.deviation > 0 ? "+" : "")\(point.deviation, specifier: "%.1f") dB")
                                .font(.caption.monospaced())
                                .foregroundColor(point.deviation > 0 ? .red : .blue)
                        }
                    }
                }
                .padding()
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
            }

            // Retest button
            Button {
                test.runTest()
            } label: {
                Label("Test Again", systemImage: "arrow.clockwise")
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func gradeView(for result: FrequencyResponseResult) -> some View {
        let grade: String
        let color: Color

        if result.averageDeviation < 2 {
            grade = "A+"
            color = .green
        } else if result.averageDeviation < 3 {
            grade = "A"
            color = .green
        } else if result.averageDeviation < 5 {
            grade = "B"
            color = .blue
        } else if result.averageDeviation < 8 {
            grade = "C"
            color = .orange
        } else {
            grade = "D"
            color = .red
        }

        return Text(grade)
            .font(.title.bold())
            .foregroundColor(.white)
            .frame(width: 50, height: 50)
            .background(color)
            .cornerRadius(10)
    }

    private func statBox(title: String, value: String) -> some View {
        VStack {
            Text(value)
                .font(.headline.monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray5))
        .cornerRadius(10)
    }

    private func frequencyLabel(_ freq: Float) -> String {
        if freq >= 1000 {
            return String(format: "%.0fk", freq / 1000)
        } else {
            return String(format: "%.0f", freq)
        }
    }
}

#Preview {
    FrequencyResponseView()
        .padding()
}
