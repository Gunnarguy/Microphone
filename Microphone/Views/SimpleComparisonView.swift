//
//  SimpleComparisonView.swift
//  Microphone
//
//  Simple, focused before/after microphone comparison
//

import SwiftUI

/// The main comparison view - simple press to record, see all metrics
struct SimpleComparisonView: View {
    @ObservedObject var audioManager: AudioManager

    @State private var beforeSnapshot: AudioSnapshot?
    @State private var afterSnapshot: AudioSnapshot?
    @State private var isRecording = false
    @State private var recordingType: SnapshotType?

    private var hasComparison: Bool {
        beforeSnapshot != nil && afterSnapshot != nil
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                headerSection

                // Recording buttons
                recordingSection

                // Live preview when not comparing
                if !hasComparison {
                    livePreviewSection
                }

                // Comparison results
                if hasComparison {
                    comparisonResultsSection
                }
            }
            .padding()
        }
        .background(Color(white: 0.05))
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 8) {
            Text("🎤 Microphone Test")
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Text("Record before & after cleaning to compare quality")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top)
    }

    // MARK: - Recording Section

    private var recordingSection: some View {
        VStack(spacing: 16) {
            // Progress bar if recording
            if case .recording(let type) = audioManager.recordingState {
                recordingProgressBar(type: type)
            }

            // Two big buttons
            HStack(spacing: 16) {
                // BEFORE button
                BigRecordButton(
                    title: "BEFORE",
                    subtitle: beforeSnapshot != nil ? "✓ Recorded" : "Tap to record",
                    color: .orange,
                    isRecorded: beforeSnapshot != nil,
                    isRecording: audioManager.recordingState == .recording(type: .before),
                    isDisabled: audioManager.recordingState != .idle
                ) {
                    startRecording(type: .before)
                }

                // AFTER button
                BigRecordButton(
                    title: "AFTER",
                    subtitle: afterSnapshot != nil ? "✓ Recorded" : (beforeSnapshot != nil ? "Tap to record" : "Record BEFORE first"),
                    color: .cyan,
                    isRecorded: afterSnapshot != nil,
                    isRecording: audioManager.recordingState == .recording(type: .after),
                    isDisabled: audioManager.recordingState != .idle || beforeSnapshot == nil
                ) {
                    startRecording(type: .after)
                }
            }

            // Reset button
            if beforeSnapshot != nil || afterSnapshot != nil {
                Button {
                    withAnimation {
                        beforeSnapshot = nil
                        afterSnapshot = nil
                    }
                } label: {
                    Label("Start Over", systemImage: "arrow.counterclockwise")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(white: 0.1))
        .cornerRadius(16)
    }

    private func recordingProgressBar(type: SnapshotType) -> some View {
        VStack(spacing: 8) {
            HStack {
                Circle()
                    .fill(Color.red)
                    .frame(width: 12, height: 12)
                    .overlay(
                        Circle()
                            .stroke(Color.red.opacity(0.5), lineWidth: 3)
                            .scaleEffect(1.5)
                            .opacity(0.7)
                    )

                Text("Recording \(type.rawValue)...")
                    .font(.headline)
                    .foregroundColor(.white)

                Spacer()

                Text("\(Int(audioManager.recordingProgress * 100))%")
                    .font(.headline.monospacedDigit())
                    .foregroundColor(.white)
            }

            ProgressView(value: Double(audioManager.recordingProgress))
                .tint(type == .before ? .orange : .cyan)
        }
        .padding()
        .background(Color.red.opacity(0.2))
        .cornerRadius(12)
    }

    // MARK: - Live Preview

    private var livePreviewSection: some View {
        VStack(spacing: 16) {
            HStack {
                Circle()
                    .fill(audioManager.isEngineRunning ? Color.green : Color.gray)
                    .frame(width: 8, height: 8)
                Text("LIVE PREVIEW")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
            }

            // Current level
            VStack(spacing: 8) {
                Text(String(format: "%.0f dB", audioManager.smoothedLevel))
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundColor(levelColor)

                // Level bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.1))

                        RoundedRectangle(cornerRadius: 4)
                            .fill(levelColor)
                            .frame(width: levelWidth(in: geo.size.width))
                    }
                }
                .frame(height: 12)
            }

            // Quick metrics grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                QuickMetric(label: "RMS", value: String(format: "%.1f dB", audioManager.smoothedMetrics.rmsDB), color: .blue)
                QuickMetric(label: "Peak", value: String(format: "%.1f dB", audioManager.smoothedMetrics.peakDB), color: .orange)
                QuickMetric(label: "Clarity", value: String(format: "%.0f%%", audioManager.smoothedMetrics.clarityScore), color: .green)
                QuickMetric(label: "Centroid", value: String(format: "%.0f Hz", audioManager.smoothedMetrics.spectralCentroid), color: .purple)
            }
        }
        .padding()
        .background(Color(white: 0.1))
        .cornerRadius(16)
    }

    private var levelColor: Color {
        let level = audioManager.smoothedLevel
        if level > -6 { return .red }
        if level > -20 { return .yellow }
        return .green
    }

    private func levelWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (audioManager.smoothedLevel + 60) / 60
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }

    // MARK: - Comparison Results

    private var comparisonResultsSection: some View {
        VStack(spacing: 20) {
            // Grade
            if let before = beforeSnapshot, let after = afterSnapshot {
                let comparison = SnapshotComparison(before: before, after: after)

                gradeCard(comparison)

                // Side by side metrics
                sideByeSideMetrics(before: before, after: after)

                // Band comparison
                bandComparisonSection(before: before, after: after)

                // Summary
                summaryCard(comparison)
            }
        }
    }

    private func gradeCard(_ comparison: SnapshotComparison) -> some View {
        VStack(spacing: 12) {
            Text("RESULT")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            Text(comparison.grade)
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .foregroundColor(gradeColor(comparison.grade))

            Text(comparison.summaryText)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(gradeColor(comparison.grade).opacity(0.15))
        .cornerRadius(16)
    }

    private func gradeColor(_ grade: String) -> Color {
        switch grade {
        case "A+", "A": return .green
        case "B": return .blue
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }

    private func sideByeSideMetrics(before: AudioSnapshot, after: AudioSnapshot) -> some View {
        VStack(spacing: 16) {
            HStack {
                Text("📊 ALL METRICS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
            }

            // Header row
            HStack {
                Text("Metric")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("BEFORE")
                    .font(.caption.bold())
                    .foregroundColor(.orange)
                    .frame(width: 80)

                Text("AFTER")
                    .font(.caption.bold())
                    .foregroundColor(.cyan)
                    .frame(width: 80)

                Text("Δ")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                    .frame(width: 60)
            }
            .padding(.horizontal)

            Divider()

            // Metrics rows
            MetricComparisonRow(name: "RMS Level", beforeValue: before.rmsDB, afterValue: after.rmsDB, unit: "dB", higherIsBetter: true)
            MetricComparisonRow(name: "Peak Level", beforeValue: before.peakDB, afterValue: after.peakDB, unit: "dB", higherIsBetter: true)
            MetricComparisonRow(name: "Clarity Score", beforeValue: before.clarityScore, afterValue: after.clarityScore, unit: "%", higherIsBetter: true)
            MetricComparisonRow(name: "Spectral Centroid", beforeValue: before.spectralCentroid, afterValue: after.spectralCentroid, unit: "Hz", higherIsBetter: true)

            Divider()

            // Band metrics
            Text("FREQUENCY BANDS")
                .font(.caption2.bold())
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)

            ForEach(["subBass", "bass", "lowMids", "mids", "highMids", "presence", "brilliance"], id: \.self) { band in
                let beforeVal = before.bands[band] ?? -80
                let afterVal = after.bands[band] ?? -80
                MetricComparisonRow(
                    name: bandDisplayName(band),
                    beforeValue: beforeVal,
                    afterValue: afterVal,
                    unit: "dB",
                    higherIsBetter: band == "presence" || band == "brilliance",
                    isKeyMetric: band == "presence" || band == "brilliance"
                )
            }
        }
        .padding()
        .background(Color(white: 0.1))
        .cornerRadius(16)
    }

    private func bandDisplayName(_ band: String) -> String {
        switch band {
        case "subBass": return "Sub Bass (20-60Hz)"
        case "bass": return "Bass (60-250Hz)"
        case "lowMids": return "Low Mids (250-500Hz)"
        case "mids": return "Mids (500-2kHz)"
        case "highMids": return "High Mids (2-4kHz)"
        case "presence": return "Presence (4-6kHz) ⭐"
        case "brilliance": return "Brilliance (6-20kHz) ⭐"
        default: return band
        }
    }

    private func bandComparisonSection(before: AudioSnapshot, after: AudioSnapshot) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text("📈 VISUAL COMPARISON")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
            }

            BandComparisonView(
                beforeBands: before.bands,
                afterBands: after.bands,
                showImprovement: true
            )
        }
    }

    private func summaryCard(_ comparison: SnapshotComparison) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text("📝 SUMMARY")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                SummaryRow(label: "Clarity Improvement", value: comparison.clarityImprovement, suffix: "%")
                SummaryRow(label: "High Freq Improvement", value: comparison.highFrequencyImprovement, suffix: "%")
                SummaryRow(label: "Brilliance Change", value: comparison.brillianceImprovement, suffix: "%")
            }
        }
        .padding()
        .background(Color(white: 0.1))
        .cornerRadius(16)
    }

    // MARK: - Recording Actions

    private func startRecording(type: SnapshotType) {
        audioManager.onRecordingComplete = { recordedType, samples in
            let snapshot = AudioSnapshot(type: recordedType, samples: samples)

            withAnimation {
                switch recordedType {
                case .before:
                    beforeSnapshot = snapshot
                case .after:
                    afterSnapshot = snapshot
                }
            }
        }

        audioManager.startRecording(type: type)
    }
}

