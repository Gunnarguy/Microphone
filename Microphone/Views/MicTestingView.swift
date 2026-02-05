//
//  MicTestingView.swift
//  Microphone
//
//  Main testing dashboard for comprehensive microphone profiling
//

import SwiftUI
import Combine

struct MicTestingView: View {
    @StateObject private var audioManager = AudioManager()
    @StateObject private var profileManager = ProfileManager.shared
    @StateObject private var sessionTracker = SessionTracker()
    @StateObject private var exportManager = ExportManager.shared
    @StateObject private var latencyTest = LatencyTest()
    @StateObject private var maxSPLTest = MaxSPLTest()

    @State private var showProfilePicker = false
    @State private var showNewProfileSheet = false
    @State private var showProfileComparison = false
    @State private var showSettings = false
    @State private var showShareSheet = false
    @State private var showExportOptions = false
    @State private var shareItems: [Any] = []
    @State private var selectedTab = 0

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                // MARK: - Compare Tab (Primary Feature)
                dashboardTab
                    .tabItem {
                        Label("Compare", systemImage: "mic.badge.plus")
                    }
                    .tag(0)

                // MARK: - Live Tab (Lightweight real-time)
                liveTab
                    .tabItem {
                        Label("Live", systemImage: "dot.radiowaves.left.and.right")
                    }
                    .tag(1)

                // MARK: - Tests Tab
                testsTab
                    .tabItem {
                        Label("Tests", systemImage: "waveform.badge.magnifyingglass")
                    }
                    .tag(2)

                // MARK: - Monitor Tab (Heavy analysis)
                liveMonitorTab
                    .tabItem {
                        Label("Analyze", systemImage: "chart.xyaxis.line")
                    }
                    .tag(3)

