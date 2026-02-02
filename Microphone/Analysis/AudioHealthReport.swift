//
//  AudioHealthReport.swift
//  Microphone
//
//  Comprehensive audio health diagnostic combining all tests
//

import Foundation
import SwiftUI
import Combine

/// Individual test result within the health report
struct TestComponentResult: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let score: Float  // 0-100
    let status: TestStatus
    let details: String
    let recommendations: [String]

    enum TestStatus {
        case excellent
        case good
        case fair
        case poor
        case critical

        var color: Color {
            switch self {
            case .excellent: return .green
            case .good: return .blue
            case .fair: return .yellow
            case .poor: return .orange
            case .critical: return .red
            }
        }

        var label: String {
            switch self {
            case .excellent: return "Excellent"
            case .good: return "Good"
            case .fair: return "Fair"
            case .poor: return "Poor"
            case .critical: return "Critical"
            }
        }
    }
}

/// Complete audio health diagnostic report
struct AudioHealthReportData {
    let timestamp: Date
    let overallScore: Float  // 0-100
    let overallGrade: String
    let componentResults: [TestComponentResult]
    let topRecommendations: [String]
    let summary: String

    var gradeColor: Color {
        switch overallGrade {
        case "A+", "A": return .green
        case "A-", "B+", "B": return .blue
        case "B-", "C+", "C": return .yellow
        case "C-", "D+", "D": return .orange
        default: return .red
        }
    }
}

/// Generates comprehensive audio health reports
@MainActor
class AudioHealthReportGenerator: ObservableObject {
    @Published var isGenerating = false
    @Published var progress: Float = 0
    @Published var currentStep = ""
    @Published var report: AudioHealthReportData?

    private var lastBaseline: AudioSnapshot?
    private var lastClean: AudioSnapshot?
    private var lastComparison: SnapshotComparison?

    func generateReport(
        baseline: AudioSnapshot,
        clean: AudioSnapshot,
        comparison: SnapshotComparison
    ) {
        isGenerating = true
        progress = 0

        self.lastBaseline = baseline
        self.lastClean = clean
        self.lastComparison = comparison

        Task {
            await generateFullReport()
        }
    }

    private func generateFullReport() async {
        var components: [TestComponentResult] = []

        // 1. Overall Noise Floor Analysis
        currentStep = "Analyzing noise floor..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.1

        let noiseFloorResult = analyzeNoiseFloor()
        components.append(noiseFloorResult)

        // 2. High Frequency Response
        currentStep = "Checking high frequency response..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.25

        let hfResult = analyzeHighFrequencyResponse()
        components.append(hfResult)

        // 3. Low Frequency Response
        currentStep = "Checking low frequency response..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.4

        let lfResult = analyzeLowFrequencyResponse()
        components.append(lfResult)

        // 4. Mid-Range Clarity
        currentStep = "Analyzing mid-range clarity..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.55

        let midResult = analyzeMidRangeClarity()
        components.append(midResult)

        // 5. Dynamic Range
        currentStep = "Measuring dynamic range..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.7

        let dynamicResult = analyzeDynamicRange()
        components.append(dynamicResult)

        // 6. Debris/Blockage Detection
        currentStep = "Detecting potential blockage..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 0.85

        let blockageResult = analyzeBlockage()
        components.append(blockageResult)

        // 7. Spectral Balance
        currentStep = "Evaluating spectral balance..."
        try? await Task.sleep(nanoseconds: 200_000_000)
        progress = 1.0

        let balanceResult = analyzeSpectralBalance()
        components.append(balanceResult)

        // Calculate overall score
        let overallScore = components.reduce(0) { $0 + $1.score } / Float(components.count)
        let grade = scoreToGrade(overallScore)

        // Generate top recommendations
        let topRecommendations = generateTopRecommendations(from: components)

        // Generate summary
        let summary = generateSummary(score: overallScore, components: components)

        report = AudioHealthReportData(
            timestamp: Date(),
            overallScore: overallScore,
            overallGrade: grade,
            componentResults: components,
            topRecommendations: topRecommendations,
            summary: summary
        )

        HapticsManager.shared.gradeReveal(grade: grade)

        isGenerating = false
    }

    // MARK: - Analysis Methods

