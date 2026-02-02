//
//  AudioSnapshot.swift
//  Microphone
//
//  Models for storing and comparing audio analysis snapshots
//

import Foundation
import Accelerate

/// A snapshot of audio analysis data
struct AudioSnapshot: Identifiable, Codable {
    let id: UUID
    let type: String  // "before" or "after"
    let timestamp: Date
    let duration: TimeInterval

    // Averaged spectrum data
    var spectrum: [Float]

    // Frequency band averages
    var bands: [String: Float]

    // Overall metrics
    var rmsDB: Float
    var peakDB: Float
    var spectralCentroid: Float
    var clarityScore: Float

    init(
        type: SnapshotType,
        samples: [Float],
        sampleRate: Float = 48000,
        fftSize: Int = 4096
    ) {
        self.id = UUID()
        self.type = type.rawValue.lowercased()
        self.timestamp = Date()
        self.duration = Double(samples.count) / Double(sampleRate)

        // Analyze the samples
        let analysis = AudioSnapshot.analyzeFullRecording(
            samples: samples,
            sampleRate: sampleRate,
            fftSize: fftSize
        )

        self.spectrum = analysis.spectrum
        self.bands = analysis.bands
        self.rmsDB = analysis.rmsDB
        self.peakDB = analysis.peakDB
        self.spectralCentroid = analysis.spectralCentroid
        self.clarityScore = analysis.clarityScore
    }

    /// Analyze an entire recording and return averaged results
    private static func analyzeFullRecording(
        samples: [Float],
        sampleRate: Float,
        fftSize: Int
    ) -> (spectrum: [Float], bands: [String: Float], rmsDB: Float, peakDB: Float, spectralCentroid: Float, clarityScore: Float) {

        guard samples.count >= fftSize else {
            return (
                spectrum: [Float](repeating: -80, count: fftSize / 2),
                bands: [:],
                rmsDB: -60,
                peakDB: -60,
                spectralCentroid: 0,
                clarityScore: 0
            )
        }

        // Create window
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        // Create FFT setup
        guard let fftSetup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(fftSize), .FORWARD) else {
            return (
                spectrum: [Float](repeating: -80, count: fftSize / 2),
                bands: [:],
                rmsDB: -60,
                peakDB: -60,
                spectralCentroid: 0,
                clarityScore: 0
            )
        }
        defer { vDSP_DFT_DestroySetup(fftSetup) }

        // Process in chunks and average
        let hopSize = fftSize / 2
        let numFrames = (samples.count - fftSize) / hopSize + 1

        var accumulatedSpectrum = [Float](repeating: 0, count: fftSize / 2)
        var totalRMS: Float = 0
        var maxPeak: Float = -Float.infinity

        for frameIndex in 0..<numFrames {
            let startIndex = frameIndex * hopSize
            let endIndex = startIndex + fftSize
            guard endIndex <= samples.count else { break }

            var frameSamples = Array(samples[startIndex..<endIndex])

            // Apply window
            vDSP_vmul(frameSamples, 1, window, 1, &frameSamples, 1, vDSP_Length(fftSize))

            // Perform FFT
            let realInput = frameSamples
            let imagInput = [Float](repeating: 0, count: fftSize)
            var realOutput = [Float](repeating: 0, count: fftSize)
            var imagOutput = [Float](repeating: 0, count: fftSize)

            vDSP_DFT_Execute(fftSetup, realInput, imagInput, &realOutput, &imagOutput)

            // Calculate magnitudes
            var magnitudes = [Float](repeating: 0, count: fftSize / 2)

            realOutput.withUnsafeBufferPointer { realPtr in
                imagOutput.withUnsafeBufferPointer { imagPtr in
                    var splitComplex = DSPSplitComplex(
                        realp: UnsafeMutablePointer(mutating: realPtr.baseAddress!),
                        imagp: UnsafeMutablePointer(mutating: imagPtr.baseAddress!)
                    )
                    vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(fftSize / 2))
                }
            }

            // Convert to dB
            var dbMagnitudes = [Float](repeating: 0, count: fftSize / 2)
            var one: Float = 1e-10
            vDSP_vsadd(magnitudes, 1, &one, &magnitudes, 1, vDSP_Length(fftSize / 2))
            var zeroRef: Float = 1.0
            vDSP_vdbcon(magnitudes, 1, &zeroRef, &dbMagnitudes, 1, vDSP_Length(fftSize / 2), 0)

            // Accumulate spectrum
            vDSP_vadd(accumulatedSpectrum, 1, dbMagnitudes, 1, &accumulatedSpectrum, 1, vDSP_Length(fftSize / 2))

            // Calculate frame RMS
            var frameRMS: Float = 0
            vDSP_rmsqv(frameSamples, 1, &frameRMS, vDSP_Length(frameSamples.count))
            totalRMS += frameRMS