                // MARK: - Profiles Tab
                profilesTab
                    .tabItem {
                        Label("Profiles", systemImage: "rectangle.stack.person.crop")
                    }
                    .tag(4)
            }
            .navigationTitle(navigationTitle)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let profile = profileManager.currentProfile {
                            Section {
                                Text("Current: \(profile.name)")
                                    .font(.caption)
                            }
                        }

                        Button {
                            showNewProfileSheet = true
                        } label: {
                            Label("New Profile", systemImage: "plus")
                        }

                        Button {
                            showProfilePicker = true
                        } label: {
                            Label("Switch Profile", systemImage: "arrow.triangle.swap")
                        }

                        Divider()

                        Button {
                            showSettings = true
                        } label: {
                            Label("Settings", systemImage: "gear")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showNewProfileSheet) {
            NewProfileSheet(profileManager: profileManager)
        }
        .sheet(isPresented: $showProfilePicker) {
            ProfilePickerSheet(profileManager: profileManager)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(audioManager: audioManager)
        }
        .onAppear {
            // Start audio engine immediately for live feedback
            audioManager.startEngine()

            // Create default profile if none exists
            if profileManager.profiles.isEmpty {
                let _ = profileManager.createProfile(
                    name: "My iPhone",
                    deviceModel: UIDevice.current.model
                )
            }
        }
        .onDisappear {
            // Keep engine running for background monitoring
            // audioManager.stopEngine()
        }
    }

    private var navigationTitle: String {
        switch selectedTab {
        case 0: return "Compare"
        case 1: return "Live"
        case 2: return "Test Suite"
        case 3: return "Analyze"
        case 4: return "Profiles"
        default: return "Compare"
        }
    }

    // MARK: - Dashboard Tab

    private var dashboardTab: some View {
        // Primary feature: Simple before/after comparison
        SimpleComparisonView(audioManager: audioManager)
    }

    // MARK: - Live Tab (Lightweight, smooth real-time)

    private var liveTab: some View {
        VStack(spacing: 0) {
            // Live indicator with key Hz data
            HStack {
                Circle()
                    .fill(audioManager.isEngineRunning ? Color.red : Color.gray)
                    .frame(width: 10, height: 10)
                Text("LIVE")
                    .font(.caption.bold())
                    .foregroundColor(audioManager.isEngineRunning ? .red : .secondary)

                // Current input device indicator
                Text("•")
                    .foregroundColor(.secondary)
                Text(audioManager.selectedInputDevice)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer()
                Text(String(format: "%.0f dB", audioManager.smoothedLevel))
                    .font(.system(.title2, design: .rounded).bold().monospacedDigit())
                    .foregroundColor(liveTabLevelColor)
            }
            .padding()
            .background(Color(white: 0.08))

            // Real-time Hz data strip
            HStack(spacing: 12) {
                LiveHzMetric(
                    label: "FUNDAMENTAL",
                    value: audioManager.smoothedMetrics.fundamentalFreq,
                    color: .cyan
                )
                LiveHzMetric(
                    label: "CENTROID",
                    value: audioManager.smoothedMetrics.spectralCentroid,
                    color: .purple
                )
                LiveHzMetric(
                    label: "ROLLOFF",
                    value: audioManager.smoothedMetrics.spectralRolloff,
                    color: .orange
                )
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))

            // Big smooth level meter
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.05))

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.green, .yellow, .orange, .red],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: liveTabLevelWidth(in: geo.size.width))
                        .animation(.linear(duration: 0.05), value: audioManager.smoothedLevel)

                    // Peak hold marker
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 3)
                        .offset(x: liveTabPeakWidth(in: geo.size.width) - 1.5)
                }
            }
            .frame(height: 30)

            // Smooth spectrum with Hz scale
            ZStack(alignment: .bottom) {
                SmoothedSpectrumView(spectrum: audioManager.smoothedSpectrum, level: audioManager.smoothedLevel)
                    .drawingGroup()

                // Hz scale overlay
                HStack {
                    Text("20")
                    Spacer()
                    Text("100")
                    Spacer()
                    Text("1k")
                    Spacer()
                    Text("5k")
                    Spacer()
                    Text("10k")
                    Spacer()
                    Text("20k Hz")
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.5))
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
            }
            .frame(maxHeight: .infinity)

            // Additional real-time metrics
            HStack(spacing: 8) {
                LiveDataCell(label: "SNR", value: String(format: "%.0f dB", audioManager.smoothedMetrics.snr), color: .green)
                LiveDataCell(label: "THD", value: String(format: "%.2f%%", audioManager.smoothedMetrics.thd), color: .red)
                LiveDataCell(label: "ZCR", value: String(format: "%.0f/s", audioManager.smoothedMetrics.zeroCrossingRate), color: .yellow)
                LiveDataCell(label: "FLUX", value: String(format: "%.1f", audioManager.smoothedMetrics.spectralFlux), color: .blue)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(Color(white: 0.05))

            // Frequency bands with Hz labels
            HStack(spacing: 4) {
                LiveBandBarHz(name: "20-60", value: audioManager.smoothedBands.subBass, color: .red)
                LiveBandBarHz(name: "60-250", value: audioManager.smoothedBands.bass, color: .orange)
                LiveBandBarHz(name: "250-500", value: audioManager.smoothedBands.lowMids, color: .yellow)
                LiveBandBarHz(name: "0.5-2k", value: audioManager.smoothedBands.mids, color: .green)
                LiveBandBarHz(name: "2-4k", value: audioManager.smoothedBands.highMids, color: .cyan)
                LiveBandBarHz(name: "4-6k", value: audioManager.smoothedBands.presence, color: .blue)
                LiveBandBarHz(name: "6-20k", value: audioManager.smoothedBands.brilliance, color: .purple)
            }
            .padding()
            .frame(height: 100)
            .background(Color(white: 0.08))
        }
        .background(Color.black)
    }

    private var liveTabLevelColor: Color {
        let level = audioManager.smoothedLevel
        if level > -6 { return .red }
        if level > -15 { return .orange }
        if level > -25 { return .yellow }
        return .green
    }

    private func liveTabLevelWidth(in totalWidth: CGFloat) -> CGFloat {
        // Range: -96 dB (silence) to 0 dB (max)
        // This gives proper headroom so normal sounds don't max out
        let normalized = (audioManager.smoothedLevel + 96) / 96
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }

    private func liveTabPeakWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (audioManager.peakHold + 96) / 96
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }

    private var liveVisualizerCard: some View {
        VStack(spacing: 20) {
            // Header with live status and main level
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(audioManager.isEngineRunning ? Color.red : Color.gray)
                        .frame(width: 10, height: 10)
                        .shadow(color: audioManager.isEngineRunning ? .red.opacity(0.5) : .clear, radius: 4)

                    Text("LIVE X-RAY")
                        .font(.caption.bold())
                        .foregroundColor(audioManager.isEngineRunning ? .red : .secondary)
                }

                Spacer()

                // Main level display - smooth and readable
                VStack(alignment: .trailing, spacing: 2) {
                    Text(loudnessDescription)
                        .font(.caption.bold())
                        .foregroundColor(levelColor)
                    Text(String(format: "%.0f dB", audioManager.smoothedLevel))
                        .font(.system(.title3, design: .rounded).bold())
                        .foregroundColor(levelColor)
                }
            }

            // Big Visual Level Indicator
            VStack(spacing: 8) {
                // Spectrum visualization
                SmoothedSpectrumView(spectrum: audioManager.smoothedSpectrum, level: audioManager.smoothedLevel)
                    .frame(height: 80)

                // Level meter with peak hold
                SmoothedLevelMeter(level: audioManager.smoothedLevel, peak: audioManager.peakHold)
                    .frame(height: 20)

                // What it means
                Text(levelExplanation)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            // Frequency Response - The "X-Ray" of Your Mic
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("🎚️ FREQUENCY RESPONSE")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(frequencyBalanceDescription)
                        .font(.caption.bold())
                        .foregroundColor(frequencyBalanceColor)
                }

                SmoothedBandDisplay(bands: audioManager.smoothedBands)
                    .frame(height: 80)

                Text(frequencyExplanation)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            // Key Metrics - Explained Simply
            VStack(spacing: 12) {
                HStack {
                    Text("📊 LIVE STATS")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    Spacer()
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ExplainedMetricCard(
                        icon: "📢",
                        title: "Average Volume",
                        value: String(format: "%.0f dB", audioManager.smoothedMetrics.rmsDB),
                        explanation: rmsExplanation,
                        quality: volumeQuality
                    )

                    ExplainedMetricCard(
                        icon: "⚡️",
                        title: "Peak Volume",
                        value: String(format: "%.0f dB", audioManager.smoothedMetrics.peakDB),
                        explanation: peakExplanation,
                        quality: peakQuality
                    )

                    ExplainedMetricCard(
                        icon: "🎯",
                        title: "Tone Center",
                        value: String(format: "%.0f Hz", audioManager.smoothedMetrics.spectralCentroid),
                        explanation: centroidExplanation,
                        quality: .neutral
                    )

                    ExplainedMetricCard(
                        icon: "✨",
                        title: "Clarity Score",
                        value: String(format: "%.0f%%", audioManager.smoothedMetrics.clarityScore),
                        explanation: clarityExplanation,
                        quality: clarityQuality
                    )
                }
            }

            // High Frequency Detail - Critical for Mic Quality
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("🔬 HIGH-FREQ DETAIL")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(highFreqStatus)
                        .font(.caption.bold())
                        .foregroundColor(highFreqColor)
                }

                HStack(spacing: 8) {
                    HighFreqBar(label: "Presence\n4-6kHz", value: audioManager.smoothedBands.presence, description: "Voice clarity")
                    HighFreqBar(label: "Brilliance\n6-20kHz", value: audioManager.smoothedBands.brilliance, description: "Air & sparkle")
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }

    // MARK: - Layman Explanations

    private var loudnessDescription: String {
        let level = audioManager.smoothedLevel
        if level > -6 { return "🔴 VERY LOUD" }
        if level > -15 { return "🟡 LOUD" }
        if level > -30 { return "🟢 GOOD" }
        if level > -45 { return "🔵 QUIET" }
        return "⚫ VERY QUIET"
    }

    private var levelExplanation: String {
        let level = audioManager.smoothedLevel
        if level > -6 { return "Audio is clipping! Lower your volume or move away from the mic." }
        if level > -15 { return "Strong signal. Great for recording if it stays under -6dB." }
        if level > -30 { return "Perfect recording level. Clear audio with plenty of headroom." }
        if level > -45 { return "Low volume. Speak louder or move closer to the mic." }
        return "Very quiet. Is the mic picking up your voice?"
    }

    private var frequencyBalanceDescription: String {
        let lowEnd = (audioManager.smoothedBands.subBass + audioManager.smoothedBands.bass) / 2
        let highEnd = (audioManager.smoothedBands.presence + audioManager.smoothedBands.brilliance) / 2
        let diff = highEnd - lowEnd

        if abs(diff) < 10 { return "⚖️ BALANCED" }
        if diff > 15 { return "✨ BRIGHT" }
        if diff > 0 { return "🔆 SLIGHTLY BRIGHT" }
        if diff < -15 { return "🎸 BASS HEAVY" }
        return "📻 WARM"
    }

    private var frequencyBalanceColor: Color {
        let diff = (audioManager.smoothedBands.presence + audioManager.smoothedBands.brilliance) / 2 -
                   (audioManager.smoothedBands.subBass + audioManager.smoothedBands.bass) / 2
        if abs(diff) < 10 { return .green }
        if abs(diff) < 20 { return .yellow }
        return .orange
    }

    private var frequencyExplanation: String {
        "Left = low rumble (bass), Right = high sparkle (treble). Good mics capture both ends evenly."
    }

    private var rmsExplanation: String {
        let rms = audioManager.smoothedMetrics.rmsDB
        if rms > -20 { return "Strong average level" }
        if rms > -35 { return "Good average level" }
        return "Boost your signal"
    }

    private var peakExplanation: String {
        let peak = audioManager.smoothedMetrics.peakDB
        if peak > -3 { return "⚠️ Near clipping!" }
        if peak > -10 { return "Good headroom" }
        return "Plenty of room"
    }

    private var centroidExplanation: String {
        let cent = audioManager.smoothedMetrics.spectralCentroid
        if cent > 3000 { return "Bright/treble focused" }
        if cent > 1500 { return "Voice range centered" }
        if cent > 500 { return "Warm/mid focused" }
        return "Low frequency dominant"
    }

    private var clarityExplanation: String {
        let clarity = audioManager.smoothedMetrics.clarityScore
        if clarity > 70 { return "Excellent clarity!" }
        if clarity > 50 { return "Good clarity" }
        if clarity > 30 { return "Muddy - boost highs" }
        return "Very muddy signal"
    }

    private var volumeQuality: MetricQuality {
        let rms = audioManager.smoothedMetrics.rmsDB
        if rms > -15 && rms < -6 { return .excellent }
        if rms > -25 && rms < -3 { return .good }
        return .needsWork
    }

    private var peakQuality: MetricQuality {
        let peak = audioManager.smoothedMetrics.peakDB
        if peak > -3 { return .needsWork }
        if peak > -6 { return .good }
        return .excellent
    }

    private var clarityQuality: MetricQuality {
        let clarity = audioManager.smoothedMetrics.clarityScore
        if clarity > 70 { return .excellent }
        if clarity > 50 { return .good }
        return .needsWork
    }

    private var highFreqStatus: String {
        let avg = (audioManager.smoothedBands.presence + audioManager.smoothedBands.brilliance) / 2
        if avg > -30 { return "EXCELLENT" }
        if avg > -45 { return "GOOD" }
        if avg > -55 { return "WEAK" }
        return "POOR"
    }

    private var highFreqColor: Color {
        let avg = (audioManager.smoothedBands.presence + audioManager.smoothedBands.brilliance) / 2
        if avg > -30 { return .green }
        if avg > -45 { return .yellow }
        return .red
    }

    private var levelIcon: String {
        let level = audioManager.smoothedLevel
        if level > -12 {
            return "speaker.wave.3.fill"
        } else if level > -30 {
            return "speaker.wave.2.fill"
        } else if level > -50 {
            return "speaker.wave.1.fill"
        } else {
            return "speaker.fill"
        }
    }

    private func barColor(for index: Int, level: Float) -> Color {
        let threshold = Float(index - 10) * 3  // -30 to +30 range mapped to 0-20 bars
        let isActive = level > threshold - 30

        if !isActive {
            return Color(.systemGray4)
        }

        if index >= 17 {
            return .red
        } else if index >= 14 {
            return .yellow
        } else {
            return .green
        }
    }

    private var currentProfileCard: some View {
        VStack(spacing: 16) {
            if let profile = profileManager.currentProfile {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profile.name)
                            .font(.title2.bold())

                        Text(profile.deviceModel.isEmpty ? "No device specified" : profile.deviceModel)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    // Overall Score
                    if let score = profile.overallScore, let grade = profile.grade {
                        VStack {
                            Text(grade)
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .foregroundColor(gradeColor(grade))

                            Text("\(score)/100")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        VStack {
                            Text("--")
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .foregroundColor(.secondary)

                            Text("Not tested")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // Completion Progress
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Profile Completion")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Spacer()

                        Text("\(profile.completionPercentage)%")
                            .font(.caption.bold())
                    }

                    ProgressView(value: Float(profile.completionPercentage) / 100)
                        .tint(profile.isComplete ? .green : .accentColor)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "mic.badge.plus")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)

                    Text("No Profile Selected")
                        .font(.headline)

                    Button("Create Profile") {
                        showNewProfileSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 20)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }

    private func quickStatsGrid(_ profile: MicrophoneProfile) -> some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 12) {
            QuickStatCard(
                title: "Noise Floor",
                value: profile.noiseCharacteristics.map { String(format: "%.0f dB", $0.noiseFloorDB) } ?? "--",
                icon: "speaker.wave.1",
                color: .blue
            )

            QuickStatCard(
                title: "Frequency",
                value: profile.frequencyResponse.map { String(format: "%.0f", $0.flatnessScore) } ?? "--",
                icon: "waveform.path.ecg",
                color: .purple
            )

            QuickStatCard(
                title: "Latency",
                value: profile.impulseResponse.map { String(format: "%.0f ms", $0.latencyMs) } ?? "--",
                icon: "clock",
                color: .orange
            )

            QuickStatCard(
                title: "Dynamic",
                value: profile.dynamicRange.map { String(format: "%.0f dB", $0.dynamicRangeDB) } ?? "--",
                icon: "arrow.up.arrow.down",
                color: .green
            )

            QuickStatCard(
                title: "Clarity",
                value: profile.speechClarity.map { String(format: "%.0f%%", $0.clarityScore) } ?? "--",
                icon: "text.bubble",
                color: .cyan
            )

            QuickStatCard(
                title: "THD",
                value: profile.distortion.map { String(format: "%.2f%%", $0.thdPercentage) } ?? "--",
                icon: "waveform.path",
                color: .red
            )
        }
    }

    private var testProgressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TEST PROGRESS")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            if let profile = profileManager.currentProfile {
                VStack(spacing: 8) {
                    TestProgressRow(
                        name: "Frequency Response",
                        isComplete: profile.frequencyResponse != nil,
                        icon: "waveform.path.ecg"
                    )
                    TestProgressRow(
                        name: "Noise Analysis",
                        isComplete: profile.noiseCharacteristics != nil,
                        icon: "speaker.wave.1"
                    )
                    TestProgressRow(
                        name: "Dynamic Range",
                        isComplete: profile.dynamicRange != nil,
                        icon: "arrow.up.arrow.down"
                    )
                    TestProgressRow(
                        name: "Impulse Response",
                        isComplete: profile.impulseResponse != nil,
                        icon: "bolt"
                    )
                    TestProgressRow(
                        name: "Speech Clarity",
                        isComplete: profile.speechClarity != nil,
                        icon: "text.bubble"
                    )
                    TestProgressRow(
                        name: "Distortion",
                        isComplete: profile.distortion != nil,
                        icon: "waveform.path"
                    )
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }

    private var liveAudioLevelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LIVE INPUT")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)

                Spacer()

                Text(String(format: "%.1f dB", audioManager.inputLevel))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            // Level meter
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.systemGray5))

                    Rectangle()
                        .fill(levelColor)
                        .frame(width: levelWidth(in: geometry.size.width))
                }
            }
            .frame(height: 20)
            .cornerRadius(4)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }

    private var levelColor: Color {
        let level = audioManager.smoothedLevel
        if level > -6 {
            return .red
        } else if level > -12 {
            return .orange
        } else if level > -20 {
            return .yellow
        } else if level > -40 {
            return .green
        } else {
            return .blue
        }
    }

    private func levelWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (audioManager.smoothedLevel + 60) / 60 // -60 to 0 -> 0 to 1
        return max(0, min(totalWidth, CGFloat(normalized) * totalWidth))
    }

    // MARK: - Tests Tab (Professional Audio Engineering Tests)

    private var testsTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Professional header
                testHeader

                // Test signal control
                testSignalControl

                // Professional Tests
                VStack(spacing: 12) {
                    ProTestCard(
                        test: .noiseFloor,
                        title: "Noise Floor (EIN)",
                        subtitle: "Equivalent Input Noise - lower is better",
                        icon: "speaker.slash.fill",
                        color: .blue,
                        result: noiseFloorResult,
                        unit: "dBFS",
                        rating: noiseFloorRating,
                        isRunning: runningTest == .noiseFloor,
                        reference: "Pro: < -60 | Good: < -50 | Fair: < -40"
                    ) {
                        runProNoiseFloorTest()
                    }

                    ProTestCard(
                        test: .sensitivity,
                        title: "Sensitivity",
                        subtitle: "Response to reference 1kHz tone",
                        icon: "dial.high.fill",
                        color: .green,
                        result: sensitivityResult,
                        unit: "dBFS",
                        rating: sensitivityRating,
                        isRunning: runningTest == .sensitivity,
                        reference: "Strong: > -12 | Normal: > -24 | Weak: > -36"
                    ) {
                        runSensitivityTest()
                    }

                    ProTestCard(
                        test: .frequencyResponse,
                        title: "Frequency Response",
                        subtitle: "20Hz–20kHz sweep deviation",
                        icon: "waveform.path.ecg",
                        color: .purple,
                        result: freqResponseResult,
                        unit: "dB",
                        rating: freqResponseRating,
                        isRunning: runningTest == .frequencyResponse,
                        reference: "Flat: ±3dB | Good: ±6dB | Colored: ±12dB"
                    ) {
                        runFrequencyResponseTest()
                    }

                    ProTestCard(
                        test: .thd,
                        title: "THD+N",
                        subtitle: "Total Harmonic Distortion + Noise",
                        icon: "waveform.badge.exclamationmark",
                        color: .red,
                        result: thdResult,
                        unit: "%",
                        rating: thdRating,
                        isRunning: runningTest == .thd,
                        reference: "Excellent: < 0.1% | Good: < 1% | Fair: < 3%"
                    ) {
                        runTHDTest()
                    }

                    ProTestCard(
                        test: .snr,
                        title: "SNR",
                        subtitle: "Signal-to-Noise Ratio",
                        icon: "arrow.up.arrow.down.circle.fill",
                        color: .cyan,
                        result: snrResult,
                        unit: "dB",
                        rating: snrRating,
                        isRunning: runningTest == .snr,
                        reference: "Pro: > 70dB | Good: > 55dB | Fair: > 40dB"
                    ) {
                        runSNRTest()
                    }

                    ProTestCard(
                        test: .highFreqRolloff,
                        title: "HF Response",
                        subtitle: "High frequency capture (8kHz–16kHz)",
                        icon: "bolt.horizontal.fill",
                        color: .orange,
                        result: hfRolloffResult,
                        unit: "dB",
                        rating: hfRolloffRating,
                        isRunning: runningTest == .highFreqRolloff,
                        reference: "Bright: > -6dB | Normal: > -12dB | Dull: > -24dB"
                    ) {
                        runHFRolloffTest()
                    }

                    // Advanced Tests Section
                    Text("ADVANCED TESTS")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)

                    // Latency Test
                    advancedTestCard(
                        title: "Audio Latency",
                        subtitle: "Round-trip delay measurement",
                        icon: "clock.arrow.2.circlepath",
                        color: .indigo,
                        result: latencyTest.result.map { "\(String(format: "%.1f", $0.roundTripMs))ms" } ?? "—",
                        isRunning: latencyTest.isRunning,
                        reference: "Pro: <10ms | Good: <20ms | Fair: <50ms"
                    ) {
                        latencyTest.runTest()
                    }

                    // Max SPL Test
                    advancedTestCard(
                        title: "Max SPL Handling",
                        subtitle: "Clipping threshold detection",
                        icon: "speaker.wave.3.fill",
                        color: .pink,
                        result: maxSPLTest.maxCleanLevel != 0 ? "\(String(format: "%.1f", maxSPLTest.maxCleanLevel)) dBFS" : "—",
                        isRunning: maxSPLTest.isRunning,
                        reference: "Tests maximum volume before distortion"
                    ) {
                        maxSPLTest.runTest(audioManager: audioManager)
                    }
                }
                .padding(.horizontal)

                // Session drift warning
                if let warning = sessionTracker.driftWarning {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        Text(warning)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color.yellow.opacity(0.1))
                    .cornerRadius(8)
                    .padding(.horizontal)
                }

                // Run Full Suite
                Button {
                    runFullTestSuite()
                } label: {
                    HStack(spacing: 12) {
                        if runningTest == .fullSuite {
                            ProgressView()
                                .tint(.white)
                            Text("Running Full Suite...")
                        } else {
                            Image(systemName: "play.circle.fill")
                                .font(.title2)
                            VStack(alignment: .leading) {
                                Text("Run Full Test Suite")
                                    .fontWeight(.semibold)
                                Text("Plays reference tones • ~30 seconds")
                                    .font(.caption)
                                    .opacity(0.8)
                            }
                        }
                        Spacer()
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(runningTest != nil ? Color.gray : Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
                .disabled(runningTest != nil)
                .padding(.horizontal)

                // Results
                if hasAnyProResults {
                    proResultsSummary
                }

                if hasAllProResults {
                    proOverallGrade
                }

                // Expert info
                expertInfoSection
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: - Test Header

    private var testHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "waveform.badge.magnifyingglass")
                    .font(.title)
                    .foregroundColor(.accentColor)
                Text("Pro Audio Tests")
                    .font(.title2.bold())
            }

            Text("Reference signals play through this device's speaker.\nHold device 15-30cm from mic being tested.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top)
    }

    // MARK: - Test Signal Control

    private var testSignalControl: some View {
        VStack(spacing: 8) {
            HStack {
                Text("TEST SIGNAL")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()

                if audioManager.signalGenerator.isPlaying {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                        Text("PLAYING")
                            .font(.caption.bold())
                            .foregroundColor(.red)
                    }
                }
            }

            HStack(spacing: 12) {
                // Signal type picker
                Picker("Signal", selection: $audioManager.signalGenerator.signalType) {
                    ForEach(SignalType.allCases) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGray5))
                .cornerRadius(8)

                // Play/Stop button
                Button {
                    if audioManager.signalGenerator.isPlaying {
                        audioManager.signalGenerator.stop()
                    } else {
                        audioManager.signalGenerator.start()
                    }
                } label: {
                    Image(systemName: audioManager.signalGenerator.isPlaying ? "stop.fill" : "play.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                        .frame(width: 50, height: 44)
                        .background(audioManager.signalGenerator.isPlaying ? Color.red : Color.green)
                        .cornerRadius(8)
                }
            }

            // Volume slider
            HStack {
                Image(systemName: "speaker.fill")
                    .foregroundColor(.secondary)
                Slider(value: Binding(
                    get: { Double(audioManager.signalGenerator.volume) },
                    set: { audioManager.signalGenerator.setVolume(Float($0)) }
                ), in: 0...1)
                Image(systemName: "speaker.wave.3.fill")
                    .foregroundColor(.secondary)
            }
            .font(.caption)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    // MARK: - Professional Test State

    @State private var runningTest: ProTestType?

    // Results
    @State private var noiseFloorResult: String = "—"
    @State private var sensitivityResult: String = "—"
    @State private var freqResponseResult: String = "—"
    @State private var thdResult: String = "—"
    @State private var snrResult: String = "—"
    @State private var hfRolloffResult: String = "—"

    // Raw values for scoring
    @State private var noiseFloorValue: Float = 0
    @State private var sensitivityValue: Float = 0
    @State private var freqResponseValue: Float = 0
    @State private var thdValue: Float = 0
    @State private var snrValue: Float = 0
    @State private var hfRolloffValue: Float = 0

    enum ProTestType {
        case noiseFloor, sensitivity, frequencyResponse, thd, snr, highFreqRolloff, fullSuite
    }

    // MARK: - Audio Engineering Constants (Industry Standard Thresholds)

    private enum AudioConstants {
        // Noise Floor (EIN) - dBFS thresholds for iPhone mics
        static let noiseFloorExcellent: Float = -60  // Studio grade
        static let noiseFloorGood: Float = -50       // Professional
        static let noiseFloorFair: Float = -40       // Consumer
        static let noiseFloorPoor: Float = -30       // Degraded/blocked

        // Sensitivity at 1kHz reference - dBFS
        static let sensitivityStrong: Float = -12    // High sensitivity
        static let sensitivityNormal: Float = -24    // Normal
        static let sensitivityWeak: Float = -36      // Low/blocked

        // Frequency Response deviation - dB (flatter is better)
        static let freqResponseFlat: Float = 3       // ±3dB is broadcast standard
        static let freqResponseGood: Float = 6       // ±6dB acceptable
        static let freqResponseColored: Float = 12   // ±12dB noticeable coloration

        // THD+N - percentage
        static let thdExcellent: Float = 0.1         // Studio grade
        static let thdGood: Float = 1.0              // Professional
        static let thdFair: Float = 3.0              // Consumer
        static let thdPoor: Float = 10.0             // Distorting

        // SNR - dB (higher is better)
        static let snrExcellent: Float = 70          // Studio grade
        static let snrGood: Float = 55               // Professional
        static let snrFair: Float = 40               // Consumer

        // High Frequency Response at 10kHz relative to 1kHz - dB
        static let hfBright: Float = -6              // Enhanced highs
        static let hfNormal: Float = -12             // Normal rolloff
        static let hfDull: Float = -24               // Blocked/dirty

        // Test durations (seconds)
        static let noiseFloorDuration: Double = 3.0
        static let toneDuration: Double = 2.0
        static let sweepDuration: Double = 5.0
    }

    // MARK: - Rating Calculations

    private var noiseFloorRating: String {
        guard noiseFloorValue != 0 else { return "" }
        if noiseFloorValue <= AudioConstants.noiseFloorExcellent { return "Excellent" }
        if noiseFloorValue <= AudioConstants.noiseFloorGood { return "Good" }
        if noiseFloorValue <= AudioConstants.noiseFloorFair { return "Fair" }
        return "Poor"
    }

    private var sensitivityRating: String {
        guard sensitivityValue != 0 else { return "" }
        if sensitivityValue >= AudioConstants.sensitivityStrong { return "Strong" }
        if sensitivityValue >= AudioConstants.sensitivityNormal { return "Normal" }
        if sensitivityValue >= AudioConstants.sensitivityWeak { return "Weak" }
        return "Very Weak"
    }

    private var freqResponseRating: String {
        guard freqResponseValue != 0 else { return "" }
        if freqResponseValue <= AudioConstants.freqResponseFlat { return "Flat" }
        if freqResponseValue <= AudioConstants.freqResponseGood { return "Good" }
        if freqResponseValue <= AudioConstants.freqResponseColored { return "Colored" }
        return "Uneven"
    }

    private var thdRating: String {
        guard thdValue != 0 else { return "" }
        if thdValue <= AudioConstants.thdExcellent { return "Excellent" }
        if thdValue <= AudioConstants.thdGood { return "Good" }
        if thdValue <= AudioConstants.thdFair { return "Fair" }
        return "Distorted"
    }

    private var snrRating: String {
        guard snrValue != 0 else { return "" }
        if snrValue >= AudioConstants.snrExcellent { return "Excellent" }
        if snrValue >= AudioConstants.snrGood { return "Good" }
        if snrValue >= AudioConstants.snrFair { return "Fair" }
        return "Noisy"
    }

    private var hfRolloffRating: String {
        guard hfRolloffValue != 0 else { return "" }
        if hfRolloffValue >= AudioConstants.hfBright { return "Bright" }
        if hfRolloffValue >= AudioConstants.hfNormal { return "Normal" }
        if hfRolloffValue >= AudioConstants.hfDull { return "Dull" }
        return "Blocked"
    }

    private var hasAnyProResults: Bool {
        noiseFloorResult != "—" || sensitivityResult != "—" || freqResponseResult != "—" ||
        thdResult != "—" || snrResult != "—" || hfRolloffResult != "—"
    }

    private var hasAllProResults: Bool {
        noiseFloorResult != "—" && sensitivityResult != "—" && freqResponseResult != "—" &&
        thdResult != "—" && snrResult != "—" && hfRolloffResult != "—"
    }

    // MARK: - Professional Test Functions

    private func runProNoiseFloorTest() {
        guard runningTest == nil else { return }
        runningTest = .noiseFloor

        // Stop any playing signal for silence measurement
        audioManager.signalGenerator.stop()

        Task {
            // Wait for signal to stop
            try? await Task.sleep(nanoseconds: 500_000_000)

            // Measure noise floor over 3 seconds (60 samples)
            var samples: [Float] = []
            for _ in 0..<60 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                samples.append(audioManager.smoothedMetrics.rmsDB)
            }

            // Use the quietest 10% as the noise floor (reject transients)
            let sorted = samples.sorted()
            let bottomTen = Array(sorted.prefix(6))
            let noiseFloor = bottomTen.reduce(0, +) / Float(bottomTen.count)

            await MainActor.run {
                noiseFloorValue = noiseFloor
                noiseFloorResult = String(format: "%.1f", noiseFloor)
                runningTest = nil
            }
        }
    }

    private func runSensitivityTest() {
        guard runningTest == nil else { return }
        runningTest = .sensitivity

        Task {
            // Play 1kHz reference tone (industry standard for sensitivity measurement)
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sine1kHz
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }

            // Let it stabilize
            try? await Task.sleep(nanoseconds: 500_000_000)

            // Measure response for 2 seconds
            var peakLevels: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                peakLevels.append(audioManager.smoothedMetrics.peakDB)
            }

            await MainActor.run {
                audioManager.signalGenerator.stop()
            }

            // Use average of top 20% peaks
            let sorted = peakLevels.sorted().reversed()
            let topPeaks = Array(sorted.prefix(8))
            let sensitivity = topPeaks.reduce(0, +) / Float(topPeaks.count)

            await MainActor.run {
                sensitivityValue = sensitivity
                sensitivityResult = String(format: "%.1f", sensitivity)
                runningTest = nil
            }
        }
    }

    private func runFrequencyResponseTest() {
        guard runningTest == nil else { return }
        runningTest = .frequencyResponse

        Task {
            // Play sweep and measure band levels
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sineSweep
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }

            // Collect band data over sweep duration
            var bassLevels: [Float] = []
            var midLevels: [Float] = []
            var highLevels: [Float] = []

            for _ in 0..<100 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                bassLevels.append(audioManager.smoothedBands.bass)
                midLevels.append(audioManager.smoothedBands.mids)
                highLevels.append(audioManager.smoothedBands.brilliance)
            }

            await MainActor.run {
                audioManager.signalGenerator.stop()
            }

            // Calculate deviation from flat
            let avgBass = bassLevels.reduce(0, +) / Float(bassLevels.count)
            let avgMid = midLevels.reduce(0, +) / Float(midLevels.count)
            let avgHigh = highLevels.reduce(0, +) / Float(highLevels.count)

            let overall = (avgBass + avgMid + avgHigh) / 3
            let maxDev = max(abs(avgBass - overall), abs(avgMid - overall), abs(avgHigh - overall))

            await MainActor.run {
                freqResponseValue = maxDev
                freqResponseResult = String(format: "±%.1f", maxDev)
                runningTest = nil
            }
        }
    }

    private func runTHDTest() {
        guard runningTest == nil else { return }
        runningTest = .thd

        Task {
            // Play pure 1kHz sine wave for THD measurement (harmonics appear at 2kHz, 3kHz, etc.)
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sine1kHz
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }

            try? await Task.sleep(nanoseconds: 500_000_000)

            // Measure THD
            var thdSamples: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                thdSamples.append(audioManager.smoothedMetrics.thd)
            }

            await MainActor.run {
                audioManager.signalGenerator.stop()
            }

            let avgTHD = thdSamples.reduce(0, +) / Float(thdSamples.count)

            await MainActor.run {
                thdValue = avgTHD
                thdResult = String(format: "%.2f", avgTHD)
                runningTest = nil
            }
        }
    }

    private func runSNRTest() {
        guard runningTest == nil else { return }
        runningTest = .snr

        Task {
            // First measure noise floor (silence)
            await MainActor.run {
                audioManager.signalGenerator.stop()
            }
            try? await Task.sleep(nanoseconds: 500_000_000)

            var noiseLevels: [Float] = []
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                noiseLevels.append(audioManager.smoothedMetrics.rmsDB)
            }
            let noiseFloor = noiseLevels.sorted().prefix(3).reduce(0, +) / 3

            // Then measure signal level
            await MainActor.run {
                audioManager.signalGenerator.signalType = .pinkNoise
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }

            try? await Task.sleep(nanoseconds: 500_000_000)

            var signalLevels: [Float] = []
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                signalLevels.append(audioManager.smoothedMetrics.rmsDB)
            }
            let signalLevel = signalLevels.reduce(0, +) / Float(signalLevels.count)

            await MainActor.run {
                audioManager.signalGenerator.stop()
            }

            let snr = signalLevel - noiseFloor

            await MainActor.run {
                snrValue = snr
                snrResult = String(format: "%.0f", snr)
                runningTest = nil
            }
        }
    }

    private func runHFRolloffTest() {
        guard runningTest == nil else { return }
        runningTest = .highFreqRolloff

        Task {
            // Play pink noise and compare mid to high frequencies
            await MainActor.run {
                audioManager.signalGenerator.signalType = .pinkNoise
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }

            try? await Task.sleep(nanoseconds: 500_000_000)

            var midLevels: [Float] = []
            var highLevels: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                midLevels.append(audioManager.smoothedBands.mids)
                highLevels.append(audioManager.smoothedBands.brilliance)
            }

            await MainActor.run {
                audioManager.signalGenerator.stop()
            }

            let avgMid = midLevels.reduce(0, +) / Float(midLevels.count)
            let avgHigh = highLevels.reduce(0, +) / Float(highLevels.count)
            let rolloff = avgHigh - avgMid  // Negative = rolloff

            await MainActor.run {
                hfRolloffValue = rolloff
                hfRolloffResult = String(format: "%.1f", rolloff)
                runningTest = nil
            }
        }
    }

    private func runFullTestSuite() {
        guard runningTest == nil else { return }
        runningTest = .fullSuite

        Task {
            // 1. Noise Floor (silence)
            audioManager.signalGenerator.stop()
            try? await Task.sleep(nanoseconds: 500_000_000)
            var samples: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                samples.append(audioManager.smoothedMetrics.rmsDB)
            }
            let nf = samples.sorted().prefix(4).reduce(0, +) / 4
            await MainActor.run {
                noiseFloorValue = nf
                noiseFloorResult = String(format: "%.1f", nf)
            }

            // 2. Sensitivity & THD (1kHz pure tone - industry standard)
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sine1kHz
                audioManager.signalGenerator.setVolume(0.7)
                audioManager.signalGenerator.start()
            }
            try? await Task.sleep(nanoseconds: 500_000_000)

            var peaks: [Float] = []
            var thds: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                peaks.append(audioManager.smoothedMetrics.peakDB)
                thds.append(audioManager.smoothedMetrics.thd)
            }
            let sens = peaks.sorted().reversed().prefix(8).reduce(0, +) / 8
            let thd = thds.reduce(0, +) / Float(thds.count)
            await MainActor.run {
                sensitivityValue = sens
                sensitivityResult = String(format: "%.1f", sens)
                thdValue = thd
                thdResult = String(format: "%.2f", thd)
                audioManager.signalGenerator.stop()
            }

            // 3. Frequency Response (sine sweep 20Hz-20kHz)
            try? await Task.sleep(nanoseconds: 300_000_000)
            await MainActor.run {
                audioManager.signalGenerator.signalType = .sineSweep
                audioManager.signalGenerator.start()
            }
            try? await Task.sleep(nanoseconds: 500_000_000)

            var bass: [Float] = []
            var mids: [Float] = []
            var highs: [Float] = []
            for _ in 0..<60 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                bass.append(audioManager.smoothedBands.bass)
                mids.append(audioManager.smoothedBands.mids)
                highs.append(audioManager.smoothedBands.brilliance)
            }
            let avgB = bass.reduce(0, +) / Float(bass.count)
            let avgM = mids.reduce(0, +) / Float(mids.count)
            let avgH = highs.reduce(0, +) / Float(highs.count)
            let overall = (avgB + avgM + avgH) / 3
            let dev = max(abs(avgB - overall), abs(avgM - overall), abs(avgH - overall))
            await MainActor.run {
                freqResponseValue = dev
                freqResponseResult = String(format: "±%.1f", dev)
                audioManager.signalGenerator.stop()
            }

            // 4. SNR & HF Response (pink noise - equal energy per octave)
            try? await Task.sleep(nanoseconds: 300_000_000)
            await MainActor.run {
                audioManager.signalGenerator.signalType = .pinkNoise
                audioManager.signalGenerator.start()
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
            var sigLevels: [Float] = []
            var midLevs: [Float] = []
            var hiLevs: [Float] = []
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                sigLevels.append(audioManager.smoothedMetrics.rmsDB)
                midLevs.append(audioManager.smoothedBands.mids)
                hiLevs.append(audioManager.smoothedBands.brilliance)
            }
            let sigAvg = sigLevels.reduce(0, +) / Float(sigLevels.count)
            let snrVal = sigAvg - nf
            let midAvg = midLevs.reduce(0, +) / Float(midLevs.count)
            let hiAvg = hiLevs.reduce(0, +) / Float(hiLevs.count)
            let hfRoll = hiAvg - midAvg

            await MainActor.run {
                snrValue = snrVal
                snrResult = String(format: "%.0f", snrVal)
                hfRolloffValue = hfRoll
                hfRolloffResult = String(format: "%.1f", hfRoll)
                audioManager.signalGenerator.stop()
                runningTest = nil
            }
        }
    }

    // MARK: - Pro Results Views

    private var proResultsSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TEST RESULTS")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            VStack(spacing: 6) {
                if noiseFloorResult != "—" {
                    ProResultRow(label: "Noise Floor", value: noiseFloorResult, unit: "dBFS", rating: noiseFloorRating)
                }
                if sensitivityResult != "—" {
                    ProResultRow(label: "Sensitivity", value: sensitivityResult, unit: "dBFS", rating: sensitivityRating)
                }
                if freqResponseResult != "—" {
                    ProResultRow(label: "Freq Response", value: freqResponseResult, unit: "dB", rating: freqResponseRating)
                }
                if thdResult != "—" {
                    ProResultRow(label: "THD+N", value: thdResult, unit: "%", rating: thdRating)
                }
                if snrResult != "—" {
                    ProResultRow(label: "SNR", value: snrResult, unit: "dB", rating: snrRating)
                }
                if hfRolloffResult != "—" {
                    ProResultRow(label: "HF Response", value: hfRolloffResult, unit: "dB", rating: hfRolloffRating)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private var proOverallGrade: some View {
        let grade = calculateProGrade()

        return VStack(spacing: 12) {
            Text("OVERALL MICROPHONE GRADE")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            Text(grade.letter)
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .foregroundColor(grade.color)

            Text(grade.description)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            // Score breakdown
            HStack(spacing: 8) {
                MiniScoreBar(label: "Noise", score: noiseScore, color: .blue)
                MiniScoreBar(label: "Sens", score: sensitivityScore, color: .green)
                MiniScoreBar(label: "Freq", score: freqScore, color: .purple)
                MiniScoreBar(label: "THD", score: thdScore, color: .red)
                MiniScoreBar(label: "SNR", score: snrScore, color: .cyan)
                MiniScoreBar(label: "HF", score: hfScore, color: .orange)
            }
            .frame(height: 50)

            Divider()

            // Reference comparison
            referenceComparisonSection

            // Export buttons
            HStack(spacing: 12) {
                Button {
                    exportResults()
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }

                Button {
                    shareResultsImage()
                } label: {
                    Label("Share", systemImage: "photo")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
        .sheet(isPresented: $showShareSheet) {
            #if os(iOS)
            ShareSheet(items: shareItems)
            #else
            Text("Sharing not available on macOS")
            #endif
        }
    }

    // MARK: - Reference Comparison

    private var referenceComparisonSection: some View {
        let reference = MicrophoneReferenceDatabase.referenceForCurrentDevice()
        let avgScore = (noiseScore + sensitivityScore + freqScore + thdScore + snrScore + hfScore) / 6

        return VStack(alignment: .leading, spacing: 8) {
            Text("vs \(reference.deviceModel) REFERENCE")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Circle()
                            .fill(avgScore >= 80 ? Color.green : avgScore >= 60 ? Color.yellow : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(avgScore >= 80 ? "At or above spec" : avgScore >= 60 ? "Within tolerance" : "Below spec")
                            .font(.caption)
                    }

                    Text("Ref EIN: \(String(format: "%.0f", reference.equivalentInputNoiseDbA)) dBA")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text("\(Int(avgScore))%")
                    .font(.title2.bold())
                    .foregroundColor(avgScore >= 80 ? .green : avgScore >= 60 ? .yellow : .orange)
                Text("Health")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(10)
        .background(Color(.systemGray5))
        .cornerRadius(8)
    }

    // MARK: - Export Functions

    private func exportResults() {
        let data = exportManager.createExportData(
            noiseFloor: noiseFloorValue != 0 ? noiseFloorValue : nil,
            sensitivity: sensitivityValue != 0 ? sensitivityValue : nil,
            frequencyResponse: freqResponseValue != 0 ? freqResponseValue : nil,
            thd: thdValue != 0 ? thdValue : nil,
            snr: snrValue != 0 ? snrValue : nil,
            hfRolloff: hfRolloffValue != 0 ? hfRolloffValue : nil,
            spectrum: audioManager.liveSpectrum.isEmpty ? nil : audioManager.liveSpectrum,
            bands: audioManager.smoothedBands
        )

        if let url = exportManager.exportCSV(data) {
            shareItems = [url]
            showShareSheet = true
        }
    }

    private func shareResultsImage() {
        let data = exportManager.createExportData(
            noiseFloor: noiseFloorValue != 0 ? noiseFloorValue : nil,
            sensitivity: sensitivityValue != 0 ? sensitivityValue : nil,
            frequencyResponse: freqResponseValue != 0 ? freqResponseValue : nil,
            thd: thdValue != 0 ? thdValue : nil,
            snr: snrValue != 0 ? snrValue : nil,
            hfRolloff: hfRolloffValue != 0 ? hfRolloffValue : nil,
            spectrum: nil,
            bands: nil
        )

        let cardView = ExportableResultsCard(data: data)

        if let image = exportManager.createResultsImage(view: cardView) {
            shareItems = [image]
            showShareSheet = true
        }
    }

    // Score calculations (0-100)
    private var noiseScore: Float {
        // -70 = 100, -30 = 0
        max(0, min(100, (noiseFloorValue + 70) / -40 * 100 + 100))
    }
    private var sensitivityScore: Float {
        // -6 = 100, -42 = 0
        max(0, min(100, (sensitivityValue + 42) / 36 * 100))
    }
    private var freqScore: Float {
        // ±2 = 100, ±15 = 0
        max(0, min(100, (15 - freqResponseValue) / 13 * 100))
    }
    private var thdScore: Float {
        // 0.05% = 100, 5% = 0
        max(0, min(100, (5 - thdValue) / 4.95 * 100))
    }
    private var snrScore: Float {
        // 80dB = 100, 20dB = 0
        max(0, min(100, (snrValue - 20) / 60 * 100))
    }
    private var hfScore: Float {
        // -3dB = 100, -30dB = 0
        max(0, min(100, (hfRolloffValue + 30) / 27 * 100))
    }

    private func calculateProGrade() -> (letter: String, color: Color, description: String) {
        let avg = (noiseScore + sensitivityScore + freqScore + thdScore + snrScore + hfScore) / 6

        if avg >= 90 { return ("A+", .green, "Studio-grade microphone quality") }
        if avg >= 80 { return ("A", .green, "Excellent microphone condition") }
        if avg >= 70 { return ("B+", .blue, "Very good quality") }
        if avg >= 60 { return ("B", .blue, "Good quality for most uses") }
        if avg >= 50 { return ("C+", .yellow, "Acceptable but could improve") }
        if avg >= 40 { return ("C", .yellow, "Noticeable degradation - consider cleaning") }
        if avg >= 30 { return ("D", .orange, "Poor quality - microphone may be blocked or damaged") }
        return ("F", .red, "Failed - significant issues detected")
    }

    private var expertInfoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AUDIO ENGINEERING REFERENCE")
                .font(.caption.bold())
                .foregroundColor(.secondary)

            Text("""
            • EIN (Equivalent Input Noise): The self-noise of a mic referenced to input. Pro mics: < -120dBu. iPhone mics: typically -55 to -65 dBFS.

            • THD+N: Total Harmonic Distortion plus Noise. Measures nonlinearity. < 1% is good for consumer devices.

            • SNR: Signal-to-Noise Ratio. The difference between signal level and noise floor. Higher is better.

            • Frequency Response: How evenly the mic captures all frequencies. ±3dB is broadcast standard.
            """)
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    // MARK: - Advanced Test Card Helper

    @ViewBuilder
    private func advancedTestCard(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        result: String,
        isRunning: Bool,
        reference: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.2))
                        .frame(width: 50, height: 50)
                    if isRunning {
                        ProgressView()
                            .tint(color)
                    } else {
                        Image(systemName: icon)
                            .font(.title2)
                            .foregroundColor(color)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(reference)
                        .font(.system(size: 9))
                        .foregroundColor(.secondary.opacity(0.8))
                }

                Spacer()

                if result == "—" {
                    VStack {
                        Text("RUN")
                            .font(.caption.bold())
                            .foregroundColor(color)
                        Image(systemName: "play.fill")
                            .font(.caption)
                            .foregroundColor(color)
                    }
                } else {
                    Text(result)
                        .font(.system(.title3, design: .rounded).bold().monospacedDigit())
                        .foregroundColor(color)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .disabled(isRunning)
    }

    // MARK: - Live Monitor Tab

    private var liveMonitorTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Live status header
                liveMonitorHeader

                // Big readable level display
                smoothBigLevelDisplay

                // Explained Frequency Spectrum
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("🎵 WHAT YOUR MIC HEARS")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("Real-time frequency analysis")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal)

                    SmoothedSpectrumView(spectrum: audioManager.smoothedSpectrum, level: audioManager.smoothedLevel)
                        .frame(height: 120)
                        .padding(.horizontal)

                    Text("Left side = low bass sounds, Right side = high treble sounds. Taller bars = louder at that frequency.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }

                // Frequency Bands with explanations
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("🎚️ FREQUENCY BREAKDOWN")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(frequencyBalanceDescription)
                            .font(.caption.bold())
                            .foregroundColor(frequencyBalanceColor)
                    }
                    .padding(.horizontal)

                    SmoothedBandDisplay(bands: audioManager.smoothedBands)
                        .frame(height: 100)
                        .padding(.horizontal)

                    Text("Each bar shows how well your mic captures that frequency range. Tall purple bar on right = great high-frequency clarity.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }

                // Waterfall Spectrogram
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("📜 SOUND HISTORY")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("Scrolling over time")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal)

                    WaterfallSpectrogramView(spectrum: audioManager.smoothedSpectrum)
                        .frame(height: 180)

                    Text("Bright colors = loud sounds. This scrolls down as time passes, showing you sound patterns over time.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }

                // Deep Analysis with explanations
                deepAnalysisSection

                // FULL PRO METRICS SECTION - All parameters exposed
                fullProMetricsSection

                // 3D Visualizer
                VStack(alignment: .leading, spacing: 8) {
                    Text("🎨 3D VISUALIZATION")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                        .padding(.horizontal)

                    AudioVisualizerView(spectrum: audioManager.smoothedSpectrum, style: .bars)
                        .frame(height: 250)
                }
            }
            .padding(.vertical)
        }
    }

    private var liveMonitorHeader: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(audioManager.isEngineRunning ? Color.red : Color.gray)
                    .frame(width: 12, height: 12)
                    .shadow(color: audioManager.isEngineRunning ? .red.opacity(0.5) : .clear, radius: 4)

                VStack(alignment: .leading) {
                    Text("LIVE MONITOR")
                        .font(.headline.bold())
                        .foregroundColor(audioManager.isEngineRunning ? .primary : .secondary)
                    Text("X-Ray vision into your microphone")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // Sample Rate indicator
            VStack(alignment: .trailing) {
                Text("48kHz")
                    .font(.caption.monospacedDigit().bold())
                Text("Sample Rate")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(.systemGray5))
            .cornerRadius(6)
        }
        .padding(.horizontal)
    }

    private var smoothBigLevelDisplay: some View {
        VStack(spacing: 16) {
            // Status description
            Text(loudnessDescription)
                .font(.headline)
                .foregroundColor(levelColor)

            // Big dB readout - SMOOTHED
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(String(format: "%.0f", audioManager.smoothedLevel))
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundColor(levelColor)

                Text("dB")
                    .font(.title)
                    .foregroundColor(.secondary)
            }

            // What this means
            Text(levelExplanation)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            // Full-width level meter with peak
            SmoothedLevelMeter(level: audioManager.smoothedLevel, peak: audioManager.peakHold)
                .frame(height: 28)
                .padding(.horizontal)

            // Three key stats explained
            HStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text("📢 Average")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.0f dB", audioManager.smoothedMetrics.rmsDB))
                        .font(.headline.monospacedDigit())
                        .foregroundColor(volumeQuality.color)
                    Text(rmsExplanation)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                    Text("⚡️ Peak")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.0f dB", audioManager.smoothedMetrics.peakDB))
                        .font(.headline.monospacedDigit())
                        .foregroundColor(peakQuality.color)
                    Text(peakExplanation)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                    Text("📊 Dynamic")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.0f dB", audioManager.smoothedMetrics.crestFactor))
                        .font(.headline.monospacedDigit())
                    Text("Peak vs average")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
        .padding(.horizontal)
    }

    private var deepAnalysisSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("🔬 DEEP ANALYSIS")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
                Text("What the pros look at")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ExplainedMetricCard(
                    icon: "🎯",
                    title: "Spectral Center",
                    value: String(format: "%.0f Hz", audioManager.smoothedMetrics.spectralCentroid),
                    explanation: centroidExplanation,
                    quality: .neutral
                )

                ExplainedMetricCard(
                    icon: "〰️",
                    title: "Zero Crossings",
                    value: String(format: "%.0f/sec", audioManager.smoothedMetrics.zeroCrossingRate),
                    explanation: "How often signal crosses zero. Higher = more high frequencies.",
                    quality: .neutral
                )

                ExplainedMetricCard(
                    icon: "✨",
                    title: "Clarity Score",
                    value: String(format: "%.0f%%", audioManager.smoothedMetrics.clarityScore),
                    explanation: clarityExplanation,
                    quality: clarityQuality
                )

                ExplainedMetricCard(
                    icon: "🔊",
                    title: "Brilliance",
                    value: String(format: "%.0f dB", audioManager.smoothedBands.brilliance),
                    explanation: "High frequency sparkle. Higher = clearer, more detailed sound.",
                    quality: highFreqQuality
                )
            }
            .padding(.horizontal)

            // Mini band breakdown
            VStack(alignment: .leading, spacing: 8) {
                Text("All 7 Frequency Bands (in dB)")
                    .font(.caption2.bold())
                    .foregroundColor(.secondary)

                HStack(spacing: 6) {
                    BandPill(name: "Sub", value: audioManager.smoothedBands.subBass, color: .red)
                    BandPill(name: "Bass", value: audioManager.smoothedBands.bass, color: .orange)
                    BandPill(name: "Low", value: audioManager.smoothedBands.lowMids, color: .yellow)
                    BandPill(name: "Mid", value: audioManager.smoothedBands.mids, color: .green)
                    BandPill(name: "High", value: audioManager.smoothedBands.highMids, color: .cyan)
                    BandPill(name: "Pres", value: audioManager.smoothedBands.presence, color: .blue)
                    BandPill(name: "Bril", value: audioManager.smoothedBands.brilliance, color: .purple)
                }
            }
            .padding(.horizontal)
        }
    }

    private var highFreqQuality: MetricQuality {
        let bril = audioManager.smoothedBands.brilliance
        if bril > -30 { return .excellent }
        if bril > -45 { return .good }
        return .needsWork
    }

    // MARK: - Full Pro Metrics Section (ALL Parameters Exposed)

    private var fullProMetricsSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Section Header
            HStack {
                Text("🧪 FULL PARAMETER EXPOSURE")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
                Text("Every metric your device can capture")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)

            // Level Metrics Section
            VStack(alignment: .leading, spacing: 10) {
                Text("📢 LEVEL ANALYSIS")
                    .font(.caption2.bold())
                    .foregroundColor(.cyan)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ProMetricMini(
                        label: "RMS",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.rmsDB),
                        unit: "dB",
                        tooltip: "Average loudness"
                    )
                    ProMetricMini(
                        label: "Peak",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.peakDB),
                        unit: "dB",
                        tooltip: "Maximum level"
                    )
                    ProMetricMini(
                        label: "True Peak",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.truePeakDB),
                        unit: "dB",
                        tooltip: "Inter-sample peak"
                    )
                    ProMetricMini(
                        label: "LUFS",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.lufsShortTerm),
                        unit: "",
                        tooltip: "Loudness Units"
                    )
                    ProMetricMini(
                        label: "Dynamic",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.dynamicRange),
                        unit: "dB",
                        tooltip: "Level range"
                    )
                    ProMetricMini(
                        label: "Crest",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.crestFactor),
                        unit: "dB",
                        tooltip: "Peak to average"
                    )
                }
                .padding(.horizontal)
            }

            // Spectral Metrics Section
            VStack(alignment: .leading, spacing: 10) {
                Text("🌈 SPECTRAL ANALYSIS")
                    .font(.caption2.bold())
                    .foregroundColor(.purple)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ProMetricMini(
                        label: "Centroid",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.spectralCentroid),
                        unit: "Hz",
                        tooltip: "Brightness center"
                    )
                    ProMetricMini(
                        label: "Spread",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.spectralSpread),
                        unit: "Hz",
                        tooltip: "Frequency width"
                    )
                    ProMetricMini(
                        label: "Rolloff",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.spectralRolloff),
                        unit: "Hz",
                        tooltip: "85% energy point"
                    )
                    ProMetricMini(
                        label: "Flux",
                        value: String(format: "%.2f", audioManager.smoothedMetrics.spectralFlux),
                        unit: "",
                        tooltip: "Rate of change"
                    )
                    ProMetricMini(
                        label: "Flatness",
                        value: String(format: "%.3f", audioManager.smoothedMetrics.spectralFlatness),
                        unit: "",
                        tooltip: "Noise-like = 1"
                    )
                    ProMetricMini(
                        label: "Slope",
                        value: String(format: "%.3f", audioManager.smoothedMetrics.spectralSlope),
                        unit: "",
                        tooltip: "Brightness decay"
                    )
                    ProMetricMini(
                        label: "Kurtosis",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.spectralKurtosis),
                        unit: "",
                        tooltip: "Peak sharpness"
                    )
                }
                .padding(.horizontal)
            }

            // Harmonic Metrics Section
            VStack(alignment: .leading, spacing: 10) {
                Text("🎵 HARMONIC ANALYSIS")
                    .font(.caption2.bold())
                    .foregroundColor(.green)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ProMetricMini(
                        label: "Fundamental",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.fundamentalFreq),
                        unit: "Hz",
                        tooltip: "Base pitch"
                    )
                    ProMetricMini(
                        label: "Harmonic %",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.harmonicRatio * 100),
                        unit: "%",
                        tooltip: "Tonal content"
                    )
                    ProMetricMini(
                        label: "THD",
                        value: String(format: "%.2f", audioManager.smoothedMetrics.thd),
                        unit: "%",
                        tooltip: "Distortion"
                    )
                    ProMetricMini(
                        label: "Inharmonicity",
                        value: String(format: "%.2f", audioManager.smoothedMetrics.inharmonicity),
                        unit: "",
                        tooltip: "Frequency drift"
                    )
                }
                .padding(.horizontal)
            }

            // Temporal Metrics Section
            VStack(alignment: .leading, spacing: 10) {
                Text("⏱️ TEMPORAL ANALYSIS")
                    .font(.caption2.bold())
                    .foregroundColor(.orange)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ProMetricMini(
                        label: "Zero Cross",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.zeroCrossingRate),
                        unit: "/s",
                        tooltip: "Sign changes"
                    )
                    ProMetricMini(
                        label: "Attack",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.attackTime),
                        unit: "ms",
                        tooltip: "Rise time"
                    )
                    ProMetricMini(
                        label: "Temporal C",
                        value: String(format: "%.2f", audioManager.smoothedMetrics.temporalCentroid),
                        unit: "",
                        tooltip: "Energy center"
                    )
                }
                .padding(.horizontal)
            }

            // Noise/Quality Metrics Section
            VStack(alignment: .leading, spacing: 10) {
                Text("🔇 NOISE & QUALITY")
                    .font(.caption2.bold())
                    .foregroundColor(.red)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ProMetricMini(
                        label: "Noise Floor",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.noiseFloorDB),
                        unit: "dB",
                        tooltip: "Quietest level"
                    )
                    ProMetricMini(
                        label: "SNR",
                        value: String(format: "%.1f", audioManager.smoothedMetrics.snr),
                        unit: "dB",
                        tooltip: "Signal to noise"
                    )
                    ProMetricMini(
                        label: "Clarity",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.clarityScore),
                        unit: "%",
                        tooltip: "Voice clarity"
                    )
                    ProMetricMini(
                        label: "Quality",
                        value: String(format: "%.0f", audioManager.smoothedMetrics.qualityScore),
                        unit: "%",
                        tooltip: "Overall grade"
                    )
                    ProMetricMini(
                        label: "DC Offset",
                        value: String(format: "%.4f", audioManager.smoothedMetrics.dcOffset),
                        unit: "",
                        tooltip: "Signal bias"
                    )
                    ProMetricMini(
                        label: "Clipping",
                        value: String(format: "%d", audioManager.smoothedMetrics.samplesPeakCount),
                        unit: "",
                        tooltip: "Clipped samples"
                    )
                }
                .padding(.horizontal)
            }

            // Waveform Stats Section
            VStack(alignment: .leading, spacing: 10) {
                Text("📊 WAVEFORM STATS")
                    .font(.caption2.bold())
                    .foregroundColor(.blue)
                    .padding(.horizontal)

                HStack(spacing: 12) {
                    WaveformStatBar(
                        label: "Peak +",
                        value: audioManager.smoothedMetrics.waveformPeakPositive,
                        color: .green
                    )
                    WaveformStatBar(
                        label: "Peak -",
                        value: abs(audioManager.smoothedMetrics.waveformPeakNegative),
                        color: .red
                    )
                }
                .frame(height: 60)
                .padding(.horizontal)

                // Balance indicator
                HStack {
                    Text("Waveform Symmetry:")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    let symmetry = calculateSymmetry()
                    Text(symmetry > 0.9 ? "Excellent" : symmetry > 0.7 ? "Good" : "Asymmetric")
                        .font(.caption2.bold())
                        .foregroundColor(symmetry > 0.9 ? .green : symmetry > 0.7 ? .yellow : .orange)

                    Spacer()

                    Text(String(format: "%.0f%%", symmetry * 100))
                        .font(.caption.monospacedDigit().bold())
                }
                .padding(.horizontal)
            }

            // Frequency Balance Visual
            VStack(alignment: .leading, spacing: 10) {
                Text("⚖️ FREQUENCY BALANCE")
                    .font(.caption2.bold())
                    .foregroundColor(.teal)
                    .padding(.horizontal)

                FrequencyBalanceBar(
                    lowRatio: audioManager.smoothedBands.lowHighRatio
                )
                .frame(height: 30)
                .padding(.horizontal)

                HStack {
                    Text("Bass Heavy")
                        .font(.caption2)
                        .foregroundColor(.red)
                    Spacer()
                    Text("Balanced")
                        .font(.caption2)
                        .foregroundColor(.green)
                    Spacer()
                    Text("Treble Heavy")
                        .font(.caption2)
                        .foregroundColor(.purple)
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
        .background(Color(.systemGray6).opacity(0.5))
        .cornerRadius(16)
        .padding(.horizontal)
    }

    private func calculateSymmetry() -> Float {
        let pos = abs(audioManager.smoothedMetrics.waveformPeakPositive)
        let neg = abs(audioManager.smoothedMetrics.waveformPeakNegative)
        guard max(pos, neg) > 0 else { return 1 }
        return min(pos, neg) / max(pos, neg)
    }

    private var bigLevelDisplay: some View {
        VStack(spacing: 12) {
            // Big dB readout - smoothed, no animation needed
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(String(format: "%.0f", audioManager.smoothedLevel))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundColor(levelColor)

                Text("dB")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }

            // Full-width level meter - use smoothed level
            SmoothedLevelMeter(level: audioManager.smoothedLevel, peak: audioManager.peakHold)
                .frame(height: 24)
                .padding(.horizontal)

            // Peak and RMS
            HStack(spacing: 40) {
                VStack {
                    Text("RMS")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f dB", audioManager.liveMetrics.rmsDB))
                        .font(.headline.monospacedDigit())
                }

                VStack {
                    Text("PEAK")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f dB", audioManager.liveMetrics.peakDB))
                        .font(.headline.monospacedDigit())
                        .foregroundColor(audioManager.liveMetrics.peakDB > -6 ? .red : .primary)
                }

                VStack {
                    Text("CREST")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(String(format: "%.1f dB", audioManager.liveMetrics.crestFactor))
                        .font(.headline.monospacedDigit())
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(16)
        .padding(.horizontal)
    }

    private var comprehensiveMetricsGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("REAL-TIME ANALYSIS")
                .font(.caption.bold())
                .foregroundColor(.secondary)
                .padding(.horizontal)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                MetricCard(
                    icon: "waveform.path.ecg",
                    title: "Spectral Centroid",
                    value: String(format: "%.0f Hz", audioManager.liveMetrics.spectralCentroid),
                    color: .purple
                )

                MetricCard(
                    icon: "arrow.up.arrow.down",
                    title: "Zero Crossings",
                    value: String(format: "%.0f/s", audioManager.liveMetrics.zeroCrossingRate),
                    color: .blue
                )

                MetricCard(
                    icon: "sparkles",
                    title: "Clarity Score",
                    value: String(format: "%.0f", audioManager.liveMetrics.clarityScore),
                    color: .green
                )

                MetricCard(
                    icon: "speaker.wave.1",
                    title: "Sub-Bass",
                    value: String(format: "%.1f dB", audioManager.liveBands.subBass),
                    color: .red
                )

                MetricCard(
                    icon: "speaker.wave.2",
                    title: "Mids",
                    value: String(format: "%.1f dB", audioManager.liveBands.mids),
                    color: .green
                )

                MetricCard(
                    icon: "speaker.wave.3",
                    title: "Brilliance",
                    value: String(format: "%.1f dB", audioManager.liveBands.brilliance),
                    color: .purple
                )
            }
            .padding(.horizontal)
        }
    }

    // MARK: - Profiles Tab

    private var profilesTab: some View {
        List {
            Section {
                Button {
                    showNewProfileSheet = true
                } label: {
                    Label("Create New Profile", systemImage: "plus.circle.fill")
                }

                if profileManager.profiles.count >= 2 {
                    Button {
                        showProfileComparison = true
                    } label: {
                        Label("Compare Profiles", systemImage: "arrow.left.arrow.right")
                    }
                }
            }

            Section("Your Profiles") {
                ForEach(profileManager.profiles) { profile in
                    ProfileRowView(
                        profile: profile,
                        isSelected: profile.id == profileManager.currentProfile?.id,
                        onSelect: {
                            profileManager.setCurrentProfile(profile)
                        }
                    )
                }
                .onDelete { indexSet in
                    for index in indexSet {
                        profileManager.deleteProfile(profileManager.profiles[index])
                    }
                }
            }
        }
        .sheet(isPresented: $showProfileComparison) {
            ProfileComparisonView(profileManager: profileManager)
        }
    }

    // MARK: - Helpers

    private func gradeColor(_ grade: String) -> Color {
        switch grade {
        case "A+", "A", "A-": return .green
        case "B+", "B", "B-": return .cyan
        case "C+", "C", "C-": return .yellow
        case "D": return .orange
        default: return .red
        }
    }
}

