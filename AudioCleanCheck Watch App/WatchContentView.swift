//
//  WatchContentView.swift
//  AudioCleanCheck Watch App
//
//  Main content view for watchOS
//

import SwiftUI

struct WatchContentView: View {
    @StateObject private var audioManager = WatchAudioManager()

    var body: some View {
        VStack(spacing: 12) {
            // Connection status
            HStack {
                Circle()
                    .fill(audioManager.isConnected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)

                Text(audioManager.isConnected ? "Connected" : "Not Connected")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }

            Spacer()

            // Level indicator
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 8)
                    .frame(width: 100, height: 100)

                Circle()
                    .trim(from: 0, to: audioManager.normalizedLevel)
                    .stroke(levelColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.1), value: audioManager.normalizedLevel)

                VStack(spacing: 2) {
                    Image(systemName: audioManager.isRecording ? "waveform" : "mic.fill")
                        .font(.title2)
                        .foregroundColor(audioManager.isRecording ? .red : .cyan)

                    Text(audioManager.isRecording ? "REC" : "READY")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
            }

            Spacer()

            // Record button
            Button(action: toggleRecording) {
                HStack {
                    Image(systemName: audioManager.isRecording ? "stop.fill" : "record.circle")
                    Text(audioManager.isRecording ? "Stop" : "Record")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(audioManager.isRecording ? .red : .cyan)
            .disabled(!audioManager.permissionGranted)

            // Status text
            if !audioManager.permissionGranted {
                Text("Mic access required")
                    .font(.caption2)
                    .foregroundColor(.orange)
            } else if audioManager.isStreaming {
                HStack {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                    Text("Streaming to iPhone")
                }
                .font(.caption2)
                .foregroundColor(.green)
            }
        }
        .padding()
    }

    private var levelColor: Color {
        if audioManager.audioLevel > -12 {
            return .red
        } else if audioManager.audioLevel > -24 {
            return .yellow
        } else {
            return .cyan
        }
    }

    private func toggleRecording() {
        if audioManager.isRecording {
            audioManager.stopRecording()
        } else {
            audioManager.startRecording()
        }
    }
}

#Preview {
    WatchContentView()
}
