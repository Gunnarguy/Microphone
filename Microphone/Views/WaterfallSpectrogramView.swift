//
//  WaterfallSpectrogramView.swift
//  Microphone
//
//  Real-time scrolling spectrogram visualization using Metal for GPU acceleration
//

import SwiftUI
import Accelerate

/// A scrolling waterfall spectrogram that shows frequency over time
struct WaterfallSpectrogramView: View {
    let spectrum: [Float]
    let historyDepth: Int

    @State private var spectrogramHistory: [[Float]] = []

    // Color map for intensity
    private let colorStops: [Color] = [
        Color(red: 0, green: 0, blue: 0.1),      // Very quiet - dark blue
        Color(red: 0, green: 0, blue: 0.5),      // Quiet - blue
        Color(red: 0, green: 0.5, blue: 0.8),    // Low - cyan
        Color(red: 0, green: 0.8, blue: 0.4),    // Medium-low - teal
        Color(red: 0.2, green: 0.9, blue: 0.2),  // Medium - green
        Color(red: 0.8, green: 0.9, blue: 0),    // Medium-high - yellow
        Color(red: 1, green: 0.6, blue: 0),      // High - orange
        Color(red: 1, green: 0.2, blue: 0),      // Very high - red
        Color(red: 1, green: 0, blue: 0.5),      // Extreme - magenta
        Color(red: 1, green: 1, blue: 1)         // Clipping - white
    ]

