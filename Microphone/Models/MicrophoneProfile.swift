//
//  MicrophoneProfile.swift
//  Microphone
//
//  Comprehensive microphone profile storing all test results and device characteristics
//

import Foundation
import SwiftUI

/// Complete profile of a microphone's capabilities and characteristics
struct MicrophoneProfile: Identifiable, Codable {
    let id: UUID
    var name: String
    var deviceModel: String
    var notes: String
    let createdAt: Date
    var lastTestedAt: Date

    // MARK: - Test Results
    var frequencyResponse: FrequencyResponseProfile?
    var noiseCharacteristics: NoiseProfile?
    var dynamicRange: DynamicRangeProfile?
    var impulseResponse: ImpulseProfile?
    var speechClarity: SpeechClarityProfile?
    var distortion: DistortionProfile?

    // MARK: - Overall Scores
    var overallScore: Int? // 0-100
    var grade: String?

    init(name: String, deviceModel: String = "", notes: String = "") {
        self.id = UUID()
        self.name = name
        self.deviceModel = deviceModel
        self.notes = notes
        self.createdAt = Date()
        self.lastTestedAt = Date()
    }

    // MARK: - Computed Properties

    var completionPercentage: Int {
        var completed = 0
        let total = 6

        if frequencyResponse != nil { completed += 1 }
        if noiseCharacteristics != nil { completed += 1 }
        if dynamicRange != nil { completed += 1 }
        if impulseResponse != nil { completed += 1 }
        if speechClarity != nil { completed += 1 }
        if distortion != nil { completed += 1 }

        return Int((Float(completed) / Float(total)) * 100)
    }

    var isComplete: Bool {
        completionPercentage == 100
    }

    mutating func calculateOverallScore() {
        var scores: [Float] = []

        if let freq = frequencyResponse {
            scores.append(freq.flatnessScore)
        }
        if let noise = noiseCharacteristics {
            scores.append(noise.qualityScore)
        }
        if let dynamic = dynamicRange {
            scores.append(dynamic.qualityScore)
        }
        if let impulse = impulseResponse {
            scores.append(impulse.qualityScore)
        }
        if let speech = speechClarity {
            scores.append(speech.clarityScore)
        }
        if let distort = distortion {
            scores.append(100 - distort.thdPercentage) // Lower THD = better
        }

        guard !scores.isEmpty else {
            overallScore = nil
            grade = nil
            return
        }

        let average = scores.reduce(0, +) / Float(scores.count)
        overallScore = Int(average)
        grade = calculateGrade(from: average)
    }

    private func calculateGrade(from score: Float) -> String {
        switch score {
        case 95...100: return "A+"
        case 90..<95: return "A"
        case 85..<90: return "A-"
        case 80..<85: return "B+"
        case 75..<80: return "B"
        case 70..<75: return "B-"
        case 65..<70: return "C+"
        case 60..<65: return "C"
        case 55..<60: return "C-"
        case 50..<55: return "D"
        default: return "F"
        }
    }
}

// MARK: - Frequency Response Profile

struct FrequencyResponseProfile: Codable {
    let timestamp: Date

    // Frequency bands in dB
    var subBass: Float      // 20-60 Hz
    var bass: Float         // 60-250 Hz
    var lowMids: Float      // 250-500 Hz
    var mids: Float         // 500-2000 Hz
    var highMids: Float     // 2000-4000 Hz
    var presence: Float     // 4000-6000 Hz
    var brilliance: Float   // 6000-20000 Hz

    // Full spectrum data
    var spectrum: [Float]

    // Metrics
    var lowFrequencyExtension: Float    // -3dB point in Hz
    var highFrequencyExtension: Float   // -3dB point in Hz
    var spectralTilt: Float             // dB/octave
    var flatnessScore: Float            // 0-100, how flat the response is