// MARK: - Supporting Views

struct BigRecordButton: View {
    let title: String
    let subtitle: String
    let color: Color
    let isRecorded: Bool
    let isRecording: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(color.opacity(isDisabled ? 0.1 : 0.2))
                        .frame(width: 70, height: 70)

                    if isRecording {
                        // Pulsing animation
                        Circle()
                            .stroke(color, lineWidth: 3)
                            .frame(width: 70, height: 70)
                            .scaleEffect(1.3)
                            .opacity(0.5)

                        Image(systemName: "waveform")
                            .font(.title)
                            .foregroundColor(color)
                    } else if isRecorded {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 36))
                            .foregroundColor(.green)
                    } else {
                        Image(systemName: "mic.fill")
                            .font(.title)
                            .foregroundColor(isDisabled ? .gray : color)
                    }
                }

                Text(title)
                    .font(.headline.bold())
                    .foregroundColor(isDisabled ? .gray : .white)

                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(color.opacity(isDisabled ? 0.05 : 0.1))
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isRecorded ? Color.green : color.opacity(0.3), lineWidth: isRecorded ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

struct QuickMetric: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.title3, design: .rounded).bold())
                .foregroundColor(.white)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.15))
        .cornerRadius(10)
    }
}

struct MetricComparisonRow: View {
    let name: String
    let beforeValue: Float
    let afterValue: Float
    let unit: String
    var higherIsBetter: Bool = true
    var isKeyMetric: Bool = false

