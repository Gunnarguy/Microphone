//
//  ProMetricsView.swift
//  Microphone
//
//  Advanced metrics view with SNR, phase coherence, flatness, and more
//

import SwiftUI

/// Extended audio metrics for pro mode
struct ProAudioMetrics {
    var snrEstimate: Float = 0          // Signal-to-noise ratio estimate
    var dynamicRange: Float = 0          // Dynamic range in dB
    var spectralFlatness: Float = 0      // 0-1, higher = more noise-like
    var spectralFlux: Float = 0          // Rate of spectral change
    var harmonicRatio: Float = 0         // Harmonic to noise ratio
    var spectralRolloff: Float = 0       // Frequency below which 85% of energy
    var spectralSpread: Float = 0        // Bandwidth around centroid
    var loudnessLUFS: Float = -60        // Integrated loudness
    var truePeak: Float = -60            // True peak level
    var phaseCoherence: Float = 0        // Stereo phase coherence (if stereo)
}

/// Calculator for pro metrics
class ProMetricsCalculator {
    private var sampleRate: Float = 48000

    func setSampleRate(_ rate: Float) {
        sampleRate = rate
    }

    func calculate(spectrum: [Float], samples: [Float]) -> ProAudioMetrics {
        var metrics = ProAudioMetrics()

        metrics.snrEstimate = estimateSNR(spectrum: spectrum)
        metrics.dynamicRange = calculateDynamicRange(samples: samples)
        metrics.spectralFlatness = calculateSpectralFlatness(spectrum: spectrum)
        metrics.spectralFlux = 0  // Would need previous spectrum
        metrics.harmonicRatio = estimateHarmonicRatio(spectrum: spectrum)
        metrics.spectralRolloff = calculateSpectralRolloff(spectrum: spectrum)
        metrics.spectralSpread = calculateSpectralSpread(spectrum: spectrum)
        metrics.loudnessLUFS = estimateLUFS(samples: samples)
        metrics.truePeak = calculateTruePeak(samples: samples)

        return metrics
    }

    private func estimateSNR(spectrum: [Float]) -> Float {
        // Estimate SNR by comparing peak bins to noise floor
        guard !spectrum.isEmpty else { return 0 }

        let sorted = spectrum.sorted()
        let noiseFloor = sorted.prefix(spectrum.count / 4).reduce(0, +) / Float(spectrum.count / 4)
        let signalPeak = sorted.suffix(10).reduce(0, +) / 10

        return signalPeak - noiseFloor
    }

    private func calculateDynamicRange(samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }

        var peak: Float = 0
        var rms: Float = 0

        // Calculate peak
        for sample in samples {
            peak = max(peak, abs(sample))
        }

        // Calculate RMS
        let sumSquares = samples.reduce(0) { $0 + $1 * $1 }
        rms = sqrt(sumSquares / Float(samples.count))

        let peakDB = 20 * log10(max(peak, 1e-10))
        let rmsDB = 20 * log10(max(rms, 1e-10))

        return peakDB - rmsDB
    }

    private func calculateSpectralFlatness(spectrum: [Float]) -> Float {
        // Wiener entropy - geometric mean / arithmetic mean
        guard !spectrum.isEmpty else { return 0 }

        // Convert from dB to linear
        let linear = spectrum.map { pow(10, $0 / 20) }

        // Geometric mean (use log sum for numerical stability)
        let logSum = linear.map { log(max($0, 1e-10)) }.reduce(0, +)
        let geometricMean = exp(logSum / Float(linear.count))

        // Arithmetic mean
        let arithmeticMean = linear.reduce(0, +) / Float(linear.count)

        guard arithmeticMean > 0 else { return 0 }

        return min(1, geometricMean / arithmeticMean)
    }

    private func estimateHarmonicRatio(spectrum: [Float]) -> Float {
        // Find peaks and estimate harmonic content
        guard spectrum.count > 100 else { return 0 }

        // Find fundamental (highest peak in low frequency region)
        var fundamentalBin = 0
        var fundamentalLevel: Float = -100

        for i in 5..<(spectrum.count / 4) {
            if spectrum[i] > fundamentalLevel {
                fundamentalLevel = spectrum[i]
                fundamentalBin = i
            }
        }

        guard fundamentalBin > 0 else { return 0 }

        // Check for harmonics
        var harmonicEnergy: Float = 0
        var totalEnergy: Float = 0

        for i in 0..<spectrum.count {
            let linear = pow(10, spectrum[i] / 20)
            totalEnergy += linear

            // Check if this bin is a harmonic
            for h in 1...8 {
                let expectedBin = fundamentalBin * h
                if abs(i - expectedBin) < 3 {
                    harmonicEnergy += linear
                    break
                }
            }
        }

        guard totalEnergy > 0 else { return 0 }
        return min(1, harmonicEnergy / totalEnergy)
    }

    private func calculateSpectralRolloff(spectrum: [Float]) -> Float {
        // Frequency below which 85% of spectral energy lies
        guard !spectrum.isEmpty else { return 0 }

        let linear = spectrum.map { pow(10, $0 / 20) }
        let totalEnergy = linear.reduce(0, +)
        let threshold = totalEnergy * 0.85

        var cumulative: Float = 0
        var rolloffBin = 0

        for (i, energy) in linear.enumerated() {
            cumulative += energy
            if cumulative >= threshold {
                rolloffBin = i
                break
            }
        }

        let binWidth = sampleRate / Float(spectrum.count * 2)
        return Float(rolloffBin) * binWidth
    }

    private func calculateSpectralSpread(spectrum: [Float]) -> Float {
        // Standard deviation of frequencies weighted by magnitude
        guard !spectrum.isEmpty else { return 0 }

        let binWidth = sampleRate / Float(spectrum.count * 2)
        let linear = spectrum.map { pow(10, $0 / 20) }
        let totalMagnitude = linear.reduce(0, +)

        guard totalMagnitude > 0 else { return 0 }

        // Calculate centroid
        var centroid: Float = 0
        for (i, mag) in linear.enumerated() {
            centroid += Float(i) * binWidth * mag
        }
        centroid /= totalMagnitude

        // Calculate spread (weighted standard deviation)
        var spread: Float = 0
        for (i, mag) in linear.enumerated() {
            let freq = Float(i) * binWidth
            let diff = freq - centroid
            spread += diff * diff * mag
        }
        spread = sqrt(spread / totalMagnitude)

        return spread
    }

    private func estimateLUFS(samples: [Float]) -> Float {
        // Simplified LUFS estimation (not ITU-R BS.1770 compliant)
        guard !samples.isEmpty else { return -60 }

        var rms: Float = 0
        let sumSquares = samples.reduce(0) { $0 + $1 * $1 }
        rms = sqrt(sumSquares / Float(samples.count))

        // LUFS is approximately RMS in dB with a -0.691 offset for loudness weighting
        return 20 * log10(max(rms, 1e-10)) - 0.691
    }

    private func calculateTruePeak(samples: [Float]) -> Float {
        // True peak with 4x oversampling simulation
        guard !samples.isEmpty else { return -60 }

        var truePeak: Float = 0

        // Simple approach: check sample peaks and interpolated peaks
        for i in 1..<(samples.count - 1) {
            let current = abs(samples[i])
            truePeak = max(truePeak, current)

            // Parabolic interpolation for inter-sample peaks
            let prev = samples[i - 1]
            let next = samples[i + 1]
            let curr = samples[i]

            // Estimate peak between samples
            let d = (prev - next) / 2
            let dd = prev - 2 * curr + next

            if abs(dd) > 1e-10 {
                let interpolatedPeak = curr - d * d / (2 * dd)
                truePeak = max(truePeak, abs(interpolatedPeak))
            }
        }

        return 20 * log10(max(truePeak, 1e-10))
    }
}