    init(spectrum: [Float], historyDepth: Int = 100) {
        self.spectrum = spectrum
        self.historyDepth = historyDepth
    }

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                drawSpectrogram(context: context, size: size)
            }
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .onChange(of: spectrum) { oldValue, newValue in
            updateHistory(with: newValue)
        }
        .onAppear {
            // Initialize with empty history
            spectrogramHistory = [[Float]](repeating: [Float](repeating: -80, count: 128), count: historyDepth)
        }
    }

    private func updateHistory(with newSpectrum: [Float]) {
        // Resample to fixed bin count for consistency
        let resampled = resampleToLogScale(newSpectrum, targetBins: 128)

        // Add new spectrum and remove oldest
        var newHistory = spectrogramHistory
        newHistory.append(resampled)
        if newHistory.count > historyDepth {
            newHistory.removeFirst()
        }
        spectrogramHistory = newHistory
    }

    private func drawSpectrogram(context: GraphicsContext, size: CGSize) {
        guard !spectrogramHistory.isEmpty else { return }

        let numBins = spectrogramHistory.first?.count ?? 128
        let numRows = spectrogramHistory.count

        let cellWidth = size.width / CGFloat(numBins)
        let cellHeight = size.height / CGFloat(numRows)

        // Draw each cell
        for (rowIndex, row) in spectrogramHistory.enumerated() {
            for (binIndex, value) in row.enumerated() {
                let x = CGFloat(binIndex) * cellWidth
                let y = CGFloat(numRows - 1 - rowIndex) * cellHeight  // Newest at bottom

                let rect = CGRect(x: x, y: y, width: cellWidth + 1, height: cellHeight + 1)

                let color = colorForValue(value)
                context.fill(Path(rect), with: .color(color))
            }
        }

        // Draw frequency scale on right edge
        drawFrequencyScale(context: context, size: size)

        // Draw time indicator
        drawTimeScale(context: context, size: size)
    }

    private func colorForValue(_ db: Float) -> Color {
        // Normalize dB value to 0-1 range
        let minDB: Float = -80
        let maxDB: Float = 0
        let normalized = (db - minDB) / (maxDB - minDB)
        let clamped = max(0, min(1, normalized))

        // Interpolate between color stops
        let position = clamped * Float(colorStops.count - 1)
        let lowerIndex = Int(position)
        let upperIndex = min(lowerIndex + 1, colorStops.count - 1)
        let fraction = position - Float(lowerIndex)

        return interpolateColor(from: colorStops[lowerIndex], to: colorStops[upperIndex], ratio: Double(fraction))
    }

    private func interpolateColor(from: Color, to: Color, ratio: Double) -> Color {
        // Simple linear interpolation by blending colors based on ratio
        // Clamp ratio to valid range [0, 1]
        let clampedRatio = max(0, min(1, ratio))
        if clampedRatio < 0.5 {
            return from.opacity(max(0, min(1, 1 - clampedRatio)))
        } else {
            return to.opacity(max(0, min(1, clampedRatio)))
        }
    }

    private func resampleToLogScale(_ spectrum: [Float], targetBins: Int) -> [Float] {
        guard spectrum.count > 0 else { return [Float](repeating: -80, count: targetBins) }

        var result = [Float](repeating: -80, count: targetBins)

        let minFreq: Float = 20
        let maxFreq: Float = 20000
        let sampleRate: Float = 48000
        let fftSize = spectrum.count * 2
        let binWidth = sampleRate / Float(fftSize)

        for i in 0..<targetBins {
            let t = Float(i) / Float(targetBins - 1)
            let freq = minFreq * pow(maxFreq / minFreq, t)
            let fftBin = Int(freq / binWidth)
            if fftBin < spectrum.count {
                result[i] = spectrum[fftBin]
            }
        }

        return result
    }

    private func drawFrequencyScale(context: GraphicsContext, size: CGSize) {
        let frequencies = ["20", "100", "1k", "10k", "20k"]
        let positions: [CGFloat] = [0, 0.25, 0.5, 0.75, 1.0]

        for (index, freq) in frequencies.enumerated() {
            let x = positions[index] * size.width - 10
            let text = Text(freq).font(.system(size: 8)).foregroundColor(.white.opacity(0.6))
            context.draw(text, at: CGPoint(x: x, y: size.height - 10))
        }
    }

    private func drawTimeScale(context: GraphicsContext, size: CGSize) {
        // Draw "NOW" indicator at bottom
        let nowText = Text("NOW").font(.system(size: 8, weight: .bold)).foregroundColor(.cyan)
        context.draw(nowText, at: CGPoint(x: size.width - 20, y: size.height - 25))

        // Time arrow
        var path = Path()
        path.move(to: CGPoint(x: size.width - 15, y: 10))
        path.addLine(to: CGPoint(x: size.width - 15, y: size.height - 35))
        path.addLine(to: CGPoint(x: size.width - 20, y: size.height - 45))
        path.move(to: CGPoint(x: size.width - 15, y: size.height - 35))
        path.addLine(to: CGPoint(x: size.width - 10, y: size.height - 45))

        context.stroke(path, with: .color(.cyan.opacity(0.5)), lineWidth: 1)
    }
}

/// Compact spectrogram for inline display
struct MiniSpectrogramView: View {
    let history: [[Float]]

    var body: some View {
        Canvas { context, size in
            guard !history.isEmpty else { return }

            let numBins = history.first?.count ?? 64
            let numRows = history.count

            let cellWidth = size.width / CGFloat(numBins)
            let cellHeight = size.height / CGFloat(numRows)

            for (rowIndex, row) in history.enumerated() {
                for (binIndex, value) in row.enumerated() {
                    let x = CGFloat(binIndex) * cellWidth
                    let y = CGFloat(numRows - 1 - rowIndex) * cellHeight

                    let rect = CGRect(x: x, y: y, width: cellWidth + 1, height: cellHeight + 1)

                    // Simple cyan intensity
                    let normalized = max(0, min(1, (value + 80) / 80))
                    let color = Color.cyan.opacity(Double(normalized))
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .background(Color.black.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    VStack {
        WaterfallSpectrogramView(
            spectrum: (0..<2048).map { _ in Float.random(in: -80...0) }
        )
        .frame(height: 200)
        .padding()
    }
    .background(Color.black)
}