// MARK: - Supporting Views

struct QuickStatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)

            Text(value)
                .font(.headline.monospacedDigit())

            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

struct TestProgressRow: View {
    let name: String
    let isComplete: Bool
    let icon: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(isComplete ? .green : .secondary)
                .frame(width: 24)

            Text(name)
                .font(.subheadline)

            Spacer()

            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isComplete ? .green : .secondary)
        }
    }
}

struct TestCard: View {
    let title: String
    let description: String
    let duration: String
    let icon: String
    let color: Color
    let isComplete: Bool

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title)
                .foregroundColor(color)
                .frame(width: 44)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)

                    if isComplete {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                    }
                }

                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(duration)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

struct ProfileRowView: View {
    let profile: MicrophoneProfile
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(profile.name)
                            .font(.headline)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.accentColor)
                                .font(.caption)
                        }
                    }

                    Text("\(profile.completionPercentage)% complete • \(profile.deviceModel)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if let grade = profile.grade {
                    Text(grade)
                        .font(.title3.bold())
                        .foregroundColor(.accentColor)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sheet Views

struct NewProfileSheet: View {
    @ObservedObject var profileManager: ProfileManager
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var deviceModel = ""
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Info") {
                    TextField("Profile Name", text: $name)
                    TextField("Device Model (optional)", text: $deviceModel)
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(height: 100)
                }
            }
            .navigationTitle("New Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let _ = profileManager.createProfile(
                            name: name.isEmpty ? "Untitled Profile" : name,
                            deviceModel: deviceModel,
                            notes: notes
                        )
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ProfilePickerSheet: View {
    @ObservedObject var profileManager: ProfileManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(profileManager.profiles) { profile in
                Button {
                    profileManager.setCurrentProfile(profile)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(profile.name)
                                .font(.headline)
                            Text(profile.deviceModel)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if profile.id == profileManager.currentProfile?.id {
                            Image(systemName: "checkmark")
                                .foregroundColor(.accentColor)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Select Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Live Breathing Waveform

struct LiveBreathingWaveform: View {
    let spectrum: [Float]
    let level: Float

    @State private var phase: Double = 0

    private let timer = Timer.publish(every: 1/60, on: .main, in: .common).autoconnect()

    var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            let midY = height / 2

            // Draw waveform based on spectrum
            var path = Path()
            path.move(to: CGPoint(x: 0, y: midY))

            let barCount = min(spectrum.count, 64)
            let barWidth = width / CGFloat(barCount)

            for i in 0..<barCount {
                let spectrumIndex = i * spectrum.count / barCount
                let amplitude = spectrum.indices.contains(spectrumIndex) ? spectrum[spectrumIndex] : -60

                // Normalize: -60 to 0 dB -> 0 to 1
                let normalizedAmplitude = CGFloat((amplitude + 60) / 60)
                let barHeight = normalizedAmplitude * height * 0.8

                let x = CGFloat(i) * barWidth + barWidth / 2

                // Add breathing animation
                let breathingOffset = sin(phase + Double(i) * 0.2) * 3

                // Draw upward bar
                let topY = midY - barHeight / 2 + CGFloat(breathingOffset)
                let bottomY = midY + barHeight / 2 - CGFloat(breathingOffset)

                // Gradient color based on frequency
                let hue = Double(i) / Double(barCount) * 0.3 + 0.5 // Cyan to purple range
                let color = Color(hue: hue, saturation: 0.8, brightness: 0.9)

                let barRect = CGRect(
                    x: x - barWidth * 0.4,
                    y: topY,
                    width: barWidth * 0.8,
                    height: max(2, bottomY - topY)
                )

                context.fill(
                    Path(roundedRect: barRect, cornerRadius: barWidth * 0.2),
                    with: .color(color.opacity(0.8))
                )
            }

            // Draw a subtle glow at the center
            let glowRadius = CGFloat((level + 60) / 60) * 50 + 10
            let glowRect = CGRect(
                x: width / 2 - glowRadius,
                y: midY - glowRadius / 4,
                width: glowRadius * 2,
                height: glowRadius / 2
            )
            context.fill(
                Path(ellipseIn: glowRect),
                with: .color(.cyan.opacity(0.1))
            )
        }
        .onReceive(timer) { _ in
            phase += 0.05
        }
        .drawingGroup() // Optimize rendering
    }
}

// MARK: - Alternative: Circular Breathing Visualizer

struct CircularBreathingVisualizer: View {
    let spectrum: [Float]
    let level: Float

    @State private var rotation: Double = 0
    @State private var breathScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            // Outer ring
            ForEach(0..<32, id: \.self) { i in
                let spectrumIndex = i * spectrum.count / 32
                let amplitude = spectrum.indices.contains(spectrumIndex) ? spectrum[spectrumIndex] : -60
                let normalizedAmplitude = CGFloat((amplitude + 60) / 60)

                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            colors: [.cyan, .purple],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: 6, height: 20 + normalizedAmplitude * 40)
                    .offset(y: -60)
                    .rotationEffect(.degrees(Double(i) * (360.0 / 32.0)))
            }

            // Center pulse
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.cyan.opacity(0.6), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 40
                    )
                )
                .frame(width: 80, height: 80)
                .scaleEffect(breathScale)

            // Level display
            Text(String(format: "%.0f", level))
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
        .rotationEffect(.degrees(rotation))
        .onAppear {
            withAnimation(.linear(duration: 20).repeatForever(autoreverses: false)) {
                rotation = 360
            }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                breathScale = 1.15
            }
        }
    }
}

