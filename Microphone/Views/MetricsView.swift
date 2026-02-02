//
//  MetricsView.swift
//  Microphone
//
//  Dashboard showing real-time audio metrics
//

import SwiftUI

/// Gauge-style metric display
struct MetricGauge: View {
    let title: String
    let value: Float
    let unit: String
    let minValue: Float
    let maxValue: Float
    let color: Color
    let iconName: String

    private var normalizedValue: Double {
        Double((value - minValue) / (maxValue - minValue))
    }

    var body: some View {
        VStack(spacing: 8) {
            // Icon and title
            HStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.caption)
                Text(title)
                    .font(.caption)
            }
            .foregroundColor(.gray)

            // Gauge
            ZStack {
                // Background arc
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.gray.opacity(0.3), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(90))

                // Value arc
                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.7 * max(0, min(1, normalizedValue)))
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(90))

                // Value text
                VStack(spacing: 0) {
                    Text(formatValue(value))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Text(unit)
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                }
            }
            .frame(width: 70, height: 70)
        }
        .padding(8)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func formatValue(_ value: Float) -> String {
        if abs(value) >= 1000 {
            return String(format: "%.1fk", value / 1000)
        } else if abs(value) >= 100 {
            return String(format: "%.0f", value)
        } else if abs(value) >= 10 {
            return String(format: "%.1f", value)
        } else {
            return String(format: "%.2f", value)
        }
    }
}

/// Real-time metrics dashboard - Enhanced with all new metrics
struct MetricsDashboard: View {
    let metrics: AudioMetrics

    var body: some View {
        VStack(spacing: 12) {
            Text("Audio Metrics")
                .font(.headline)
                .foregroundColor(.white)

            // Level Metrics Row
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 8) {
                MetricGauge(
                    title: "RMS",
                    value: metrics.rmsDB,
                    unit: "dB",
                    minValue: -60,
                    maxValue: 0,
                    color: .cyan,
                    iconName: "speaker.wave.2"
                )

                MetricGauge(
                    title: "Peak",
                    value: metrics.peakDB,
                    unit: "dB",
                    minValue: -60,
                    maxValue: 0,
                    color: .green,
                    iconName: "waveform.path.ecg"
                )

                MetricGauge(
                    title: "True Peak",
                    value: metrics.truePeakDB,
                    unit: "dB",
                    minValue: -60,
                    maxValue: 0,
                    color: .yellow,
                    iconName: "waveform.path.ecg.rectangle"
                )

                MetricGauge(
                    title: "Crest",
                    value: metrics.crestFactor,
                    unit: "dB",
                    minValue: 0,
                    maxValue: 20,
                    color: .orange,
                    iconName: "chart.bar"
                )
            }

            // Spectral Metrics Row
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 8) {
                MetricGauge(
                    title: "Centroid",
                    value: metrics.spectralCentroid,
                    unit: "Hz",
                    minValue: 0,
                    maxValue: 10000,
                    color: .purple,
                    iconName: "target"
                )

                MetricGauge(
                    title: "Spread",
                    value: metrics.spectralSpread,
                    unit: "Hz",
                    minValue: 0,
                    maxValue: 5000,
                    color: .pink,
                    iconName: "arrow.left.and.right"
                )

                MetricGauge(
                    title: "Rolloff",
                    value: metrics.spectralRolloff,
                    unit: "Hz",
                    minValue: 0,
                    maxValue: 20000,
                    color: .indigo,
                    iconName: "chart.line.downtrend.xyaxis"
                )

                MetricGauge(
                    title: "Flatness",
                    value: metrics.spectralFlatness * 100,
                    unit: "%",
                    minValue: 0,
                    maxValue: 100,
                    color: .teal,
                    iconName: "square.split.diagonal"
                )
            }

            // Quality Metrics Row
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 8) {
                MetricGauge(
                    title: "Clarity",
                    value: metrics.clarityScore,
                    unit: "%",
                    minValue: 0,
                    maxValue: 100,
                    color: .mint,
                    iconName: "sparkles"
                )

                MetricGauge(
                    title: "Quality",
                    value: metrics.qualityScore,
                    unit: "%",
                    minValue: 0,
                    maxValue: 100,
                    color: .green,
                    iconName: "star.fill"
                )

                MetricGauge(
                    title: "SNR",
                    value: metrics.snr,
                    unit: "dB",
                    minValue: 0,
                    maxValue: 60,
                    color: .blue,
                    iconName: "antenna.radiowaves.left.and.right"
                )

                MetricGauge(
                    title: "THD",
                    value: metrics.thd,
                    unit: "%",
                    minValue: 0,
                    maxValue: 10,
                    color: .red,
                    iconName: "waveform.path"
                )
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Level meter with peak hold
struct LevelMeter: View {
    let level: Float  // in dB
    let minLevel: Float = -60
    let maxLevel: Float = 0
    let peakHoldDuration: Double = 1.0

    @State private var peakLevel: Float = -60
    @State private var peakHoldTime: Date = Date()

    private var normalizedLevel: CGFloat {
        CGFloat((level - minLevel) / (maxLevel - minLevel))
    }

    private var normalizedPeak: CGFloat {
        CGFloat((peakLevel - minLevel) / (maxLevel - minLevel))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Background
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))

                // Level bar with gradient
                RoundedRectangle(cornerRadius: 4)
                    .fill(levelGradient)
                    .frame(width: max(0, normalizedLevel * geometry.size.width))

                // Peak indicator
                if peakLevel > minLevel + 1 {
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2)
                        .offset(x: normalizedPeak * geometry.size.width - 1)
                }

                // dB markers
                HStack {
                    ForEach([-48, -24, -12, -6, 0], id: \.self) { db in
                        let position = CGFloat((Float(db) - minLevel) / (maxLevel - minLevel))
                        Rectangle()
                            .fill(Color.white.opacity(0.3))
                            .frame(width: 1, height: geometry.size.height * 0.3)
                            .offset(x: position * geometry.size.width)
                    }
                    Spacer()
                }
            }
        }
        .frame(height: 20)
        .onChange(of: level) { _, newLevel in
            updatePeak(newLevel)
        }
    }

    private var levelGradient: LinearGradient {
        LinearGradient(
            colors: [.green, .yellow, .orange, .red],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func updatePeak(_ newLevel: Float) {
        let now = Date()
        if newLevel > peakLevel || now.timeIntervalSince(peakHoldTime) > peakHoldDuration {
            peakLevel = newLevel
            peakHoldTime = now
        }
    }
}

/// Input level display with meter
struct InputLevelView: View {
    let level: Float
    let isRecording: Bool

    var body: some View {
        HStack(spacing: 12) {
            // Recording indicator
            Circle()
                .fill(isRecording ? Color.red : Color.gray)
                .frame(width: 12, height: 12)
                .overlay {
                    if isRecording {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 12, height: 12)
                            .opacity(0.5)
                            .scaleEffect(1.5)
                            .animation(.easeInOut(duration: 0.5).repeatForever(), value: isRecording)
                    }
                }

            // Level meter
            LevelMeter(level: level)

            // dB value
            Text(String(format: "%.1f dB", level))
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.gray)
                .frame(width: 60)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    VStack(spacing: 20) {
        MetricsDashboard(metrics: AudioMetrics())

        InputLevelView(level: -24, isRecording: true)
    }
    .padding()
    .background(Color(white: 0.1))
}
