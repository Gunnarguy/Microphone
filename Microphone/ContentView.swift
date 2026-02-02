//
//  ContentView.swift
//  Microphone
//
//  AudioCleanCheck - Main content view
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @StateObject private var audioManager = AudioManager()
    @State private var beforeSnapshot: AudioSnapshot?
    @State private var afterSnapshot: AudioSnapshot?
    @State private var showSettings = false
    @State private var showComparison = false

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
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(audioManager: audioManager)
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
        ScrollView {
            VStack(spacing: 16) {
                // Header
                headerView

                // Spectrum visualizer
                spectrumSection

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
                    onRecordBefore: { recordSnapshot(type: .before) },
                    onRecordAfter: { recordSnapshot(type: .after) },
                    onClear: { clearSnapshots() }
                )

                // Comparison results
                if let comparison = comparison {
                    comparisonSection(comparison)
                }
            }
            .padding()
        }
    }

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("AudioCleanCheck")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                Text("Test your microphone before & after cleaning")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }

            Spacer()

            Button(action: { showSettings = true }) {
                Image(systemName: "gear")
                    .font(.title2)
                    .foregroundColor(.cyan)
            }
            .buttonStyle(.plain)
        }
    }

    private var spectrumSection: some View {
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
    }

    private func comparisonSection(_ comparison: SnapshotComparison) -> some View {
        VStack(spacing: 16) {
            // Band comparison chart
            BandComparisonView(
                beforeBands: comparison.before.bands,
                afterBands: comparison.after.bands,
                showImprovement: true
            )

            // Summary
            ImprovementSummaryView(comparison: comparison)
        }
    }

    private func setupRecordingCallback() {
        audioManager.onRecordingComplete = { type, samples in
            let snapshot = AudioSnapshot(type: type, samples: samples)

            switch type {
            case .before:
                beforeSnapshot = snapshot
            case .after:
                afterSnapshot = snapshot
            }
        }
    }

    private func recordSnapshot(type: SnapshotType) {
        audioManager.startRecording(type: type)
    }

    private func clearSnapshots() {
        beforeSnapshot = nil
        afterSnapshot = nil
        showComparison = false
    }
}

/// Permission request view
struct PermissionRequestView: View {
    @ObservedObject var audioManager: AudioManager
    @State private var isRequesting = false

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "mic.slash.circle")
                .font(.system(size: 80))
                .foregroundColor(.orange)

            Text("Microphone Access Required")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(.white)

            Text("AudioCleanCheck needs microphone access to analyze your audio quality before and after cleaning.")
                .font(.body)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button(action: requestAccess) {
                HStack {
                    if isRequesting {
                        ProgressView()
                            .scaleEffect(0.8)
                            .padding(.trailing, 4)
                    } else {
                        Image(systemName: "mic.fill")
                    }
                    Text("Grant Access")
                }
                .font(.headline)
                .foregroundColor(.black)
                .padding(.horizontal, 32)
                .padding(.vertical, 12)
                .background(Color.cyan)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isRequesting)

            #if os(macOS)
            Button("Open System Settings") {
                openSystemSettings()
            }
            .font(.caption)
            .foregroundColor(.cyan)

            Text("Grant microphone access in Privacy & Security → Microphone")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            #else
            Text("You can also grant access in Settings → AudioCleanCheck → Microphone")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            #endif
        }
        .padding()
    }

    private func requestAccess() {
        isRequesting = true
        Task {
            await audioManager.checkPermission()
            isRequesting = false
        }
    }

    #if os(macOS)
    private func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }
    #endif
}

#Preview {
    ContentView()
}