// MARK: - Live Spectrum Bars (legacy, prefer SmoothedSpectrumView)

struct LiveSpectrumBars: View {
    let spectrum: [Float]
    let level: Float

    private let barCount = 32

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(0..<barCount, id: \.self) { i in
                    let amplitude = getAmplitude(for: i)
                    let normalizedHeight = CGFloat((amplitude + 80) / 80) * geometry.size.height

                    RoundedRectangle(cornerRadius: 2)
                        .fill(barGradient(for: i))
                        .frame(height: max(4, normalizedHeight))
                        // No animation - expect pre-smoothed data
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func getAmplitude(for index: Int) -> Float {
        guard !spectrum.isEmpty else { return -80 }
        let spectrumIndex = index * spectrum.count / barCount
        return spectrum.indices.contains(spectrumIndex) ? spectrum[spectrumIndex] : -80
    }

    private func barGradient(for index: Int) -> LinearGradient {
        let hue = Double(index) / Double(barCount) * 0.35  // Blue to green range
        return LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.9, brightness: 0.9),
                Color(hue: hue + 0.1, saturation: 0.8, brightness: 0.7)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

// MARK: - Live Level Meter (legacy, prefer SmoothedLevelMeter)

struct LiveLevelMeter: View {
    let level: Float

    private let segments = 40

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                ForEach(0..<segments, id: \.self) { i in
                    let threshold = Float(i - segments) * (60.0 / Float(segments)) // -60 to 0
                    let isActive = level > threshold

                    Rectangle()
                        .fill(segmentColor(for: i, active: isActive))
                        // No animation - expect pre-smoothed data
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func segmentColor(for index: Int, active: Bool) -> Color {
        if !active {
            return Color(.systemGray5)
        }

        let ratio = Float(index) / Float(segments)
        if ratio > 0.9 {
            return .red
        } else if ratio > 0.75 {
            return .orange
        } else if ratio > 0.6 {
            return .yellow
        } else {
            return .green
        }
    }
}

// MARK: - Live Band Display

struct LiveBandDisplay: View {
    let bands: FrequencyBands

    var body: some View {
        HStack(spacing: 8) {
            LiveBandBar(name: "Sub", value: bands.subBass, color: .red)
            LiveBandBar(name: "Bass", value: bands.bass, color: .orange)
            LiveBandBar(name: "Low", value: bands.lowMids, color: .yellow)
            LiveBandBar(name: "Mid", value: bands.mids, color: .green)
            LiveBandBar(name: "High", value: bands.highMids, color: .cyan)
            LiveBandBar(name: "Pres", value: bands.presence, color: .blue)
            LiveBandBar(name: "Bril", value: bands.brilliance, color: .purple)
        }
    }
}

struct LiveBandBar: View {
    let name: String
    let value: Float
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let normalizedHeight = CGFloat((value + 80) / 80) * geometry.size.height

                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(0.3))
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color)
                            .frame(height: max(2, normalizedHeight))
                    }
            }

            Text(name)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Live Metric Pill

