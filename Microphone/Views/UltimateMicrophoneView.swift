//
//  UltimateMicrophoneView.swift
//  Microphone
//
//  The ultimate microphone testing experience - everything in one place
//

import SwiftUI

struct UltimateMicrophoneView: View {
    // MARK: - State
    @StateObject private var audioManager = AudioManager()
    @StateObject private var historyManager = TestHistoryManager.shared

    @State private var selectedTab = 0
    @State private var showSettings = false
    @State private var showTestHistory = false
    @State private var showShareSheet = false

    // Baseline/Clean snapshots for comparison
    @State private var baselineSnapshot: AudioSnapshot?
    @State private var cleanSnapshot: AudioSnapshot?
    @State private var comparison: SnapshotComparison?

    // For grade reveal animation
    @State private var showGradeReveal = false
    @State private var showConfetti = false

    // Test tracking
    @State private var testStage: TestStage = .ready

    // Recording samples buffer
    @State private var recordingBuffer: [Float] = []

    enum TestStage: String, CaseIterable {
        case ready = "Ready to Test"
        case captureBaseline = "Capture Baseline"
        case playTone = "Playing Test Tone"
        case captureCleaned = "Capture After Clean"
        case analyzing = "Analyzing Results"
        case complete = "Test Complete"

        var icon: String {
            switch self {
            case .ready: return "play.circle"
            case .captureBaseline: return "1.circle.fill"
            case .playTone: return "speaker.wave.3.fill"
            case .captureCleaned: return "2.circle.fill"
            case .analyzing: return "gearshape.2.fill"
            case .complete: return "checkmark.circle.fill"
            }
        }
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                // MARK: - Main Test Tab
                mainTestTab
                    .tabItem {
                        Label("Test", systemImage: "waveform.circle")
                    }
                    .tag(0)

                // MARK: - Spectrum Tab
                spectrumTab
                    .tabItem {
                        Label("Spectrum", systemImage: "waveform.path.ecg")
                    }
                    .tag(1)

                // MARK: - Pro Tests Tab
                proTestsTab
                    .tabItem {
                        Label("Pro Tests", systemImage: "gauge.with.dots.needle.bottom.50percent")
                    }
                    .tag(2)

