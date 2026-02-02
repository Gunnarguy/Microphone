//
//  BlockageDetector.swift
//  Microphone
//
//  ML-inspired heuristic analysis to detect microphone port blockage
//  Uses multiple signal features to estimate debris/blockage likelihood
//

import Foundation
import Accelerate

/// Result of blockage detection analysis
struct BlockageAnalysis: Codable {
    let blockageScore: Float        // 0-100, higher = more likely blocked
    let confidence: Float           // 0-100, confidence in the analysis
    let severity: BlockageSeverity
    let indicators: [BlockageIndicator]
    let recommendation: String

    enum BlockageSeverity: String, Codable {
        case clear = "Clear"
        case minimal = "Minimal"
        case moderate = "Moderate"
        case significant = "Significant"
        case severe = "Severe"
    }
}

/// Individual indicator contributing to blockage score
struct BlockageIndicator: Identifiable, Codable {
    let id: UUID
    let name: String
    let value: Float
    let weight: Float
    let description: String
    let isAnomalous: Bool

    init(name: String, value: Float, weight: Float, description: String, isAnomalous: Bool) {
        self.id = UUID()
        self.name = name
        self.value = value
        self.weight = weight
        self.description = description
        self.isAnomalous = isAnomalous
    }
}

/// Analyzes audio characteristics to detect potential microphone blockage
class BlockageDetector {

    // Baseline characteristics of a "clean" microphone (can be learned)
    private var cleanBaseline: CleanMicBaseline?

    struct CleanMicBaseline: Codable {
        var brillianceLevel: Float      // Expected high-frequency response
        var presenceLevel: Float        // Expected presence band level
        var spectralTilt: Float         // Expected spectral slope
        var highFreqRolloff: Float      // Expected HF rolloff frequency
        var noiseFloor: Float           // Expected noise floor
    }

    init() {
        // Default baseline for typical smartphone microphone
        cleanBaseline = CleanMicBaseline(
            brillianceLevel: -25,
            presenceLevel: -20,
            spectralTilt: -3,           // dB per octave
            highFreqRolloff: 18000,
            noiseFloor: -60
        )
    }

    // MARK: - Main Analysis

    /// Analyze a spectrum for signs of blockage
    func analyze(spectrum: [Float], bands: [String: Float], sampleRate: Float = 48000) -> BlockageAnalysis {
        var indicators: [BlockageIndicator] = []
        var totalScore: Float = 0
        var totalWeight: Float = 0

        // 1. High Frequency Attenuation Check
        let hfIndicator = analyzeHighFrequencyAttenuation(spectrum: spectrum, sampleRate: sampleRate)
        indicators.append(hfIndicator)
        totalScore += hfIndicator.value * hfIndicator.weight
        totalWeight += hfIndicator.weight

        // 2. Brilliance Band Analysis
        let brillianceIndicator = analyzeBrillianceBand(bands: bands)
        indicators.append(brillianceIndicator)
        totalScore += brillianceIndicator.value * brillianceIndicator.weight
        totalWeight += brillianceIndicator.weight

        // 3. Spectral Tilt Analysis
        let tiltIndicator = analyzeSpectralTilt(spectrum: spectrum, sampleRate: sampleRate)
        indicators.append(tiltIndicator)
        totalScore += tiltIndicator.value * tiltIndicator.weight
        totalWeight += tiltIndicator.weight

        // 4. Presence-to-Brilliance Ratio
        let ratioIndicator = analyzePresenceBrillianceRatio(bands: bands)
        indicators.append(ratioIndicator)
        totalScore += ratioIndicator.value * ratioIndicator.weight
        totalWeight += ratioIndicator.weight

        // 5. High-Frequency Rolloff Detection
        let rolloffIndicator = analyzeHighFrequencyRolloff(spectrum: spectrum, sampleRate: sampleRate)
        indicators.append(rolloffIndicator)
        totalScore += rolloffIndicator.value * rolloffIndicator.weight
        totalWeight += rolloffIndicator.weight

        // 6. Muffled Sound Detection (low-mid emphasis)
        let muffledIndicator = analyzeMuffledSound(bands: bands)
        indicators.append(muffledIndicator)
        totalScore += muffledIndicator.value * muffledIndicator.weight
        totalWeight += muffledIndicator.weight

        // 7. Resonance Anomaly Detection
        let resonanceIndicator = analyzeResonanceAnomalies(spectrum: spectrum, sampleRate: sampleRate)
        indicators.append(resonanceIndicator)
        totalScore += resonanceIndicator.value * resonanceIndicator.weight
        totalWeight += resonanceIndicator.weight

        // Calculate final blockage score
        let blockageScore = min(100, max(0, totalScore / totalWeight))

        // Calculate confidence based on indicator agreement
        let confidence = calculateConfidence(indicators: indicators)

        // Determine severity
        let severity = determineSeverity(score: blockageScore)

        // Generate recommendation
        let recommendation = generateRecommendation(severity: severity, indicators: indicators)

        return BlockageAnalysis(
            blockageScore: blockageScore,
            confidence: confidence,
            severity: severity,
            indicators: indicators,
            recommendation: recommendation
        )
    }