struct LiveMetricPill: View {
    let label: String
    let value: String
    let unit: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)

            HStack(spacing: 1) {
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(color)
                Text(unit)
                    .font(.system(size: 8))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(color.opacity(0.1))
        .cornerRadius(8)
    }
}

// MARK: - Metric Card for Grid

struct MetricCard: View {
    let icon: String
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)

            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

// MARK: - Metric Quality Enum

enum MetricQuality {
    case excellent, good, neutral, needsWork

    var color: Color {
        switch self {
        case .excellent: return .green
        case .good: return .blue
        case .neutral: return .gray
        case .needsWork: return .orange
        }
    }

    var icon: String {
        switch self {
        case .excellent: return "checkmark.circle.fill"
        case .good: return "checkmark.circle"
        case .neutral: return "circle"
        case .needsWork: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - Smoothed Spectrum View (Less Jumpy)

struct SmoothedSpectrumView: View {
    let spectrum: [Float]
    let level: Float

    private let barCount = 48  // More bars for smoother visualization

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                ForEach(0..<barCount, id: \.self) { index in
                    let value = barValue(for: index)
                    // Range: -96 dB (floor) to -6 dB (loud) - gives headroom
                    // Clamp to prevent negative heights
                    let normalizedHeight = CGFloat(max(0, (value + 96) / 90)) * geometry.size.height

                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(barGradient(for: index, value: value))
                        .frame(height: max(2, min(geometry.size.height, normalizedHeight)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        // No animation modifier - data is already smoothed by AudioManager's display link
    }

    private func barValue(for index: Int) -> Float {
        guard !spectrum.isEmpty else { return -80 }
        // Average a small range of bins for even smoother display
        let binStart = Int(Float(index) / Float(barCount) * Float(spectrum.count))
        let binEnd = Int(Float(index + 1) / Float(barCount) * Float(spectrum.count))
        let clampedStart = min(binStart, spectrum.count - 1)
        let clampedEnd = min(binEnd, spectrum.count)

        if clampedStart >= clampedEnd { return spectrum[clampedStart] }

        var sum: Float = 0
        for i in clampedStart..<clampedEnd {
            sum += spectrum[i]
        }
        return sum / Float(clampedEnd - clampedStart)
    }

    private func barGradient(for index: Int, value: Float) -> LinearGradient {
        let ratio = Float(index) / Float(barCount)
        // Brightness: -96dB = 0.1, -20dB = 1.0 (full brightness)
        let brightness = max(0.1, min(1.0, (value + 96) / 76))

        if ratio < 0.25 {
            return LinearGradient(colors: [.red.opacity(Double(brightness)), .orange.opacity(Double(brightness))], startPoint: .bottom, endPoint: .top)
        } else if ratio < 0.5 {
            return LinearGradient(colors: [.orange.opacity(Double(brightness)), .yellow.opacity(Double(brightness))], startPoint: .bottom, endPoint: .top)
        } else if ratio < 0.75 {
            return LinearGradient(colors: [.green.opacity(Double(brightness)), .cyan.opacity(Double(brightness))], startPoint: .bottom, endPoint: .top)
        } else {
            return LinearGradient(colors: [.blue.opacity(Double(brightness)), .purple.opacity(Double(brightness))], startPoint: .bottom, endPoint: .top)
        }
    }
}

// MARK: - Smoothed Level Meter with Peak Hold

struct SmoothedLevelMeter: View {
    let level: Float
    let peak: Float

    private let segments = 50

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Background
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(.systemGray5))

                // Active level - no animation, data is pre-smoothed
                RoundedRectangle(cornerRadius: 6)
                    .fill(meterGradient)
                    .frame(width: levelWidth(in: geometry.size.width))

                // Peak hold marker
                Rectangle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 2)
                    .offset(x: peakOffset(in: geometry.size.width))
                    .shadow(color: .white.opacity(0.5), radius: 2)

                // dB markers
                HStack {
                    Text("-60")
                    Spacer()
                    Text("-30")
                    Spacer()
                    Text("-12")
                    Spacer()
                    Text("0")
                }
                .font(.system(size: 8))
                .foregroundColor(.white.opacity(0.7))
                .padding(.horizontal, 4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var meterGradient: LinearGradient {
        LinearGradient(
            colors: [.green, .green, .yellow, .orange, .red],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func levelWidth(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (level + 60) / 60  // -60 to 0 -> 0 to 1
        return CGFloat(max(0, min(1, normalized))) * totalWidth
    }

    private func peakOffset(in totalWidth: CGFloat) -> CGFloat {
        let normalized = (peak + 60) / 60
        return CGFloat(max(0, min(1, normalized))) * totalWidth - 1.5
    }
}

// MARK: - Smoothed Frequency Band Display

struct SmoothedBandDisplay: View {
    let bands: FrequencyBands

    var body: some View {
        HStack(spacing: 6) {
            SmoothedBandBar(
                label: "Sub\n20-60",
                value: bands.subBass,
                color: .red,
                description: "Rumble"
            )
            SmoothedBandBar(
                label: "Bass\n60-250",
                value: bands.bass,
                color: .orange,
                description: "Punch"
            )
            SmoothedBandBar(
                label: "Low\n250-500",
                value: bands.lowMids,
                color: .yellow,
                description: "Warmth"
            )
            SmoothedBandBar(
                label: "Mid\n500-2k",
                value: bands.mids,
                color: .green,
                description: "Body"
            )
            SmoothedBandBar(
                label: "High\n2k-4k",
                value: bands.highMids,
                color: .cyan,
                description: "Presence"
            )
            SmoothedBandBar(
                label: "Pres\n4k-6k",
                value: bands.presence,
                color: .blue,
                description: "Clarity"
            )
            SmoothedBandBar(
                label: "Bril\n6k-20k",
                value: bands.brilliance,
                color: .purple,
                description: "Air"
            )
        }
        // No animation - data is pre-smoothed by AudioManager display link
    }
}

struct SmoothedBandBar: View {
    let label: String
    let value: Float
    let color: Color
    let description: String

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let normalizedHeight = CGFloat((value + 80) / 80) * geometry.size.height

                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.opacity(0.2))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [color.opacity(0.7), color], startPoint: .bottom, endPoint: .top))
                        .frame(height: max(4, normalizedHeight))
                }
            }

            VStack(spacing: 0) {
                Text(description)
                    .font(.system(size: 7, weight: .medium))
                    .foregroundColor(color)
                Text(label)
                    .font(.system(size: 6))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Explained Metric Card (Layman Friendly)

struct ExplainedMetricCard: View {
    let icon: String
    let title: String
    let value: String
    let explanation: String
    let quality: MetricQuality

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(icon)
                    .font(.title3)
                Text(title)
                    .font(.caption.bold())
                    .foregroundColor(.primary)
                Spacer()
                Image(systemName: quality.icon)
                    .font(.caption)
                    .foregroundColor(quality.color)
            }

            Text(value)
                .font(.system(.title2, design: .rounded).bold())
                .foregroundColor(quality.color)

            Text(explanation)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(quality.color.opacity(0.1))
        .cornerRadius(12)
    }
}

// MARK: - High Frequency Bar

struct HighFreqBar: View {
    let label: String
    let value: Float
    let description: String