    var bandsDictionary: [String: Float] {
        [
            "subBass": subBass,
            "bass": bass,
            "lowMids": lowMids,
            "mids": mids,
            "highMids": highMids,
            "presence": presence,
            "brilliance": brilliance
        ]
    }

    var summary: String {
        if flatnessScore > 85 {
            return "Excellent flat response across all frequencies"
        } else if flatnessScore > 70 {
            return "Good response with minor coloration"
        } else if flatnessScore > 55 {
            return "Moderate response - some frequency emphasis"
        } else {
            return "Significant frequency coloration detected"
        }
    }
}

// MARK: - Noise Profile

struct NoiseProfile: Codable {
    let timestamp: Date

    var noiseFloorDB: Float             // Self-noise level
    var snrEstimate: Float              // Signal-to-noise ratio
    var spectralFlatness: Float         // 0-1, how noise-like
    var dominantNoiseFrequency: Float?  // If there's a specific noise frequency
    var noiseType: String               // "white", "pink", "hum", "hiss", etc.

    var qualityScore: Float {
        // Lower noise floor = better
        // Good mics: -70dB or lower, average: -50 to -60, poor: above -50
        if noiseFloorDB < -70 {
            return 100
        } else if noiseFloorDB < -60 {
            return 80 + ((-60 - noiseFloorDB) / 10) * 20
        } else if noiseFloorDB < -50 {
            return 60 + ((-50 - noiseFloorDB) / 10) * 20
        } else if noiseFloorDB < -40 {
            return 40 + ((-40 - noiseFloorDB) / 10) * 20
        } else {
            return max(0, 40 + (noiseFloorDB + 40) * 2)
        }
    }

    var summary: String {
        if noiseFloorDB < -65 {
            return "Exceptionally quiet - studio quality"
        } else if noiseFloorDB < -55 {
            return "Low noise - suitable for recording"
        } else if noiseFloorDB < -45 {
            return "Moderate noise - acceptable for calls"
        } else {
            return "High noise floor - may affect quality"
        }
    }
}

// MARK: - Dynamic Range Profile

struct DynamicRangeProfile: Codable {
    let timestamp: Date

    var dynamicRangeDB: Float       // Peak to noise floor
    var headroomDB: Float           // Room before clipping
    var peakLevelDB: Float          // Maximum recorded level
    var rmsLevelDB: Float           // Average level
    var crestFactor: Float          // Peak to RMS ratio

    var qualityScore: Float {
        // Good dynamic range is 60dB+, excellent is 80dB+
        if dynamicRangeDB >= 80 {
            return 100
        } else if dynamicRangeDB >= 60 {
            return 70 + ((dynamicRangeDB - 60) / 20) * 30
        } else if dynamicRangeDB >= 40 {
            return 40 + ((dynamicRangeDB - 40) / 20) * 30
        } else {
            return max(0, dynamicRangeDB)
        }
    }

    var summary: String {
        if dynamicRangeDB >= 80 {
            return "Excellent dynamic range - professional quality"
        } else if dynamicRangeDB >= 60 {
            return "Good dynamic range - suitable for most uses"
        } else if dynamicRangeDB >= 40 {
            return "Limited dynamic range - may compress loud sounds"
        } else {
            return "Poor dynamic range - significant limitations"
        }
    }
}

// MARK: - Impulse Response Profile

struct ImpulseProfile: Codable {
    let timestamp: Date

    var latencyMs: Double           // Round-trip latency
    var riseTimeMs: Double          // Time to reach peak
    var decayTimeMs: Double         // Time to decay -60dB
    var peakAmplitude: Float        // Peak level
    var transientResponse: String   // "fast", "moderate", "slow"

    var qualityScore: Float {
        // Lower latency = better. Under 10ms is excellent, under 20ms good
        var score: Float = 100

        if latencyMs > 50 {
            score -= 40
        } else if latencyMs > 20 {
            score -= Float((latencyMs - 20) / 30) * 30
        } else if latencyMs > 10 {
            score -= Float((latencyMs - 10) / 10) * 10
        }

        // Factor in rise time (faster = better)
        if riseTimeMs > 5 {
            score -= 10
        }

        return max(0, score)
    }

