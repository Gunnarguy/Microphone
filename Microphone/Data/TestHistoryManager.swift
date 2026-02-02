//
//  TestHistoryManager.swift
//  Microphone
//
//  SwiftData-based persistence for test history and microphone health tracking
//

import Foundation
import SwiftData
import Combine

/// A saved test result
@Model
class TestResult {
    var id: UUID
    var timestamp: Date
    var deviceName: String

    // Before snapshot data
    var beforeSpectrum: Data?  // Encoded [Float]
    var beforeBands: Data?     // Encoded [String: Float]
    var beforeRmsDB: Float
    var beforeClarityScore: Float

    // After snapshot data
    var afterSpectrum: Data?
    var afterBands: Data?
    var afterRmsDB: Float
    var afterClarityScore: Float

    // Comparison results
    var grade: String
    var clarityImprovement: Float
    var brillianceImprovement: Float
    var highFrequencyImprovement: Float

    // Blockage analysis
    var blockageScore: Float
    var blockageSeverity: String
    var blockageRecommendation: String

    // Notes
    var userNotes: String?

    init(
        deviceName: String,
        beforeSnapshot: AudioSnapshot,
        afterSnapshot: AudioSnapshot,
        comparison: SnapshotComparison,
        blockageAnalysis: BlockageAnalysis?
    ) {
        self.id = UUID()
        self.timestamp = Date()
        self.deviceName = deviceName

        // Encode before data
        self.beforeSpectrum = try? JSONEncoder().encode(beforeSnapshot.spectrum)
        self.beforeBands = try? JSONEncoder().encode(beforeSnapshot.bands)
        self.beforeRmsDB = beforeSnapshot.rmsDB
        self.beforeClarityScore = beforeSnapshot.clarityScore

        // Encode after data
        self.afterSpectrum = try? JSONEncoder().encode(afterSnapshot.spectrum)
        self.afterBands = try? JSONEncoder().encode(afterSnapshot.bands)
        self.afterRmsDB = afterSnapshot.rmsDB
        self.afterClarityScore = afterSnapshot.clarityScore

        // Comparison
        self.grade = comparison.grade
        self.clarityImprovement = comparison.clarityImprovement
        self.brillianceImprovement = comparison.brillianceImprovement
        self.highFrequencyImprovement = comparison.highFrequencyImprovement

        // Blockage
        self.blockageScore = blockageAnalysis?.blockageScore ?? 0
        self.blockageSeverity = blockageAnalysis?.severity.rawValue ?? "Unknown"
        self.blockageRecommendation = blockageAnalysis?.recommendation ?? ""
    }
}

/// Manager for test history with SwiftData
@MainActor
class TestHistoryManager: ObservableObject {
    static let shared = TestHistoryManager()

    private var modelContainer: ModelContainer?
    private var modelContext: ModelContext?

    @Published var recentResults: [TestResult] = []
    @Published var isLoaded = false

    init() {
        setupSwiftData()
    }

    private func setupSwiftData() {
        do {
            let schema = Schema([TestResult.self])
            let config = ModelConfiguration(schema: schema)
            modelContainer = try ModelContainer(for: schema, configurations: config)

            if let container = modelContainer {
                modelContext = ModelContext(container)
                loadRecentResults()
                isLoaded = true
            }
        } catch {
            print("Failed to setup SwiftData: \(error)")
        }
    }

    // MARK: - CRUD Operations

    func saveResult(
        deviceName: String,
        beforeSnapshot: AudioSnapshot,
        afterSnapshot: AudioSnapshot,
        comparison: SnapshotComparison,
        blockageAnalysis: BlockageAnalysis?
    ) {
        guard let context = modelContext else { return }

        let result = TestResult(
            deviceName: deviceName,
            beforeSnapshot: beforeSnapshot,
            afterSnapshot: afterSnapshot,
            comparison: comparison,
            blockageAnalysis: blockageAnalysis
        )

        context.insert(result)

        do {
            try context.save()
            loadRecentResults()
        } catch {
            print("Failed to save test result: \(error)")
        }
    }

    func loadRecentResults(limit: Int = 50) {
        guard let context = modelContext else { return }

        let descriptor = FetchDescriptor<TestResult>(
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )

        do {
            var results = try context.fetch(descriptor)
            if results.count > limit {
                results = Array(results.prefix(limit))
            }
            recentResults = results
        } catch {
            print("Failed to fetch results: \(error)")
        }
    }