    private var quality: MetricQuality {
        if value > -30 { return .excellent }
        if value > -45 { return .good }
        if value > -55 { return .neutral }
        return .needsWork
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: quality.icon)
                    .foregroundColor(quality.color)
                Text(String(format: "%.0f dB", value))
                    .font(.system(.headline, design: .rounded).bold())
                    .foregroundColor(quality.color)
            }

            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Text(description)
                .font(.caption2.bold())
                .foregroundColor(quality.color)

            // Visual bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(.systemGray5))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(quality.color)
                        .frame(width: CGFloat((value + 80) / 80) * geo.size.width)
                }
            }
            .frame(height: 8)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(quality.color.opacity(0.1))
        .cornerRadius(12)
        // No animation - data is pre-smoothed
    }
}

// MARK: - Band Pill (Compact frequency band display)

struct BandPill: View {
    let name: String
    let value: Float
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(String(format: "%.0f", value))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(color)
            Text(name)
                .font(.system(size: 7, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(color.opacity(0.15))
        .cornerRadius(6)
    }
}

// MARK: - Pro Metric Mini Card (Compact for grids)

struct ProMetricMini: View {
    let label: String
    let value: String
    let unit: String
    let tooltip: String

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(value)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)
            Text(tooltip)
                .font(.system(size: 7))
                .foregroundColor(.secondary.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(Color(.systemGray5).opacity(0.5))
        .cornerRadius(8)
    }
}