    private var delta: Float {
        afterValue - beforeValue
    }

    private var deltaColor: Color {
        if abs(delta) < 0.5 { return .secondary }
        if higherIsBetter {
            return delta > 0 ? .green : .red
        } else {
            return delta < 0 ? .green : .red
        }
    }

    var body: some View {
        HStack {
            Text(name)
                .font(.subheadline)
                .foregroundColor(isKeyMetric ? .yellow : .white)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(formatValue(beforeValue))
                .font(.system(.subheadline, design: .monospaced))
                .foregroundColor(.orange)
                .frame(width: 80)

            Text(formatValue(afterValue))
                .font(.system(.subheadline, design: .monospaced))
                .foregroundColor(.cyan)
                .frame(width: 80)

            HStack(spacing: 2) {
                if delta > 0.5 {
                    Image(systemName: "arrow.up")
                        .font(.caption2)
                } else if delta < -0.5 {
                    Image(systemName: "arrow.down")
                        .font(.caption2)
                }
                Text(formatDelta(delta))
                    .font(.system(.caption, design: .monospaced))
            }
            .foregroundColor(deltaColor)
            .frame(width: 60)
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
        .background(isKeyMetric ? Color.yellow.opacity(0.1) : Color.clear)
        .cornerRadius(6)
    }

    private func formatValue(_ value: Float) -> String {
        if unit == "%" {
            return String(format: "%.0f", value)
        } else if unit == "Hz" {
            if value >= 1000 {
                return String(format: "%.1fk", value / 1000)
            }
            return String(format: "%.0f", value)
        }
        return String(format: "%.1f", value)
    }

    private func formatDelta(_ value: Float) -> String {
        let prefix = value > 0 ? "+" : ""
        return prefix + String(format: "%.1f", value)
    }
}

struct SummaryRow: View {
    let label: String
    let value: Float
    let suffix: String

    private var color: Color {
        if value > 5 { return .green }
        if value > 0 { return .blue }
        if value > -5 { return .yellow }
        return .red
    }

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.white)

            Spacer()

            HStack(spacing: 4) {
                if value > 0 {
                    Image(systemName: "arrow.up.circle.fill")
                        .foregroundColor(.green)
                } else if value < 0 {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundColor(.red)
                }

                Text(String(format: "%+.1f%@", value, suffix))
                    .font(.system(.subheadline, design: .rounded).bold())
                    .foregroundColor(color)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SimpleComparisonView(audioManager: AudioManager())
}