    // MARK: - Individual Analyzers

    private func analyzeHighFrequencyAttenuation(spectrum: [Float], sampleRate: Float) -> BlockageIndicator {
        let fftSize = spectrum.count * 2
        let binWidth = sampleRate / Float(fftSize)

        // Compare energy in 8-16kHz vs 2-4kHz
        let highStart = Int(8000 / binWidth)
        let highEnd = min(Int(16000 / binWidth), spectrum.count - 1)
        let midStart = Int(2000 / binWidth)
        let midEnd = Int(4000 / binWidth)

        guard highStart < highEnd && midStart < midEnd else {
            return BlockageIndicator(name: "HF Attenuation", value: 0, weight: 0, description: "Insufficient data", isAnomalous: false)
        }

        let highEnergy = averageEnergy(spectrum, from: highStart, to: highEnd)
        let midEnergy = averageEnergy(spectrum, from: midStart, to: midEnd)

        // Blocked mics show more attenuation in highs relative to mids
        let attenuation = midEnergy - highEnergy  // Higher = more attenuation

        // Score: Normal attenuation ~10-15dB, blocked can be 25-40dB+
        let normalAttenuation: Float = 12
        let blockedAttenuation: Float = 30

        let score = ((attenuation - normalAttenuation) / (blockedAttenuation - normalAttenuation)) * 100
        let clampedScore = min(100, max(0, score))

        return BlockageIndicator(
            name: "High Frequency Attenuation",
            value: clampedScore,
            weight: 2.5,  // High importance
            description: String(format: "%.1f dB loss above 8kHz", attenuation),
            isAnomalous: attenuation > 20
        )
    }

    private func analyzeBrillianceBand(bands: [String: Float]) -> BlockageIndicator {
        let brilliance = bands["brilliance"] ?? -80
        let expectedLevel: Float = -25  // Typical for pink noise test

        let deviation = expectedLevel - brilliance
        let score = min(100, max(0, deviation * 3))  // 33dB deviation = 100%

        return BlockageIndicator(
            name: "Brilliance Response",
            value: score,
            weight: 2.0,
            description: String(format: "%.1f dB (expected: %.0f dB)", brilliance, expectedLevel),
            isAnomalous: brilliance < -40
        )
    }