// MARK: - Waveform Stat Bar

struct WaveformStatBar: View {
    let label: String
    let value: Float
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let height = CGFloat(min(1, value)) * geo.size.height

                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.opacity(0.2))

                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(height: height)
                }
            }

            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)

            Text(String(format: "%.3f", value))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Frequency Balance Bar

struct FrequencyBalanceBar: View {
    let lowRatio: Float  // 0 = all treble, 0.5 = balanced, 1 = all bass

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .opacity(0.3)
                .cornerRadius(8)

                // Balance indicator
                let indicatorX = CGFloat(lowRatio) * geo.size.width

                Circle()
                    .fill(Color.white)
                    .frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.3), radius: 2)
                    .overlay(
                        Circle()
                            .stroke(indicatorColor, lineWidth: 3)
                    )
                    .position(x: indicatorX, y: geo.size.height / 2)
            }
        }
    }

    private var indicatorColor: Color {
        if lowRatio > 0.4 && lowRatio < 0.6 { return .green }
        if lowRatio > 0.3 && lowRatio < 0.7 { return .yellow }
        return .orange
    }
}

// MARK: - Live Hz Metric Display

struct LiveHzMetric: View {
    let label: String
    let value: Float
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(.secondary)

            Text(formatHz(value))
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundColor(color)
                .animation(.linear(duration: 0.05), value: value)
        }
        .frame(maxWidth: .infinity)
    }

    private func formatHz(_ hz: Float) -> String {
        if hz >= 10000 {
            return String(format: "%.1fk", hz / 1000)
        } else if hz >= 1000 {
            return String(format: "%.2fk", hz / 1000)
        } else if hz > 0 {
            return String(format: "%.0f", hz)
        }
        return "—"
    }
}

