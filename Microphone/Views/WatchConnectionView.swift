//
//  WatchConnectionView.swift
//  Microphone
//
//  UI for Apple Watch connection and remote recording
//

import SwiftUI

/// View showing Apple Watch connection status and controls
struct WatchConnectionView: View {
    @ObservedObject var connectivityManager: WatchConnectivityManager
    @ObservedObject var audioManager: AudioManager
    let onUseWatchRecording: ([Float]) -> Void

    @State private var isRecordingFromWatch = false

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Image(systemName: "applewatch")
                    .font(.title2)
                    .foregroundColor(.cyan)

                Text("Apple Watch")
                    .font(.headline)
                    .foregroundColor(.white)

                Spacer()

                // Connection status
                ConnectionStatusBadge(
                    isReachable: connectivityManager.isReachable,
                    isPaired: connectivityManager.isPaired
                )
            }

            if connectivityManager.isPaired {
                // Watch status
                if connectivityManager.isReceivingAudio {
                    receivingAudioView
                } else if connectivityManager.isReachable {
                    readyToRecordView
                } else {
                    watchNotReachableView
                }
            } else {
                noPairedWatchView
            }
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var receivingAudioView: some View {
        VStack(spacing: 12) {
            // Audio level from watch
            HStack {
                Image(systemName: "waveform")
                    .foregroundColor(.green)

                LevelMeter(level: connectivityManager.receivedAudioLevel)

                Text(String(format: "%.1f dB", connectivityManager.receivedAudioLevel))
                    .font(.caption)
                    .foregroundColor(.gray)
                    .frame(width: 60)
            }

            HStack {
                Button(action: stopWatchRecording) {
                    HStack {
                        Image(systemName: "stop.fill")
                        Text("Stop")
                    }
                    .foregroundColor(.red)
                }
                .buttonStyle(.bordered)

                Button(action: useWatchRecording) {
                    HStack {
                        Image(systemName: "checkmark")
                        Text("Use Recording")
                    }
                    .foregroundColor(.white)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }

            Text("Recording from Apple Watch...")
                .font(.caption)
                .foregroundColor(.green)
        }
    }

    private var readyToRecordView: some View {
        VStack(spacing: 12) {
            Text("Watch is ready to record")
                .font(.subheadline)
                .foregroundColor(.gray)

            Button(action: startWatchRecording) {
                HStack {
                    Image(systemName: "record.circle")
                    Text("Record from Watch")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
        }
    }

    private var watchNotReachableView: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundColor(.orange)

            Text("Watch not reachable")
                .font(.subheadline)
                .foregroundColor(.gray)

            Text("Make sure your Apple Watch is nearby and unlocked")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 8)
    }

    private var noPairedWatchView: some View {
        VStack(spacing: 8) {
            Image(systemName: "applewatch.slash")
                .font(.title2)
                .foregroundColor(.gray)

            Text("No Apple Watch paired")
                .font(.subheadline)
                .foregroundColor(.gray)

            Text("Pair an Apple Watch to record audio remotely")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.7))
        }
        .padding(.vertical, 8)
    }

    private func startWatchRecording() {
        connectivityManager.clearBuffer()
        connectivityManager.requestWatchStartRecording()
        isRecordingFromWatch = true
    }

    private func stopWatchRecording() {
        connectivityManager.requestWatchStopRecording()
        isRecordingFromWatch = false
    }

    private func useWatchRecording() {
        stopWatchRecording()
        let samples = connectivityManager.getAccumulatedSamples()
        if !samples.isEmpty {
            onUseWatchRecording(samples)
        }
    }
}

/// Connection status badge
struct ConnectionStatusBadge: View {
    let isReachable: Bool
    let isPaired: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            Text(statusText)
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(statusColor.opacity(0.2))
        .clipShape(Capsule())
    }

    private var statusColor: Color {
        if isReachable { return .green }
        if isPaired { return .orange }
        return .gray
    }

    private var statusText: String {
        if isReachable { return "Connected" }
        if isPaired { return "Paired" }
        return "Not Paired"
    }
}

#Preview {
    WatchConnectionView(
        connectivityManager: WatchConnectivityManager.shared,
        audioManager: AudioManager(),
        onUseWatchRecording: { _ in }
    )
    .padding()
    .background(Color(white: 0.1))
}