    private func analyzeNoiseFloor() -> TestComponentResult {
        guard let comparison = lastComparison else {
            return defaultResult(name: "Noise Floor", icon: "waveform")
        }

        let improvement = comparison.clarityImprovement
        let score = min(100, max(0, 50 + improvement * 5))
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 70 {
            recommendations.append("Consider cleaning microphone mesh with a soft brush")
            recommendations.append("Check for environmental noise sources")
        }

        return TestComponentResult(
            name: "Noise Floor",
            icon: "waveform",
            score: score,
            status: status,
            details: "Average improvement: \(String(format: "%.1f", improvement)) dB",
            recommendations: recommendations
        )
    }

    private func analyzeHighFrequencyResponse() -> TestComponentResult {
        guard let baseline = lastBaseline,
              let clean = lastClean else {
            return defaultResult(name: "High Frequency", icon: "waveform.path.badge.plus")
        }

        // Analyze high frequency bands (8kHz+)
        let hfBands = baseline.spectrum.suffix(baseline.spectrum.count / 4)
        let cleanHF = clean.spectrum.suffix(clean.spectrum.count / 4)

        let hfAvg = hfBands.reduce(0, +) / Float(hfBands.count)
        let cleanHFAvg = cleanHF.reduce(0, +) / Float(cleanHF.count)

        let improvement = cleanHFAvg - hfAvg
        let score = min(100, max(0, 50 + improvement * 8))
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 70 {
            recommendations.append("High frequencies may be attenuated by debris")
            recommendations.append("Gently clean the microphone port")
        }

        return TestComponentResult(
            name: "High Frequency Response",
            icon: "waveform.path.badge.plus",
            score: score,
            status: status,
            details: "HF improvement: \(String(format: "%.1f", improvement)) dB",
            recommendations: recommendations
        )
    }

    private func analyzeLowFrequencyResponse() -> TestComponentResult {
        guard let baseline = lastBaseline,
              let clean = lastClean else {
            return defaultResult(name: "Low Frequency", icon: "waveform.path.badge.minus")
        }

        // Analyze low frequency bands (sub 500Hz)
        let lfBands = baseline.spectrum.prefix(baseline.spectrum.count / 8)
        let cleanLF = clean.spectrum.prefix(clean.spectrum.count / 8)

        let lfAvg = lfBands.reduce(0, +) / Float(lfBands.count)
        let cleanLFAvg = cleanLF.reduce(0, +) / Float(cleanLF.count)

        let improvement = cleanLFAvg - lfAvg
        let score = min(100, max(0, 60 + improvement * 5))
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 60 {
            recommendations.append("Low frequency response is healthy")
        }

        return TestComponentResult(
            name: "Low Frequency Response",
            icon: "waveform.path.badge.minus",
            score: score,
            status: status,
            details: "LF change: \(String(format: "%.1f", improvement)) dB",
            recommendations: recommendations
        )
    }

    private func analyzeMidRangeClarity() -> TestComponentResult {
        guard let comparison = lastComparison else {
            return defaultResult(name: "Mid-Range Clarity", icon: "speaker.wave.2")
        }

        // Mid-range is crucial for voice clarity
        let midScore = comparison.clarityImprovement
        let score = min(100, max(0, 55 + midScore * 6))
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 70 {
            recommendations.append("Voice clarity may be affected")
            recommendations.append("Check for obstructions in the mic port")
        }

        return TestComponentResult(
            name: "Mid-Range Clarity",
            icon: "speaker.wave.2",
            score: score,
            status: status,
            details: "Clarity improvement: \(String(format: "%.1f", midScore)) dB",
            recommendations: recommendations
        )
    }

    private func analyzeDynamicRange() -> TestComponentResult {
        guard let baseline = lastBaseline else {
            return defaultResult(name: "Dynamic Range", icon: "chart.line.uptrend.xyaxis")
        }

        let maxMag = baseline.spectrum.max() ?? 0
        let minMag = baseline.spectrum.min() ?? 0
        let dynamicRange = maxMag - minMag

        let score = min(100, max(0, dynamicRange + 60))
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 50 {
            recommendations.append("Limited dynamic range detected")
        }

        return TestComponentResult(
            name: "Dynamic Range",
            icon: "chart.line.uptrend.xyaxis",
            score: score,
            status: status,
            details: "Range: \(String(format: "%.1f", dynamicRange)) dB",
            recommendations: recommendations
        )
    }

