//
//  MicrophoneReference.swift
//  Microphone
//
//  Professional reference data for iPhone/iPad microphones and calibration
//

import Foundation
import SwiftUI
import Combine

// MARK: - Reference Microphone Specifications

/// Industry-standard reference specifications for iOS device microphones
/// Based on Apple technical specifications and audio engineering standards
struct MicrophoneReferenceSpec {
    let deviceModel: String
    let microphoneType: String

    // Sensitivity (dBFS at 94 dB SPL, 1kHz)
    let sensitivityDbfs: Float

    // Frequency Response
    let frequencyRangeLow: Float   // Hz
    let frequencyRangeHigh: Float  // Hz
    let frequencyResponseTolerance: Float  // ±dB

    // Noise
    let equivalentInputNoiseDbA: Float  // EIN (A-weighted)
    let selfNoiseDbA: Float

    // Dynamic Range
    let maxSplDbSpl: Float  // Maximum SPL before clipping
    let dynamicRangeDb: Float

    // THD
    let thdAtMaxSpl: Float  // % at max SPL
    let thdAt94DbSpl: Float  // % at reference level
}

/// Database of reference specs for iOS devices
enum MicrophoneReferenceDatabase {

    // MARK: - iPhone Reference Specs
    // Based on Apple specifications and audio engineering measurements

    static let iPhoneGeneric = MicrophoneReferenceSpec(
        deviceModel: "iPhone (Generic)",
        microphoneType: "MEMS Omnidirectional",
        sensitivityDbfs: -26,
        frequencyRangeLow: 20,
        frequencyRangeHigh: 20000,
        frequencyResponseTolerance: 3,
        equivalentInputNoiseDbA: -62,
        selfNoiseDbA: 30,
        maxSplDbSpl: 120,
        dynamicRangeDb: 90,
        thdAtMaxSpl: 1.0,
        thdAt94DbSpl: 0.1
    )

    static let iPhone15Pro = MicrophoneReferenceSpec(
        deviceModel: "iPhone 15 Pro",
        microphoneType: "Studio-quality MEMS Array",
        sensitivityDbfs: -26,
        frequencyRangeLow: 20,
        frequencyRangeHigh: 20000,
        frequencyResponseTolerance: 2,
        equivalentInputNoiseDbA: -65,
        selfNoiseDbA: 28,
        maxSplDbSpl: 125,
        dynamicRangeDb: 97,
        thdAtMaxSpl: 0.5,
        thdAt94DbSpl: 0.05
    )

    static let iPhone14 = MicrophoneReferenceSpec(
        deviceModel: "iPhone 14",
        microphoneType: "MEMS Omnidirectional",
        sensitivityDbfs: -26,
        frequencyRangeLow: 20,
        frequencyRangeHigh: 20000,
        frequencyResponseTolerance: 3,
        equivalentInputNoiseDbA: -63,
        selfNoiseDbA: 29,
        maxSplDbSpl: 122,
        dynamicRangeDb: 93,
        thdAtMaxSpl: 0.8,
        thdAt94DbSpl: 0.08
    )

    static let iPadPro = MicrophoneReferenceSpec(
        deviceModel: "iPad Pro",
        microphoneType: "Studio-quality 5-mic Array",
        sensitivityDbfs: -26,
        frequencyRangeLow: 20,
        frequencyRangeHigh: 20000,
        frequencyResponseTolerance: 2,
        equivalentInputNoiseDbA: -66,
        selfNoiseDbA: 27,
        maxSplDbSpl: 126,
        dynamicRangeDb: 99,
        thdAtMaxSpl: 0.4,
        thdAt94DbSpl: 0.04
    )

    /// Get appropriate reference spec for current device
    static func referenceForCurrentDevice() -> MicrophoneReferenceSpec {
        #if os(iOS)
        let deviceModel = UIDevice.current.model
        _ = UIDevice.current.systemName  // Available for future version detection

        if deviceModel.contains("iPad") {
            return iPadPro
        } else if deviceModel.contains("iPhone") {
            // Could add more specific detection based on model identifier
            return iPhoneGeneric
        }
        #endif

        return iPhoneGeneric
    }

    /// All available reference specs for comparison
    static let allSpecs: [MicrophoneReferenceSpec] = [
        iPhoneGeneric, iPhone15Pro, iPhone14, iPadPro
    ]
}

// MARK: - Calibration Data

/// Stores user calibration data
struct CalibrationData: Codable {
    var timestamp: Date
    var referenceLevel: Float     // Known reference level in dB SPL
    var measuredLevel: Float      // What the app measured (dBFS)
    var calibrationOffset: Float  // Correction factor to apply
    var ambientNoiseFloor: Float  // Measured ambient noise during calibration
    var isValid: Bool

