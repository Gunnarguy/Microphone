//
//  SignalGeneratorView.swift
//  Microphone
//
//  UI for test signal generation controls
//

import SwiftUI

/// Signal generator control panel
struct SignalGeneratorView: View {
    @ObservedObject var generator: SignalGenerator

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                Image(systemName: "waveform.circle.fill")
                    .font(.title2)
                    .foregroundColor(.cyan)

                Text("Test Signal Generator")
                    .font(.headline)
                    .foregroundColor(.white)

                Spacer()

                // Play/Stop button
                Button(action: togglePlayback) {
                    Image(systemName: generator.isPlaying ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(generator.isPlaying ? .red : .green)
                }
                .buttonStyle(.plain)
            }

            // Signal type selector
            VStack(alignment: .leading, spacing: 8) {
                Text("Signal Type")
                    .font(.caption)
                    .foregroundColor(.gray)

                Picker("Signal Type", selection: $generator.signalType) {
                    ForEach(SignalType.allCases) { type in
                        HStack {
                            Image(systemName: type.iconName)
                            Text(type.rawValue)
                        }
                        .tag(type)
                    }
                }
                .pickerStyle(.segmented)

                Text(generator.signalType.description)
                    .font(.caption2)
                    .foregroundColor(.gray.opacity(0.7))
            }

            // Volume control
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Volume")
                        .font(.caption)
                        .foregroundColor(.gray)

                    Spacer()

                    Text("\(Int(generator.volume * 100))%")
                        .font(.caption)
                        .foregroundColor(.cyan)
                }

                HStack {
                    Image(systemName: "speaker.fill")
                        .foregroundColor(.gray)

                    Slider(value: Binding(
                        get: { Double(generator.volume) },
                        set: { generator.setVolume(Float($0)) }
                    ), in: 0...1)
                    .accentColor(.cyan)

                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundColor(.gray)
                }
            }

            // Sweep progress (only shown for sine sweep)
            if generator.signalType == .sineSweep && generator.isPlaying {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Sweep Progress")
                            .font(.caption)
                            .foregroundColor(.gray)

                        Spacer()

                        Text(sweepFrequencyText)
                            .font(.caption)
                            .foregroundColor(.cyan)
                    }

                    ProgressView(value: Double(generator.sweepProgress))
                        .progressViewStyle(.linear)
                        .accentColor(.cyan)
                }
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func togglePlayback() {
        if generator.isPlaying {
            generator.stop()
        } else {
            generator.start()
        }
    }

    private var sweepFrequencyText: String {
        let freq = 20 * pow(1000, Double(generator.sweepProgress))
        if freq >= 1000 {
            return String(format: "%.1f kHz", freq / 1000)
        } else {
            return String(format: "%.0f Hz", freq)
        }
    }
}

/// Compact signal generator for smaller layouts
struct CompactSignalGeneratorView: View {
    @ObservedObject var generator: SignalGenerator

    var body: some View {
        HStack(spacing: 12) {
            // Play button
            Button(action: togglePlayback) {
                Image(systemName: generator.isPlaying ? "stop.fill" : "play.fill")
                    .font(.title3)
                    .foregroundColor(generator.isPlaying ? .red : .green)
                    .frame(width: 40, height: 40)
                    .background(Color.black.opacity(0.4))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            // Signal type
            Menu {
                ForEach(SignalType.allCases) { type in
                    Button(action: { generator.signalType = type }) {
                        Label(type.rawValue, systemImage: type.iconName)
                    }
                }
            } label: {
                HStack {
                    Image(systemName: generator.signalType.iconName)
                    Text(generator.signalType.rawValue)
                        .font(.caption)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.cyan.opacity(0.2))
                .clipShape(Capsule())
            }

            Spacer()

            // Volume
            HStack(spacing: 4) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.caption)
                    .foregroundColor(.gray)

                Slider(value: Binding(
                    get: { Double(generator.volume) },
                    set: { generator.setVolume(Float($0)) }
                ), in: 0...1)
                .frame(width: 80)
                .accentColor(.cyan)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func togglePlayback() {
        if generator.isPlaying {
            generator.stop()
        } else {
            generator.start()
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        SignalGeneratorView(generator: SignalGenerator())
        CompactSignalGeneratorView(generator: SignalGenerator())
    }
    .padding()
    .background(Color(white: 0.1))
}