    private func analyzeBlockage() -> TestComponentResult {
        guard let comparison = lastComparison else {
            return defaultResult(name: "Blockage Detection", icon: "xmark.circle")
        }

        // Use band improvements to detect blockage patterns
        let hfImprovement = comparison.highFrequencyImprovement
        let hasBlockage = hfImprovement > 5

        let score = hasBlockage ? max(30, 100 - hfImprovement * 5) : 90
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if hasBlockage {
            recommendations.append("Possible debris or blockage detected")
            recommendations.append("Clean microphone mesh with compressed air")
            recommendations.append("Use a soft brush to remove visible debris")
        }

        return TestComponentResult(
            name: "Blockage Detection",
            icon: "xmark.circle",
            score: score,
            status: status,
            details: hasBlockage ? "Potential blockage detected" : "No blockage detected",
            recommendations: recommendations
        )
    }

    private func analyzeSpectralBalance() -> TestComponentResult {
        guard let clean = lastClean else {
            return defaultResult(name: "Spectral Balance", icon: "slider.horizontal.3")
        }

        // Calculate spectral flatness
        let spectrum = clean.spectrum
        let mean = spectrum.reduce(0, +) / Float(spectrum.count)
        let variance = spectrum.reduce(0) { $0 + pow($1 - mean, 2) } / Float(spectrum.count)
        let stdDev = sqrt(variance)

        // Lower variance = more balanced
        let flatness = max(0, 100 - stdDev * 2)
        let score = flatness
        let status = statusFromScore(score)

        var recommendations: [String] = []
        if score < 60 {
            recommendations.append("Spectral response is uneven")
        }

        return TestComponentResult(
            name: "Spectral Balance",
            icon: "slider.horizontal.3",
            score: score,
            status: status,
            details: "Balance score: \(Int(flatness))/100",
            recommendations: recommendations
        )
    }

    // MARK: - Helpers

    private func defaultResult(name: String, icon: String) -> TestComponentResult {
        TestComponentResult(
            name: name,
            icon: icon,
            score: 50,
            status: .fair,
            details: "Unable to analyze",
            recommendations: []
        )
    }

    private func statusFromScore(_ score: Float) -> TestComponentResult.TestStatus {
        switch score {
        case 90...: return .excellent
        case 75..<90: return .good
        case 60..<75: return .fair
        case 40..<60: return .poor
        default: return .critical
        }
    }

    private func scoreToGrade(_ score: Float) -> String {
        switch score {
        case 97...: return "A+"
        case 93..<97: return "A"
        case 90..<93: return "A-"
        case 87..<90: return "B+"
        case 83..<87: return "B"
        case 80..<83: return "B-"
        case 77..<80: return "C+"
        case 73..<77: return "C"
        case 70..<73: return "C-"
        case 67..<70: return "D+"
        case 63..<67: return "D"
        case 60..<63: return "D-"
        default: return "F"
        }
    }

    private func generateTopRecommendations(from components: [TestComponentResult]) -> [String] {
        var allRecommendations: [(String, Float)] = []

        for component in components {
            for rec in component.recommendations {
                allRecommendations.append((rec, 100 - component.score))
            }
        }

        // Sort by priority (lower score = higher priority)
        allRecommendations.sort { $0.1 > $1.1 }

        // Remove duplicates and take top 3
        var seen = Set<String>()
        var result: [String] = []

        for (rec, _) in allRecommendations {
            if !seen.contains(rec) {
                seen.insert(rec)
                result.append(rec)
                if result.count >= 3 { break }
            }
        }

        return result
    }

    private func generateSummary(score: Float, components: [TestComponentResult]) -> String {
        let criticalIssues = components.filter { $0.status == .critical || $0.status == .poor }

        if criticalIssues.isEmpty && score >= 80 {
            return "Your microphone is in excellent condition. Sound quality is optimal for calls, recordings, and voice commands."
        } else if score >= 70 {
            return "Your microphone is in good condition with minor areas for improvement. Overall sound quality is acceptable."
        } else if score >= 50 {
            return "Your microphone has some issues that may affect sound quality. Consider cleaning or checking for obstructions."
        } else {
            let issueNames = criticalIssues.prefix(2).map { $0.name }.joined(separator: " and ")
            return "Significant issues detected with \(issueNames). Your microphone may need cleaning or service."
        }
    }
}