    private func analyzeSpectralTilt(spectrum: [Float], sampleRate: Float) -> BlockageIndicator {
        let fftSize = spectrum.count * 2
        let binWidth = sampleRate / Float(fftSize)

        // Calculate slope using linear regression on log-frequency scale
        // Sample at 500Hz, 1kHz, 2kHz, 4kHz, 8kHz
        let freqs: [Float] = [500, 1000, 2000, 4000, 8000]
        var logFreqs: [Float] = []
        var levels: [Float] = []

        for freq in freqs {
            let bin = Int(freq / binWidth)
            if bin < spectrum.count {
                logFreqs.append(log2(freq))
                levels.append(spectrum[bin])
            }
        }

        guard logFreqs.count >= 3 else {
            return BlockageIndicator(name: "Spectral Tilt", value: 0, weight: 0, description: "Insufficient data", isAnomalous: false)
        }

        // Simple linear regression for slope (dB per octave)
        let slope = calculateSlope(x: logFreqs, y: levels)

        // Normal slope for pink noise: ~-3 dB/octave
        // Blocked microphone: -6 to -10+ dB/octave
        let normalSlope: Float = -3
        let blockedSlope: Float = -8

        let score = ((slope - normalSlope) / (blockedSlope - normalSlope)) * -100
        let clampedScore = min(100, max(0, score))

        return BlockageIndicator(
            name: "Spectral Tilt",
            value: clampedScore,
            weight: 1.5,
            description: String(format: "%.1f dB/octave", slope),
            isAnomalous: slope < -5
        )
    }

    private func analyzePresenceBrillianceRatio(bands: [String: Float]) -> BlockageIndicator {
        let presence = bands["presence"] ?? -80
        let brilliance = bands["brilliance"] ?? -80

        // In a clean mic, brilliance should be close to or slightly below presence
        // In a blocked mic, brilliance drops significantly more
        let ratio = presence - brilliance

        // Normal: ~2-5dB difference
        // Blocked: 10-20dB+ difference
        let normalRatio: Float = 3
        let blockedRatio: Float = 15

        let score = ((ratio - normalRatio) / (blockedRatio - normalRatio)) * 100
        let clampedScore = min(100, max(0, score))

        return BlockageIndicator(
            name: "Presence/Brilliance Ratio",
            value: clampedScore,
            weight: 1.5,
            description: String(format: "%.1f dB difference", ratio),
            isAnomalous: ratio > 10
        )
    }

    private func analyzeHighFrequencyRolloff(spectrum: [Float], sampleRate: Float) -> BlockageIndicator {
        let fftSize = spectrum.count * 2
        let binWidth = sampleRate / Float(fftSize)

        // Find the frequency where level drops 10dB below 1kHz reference
        let refBin = Int(1000 / binWidth)
        guard refBin < spectrum.count else {
            return BlockageIndicator(name: "HF Rolloff", value: 0, weight: 0, description: "Insufficient data", isAnomalous: false)
        }

        let refLevel = spectrum[refBin]
        let threshold = refLevel - 10

        var rolloffFreq: Float = 20000
        for bin in refBin..<spectrum.count {
            if spectrum[bin] < threshold {
                rolloffFreq = Float(bin) * binWidth
                break
            }
        }

        // Normal rolloff: ~16-20kHz
        // Blocked: can drop to 4-8kHz
        let normalRolloff: Float = 16000
        let blockedRolloff: Float = 6000

        let score = ((normalRolloff - rolloffFreq) / (normalRolloff - blockedRolloff)) * 100
        let clampedScore = min(100, max(0, score))

        return BlockageIndicator(
            name: "High Frequency Rolloff",
            value: clampedScore,
            weight: 1.8,
            description: String(format: "-10dB point at %.0f Hz", rolloffFreq),
            isAnomalous: rolloffFreq < 10000
        )
    }

    private func analyzeMuffledSound(bands: [String: Float]) -> BlockageIndicator {
        let bass = bands["bass"] ?? -80
        let lowMids = bands["lowMids"] ?? -80
        let brilliance = bands["brilliance"] ?? -80

        // Muffled sound = strong low-mids, weak highs
        let lowEnergy = (bass + lowMids) / 2
        let ratio = lowEnergy - brilliance

        // Normal: low and high relatively balanced (within 10dB)
        // Muffled: lows dominate by 20dB+
        let normalRatio: Float = 5
        let muffledRatio: Float = 25

        let score = ((ratio - normalRatio) / (muffledRatio - normalRatio)) * 100
        let clampedScore = min(100, max(0, score))

        return BlockageIndicator(
            name: "Muffled Sound Detection",
            value: clampedScore,
            weight: 1.2,
            description: String(format: "Low/High ratio: %.1f dB", ratio),
            isAnomalous: ratio > 15
        )
    }

