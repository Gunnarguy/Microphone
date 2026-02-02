//
//  RecordingControlsView.swift
//  Microphone
//
//  Before/After recording controls and progress display
//

import SwiftUI

/// Main recording controls for before/after snapshots
struct RecordingControlsView: View {
    @ObservedObject var audioManager: AudioManager
    let beforeSnapshot: AudioSnapshot?
    let afterSnapshot: AudioSnapshot?
    let onRecordBefore: () -> Void
    let onRecordAfter: () -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            // Recording progress
            if case .recording(let type) = audioManager.recordingState {
                RecordingProgressView(
                    progress: audioManager.recordingProgress,
                    type: type
                )
            }

            // Control buttons
            HStack(spacing: 20) {
                // Before button
                SnapshotButton(
                    title: "Before",
                    subtitle: beforeSnapshot != nil ? "Recorded ✓" : "Record",
                    iconName: "1.circle.fill",
                    color: .orange,
                    isRecording: isRecordingBefore,
                    hasSnapshot: beforeSnapshot != nil,
                    isDisabled: !canRecordBefore,
                    action: onRecordBefore
                )

                // After button
                SnapshotButton(
                    title: "After",
                    subtitle: afterSnapshot != nil ? "Recorded ✓" : "Record",
                    iconName: "2.circle.fill",
                    color: .cyan,
                    isRecording: isRecordingAfter,
                    hasSnapshot: afterSnapshot != nil,
                    isDisabled: !canRecordAfter,
                    action: onRecordAfter
                )
            }

            // Clear button
            if beforeSnapshot != nil || afterSnapshot != nil {
                Button(action: onClear) {
                    HStack {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Clear & Restart")
                    }
                    .font(.caption)
                    .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }

            // Instructions
            InstructionsView(
                hasBeforeSnapshot: beforeSnapshot != nil,
                hasAfterSnapshot: afterSnapshot != nil
            )
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var isRecordingBefore: Bool {
        if case .recording(.before) = audioManager.recordingState { return true }
        return false
    }

    private var isRecordingAfter: Bool {
        if case .recording(.after) = audioManager.recordingState { return true }
        return false
    }

    private var canRecordBefore: Bool {
        audioManager.recordingState == .idle
    }

    private var canRecordAfter: Bool {
        audioManager.recordingState == .idle && beforeSnapshot != nil
    }
}

/// Individual snapshot recording button
struct SnapshotButton: View {
    let title: String
    let subtitle: String
    let iconName: String
    let color: Color
    let isRecording: Bool
    let hasSnapshot: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(buttonColor.opacity(0.2))
                        .frame(width: 60, height: 60)

                    if isRecording {
                        // Recording animation
                        Circle()
                            .stroke(color, lineWidth: 3)
                            .frame(width: 60, height: 60)
                            .scaleEffect(1.2)
                            .opacity(0.5)

                        Image(systemName: "waveform")
                            .font(.title2)
                            .foregroundColor(color)
                    } else if hasSnapshot {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title)
                            .foregroundColor(.green)
                    } else {
                        Image(systemName: iconName)
                            .font(.title2)
                            .foregroundColor(buttonColor)
                    }
                }

                Text(title)
                    .font(.headline)
                    .foregroundColor(.white)

                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(buttonColor.opacity(isDisabled ? 0.1 : 0.15))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(buttonColor.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
    }

    private var buttonColor: Color {
        isDisabled ? .gray : color
    }
}

/// Recording progress indicator
struct RecordingProgressView: View {
    let progress: Float
    let type: SnapshotType

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "mic.fill")
                    .foregroundColor(.red)

                Text("Recording \(type.rawValue)...")
                    .font(.subheadline)
                    .foregroundColor(.white)

                Spacer()

                Text("\(Int(progress * 100))%")
                    .font(.caption)
                    .foregroundColor(.gray)
            }

            ProgressView(value: Double(progress))
                .progressViewStyle(.linear)
                .accentColor(type == .before ? .orange : .cyan)
        }
        .padding()
        .background(Color.red.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Instructions for the user
struct InstructionsView: View {
    let hasBeforeSnapshot: Bool
    let hasAfterSnapshot: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !hasBeforeSnapshot {
                InstructionRow(
                    step: 1,
                    text: "Play a test signal and record 'Before' snapshot",
                    isActive: true
                )
            } else if !hasAfterSnapshot {
                InstructionRow(
                    step: 2,
                    text: "Clean your device port/microphone",
                    isActive: true
                )
                InstructionRow(
                    step: 3,
                    text: "Record 'After' snapshot to compare",
                    isActive: true
                )
            } else {
                InstructionRow(
                    step: 4,
                    text: "Review your results above!",
                    isActive: true,
                    isComplete: true
                )
            }
        }
        .padding(.top, 8)
    }
}

struct InstructionRow: View {
    let step: Int
    let text: String
    let isActive: Bool
    var isComplete: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            if isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            } else {
                Text("\(step)")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(isActive ? .black : .gray)
                    .frame(width: 18, height: 18)
                    .background(isActive ? Color.cyan : Color.gray.opacity(0.3))
                    .clipShape(Circle())
            }

            Text(text)
                .font(.caption)
                .foregroundColor(isActive ? .gray : .gray.opacity(0.5))
        }
    }
}

#Preview {
    RecordingControlsView(
        audioManager: AudioManager(),
        beforeSnapshot: nil,
        afterSnapshot: nil,
        onRecordBefore: {},
        onRecordAfter: {},
        onClear: {}
    )
    .padding()
    .background(Color(white: 0.1))
}