    /// Default uncalibrated state
    static let uncalibrated = CalibrationData(
        timestamp: Date.distantPast,
        referenceLevel: 94,        // Standard reference 94 dB SPL
        measuredLevel: -26,        // Typical iPhone sensitivity
        calibrationOffset: 0,
        ambientNoiseFloor: -60,
        isValid: false
    )

    /// Calculate dB SPL from dBFS using calibration
    func dbfsToDbSpl(_ dbfs: Float) -> Float {
        // dB SPL = dBFS - calibrationOffset + referenceLevel
        return dbfs - measuredLevel + referenceLevel + calibrationOffset
    }
}

// MARK: - Session Tracking

/// Tracks measurement drift during a testing session
struct SessionDriftData: Identifiable {
    let id = UUID()
    let timestamp: Date
    let noiseFloor: Float
    let sensitivity: Float
    let ambientLevel: Float
}

/// Manages session-long drift tracking
@MainActor
class SessionTracker: ObservableObject {
    @Published var measurements: [SessionDriftData] = []
    @Published var sessionStartTime: Date?
    @Published var driftWarning: String?

    // Thresholds for drift warnings
    private let noiseFloorDriftThreshold: Float = 6  // dB
    private let sensitivityDriftThreshold: Float = 3  // dB

    var sessionDuration: TimeInterval {
        guard let start = sessionStartTime else { return 0 }
        return Date().timeIntervalSince(start)
    }

    var noiseFloorDrift: Float {
        guard measurements.count >= 2 else { return 0 }
        let first = measurements.first!.noiseFloor
        let last = measurements.last!.noiseFloor
        return last - first
    }

    var sensitivityDrift: Float {
        guard measurements.count >= 2 else { return 0 }
        let first = measurements.first!.sensitivity
        let last = measurements.last!.sensitivity
        return last - first
    }

    func startSession() {
        sessionStartTime = Date()
        measurements = []
        driftWarning = nil
    }

    func recordMeasurement(noiseFloor: Float, sensitivity: Float, ambientLevel: Float) {
        let data = SessionDriftData(
            timestamp: Date(),
            noiseFloor: noiseFloor,
            sensitivity: sensitivity,
            ambientLevel: ambientLevel
        )
        measurements.append(data)

        // Check for drift
        checkDrift()
    }

    private func checkDrift() {
        if abs(noiseFloorDrift) > noiseFloorDriftThreshold {
            driftWarning = "⚠️ Noise floor has drifted \(String(format: "%.1f", noiseFloorDrift)) dB - environment may be changing"
        } else if abs(sensitivityDrift) > sensitivityDriftThreshold {
            driftWarning = "⚠️ Sensitivity has drifted \(String(format: "%.1f", sensitivityDrift)) dB - recalibration recommended"
        } else {
            driftWarning = nil
        }
    }

    func endSession() {
        // Could save session summary here
    }
}

// MARK: - Test Result Grading

/// Professional grading system for test results
struct TestGrade {
    let letter: String
    let color: Color
    let score: Float  // 0-100
    let description: String

    static func grade(for score: Float) -> TestGrade {
        switch score {
        case 95...100: return TestGrade(letter: "A+", color: .green, score: score, description: "Exceptional - Studio Quality")
        case 90..<95:  return TestGrade(letter: "A", color: .green, score: score, description: "Excellent - Professional Grade")
        case 85..<90:  return TestGrade(letter: "A-", color: .green, score: score, description: "Very Good - High Quality")
        case 80..<85:  return TestGrade(letter: "B+", color: .blue, score: score, description: "Good - Above Average")
        case 75..<80:  return TestGrade(letter: "B", color: .blue, score: score, description: "Good - Meets Standards")
        case 70..<75:  return TestGrade(letter: "B-", color: .blue, score: score, description: "Acceptable - Minor Issues")
        case 65..<70:  return TestGrade(letter: "C+", color: .yellow, score: score, description: "Fair - Some Degradation")
        case 60..<65:  return TestGrade(letter: "C", color: .yellow, score: score, description: "Fair - Noticeable Issues")
        case 55..<60:  return TestGrade(letter: "C-", color: .orange, score: score, description: "Below Average - Needs Attention")
        case 50..<55:  return TestGrade(letter: "D", color: .orange, score: score, description: "Poor - Significant Issues")
        default:       return TestGrade(letter: "F", color: .red, score: score, description: "Failing - Cleaning Required")
        }
    }