/// Pro metrics display view
struct ProMetricsView: View {
    let metrics: ProAudioMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("PRO METRICS")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2)
                    .foregroundColor(.gray)

                Spacer()

                Image(systemName: "waveform.badge.magnifyingglass")
                    .foregroundColor(.purple)
            }

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                ProMetricCard(
                    title: "SNR",
                    value: String(format: "%.1f", metrics.snrEstimate),
                    unit: "dB",
                    icon: "chart.bar.fill",
                    color: snrColor(metrics.snrEstimate)
                )

                ProMetricCard(
                    title: "Dynamic",
                    value: String(format: "%.1f", metrics.dynamicRange),
                    unit: "dB",
                    icon: "arrow.up.arrow.down",
                    color: .cyan
                )

                ProMetricCard(
                    title: "Flatness",
                    value: String(format: "%.2f", metrics.spectralFlatness),
                    unit: "",
                    icon: "line.horizontal.3",
                    color: flatnessColor(metrics.spectralFlatness)
                )

                ProMetricCard(
                    title: "Harmonic",
                    value: String(format: "%.0f", metrics.harmonicRatio * 100),
                    unit: "%",
                    icon: "waveform.path",
                    color: .orange
                )

                ProMetricCard(
                    title: "Rolloff",
                    value: formatFrequency(metrics.spectralRolloff),
                    unit: "",
                    icon: "chart.line.downtrend.xyaxis",
                    color: .yellow
                )

                ProMetricCard(
                    title: "Spread",
                    value: formatFrequency(metrics.spectralSpread),
                    unit: "",
                    icon: "arrow.left.and.right",
                    color: .blue
                )

                ProMetricCard(
                    title: "LUFS",
                    value: String(format: "%.1f", metrics.loudnessLUFS),
                    unit: "",
                    icon: "speaker.wave.3.fill",
                    color: .green
                )

                ProMetricCard(
                    title: "True Peak",
                    value: String(format: "%.1f", metrics.truePeak),
                    unit: "dB",
                    icon: "chart.bar.xaxis",
                    color: metrics.truePeak > -1 ? .red : .cyan
                )
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func snrColor(_ snr: Float) -> Color {
        if snr >= 40 { return .green }
        if snr >= 20 { return .yellow }
        return .red
    }

    private func flatnessColor(_ flatness: Float) -> Color {
        // Higher flatness = more noise-like
        if flatness < 0.3 { return .green }  // Tonal
        if flatness < 0.6 { return .cyan }   // Mixed
        return .purple  // Noise-like
    }

    private func formatFrequency(_ freq: Float) -> String {
        if freq >= 1000 {
            return String(format: "%.1fk", freq / 1000)
        }
        return String(format: "%.0f", freq)
    }
}

/// Individual pro metric card
struct ProMetricCard: View {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(color.opacity(0.7))

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundColor(color)

                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                }
            }

            Text(title)
                .font(.system(size: 9))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        ProMetricsView(
            metrics: ProAudioMetrics(
                snrEstimate: 35,
                dynamicRange: 15,
                spectralFlatness: 0.45,
                spectralFlux: 0.1,
                harmonicRatio: 0.6,
                spectralRolloff: 8500,
                spectralSpread: 2400,
                loudnessLUFS: -18,
                truePeak: -3,
                phaseCoherence: 0.95
            )
        )
        .padding()
    }
}