    var summary: String {
        if latencyMs < 10 {
            return "Ultra-low latency - excellent transient response"
        } else if latencyMs < 20 {
            return "Low latency - good for real-time use"
        } else if latencyMs < 50 {
            return "Moderate latency - may be noticeable"
        } else {
            return "High latency - not ideal for real-time"
        }
    }
}

// MARK: - Speech Clarity Profile

struct SpeechClarityProfile: Codable {
    let timestamp: Date

    var clarityScore: Float         // 0-100
    var intelligibilityIndex: Float // Speech transmission index estimate
    var frequencyBalance: String    // "warm", "neutral", "bright"
    var sibilanceLevel: String      // "harsh", "normal", "muted"
    var recognizedSampleText: String?

    var summary: String {
        if clarityScore >= 90 {
            return "Exceptional clarity - crystal clear speech"
        } else if clarityScore >= 75 {
            return "Good clarity - speech easily understood"
        } else if clarityScore >= 60 {
            return "Moderate clarity - some detail loss"
        } else {
            return "Poor clarity - speech may be hard to understand"
        }
    }
}

// MARK: - Distortion Profile

struct DistortionProfile: Codable {
    let timestamp: Date

    var thdPercentage: Float        // Total Harmonic Distortion
    var imdPercentage: Float        // Intermodulation Distortion
    var clippingThresholdDB: Float  // Level at which clipping occurs
    var linearityScore: Float       // How linear the response is

    var qualityScore: Float {
        // Lower THD = better. Under 0.1% is excellent, under 1% is good
        if thdPercentage < 0.1 {
            return 100
        } else if thdPercentage < 0.5 {
            return 90 - ((thdPercentage - 0.1) / 0.4) * 10
        } else if thdPercentage < 1.0 {
            return 80 - ((thdPercentage - 0.5) / 0.5) * 10
        } else if thdPercentage < 5.0 {
            return 70 - ((thdPercentage - 1.0) / 4.0) * 30
        } else {
            return max(0, 40 - (thdPercentage - 5.0) * 4)
        }
    }

    var summary: String {
        if thdPercentage < 0.1 {
            return "Virtually distortion-free - studio quality"
        } else if thdPercentage < 1.0 {
            return "Very low distortion - excellent quality"
        } else if thdPercentage < 3.0 {
            return "Low distortion - good for most uses"
        } else {
            return "Noticeable distortion present"
        }
    }
}

// MARK: - Profile Comparison

struct ProfileComparison {
    let profile1: MicrophoneProfile
    let profile2: MicrophoneProfile

    var frequencyResponseDifference: [String: Float]? {
        guard let freq1 = profile1.frequencyResponse,
              let freq2 = profile2.frequencyResponse else { return nil }

        return [
            "subBass": freq2.subBass - freq1.subBass,
            "bass": freq2.bass - freq1.bass,
            "lowMids": freq2.lowMids - freq1.lowMids,
            "mids": freq2.mids - freq1.mids,
            "highMids": freq2.highMids - freq1.highMids,
            "presence": freq2.presence - freq1.presence,
            "brilliance": freq2.brilliance - freq1.brilliance
        ]
    }

    var noiseFloorDifference: Float? {
        guard let noise1 = profile1.noiseCharacteristics,
              let noise2 = profile2.noiseCharacteristics else { return nil }
        return noise2.noiseFloorDB - noise1.noiseFloorDB
    }

    var overallScoreDifference: Int? {
        guard let score1 = profile1.overallScore,
              let score2 = profile2.overallScore else { return nil }
        return score2 - score1
    }

    var betterProfile: MicrophoneProfile? {
        guard let score1 = profile1.overallScore,
              let score2 = profile2.overallScore else { return nil }
        return score1 >= score2 ? profile1 : profile2
    }
}