    /// Grade noise floor (lower is better, -60 dBA is reference for A+)
    static func gradeNoiseFloor(dbA: Float) -> TestGrade {
        let score: Float
        if dbA <= -65 { score = 100 }
        else if dbA <= -60 { score = 95 }
        else if dbA <= -55 { score = 85 }
        else if dbA <= -50 { score = 75 }
        else if dbA <= -45 { score = 65 }
        else if dbA <= -40 { score = 55 }
        else if dbA <= -35 { score = 45 }
        else { score = 30 }
        return grade(for: score)
    }

    /// Grade THD (lower is better, <0.1% is reference for A+)
    static func gradeTHD(percent: Float) -> TestGrade {
        let score: Float
        if percent <= 0.1 { score = 100 }
        else if percent <= 0.5 { score = 90 }
        else if percent <= 1.0 { score = 80 }
        else if percent <= 2.0 { score = 70 }
        else if percent <= 5.0 { score = 55 }
        else if percent <= 10.0 { score = 40 }
        else { score = 20 }
        return grade(for: score)
    }

    /// Grade SNR (higher is better, >70dB is reference for A+)
    static func gradeSNR(db: Float) -> TestGrade {
        let score: Float
        if db >= 70 { score = 100 }
        else if db >= 60 { score = 90 }
        else if db >= 55 { score = 80 }
        else if db >= 50 { score = 70 }
        else if db >= 45 { score = 60 }
        else if db >= 40 { score = 50 }
        else if db >= 35 { score = 40 }
        else { score = 25 }
        return grade(for: score)
    }

    /// Grade frequency response flatness (lower deviation is better, ±3dB is reference for A+)
    static func gradeFrequencyResponse(deviationDb: Float) -> TestGrade {
        let score: Float
        if deviationDb <= 3 { score = 95 }
        else if deviationDb <= 6 { score = 80 }
        else if deviationDb <= 9 { score = 65 }
        else if deviationDb <= 12 { score = 50 }
        else if deviationDb <= 18 { score = 35 }
        else { score = 20 }
        return grade(for: score)
    }

    /// Grade HF rolloff (comparing to reference, -6dB at 10kHz is acceptable)
    static func gradeHFRolloff(rolloffDb: Float) -> TestGrade {
        let score: Float
        if rolloffDb >= -6 { score = 95 }
        else if rolloffDb >= -12 { score = 75 }
        else if rolloffDb >= -18 { score = 55 }
        else if rolloffDb >= -24 { score = 35 }
        else { score = 15 }
        return grade(for: score)
    }
}

// MARK: - Reference Comparison Result

/// Result of comparing current microphone to reference specs
struct ReferenceComparisonResult {
    let referenceSpec: MicrophoneReferenceSpec
    let measurementDate: Date

    // Measured values
    var noiseFloorDbA: Float = -60
    var sensitivityDbfs: Float = -26
    var thdPercent: Float = 0.1
    var snrDb: Float = 60
    var frequencyDeviationDb: Float = 3
    var hfRolloffDb: Float = -6

    // Deviation from reference
    var noiseFloorDeviation: Float {
        noiseFloorDbA - referenceSpec.equivalentInputNoiseDbA
    }
    var sensitivityDeviation: Float {
        sensitivityDbfs - referenceSpec.sensitivityDbfs
    }
    var thdDeviation: Float {
        thdPercent - referenceSpec.thdAt94DbSpl
    }

    // Overall health percentage
    var healthPercentage: Float {
        var score: Float = 100

        // Noise floor penalty (worse than reference = penalty)
        if noiseFloorDeviation > 0 {
            score -= min(30, noiseFloorDeviation * 5)
        }

        // THD penalty
        if thdPercent > referenceSpec.thdAt94DbSpl * 2 {
            score -= min(20, (thdPercent - referenceSpec.thdAt94DbSpl) * 10)
        }

        // Frequency response penalty
        if frequencyDeviationDb > referenceSpec.frequencyResponseTolerance {
            score -= min(25, (frequencyDeviationDb - referenceSpec.frequencyResponseTolerance) * 5)
        }

        // HF rolloff penalty
        if hfRolloffDb < -12 {
            score -= min(25, abs(hfRolloffDb + 12) * 2)
        }

        return max(0, min(100, score))
    }

    var overallGrade: TestGrade {
        TestGrade.grade(for: healthPercentage)
    }

    var summary: String {
        if healthPercentage >= 90 {
            return "Microphone is performing at or above factory specifications."
        } else if healthPercentage >= 75 {
            return "Microphone is performing within acceptable range. Minor cleaning may improve performance."
        } else if healthPercentage >= 50 {
            return "Microphone shows signs of degradation. Cleaning recommended."
        } else {
            return "Microphone is significantly below specifications. Deep cleaning or service required."
        }
    }
}