    private func analyzeResonanceAnomalies(spectrum: [Float], sampleRate: Float) -> BlockageIndicator {
        // Debris can create resonant peaks or notches
        // Look for unusual spikes or dips in the spectrum

        guard spectrum.count > 20 else {
            return BlockageIndicator(name: "Resonance", value: 0, weight: 0, description: "Insufficient data", isAnomalous: false)
        }

        // Calculate local variance
        var deviations: [Float] = []
        let windowSize = 10

        for i in windowSize..<(spectrum.count - windowSize) {
            let localWindow = Array(spectrum[(i - windowSize)..<(i + windowSize)])
            let localMean = localWindow.reduce(0, +) / Float(localWindow.count)
            let deviation = abs(spectrum[i] - localMean)
            deviations.append(deviation)
        }

        // Find max deviation
        let maxDeviation = deviations.max() ?? 0
        let avgDeviation = deviations.reduce(0, +) / Float(deviations.count)

        // Score based on anomaly severity
        let score = min(100, avgDeviation * 5)

        return BlockageIndicator(
            name: "Resonance Anomalies",
            value: score,
            weight: 0.8,
            description: String(format: "Avg deviation: %.1f dB, Max: %.1f dB", avgDeviation, maxDeviation),
            isAnomalous: maxDeviation > 15
        )
    }

    // MARK: - Helper Methods

    private func averageEnergy(_ spectrum: [Float], from: Int, to: Int) -> Float {
        guard from < to && to <= spectrum.count else { return -80 }
        let slice = Array(spectrum[from..<to])
        return slice.reduce(0, +) / Float(slice.count)
    }

    private func calculateSlope(x: [Float], y: [Float]) -> Float {
        guard x.count == y.count && x.count >= 2 else { return 0 }

        let n = Float(x.count)
        let sumX = x.reduce(0, +)
        let sumY = y.reduce(0, +)
        let sumXY = zip(x, y).map(*).reduce(0, +)
        let sumX2 = x.map { $0 * $0 }.reduce(0, +)

        let slope = (n * sumXY - sumX * sumY) / (n * sumX2 - sumX * sumX)
        return slope
    }

    private func calculateConfidence(indicators: [BlockageIndicator]) -> Float {
        // Higher confidence when indicators agree
        let values = indicators.filter { $0.weight > 0 }.map { $0.value }
        guard values.count > 1 else { return 50 }

        let mean = values.reduce(0, +) / Float(values.count)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0, +) / Float(values.count)
        let stdDev = sqrt(variance)

        // Lower variance = higher confidence
        let confidence = max(0, 100 - stdDev * 2)
        return confidence
    }

    private func determineSeverity(score: Float) -> BlockageAnalysis.BlockageSeverity {
        switch score {
        case 0..<15: return .clear
        case 15..<35: return .minimal
        case 35..<55: return .moderate
        case 55..<75: return .significant
        default: return .severe
        }
    }

    private func generateRecommendation(severity: BlockageAnalysis.BlockageSeverity, indicators: [BlockageIndicator]) -> String {
        switch severity {
        case .clear:
            return "Your microphone appears to be functioning normally. High frequencies are coming through clearly."

        case .minimal:
            return "Slight high-frequency reduction detected. A quick cleaning with a soft brush might help."

        case .moderate:
            return "Noticeable blockage detected. Try cleaning the microphone port with a soft brush or compressed air."

        case .significant:
            return "Significant debris likely present. Thoroughly clean the microphone port. Consider using isopropyl alcohol on a soft brush."

        case .severe:
            return "Severe blockage detected. The microphone port needs thorough cleaning. If cleaning doesn't help, there may be internal damage."
        }
    }
}
