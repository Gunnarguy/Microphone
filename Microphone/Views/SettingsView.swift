//
//  SettingsView.swift
//  Microphone
//
//  Settings for audio device selection and app configuration
//

import SwiftUI

// MARK: - Appearance Mode Enum

enum AppearanceMode: String, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var audioManager: AudioManager
    @Environment(\.dismiss) private var dismiss

    // Persisted Settings
    @AppStorage("appearanceMode") private var appearanceMode: String = AppearanceMode.system.rawValue
    @AppStorage("autoStartEngine") private var autoStartEngine = true
    @AppStorage("recordingDuration") private var recordingDuration = 4.0
    @AppStorage("showAdvancedMetrics") private var showAdvancedMetrics = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("soundEffectsEnabled") private var soundEffectsEnabled = true
    @AppStorage("testVolume") private var testVolume = 0.7

    private var selectedAppearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceMode) ?? .system
    }

    var body: some View {
        NavigationStack {
            List {
                // MARK: - Appearance Section
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Appearance")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        HStack(spacing: 0) {
                            ForEach(AppearanceMode.allCases, id: \.self) { mode in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        appearanceMode = mode.rawValue
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: mode.icon)
                                            .font(.title2)
                                        Text(mode.rawValue)
                                            .font(.caption)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(selectedAppearance == mode ? Color.accentColor : Color.clear)
                                    )
                                    .foregroundColor(selectedAppearance == mode ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(Color(.systemGray5))
                        .cornerRadius(12)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                // MARK: - Audio Input Section
                Section {
                    #if os(macOS)
                    Picker("Input Device", selection: $audioManager.selectedInputDevice) {
                        ForEach(audioManager.availableInputDevices, id: \.self) { device in
                            Text(device).tag(device)
                        }
                    }
                    #else
                    HStack {
                        Label("Input Device", systemImage: "mic.fill")
                        Spacer()
                        Picker("", selection: Binding(
                            get: { audioManager.selectedInputDevice },
                            set: { audioManager.selectInputDevice($0) }
                        )) {
                            ForEach(audioManager.availableInputDevices, id: \.self) { device in
                                Text(device).tag(device)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    #endif

                    Button {
                        audioManager.updateAvailableDevices()
                    } label: {
                        Label("Refresh Devices", systemImage: "arrow.clockwise")
                    }
                } header: {
                    Label("Audio Input", systemImage: "waveform")
                } footer: {
                    #if os(iOS)
                    Text("Test tones play through iPhone speaker for accurate microphone testing.")
                    #else
                    Text("Select the microphone you want to test.")
                    #endif
                }

                // MARK: - Test Settings Section
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Recording Duration", systemImage: "timer")
                            Spacer()
                            Text("\(Int(recordingDuration)) seconds")
                                .foregroundColor(.accentColor)
                                .fontWeight(.medium)
                        }
                        Slider(value: $recordingDuration, in: 2...10, step: 1) {
                            Text("Duration")
                        }
                        .tint(.accentColor)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Test Signal Volume", systemImage: "speaker.wave.2.fill")
                            Spacer()
                            Text("\(Int(testVolume * 100))%")
                                .foregroundColor(.accentColor)
                                .fontWeight(.medium)
                        }
                        Slider(value: $testVolume, in: 0.1...1.0, step: 0.1) {
                            Text("Volume")
                        }
                        .tint(.accentColor)
                    }

                    Toggle(isOn: $autoStartEngine) {
                        Label("Auto-start Audio Engine", systemImage: "play.circle.fill")
                    }
                } header: {
                    Label("Test Settings", systemImage: "slider.horizontal.3")
                }

                // MARK: - Display & Feedback Section
                Section {
                    Toggle(isOn: $showAdvancedMetrics) {
                        Label("Advanced Metrics", systemImage: "chart.bar.doc.horizontal")
                    }

                    #if os(iOS)
                    Toggle(isOn: $hapticsEnabled) {
                        Label("Haptic Feedback", systemImage: "hand.tap.fill")
                    }
                    #endif

                    Toggle(isOn: $soundEffectsEnabled) {
                        Label("Sound Effects", systemImage: "speaker.badge.exclamationmark.fill")
                    }
                } header: {
                    Label("Display & Feedback", systemImage: "eye")
                } footer: {
                    Text("Advanced metrics include THD, Zero Crossing Rate, Spectral Flux, and more.")
                }

                // MARK: - Audio Engineering Reference
                Section {
                    ExpandableInfoRow(
                        title: "Noise Floor (EIN)",
                        icon: "speaker.slash.fill",
                        color: .blue,
                        content: "Equivalent Input Noise measures mic self-noise. Pro: < -60dB, Good: < -50dB, Fair: < -40dB"
                    )

                    ExpandableInfoRow(
                        title: "THD+N",
                        icon: "waveform.badge.exclamationmark",
                        color: .red,
                        content: "Total Harmonic Distortion + Noise. Excellent: < 0.1%, Good: < 1%, Fair: < 3%"
                    )

                    ExpandableInfoRow(
                        title: "SNR",
                        icon: "arrow.up.arrow.down.circle.fill",
                        color: .cyan,
                        content: "Signal-to-Noise Ratio. Pro: > 70dB, Good: > 55dB, Fair: > 40dB"
                    )

                    ExpandableInfoRow(
                        title: "Frequency Response",
                        icon: "waveform.path.ecg",
                        color: .purple,
                        content: "Deviation from flat. Broadcast: ±3dB, Good: ±6dB, Colored: ±12dB"
                    )
                } header: {
                    Label("Audio Engineering Reference", systemImage: "book.fill")
                }

                // MARK: - Tips Section
                Section {
                    TipCard(
                        icon: "sparkles",
                        title: "Check Brilliance Band",
                        description: "The 6-20kHz range is most affected by debris. A drop here indicates blockage.",
                        color: .purple
                    )

                    TipCard(
                        icon: "ruler",
                        title: "Consistent Distance",
                        description: "Keep 15-30cm between phone speaker and test mic for accurate results.",
                        color: .orange
                    )

                    TipCard(
                        icon: "waveform",
                        title: "Use Pink Noise",
                        description: "Pink noise provides equal energy per octave - ideal for frequency response testing.",
                        color: .pink
                    )
                } header: {
                    Label("Pro Tips", systemImage: "lightbulb.fill")
                }

                // MARK: - About Section
                Section {
                    HStack {
                        Label("Version", systemImage: "info.circle")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Label("FFT Resolution", systemImage: "square.grid.3x3")
                        Spacer()
                        Text("\(audioManager.analyzer.fftSize) bins @ 48kHz")
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    }

                    HStack {
                        Label("Sample Rate", systemImage: "speedometer")
                        Spacer()
                        Text("48,000 Hz")
                            .foregroundColor(.secondary)
                    }

                    Link(destination: URL(string: "https://github.com/Gunnarguy/Microphone")!) {
                        HStack {
                            Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Label("About", systemImage: "questionmark.circle")
                }

                // MARK: - Reset Section
                Section {
                    Button(role: .destructive) {
                        resetAllSettings()
                    } label: {
                        Label("Reset All Settings", systemImage: "arrow.counterclockwise")
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 600)
        #endif
    }

    private func resetAllSettings() {
        appearanceMode = AppearanceMode.system.rawValue
        autoStartEngine = true
        recordingDuration = 4.0
        showAdvancedMetrics = false
        hapticsEnabled = true
        soundEffectsEnabled = true
        testVolume = 0.7
    }
}

// MARK: - Expandable Info Row

struct ExpandableInfoRow: View {
    let title: String
    let icon: String
    let color: Color
    let content: String

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: icon)
                        .foregroundColor(color)
                        .frame(width: 24)
                    Text(title)
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                Text(content)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 32)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

// MARK: - Tip Card

struct TipCard: View {
    let icon: String
    let title: String
    let description: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SettingsView(audioManager: AudioManager())
}
