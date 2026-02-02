//
//  SettingsView.swift
//  Microphone
//
//  Settings for audio device selection and app configuration
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var audioManager: AudioManager
    @Environment(\.dismiss) private var dismiss

    @AppStorage("autoStartEngine") private var autoStartEngine = true
    @AppStorage("recordingDuration") private var recordingDuration = 4.0
    @AppStorage("showAdvancedMetrics") private var showAdvancedMetrics = false

    var body: some View {
        NavigationStack {
            Form {
                // Input Device Section
                Section {
                    #if os(macOS)
                    Picker("Input Device", selection: $audioManager.selectedInputDevice) {
                        ForEach(audioManager.availableInputDevices, id: \.self) { device in
                            Text(device).tag(device)
                        }
                    }
                    #else
                    Picker("Input Device", selection: Binding(
                        get: { audioManager.selectedInputDevice },
                        set: { audioManager.selectInputDevice($0) }
                    )) {
                        ForEach(audioManager.availableInputDevices, id: \.self) { device in
                            Text(device).tag(device)
                        }
                    }
                    #endif

                    Button("Refresh Devices") {
                        audioManager.updateAvailableDevices()
                    }
                } header: {
                    Text("Audio Input")
                } footer: {
                    #if os(iOS)
                    Text("Select the microphone to test. Test tones will always play through the iPhone speaker.")
                    #else
                    Text("Select the microphone you want to test")
                    #endif
                }

                // Recording Settings
                Section {
                    HStack {
                        Text("Recording Duration")
                        Spacer()
                        Text("\(Int(recordingDuration))s")
                            .foregroundColor(.cyan)
                    }

                    Slider(value: $recordingDuration, in: 2...10, step: 1)
                        .accentColor(.cyan)

                    Toggle("Auto-start audio engine", isOn: $autoStartEngine)
                } header: {
                    Text("Recording")
                }

                // Display Settings
                Section {
                    Toggle("Show Advanced Metrics", isOn: $showAdvancedMetrics)
                } header: {
                    Text("Display")
                } footer: {
                    Text("Show additional audio analysis data like THD, Zero Crossing Rate, etc.")
                }

                // About Section
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.gray)
                    }

                    HStack {
                        Text("FFT Size")
                        Spacer()
                        Text("\(audioManager.analyzer.fftSize) bins")
                            .foregroundColor(.gray)
                    }

                    Link(destination: URL(string: "https://github.com")!) {
                        HStack {
                            Text("Source Code")
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                        }
                    }
                } header: {
                    Text("About")
                }

                // Tips Section
                Section {
                    TipRow(
                        icon: "speaker.wave.3",
                        title: "Use Pink Noise",
                        description: "Pink noise provides equal energy per octave, making it ideal for testing frequency response."
                    )

                    TipRow(
                        icon: "sparkles",
                        title: "Focus on Brilliance",
                        description: "The Brilliance band (6-20kHz) is most affected by debris in ports/microphones."
                    )

                    TipRow(
                        icon: "arrow.counterclockwise",
                        title: "Consistent Tests",
                        description: "Keep the same volume and distance between before/after tests for accurate comparison."
                    )
                } header: {
                    Text("Tips")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 500)
        #endif
    }
}

struct TipRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(.cyan)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SettingsView(audioManager: AudioManager())
}