                // MARK: - Lab Tab
                labTab
                    .tabItem {
                        Label("Lab", systemImage: "flask")
                    }
                    .tag(3)
            }
            .navigationTitle("Mic Check Pro")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showSettings = true
                        } label: {
                            Label("Settings", systemImage: "gear")
                        }

                        Button {
                            showTestHistory = true
                        } label: {
                            Label("Test History", systemImage: "clock")
                        }

                        if comparison != nil {
                            Button {
                                showShareSheet = true
                            } label: {
                                Label("Share Results", systemImage: "square.and.arrow.up")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(audioManager: audioManager)
        }
        .sheet(isPresented: $showTestHistory) {
            TestHistoryView(historyManager: historyManager)
        }
    }

    // MARK: - Main Test Tab

    private var mainTestTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Stage indicator
                stageIndicator

                // Main action card
                mainActionCard

                // Live levels
                liveLevelView

                // Results section (if complete)
                if testStage == .complete, let comp = comparison {
                    resultsSection(comp)
                }

                // Blockage detection
                if testStage == .complete, let baseline = baselineSnapshot {
                    let detector = BlockageDetector()
                    let analysis = detector.analyze(spectrum: baseline.spectrum, bands: baseline.bands)
                    BlockageScoreView(analysis: analysis)
                }
            }
            .padding()
        }
    }

    private var stageIndicator: some View {
        HStack(spacing: 4) {
            ForEach(Array(TestStage.allCases.enumerated()), id: \.element) { index, stage in
                let currentIndex = TestStage.allCases.firstIndex(of: testStage) ?? 0
                let isActive = stage == testStage
                let isPast = index < currentIndex

                Circle()
                    .fill(isPast ? Color.green : (isActive ? Color.accentColor : Color(.systemGray4)))
                    .frame(width: 8, height: 8)

                if stage != .complete {
                    Rectangle()
                        .fill(isPast ? Color.green : Color(.systemGray4))
                        .frame(height: 2)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal)
    }

    private var mainActionCard: some View {
        VStack(spacing: 16) {
            Image(systemName: testStage.icon)
                .font(.system(size: 50))
                .foregroundColor(.accentColor)

            Text(testStage.rawValue)
                .font(.title2.bold())

            Text(stageDescription)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            // Action button
            actionButton
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGray6))
        .cornerRadius(20)
    }

    private var stageDescription: String {
        switch testStage {
        case .ready:
            return "Hold your phone normally and tap to capture baseline audio"
        case .captureBaseline:
            return "Recording ambient noise before cleaning..."
        case .playTone:
            return "Play this through an external speaker while recording"
        case .captureCleaned:
            return "Recording audio after cleaning to compare..."
        case .analyzing:
            return "Crunching the numbers..."
        case .complete:
            return "Check your results below!"
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch testStage {
        case .ready:
            Button {
                Task { await startBaseline() }
            } label: {
                Label("Start Test", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .cornerRadius(12)
            }

        case .captureBaseline, .captureCleaned:
            ProgressView()
                .scaleEffect(1.5)

        case .playTone:
            VStack(spacing: 12) {
                Button {
                    audioManager.signalGenerator.signalType = .sineSweep
                    audioManager.signalGenerator.start()
                } label: {
                    Label("Play Test Tone", systemImage: "speaker.wave.3.fill")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.orange)
                        .cornerRadius(12)
                }

                Button {
                    Task { await startCleanCapture() }
                } label: {
                    Label("Done Cleaning - Capture", systemImage: "arrow.right")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
            }

        case .analyzing:
            ProgressView()
                .scaleEffect(1.5)

        case .complete:
            HStack(spacing: 12) {
                Button {
                    resetTest()
                } label: {
                    Label("New Test", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var liveLevelView: some View {
        HStack(spacing: 4) {
            ForEach(0..<30, id: \.self) { i in
                let threshold = Float(-60 + i * 2)
                Rectangle()
                    .fill(audioManager.inputLevel > threshold ?
                          (i > 25 ? Color.red : i > 20 ? Color.yellow : Color.green) :
                            Color(.systemGray5))
                    .frame(height: 30)
                    .cornerRadius(2)
            }
        }
        .animation(.easeOut(duration: 0.05), value: audioManager.inputLevel)
    }

    private func resultsSection(_ comparison: SnapshotComparison) -> some View {
        VStack(spacing: 16) {
            // Grade
            if showGradeReveal {
                GradeRevealView(
                    grade: comparison.grade,
                    clarityImprovement: comparison.clarityImprovement,
                    brillianceImprovement: comparison.brillianceImprovement,
                    onComplete: {
                        HapticsManager.shared.celebration()
                    }
                )
            }

            // Confetti for good grades
            if comparison.grade.hasPrefix("A") {
                ConfettiView(isActive: $showConfetti)
                    .onAppear { showConfetti = true }
            }

            // Band comparison
            BandComparisonView(
                beforeBands: baselineSnapshot!.bands,
                afterBands: cleanSnapshot!.bands,
                showImprovement: true
            )
        }
    }

    // MARK: - Spectrum Tab

    private var spectrumTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Standard spectrum
                SpectrumView(
                    spectrum: audioManager.analyzer.spectrum,
                    comparisonSpectrum: nil,
                    showComparison: false
                )
                .frame(height: 200)

                // Waterfall spectrogram
                WaterfallSpectrogramView(spectrum: audioManager.analyzer.spectrum)
                    .frame(height: 200)

                // 3D Visualizer
                AudioVisualizerView(spectrum: audioManager.analyzer.spectrum, style: .bars)
                    .frame(height: 250)

                // Pro metrics
                let calculator = ProMetricsCalculator()
                let proMetrics = calculator.calculate(spectrum: audioManager.analyzer.spectrum, samples: [])
                ProMetricsView(metrics: proMetrics)
            }
            .padding()
        }
    }

    // MARK: - Pro Tests Tab

    private var proTestsTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Frequency Response Test
                FrequencyResponseView()

                // Speech Clarity Test
                SpeechClarityView()

                // Impulse Response Test
                ImpulseTestView()
            }
            .padding()
        }
    }

    // MARK: - Lab Tab

    private var labTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // AR Visualizer
                NavigationLink {
                    ARMicrophoneView()
                        .navigationTitle("AR Audio")
                } label: {
                    featureCard(
                        title: "AR Audio Visualizer",
                        subtitle: "See audio in augmented reality",
                        icon: "arkit",
                        gradient: [.purple, .blue]
                    )
                }

                // Noise Classifier
                NoiseClassifierView()

                // Signal Generator
                SignalGeneratorView(generator: audioManager.signalGenerator)
            }
            .padding()
        }
    }

    private func featureCard(title: String, subtitle: String, icon: String, gradient: [Color]) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)

                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(
                    LinearGradient(
                        colors: gradient,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }

    // MARK: - Actions

    private func startBaseline() async {
        testStage = .captureBaseline
        HapticsManager.shared.tap()

        // Use AudioManager's recording functionality
        audioManager.onRecordingComplete = { type, samples in
            baselineSnapshot = AudioSnapshot(type: type, samples: samples)
            testStage = .playTone
            HapticsManager.shared.success()
        }
        audioManager.startRecording(type: .before)
    }

    private func startCleanCapture() async {
        testStage = .captureCleaned
        audioManager.signalGenerator.stop()
        HapticsManager.shared.tap()

        audioManager.onRecordingComplete = { type, samples in
            cleanSnapshot = AudioSnapshot(type: type, samples: samples)
            Task { await analyzeResults() }
        }
        audioManager.startRecording(type: .after)
    }

    private func analyzeResults() async {
        testStage = .analyzing

        guard let baseline = baselineSnapshot, let clean = cleanSnapshot else {
            testStage = .ready
            return
        }

        // Short delay for drama
        try? await Task.sleep(nanoseconds: 1_500_000_000)

        comparison = SnapshotComparison(before: baseline, after: clean)
        showGradeReveal = true
        testStage = .complete
        HapticsManager.shared.gradeReveal(grade: comparison?.grade ?? "C")
    }

    private func resetTest() {
        testStage = .ready
        baselineSnapshot = nil
        cleanSnapshot = nil
        comparison = nil
        showGradeReveal = false
    }
}

#Preview {
    UltimateMicrophoneView()
}
