//
//  WatchAudioManager.swift
//  AudioCleanCheck Watch App
//
//  Manages audio recording and streaming on watchOS
//

import Foundation
import AVFoundation
import WatchConnectivity
import Combine

@MainActor
class WatchAudioManager: NSObject, ObservableObject {
    // MARK: - Published Properties
    @Published var isRecording: Bool = false
    @Published var isStreaming: Bool = false
    @Published var isConnected: Bool = false
    @Published var audioLevel: Float = -60
    @Published var permissionGranted: Bool = false

    var normalizedLevel: Double {
        // Convert -60..0 dB to 0..1
        Double(max(0, min(1, (audioLevel + 60) / 60)))
    }

    // MARK: - Audio Engine
    private var audioEngine: AVAudioEngine?
    private let bufferSize: AVAudioFrameCount = 4096

    // MARK: - WatchConnectivity
    private var session: WCSession?

    override init() {
        super.init()

        setupWatchConnectivity()

        Task {
            await checkPermission()
        }
    }

    // MARK: - Setup

    private func setupWatchConnectivity() {
        if WCSession.isSupported() {
            session = WCSession.default
            session?.delegate = self
            session?.activate()
        }
    }

    func checkPermission() async {
        let session = AVAudioSession.sharedInstance()

        switch session.recordPermission {
        case .granted:
            permissionGranted = true
            setupAudioEngine()
        case .undetermined:
            session.requestRecordPermission { [weak self] granted in
                Task { @MainActor in
                    self?.permissionGranted = granted
                    if granted {
                        self?.setupAudioEngine()
                    }
                }
            }
        default:
            permissionGranted = false
        }
    }

    private func setupAudioEngine() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [])
            try session.setActive(true)

            audioEngine = AVAudioEngine()
        } catch {
            print("Failed to setup audio session: \(error)")
        }
    }

    // MARK: - Recording Control

    func startRecording() {
        guard permissionGranted, let engine = audioEngine else { return }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: format) { [weak self] buffer, time in
            Task { @MainActor in
                self?.processBuffer(buffer)
            }
        }

        do {
            try engine.start()
            isRecording = true
            isStreaming = session?.isReachable ?? false

            // Notify iPhone
            sendMessage(["command": "recordingStarted"])
        } catch {
            print("Failed to start audio engine: \(error)")
        }
    }

    func stopRecording() {
        guard let engine = audioEngine else { return }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()

        isRecording = false
        isStreaming = false

        // Notify iPhone
        sendMessage(["command": "recordingStopped"])
    }

    // MARK: - Audio Processing

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }

        let frameLength = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameLength))

        // Calculate level (clamp to -96 dB minimum)
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
        audioLevel = max(20 * log10(max(rms, 1e-10)), -96)

        // Stream to iPhone if connected
        if let session = session, session.isReachable {
            sendAudioData(samples)
            isStreaming = true
        } else {
            isStreaming = false
        }
    }

    // MARK: - WatchConnectivity Sending

    private func sendMessage(_ message: [String: Any]) {
        guard let session = session, session.isReachable else { return }

        session.sendMessage(message, replyHandler: nil) { error in
            print("Failed to send message: \(error)")
        }
    }

    private func sendAudioData(_ samples: [Float]) {
        guard let session = session, session.isReachable else { return }

        // Convert Float array to Data
        let data = samples.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }

        session.sendMessageData(data, replyHandler: nil) { error in
            print("Failed to send audio data: \(error)")
        }
    }
}

// MARK: - WCSessionDelegate
extension WatchAudioManager: WCSessionDelegate {

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.isConnected = session.isReachable
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.isConnected = session.isReachable
            if !session.isReachable {
                self.isStreaming = false
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        Task { @MainActor in
            self.handleMessage(message)
        }
    }

    @MainActor
    private func handleMessage(_ message: [String: Any]) {
        if let command = message["command"] as? String {
            switch command {
            case "startRecording":
                startRecording()
            case "stopRecording":
                stopRecording()
            default:
                break
            }
        }
    }
}

// MARK: - vDSP
import Accelerate