// MARK: - Live Data Cell

struct LiveDataCell: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 7, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(color.opacity(0.1))
        .cornerRadius(4)
    }
}

// MARK: - Live Band Bar with Hz labels

struct LiveBandBarHz: View {
    let name: String
    let value: Float
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geometry in
                // Range: -96 dB to -6 dB (wider range so bars don't max out)
                let normalizedHeight = CGFloat(max(0, (value + 96) / 90)) * geometry.size.height

                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(0.2))
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color)
                            .frame(height: max(2, min(geometry.size.height, normalizedHeight)))
                    }
            }

            Text(name)
                .font(.system(size: 7, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            Text(String(format: "%.0f", value))
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Professional Test Card

struct ProTestCard: View {
    let test: MicTestingView.ProTestType
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let result: String
    let unit: String
    let rating: String
    let isRunning: Bool
    let reference: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                // Icon
                ZStack {
                    Circle()
                        .fill(color.opacity(0.2))
                        .frame(width: 50, height: 50)
                    if isRunning {
                        ProgressView()
                            .tint(color)
                    } else {
                        Image(systemName: icon)
                            .font(.title2)
                            .foregroundColor(color)
                    }
                }

                // Info
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(reference)
                        .font(.system(size: 9))
                        .foregroundColor(.secondary.opacity(0.8))
                }

                Spacer()

                // Result
                if result == "—" {
                    VStack {
                        Text("RUN")
                            .font(.caption.bold())
                            .foregroundColor(color)
                        Image(systemName: "play.fill")
                            .font(.caption)
                            .foregroundColor(color)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(color.opacity(0.15))
                    .cornerRadius(8)
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .lastTextBaseline, spacing: 2) {
                            Text(result)
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundColor(ratingColor)
                            Text(unit)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Text(rating)
                            .font(.caption.bold())
                            .foregroundColor(ratingColor)
                    }
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isRunning ? color : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .disabled(isRunning)
    }

    private var ratingColor: Color {
        switch rating {
        case "Excellent", "Strong", "Flat", "Bright": return .green
        case "Good", "Normal": return .blue
        case "Fair", "Weak", "Colored", "Dull": return .orange
        default: return .red
        }
    }
}

// MARK: - Pro Result Row

struct ProResultRow: View {
    let label: String
    let value: String
    let unit: String
    let rating: String

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.primary)

            Spacer()

            HStack(spacing: 4) {
                Text(value)
                    .font(.subheadline.monospacedDigit().bold())
                Text(unit)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Text(rating)
                .font(.caption.bold())
                .foregroundColor(ratingColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(ratingColor.opacity(0.2))
                .cornerRadius(8)
                .frame(width: 80)
        }
    }

    private var ratingColor: Color {
        switch rating {
        case "Excellent", "Strong", "Flat", "Bright": return .green
        case "Good", "Normal": return .blue
        case "Fair", "Weak", "Colored", "Dull": return .orange
        default: return .red
        }
    }
}

// MARK: - Mini Score Bar

struct MiniScoreBar: View {
    let label: String
    let score: Float
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color.opacity(0.3))
                        .frame(height: geo.size.height)
                        .overlay(
                            VStack {
                                Spacer()
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(color)
                                    .frame(height: CGFloat(max(0, min(100, score)) / 100) * geo.size.height)
                            }
                        )
                }
            }

            Text(label)
                .font(.system(size: 7, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Score Bar

struct ScoreBar: View {
    let label: String
    let score: Float
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(height: CGFloat(score / 100) * geo.size.height)
                }
            }

            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    MicTestingView()
}