            // Track peak
            var framePeak: Float = 0
            vDSP_maxmgv(frameSamples, 1, &framePeak, vDSP_Length(frameSamples.count))
            maxPeak = max(maxPeak, framePeak)
        }

        // Average the spectrum
        var divisor = Float(numFrames)
        vDSP_vsdiv(accumulatedSpectrum, 1, &divisor, &accumulatedSpectrum, 1, vDSP_Length(fftSize / 2))

        // Clamp spectrum values
        var minDB: Float = -80
        var maxDB: Float = 0
        vDSP_vclip(accumulatedSpectrum, 1, &minDB, &maxDB, &accumulatedSpectrum, 1, vDSP_Length(fftSize / 2))

        // Calculate final metrics
        let avgRMS = totalRMS / Float(numFrames)
        let rmsDB = 20 * log10(max(avgRMS, 1e-10))
        let peakDB = 20 * log10(max(maxPeak, 1e-10))

        // Calculate bands
        let binWidth = sampleRate / Float(fftSize)

        func bandEnergy(from: Float, to: Float) -> Float {
            let startBin = max(0, Int(from / binWidth))
            let endBin = min(Int(to / binWidth), accumulatedSpectrum.count - 1)
            guard startBin < endBin else { return -80 }

            var sum: Float = 0
            let bandSlice = Array(accumulatedSpectrum[startBin...endBin])
            vDSP_sve(bandSlice, 1, &sum, vDSP_Length(bandSlice.count))
            return sum / Float(bandSlice.count)
        }

        let bands: [String: Float] = [
            "subBass": bandEnergy(from: 20, to: 60),
            "bass": bandEnergy(from: 60, to: 250),
            "lowMids": bandEnergy(from: 250, to: 500),
            "mids": bandEnergy(from: 500, to: 2000),
            "highMids": bandEnergy(from: 2000, to: 4000),
            "presence": bandEnergy(from: 4000, to: 6000),
            "brilliance": bandEnergy(from: 6000, to: 20000)
        ]

        // Calculate spectral centroid
        var weightedSum: Float = 0
        var totalMagnitude: Float = 0
        for i in 0..<accumulatedSpectrum.count {
            let frequency = Float(i) * binWidth
            let magnitude = pow(10, accumulatedSpectrum[i] / 20)
            weightedSum += frequency * magnitude
            totalMagnitude += magnitude
        }
        let spectralCentroid = totalMagnitude > 0 ? weightedSum / totalMagnitude : 0

        // Calculate clarity score
        let presence = bands["presence"] ?? -80
        let brilliance = bands["brilliance"] ?? -80
        let bass = bands["bass"] ?? -80
        let lowMids = bands["lowMids"] ?? -80

        let highFreqAvg = (presence + brilliance) / 2
        let lowFreqAvg = (bass + lowMids) / 2
        let ratio = highFreqAvg - lowFreqAvg
        let clarityScore = min(100, max(0, (ratio + 40) / 50 * 100))

        return (
            spectrum: accumulatedSpectrum,
            bands: bands,
            rmsDB: rmsDB,
            peakDB: peakDB,
            spectralCentroid: spectralCentroid,
            clarityScore: clarityScore
        )
    }
}

/// Comparison between before and after snapshots
struct SnapshotComparison {
    let before: AudioSnapshot
    let after: AudioSnapshot

    /// Percentage improvement for each band (-100 to +100)
    var bandImprovements: [String: Float] {
        var improvements: [String: Float] = [:]

        for (bandName, afterValue) in after.bands {
            if let beforeValue = before.bands[bandName] {
                // Calculate dB difference and convert to percentage
                // Positive = louder after cleaning (improvement for high frequencies)
                let diff = afterValue - beforeValue
                // Normalize: ±10dB = ±100%
                improvements[bandName] = (diff / 10.0) * 100.0
            }
        }

        return improvements
    }

    /// Overall clarity improvement percentage
    var clarityImprovement: Float {
        return after.clarityScore - before.clarityScore
    }

    /// Brilliance improvement (key metric for port cleaning)
    var brillianceImprovement: Float {
        return bandImprovements["brilliance"] ?? 0
    }

    /// High frequency improvement (presence + brilliance average)
    var highFrequencyImprovement: Float {
        let presence = bandImprovements["presence"] ?? 0
        let brilliance = bandImprovements["brilliance"] ?? 0
        return (presence + brilliance) / 2
    }

    /// Generate summary text
    var summaryText: String {
        let brillianceChange = brillianceImprovement

        if brillianceChange > 10 {
            return "Significant improvement! High frequencies are much clearer."
        } else if brillianceChange > 5 {
            return "Good improvement in high frequency response."
        } else if brillianceChange > 0 {
            return "Slight improvement detected."
        } else if brillianceChange > -5 {
            return "No significant change detected."
        } else {
            return "High frequencies may have decreased - check your microphone."
        }
    }

    /// Grade the improvement (A-F)
    var grade: String {
        let score = brillianceImprovement + clarityImprovement / 2

        if score >= 15 { return "A+" }
        if score >= 10 { return "A" }
        if score >= 5 { return "B" }
        if score >= 0 { return "C" }
        if score >= -5 { return "D" }
        return "F"
    }
}
