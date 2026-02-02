//
//  SpectrumView.swift
//  Microphone
//
//  Real-time audio spectrum visualizer using SwiftUI Canvas
//

import SwiftUI

/// Real-time spectrum analyzer visualization
struct SpectrumView: View {
    let spectrum: [Float]
    let comparisonSpectrum: [Float]?
    let showComparison: Bool

    // Color scheme
    let primaryColor: Color
    let secondaryColor: Color
    let comparisonColor: Color

    // Display settings
    let barSpacing: CGFloat = 1
    let minDB: Float = -80
    let maxDB: Float = 0

    init(
        spectrum: [Float],
        comparisonSpectrum: [Float]? = nil,
        showComparison: Bool = false,
        primaryColor: Color = .cyan,
        secondaryColor: Color = .blue,
        comparisonColor: Color = .orange
    ) {
        self.spectrum = spectrum
        self.comparisonSpectrum = comparisonSpectrum
        self.showComparison = showComparison
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.comparisonColor = comparisonColor
    }

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                drawSpectrum(context: context, size: size)
            }
            .background(Color.black.opacity(0.8))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func drawSpectrum(context: GraphicsContext, size: CGSize) {
        guard !spectrum.isEmpty else { return }

        // Use logarithmic binning for better visualization
        let displayBins = 128  // Reduced for better performance
        let logSpectrum = resampleToLogScale(spectrum, targetBins: displayBins)

        let barWidth = (size.width - CGFloat(displayBins - 1) * barSpacing) / CGFloat(displayBins)

        // Draw comparison spectrum first (behind)
        if showComparison, let comparison = comparisonSpectrum {
            let logComparison = resampleToLogScale(comparison, targetBins: displayBins)

            for i in 0..<displayBins {
                let x = CGFloat(i) * (barWidth + barSpacing)
                let normalizedValue = CGFloat((logComparison[i] - minDB) / (maxDB - minDB))
                let clampedValue = max(0, min(1, normalizedValue))
                let barHeight = clampedValue * size.height

                let rect = CGRect(
                    x: x,
                    y: size.height - barHeight,
                    width: barWidth,
                    height: barHeight
                )

                context.fill(
                    Path(roundedRect: rect, cornerRadius: barWidth / 4),
                    with: .color(comparisonColor.opacity(0.5))
                )
            }
        }

        // Draw main spectrum
        for i in 0..<displayBins {
            let x = CGFloat(i) * (barWidth + barSpacing)
            let normalizedValue = CGFloat((logSpectrum[i] - minDB) / (maxDB - minDB))
            let clampedValue = max(0, min(1, normalizedValue))
            let barHeight = clampedValue * size.height

            let rect = CGRect(
                x: x,
                y: size.height - barHeight,
                width: barWidth,
                height: barHeight
            )

            // Gradient based on frequency (low = blue, high = cyan)
            let frequencyRatio = Float(i) / Float(displayBins)
            let color = interpolateColor(from: secondaryColor, to: primaryColor, ratio: Double(frequencyRatio))

            context.fill(
                Path(roundedRect: rect, cornerRadius: barWidth / 4),
                with: .color(color)
            )
        }

        // Draw frequency labels
        drawFrequencyLabels(context: context, size: size)

        // Draw dB scale
        drawDBScale(context: context, size: size)
    }

    /// Resample spectrum to logarithmic frequency scale
    private func resampleToLogScale(_ spectrum: [Float], targetBins: Int) -> [Float] {
        guard spectrum.count > 0 else { return [Float](repeating: minDB, count: targetBins) }

        var result = [Float](repeating: minDB, count: targetBins)

        // Logarithmic frequency mapping (20Hz to 20kHz)
        let minFreq: Float = 20
        let maxFreq: Float = 20000
        let sampleRate: Float = 48000
        let fftSize = spectrum.count * 2
        let binWidth = sampleRate / Float(fftSize)

        for i in 0..<targetBins {
            // Calculate frequency range for this display bin
            let t = Float(i) / Float(targetBins - 1)
            let freq = minFreq * pow(maxFreq / minFreq, t)

            // Find corresponding FFT bin
            let fftBin = Int(freq / binWidth)
            if fftBin < spectrum.count {
                result[i] = spectrum[fftBin]
            }
        }

        return result
    }

    private func interpolateColor(from: Color, to: Color, ratio: Double) -> Color {
        // Simple linear interpolation between colors
        let clampedRatio = max(0, min(1, ratio))
        return Color(
            red: lerp(from: 0.0, to: 0.0, t: clampedRatio),      // Adjust based on your colors
            green: lerp(from: 0.5, to: 1.0, t: clampedRatio),
            blue: lerp(from: 1.0, to: 1.0, t: clampedRatio)
        )
    }

    private func lerp(from: Double, to: Double, t: Double) -> Double {
        return from + (to - from) * t
    }

    private func drawFrequencyLabels(context: GraphicsContext, size: CGSize) {
        let frequencies = ["20", "100", "500", "1k", "5k", "20k"]
        let positions: [CGFloat] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]

        for (freq, pos) in zip(frequencies, positions) {
            let x = pos * size.width
            let text = Text(freq)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.gray)

            context.draw(text, at: CGPoint(x: x, y: size.height - 8))
        }
    }

    private func drawDBScale(context: GraphicsContext, size: CGSize) {
        let dbLevels: [Float] = [0, -20, -40, -60]

        for db in dbLevels {
            let normalizedY = CGFloat((db - minDB) / (maxDB - minDB))
            let y = size.height - normalizedY * size.height

            // Draw line
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(.gray.opacity(0.3)), lineWidth: 0.5)

            // Draw label
            let text = Text("\(Int(db))dB")
                .font(.system(size: 8))
                .foregroundColor(.gray.opacity(0.7))
            context.draw(text, at: CGPoint(x: 25, y: y))
        }
    }
}

/// Compact spectrum bar for smaller displays
struct MiniSpectrumView: View {
    let spectrum: [Float]
    let barCount: Int = 32

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let value = getAveragedValue(for: index)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(barGradient(for: index))
                        .frame(height: max(2, geometry.size.height * CGFloat(value)))
                }
            }
        }
    }

    private func getAveragedValue(for index: Int) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        let binSize = spectrum.count / barCount
        let startBin = index * binSize
        let endBin = min(startBin + binSize, spectrum.count)

        var sum: Float = 0
        for i in startBin..<endBin {
            sum += (spectrum[i] + 80) / 80  // Normalize from -80..0 to 0..1
        }

        return sum / Float(endBin - startBin)
    }

    private func barGradient(for index: Int) -> LinearGradient {
        let ratio = Double(index) / Double(barCount)
        return LinearGradient(
            colors: [
                Color(hue: 0.5 + ratio * 0.1, saturation: 0.8, brightness: 0.9),
                Color(hue: 0.5 + ratio * 0.1, saturation: 0.6, brightness: 0.7)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

#Preview {
    VStack {
        SpectrumView(
            spectrum: (0..<2048).map { _ in Float.random(in: -60...(-20)) },
            showComparison: false
        )
        .frame(height: 200)

        MiniSpectrumView(
            spectrum: (0..<2048).map { _ in Float.random(in: -60...(-20)) }
        )
        .frame(height: 40)
    }
    .padding()
    .background(Color.black)
}