    func deleteResult(_ result: TestResult) {
        guard let context = modelContext else { return }

        context.delete(result)

        do {
            try context.save()
            loadRecentResults()
        } catch {
            print("Failed to delete result: \(error)")
        }
    }

    func deleteAllResults() {
        guard let context = modelContext else { return }

        for result in recentResults {
            context.delete(result)
        }

        do {
            try context.save()
            recentResults = []
        } catch {
            print("Failed to delete all results: \(error)")
        }
    }

    // MARK: - Analytics

    /// Get average grade over time
    func averageGradeScore() -> Float {
        guard !recentResults.isEmpty else { return 0 }

        let scores = recentResults.map { gradeToScore($0.grade) }
        return scores.reduce(0, +) / Float(scores.count)
    }

    /// Get improvement trend
    func improvementTrend() -> [Float] {
        return recentResults.reversed().map { $0.clarityImprovement }
    }

    /// Get blockage trend
    func blockageTrend() -> [Float] {
        return recentResults.reversed().map { $0.blockageScore }
    }

    /// Get best result
    func bestResult() -> TestResult? {
        return recentResults.max { gradeToScore($0.grade) < gradeToScore($1.grade) }
    }

    /// Get results for specific device
    func results(for deviceName: String) -> [TestResult] {
        return recentResults.filter { $0.deviceName == deviceName }
    }

    private func gradeToScore(_ grade: String) -> Float {
        switch grade {
        case "A+": return 100
        case "A": return 90
        case "B": return 80
        case "C": return 70
        case "D": return 60
        default: return 50
        }
    }
}

/// Statistics summary for the dashboard
struct HistoryStatistics {
    let totalTests: Int
    let averageGrade: String
    let averageImprovement: Float
    let bestGrade: String
    let lastTestDate: Date?
    let improvementTrend: TrendDirection

    enum TrendDirection {
        case improving
        case stable
        case declining
        case unknown
    }

    static func calculate(from results: [TestResult]) -> HistoryStatistics {
        guard !results.isEmpty else {
            return HistoryStatistics(
                totalTests: 0,
                averageGrade: "N/A",
                averageImprovement: 0,
                bestGrade: "N/A",
                lastTestDate: nil,
                improvementTrend: .unknown
            )
        }

        let totalTests = results.count

        // Average improvement
        let avgImprovement = results.map { $0.clarityImprovement }.reduce(0, +) / Float(results.count)

        // Average grade
        let gradeScores = results.map { gradeToScore($0.grade) }
        let avgScore = gradeScores.reduce(0, +) / Float(gradeScores.count)
        let avgGrade = scoreToGrade(avgScore)

        // Best grade
        let bestScore = gradeScores.max() ?? 0
        let bestGrade = scoreToGrade(bestScore)

        // Last test
        let lastTest = results.first?.timestamp

        // Trend (compare last 5 to previous 5)
        var trend: TrendDirection = .unknown
        if results.count >= 10 {
            let recent = results.prefix(5).map { $0.clarityImprovement }.reduce(0, +) / 5
            let older = results.dropFirst(5).prefix(5).map { $0.clarityImprovement }.reduce(0, +) / 5

            if recent > older + 5 {
                trend = .improving
            } else if recent < older - 5 {
                trend = .declining
            } else {
                trend = .stable
            }
        }

        return HistoryStatistics(
            totalTests: totalTests,
            averageGrade: avgGrade,
            averageImprovement: avgImprovement,
            bestGrade: bestGrade,
            lastTestDate: lastTest,
            improvementTrend: trend
        )
    }

    private static func gradeToScore(_ grade: String) -> Float {
        switch grade {
        case "A+": return 100
        case "A": return 90
        case "B": return 80
        case "C": return 70
        case "D": return 60
        default: return 50
        }
    }

    private static func scoreToGrade(_ score: Float) -> String {
        if score >= 95 { return "A+" }
        if score >= 85 { return "A" }
        if score >= 75 { return "B" }
        if score >= 65 { return "C" }
        if score >= 55 { return "D" }
        return "F"
    }
}
