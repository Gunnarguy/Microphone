//
//  EnhancedContentView.swift
//  Microphone
//
//  Enhanced main content view with all pro features
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

struct EnhancedContentView: View {
    @StateObject private var audioManager = AudioManager()
    @StateObject private var historyManager = TestHistoryManager.shared
    @StateObject private var haptics = HapticsManager.shared

    @State private var beforeSnapshot: AudioSnapshot?
    @State private var afterSnapshot: AudioSnapshot?
    @State private var blockageAnalysis: BlockageAnalysis?

    @State private var showSettings = false
    @State private var showHistory = false
    @State private var showComparison = false
    @State private var showGradeReveal = false
    @State private var showConfetti = false
    @State private var showProMetrics = false
    @State private var selectedTab: ViewTab = .main

    private let blockageDetector = BlockageDetector()
    private let proMetricsCalculator = ProMetricsCalculator()

    @State private var proMetrics = ProAudioMetrics()

    enum ViewTab: String, CaseIterable {
        case main = "Main"
        case spectrum = "Spectrum"
        case tests = "Tests"
    }

    private var comparison: SnapshotComparison? {
        guard let before = beforeSnapshot, let after = afterSnapshot else { return nil }
        return SnapshotComparison(before: before, after: after)
    }

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(white: 0.05), Color(white: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            if !audioManager.permissionGranted {
                PermissionRequestView(audioManager: audioManager)
            } else {
                mainContent
            }

            // Confetti overlay
            ConfettiView(isActive: $showConfetti)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(audioManager: audioManager)
        }
        .sheet(isPresented: $showHistory) {
            TestHistoryView(historyManager: historyManager)
        }
        .fullScreenCover(isPresented: $showGradeReveal) {
            if let comp = comparison {
                GradeRevealView(
                    grade: comp.grade,
                    clarityImprovement: comp.clarityImprovement,
                    brillianceImprovement: comp.brillianceImprovement,
                    onComplete: {
                        showGradeReveal = false

                        // Trigger confetti for A grades
                        if comp.grade.contains("A") {
                            showConfetti = true
                        }

                        // Save to history
                        if let before = beforeSnapshot, let after = afterSnapshot {
                            historyManager.saveResult(
                                deviceName: audioManager.selectedInputDevice,
                                beforeSnapshot: before,
                                afterSnapshot: after,
                                comparison: comp,
                                blockageAnalysis: blockageAnalysis
                            )
                        }
                    }
                )
            }
        }
        .onAppear {
            setupRecordingCallback()
            audioManager.startEngine()
        }
        .onDisappear {
            audioManager.stopEngine()
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            // Tab bar
            tabBar

            // Content
            TabView(selection: $selectedTab) {
                mainTab
                    .tag(ViewTab.main)

                spectrumTab
                    .tag(ViewTab.spectrum)

                testsTab
                    .tag(ViewTab.tests)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(ViewTab.allCases, id: \.self) { tab in
                Button(action: {
                    haptics.tap()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: iconForTab(tab))
                            .font(.system(size: 18))
                        Text(tab.rawValue)
                            .font(.caption2)
                    }
                    .foregroundColor(selectedTab == tab ? .cyan : .gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.black.opacity(0.8))
    }

    private func iconForTab(_ tab: ViewTab) -> String {
        switch tab {
        case .main: return "waveform.circle.fill"
        case .spectrum: return "chart.bar.fill"
        case .tests: return "testtube.2"
        }
    }

    // MARK: - Main Tab

    private var mainTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Header
                headerView

                // Quick spectrum
                SpectrumView(
                    spectrum: audioManager.analyzer.smoothedSpectrum,
                    comparisonSpectrum: showComparison ? beforeSnapshot?.spectrum : nil,
                    showComparison: showComparison && beforeSnapshot != nil
                )
                .frame(height: 150)

                // Input level
                InputLevelView(
                    level: audioManager.inputLevel,
                    isRecording: audioManager.recordingState != .idle
                )

                // Metrics dashboard
                MetricsDashboard(metrics: audioManager.analyzer.metrics)

                // Signal generator
                SignalGeneratorView(generator: audioManager.signalGenerator)

                // Recording controls
                RecordingControlsView(
                    audioManager: audioManager,
                    beforeSnapshot: beforeSnapshot,
                    afterSnapshot: afterSnapshot,
                    onRecordBefore: {
                        haptics.mediumTap()
                        recordSnapshot(type: .before)
                    },
                    onRecordAfter: {
                        haptics.mediumTap()
                        recordSnapshot(type: .after)
                    },
                    onClear: {
                        haptics.tap()
                        clearSnapshots()
                    }
                )

                // Comparison results
                if let comp = comparison {
                    comparisonSection(comp)
                }

                // Blockage score
                if let analysis = blockageAnalysis {
                    BlockageScoreView(analysis: analysis)
                }
            }
            .padding()
        }
    }

    // MARK: - Spectrum Tab

    private var spectrumTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Large spectrum view
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Frequency Spectrum")
                            .font(.headline)
                            .foregroundColor(.white)

                        Spacer()

                        if comparison != nil {
                            Toggle("Compare", isOn: $showComparison)
                                .toggleStyle(.switch)
                                .tint(.cyan)
                                .scaleEffect(0.8)
                        }
                    }

                    SpectrumView(
                        spectrum: audioManager.analyzer.smoothedSpectrum,
                        comparisonSpectrum: showComparison ? beforeSnapshot?.spectrum : nil,
                        showComparison: showComparison && beforeSnapshot != nil
                    )
                    .frame(height: 200)
                }

                // Waterfall spectrogram
                VStack(alignment: .leading, spacing: 8) {
                    Text("Spectrogram")
                        .font(.headline)
                        .foregroundColor(.white)

                    WaterfallSpectrogramView(
                        spectrum: audioManager.analyzer.spectrum
                    )
                    .frame(height: 200)
                }

                // Pro metrics toggle
                Toggle("Show Pro Metrics", isOn: $showProMetrics)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                // Pro metrics
                if showProMetrics {
                    ProMetricsView(metrics: proMetrics)
                        .onAppear {
                            updateProMetrics()
                        }
                }
            }
            .padding()
        }
    }

    // MARK: - Tests Tab

    private var testsTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Impulse response test
                ImpulseTestView()

                // Speech clarity test
                SpeechClarityView()

                // History button
                Button(action: { showHistory = true }) {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                        Text("View Test History")
                        Spacer()
                        Text("\(historyManager.recentResults.count) tests")
                            .foregroundColor(.gray)
                        Image(systemName: "chevron.right")
                            .foregroundColor(.gray)
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("AudioCleanCheck")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                Text("Test your microphone before & after cleaning")
                    .font(.caption)
                    .foregroundColor(.gray)
            }

            Spacer()

            // History button
            Button(action: { showHistory = true }) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title3)
                    .foregroundColor(.cyan)
            }
            .buttonStyle(.plain)

            // Settings button
            Button(action: { showSettings = true }) {
                Image(systemName: "gear")
                    .font(.title3)
                    .foregroundColor(.cyan)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Comparison Section

    private func comparisonSection(_ comparison: SnapshotComparison) -> some View {
        VStack(spacing: 16) {
            // Band comparison chart
            BandComparisonView(
                beforeBands: comparison.before.bands,
                afterBands: comparison.after.bands,
                showImprovement: true
            )

            // Grade reveal button
            RevealGradeButton(comparison: comparison)

            // Share button
            ShareResultsButton(
                comparison: comparison,
                blockageAnalysis: blockageAnalysis
            )
        }
    }

    // MARK: - Recording

    private func setupRecordingCallback() {
        audioManager.onRecordingComplete = { type, samples in
            haptics.success()

            let snapshot = AudioSnapshot(type: type, samples: samples)

            switch type {
            case .before:
                beforeSnapshot = snapshot

                // Analyze for blockage
                let bands = snapshot.bands
                let analysis = blockageDetector.analyze(
                    spectrum: snapshot.spectrum,
                    bands: bands
                )
                blockageAnalysis = analysis

            case .after:
                afterSnapshot = snapshot

                // Show grade reveal after both snapshots
                if beforeSnapshot != nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showGradeReveal = true
                    }
                }
            }
        }
    }

    private func recordSnapshot(type: SnapshotType) {
        audioManager.startRecording(type: type)
    }

    private func clearSnapshots() {
        beforeSnapshot = nil
        afterSnapshot = nil
        blockageAnalysis = nil
        showComparison = false
    }

    private func updateProMetrics() {
        proMetrics = proMetricsCalculator.calculate(
            spectrum: audioManager.analyzer.spectrum,
            samples: []  // Would need to pass samples
        )
    }
}

#Preview {
    EnhancedContentView()
}
