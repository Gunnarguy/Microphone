//
//  WatchConnectivityManager.swift
//  Microphone
//
//  Manages communication between iOS and watchOS for audio streaming
//

import Foundation
import WatchConnectivity
import Combine

/// Manages WatchConnectivity session for audio streaming
class WatchConnectivityManager: NSObject, ObservableObject {
    // MARK: - Singleton
    static let shared = WatchConnectivityManager()

    // MARK: - Published Properties
    @Published var isReachable: Bool = false
    @Published var isPaired: Bool = false
    @Published var isWatchAppInstalled: Bool = false
    @Published var receivedAudioLevel: Float = -60
    @Published var isReceivingAudio: Bool = false
    @Published var lastError: String?

    // MARK: - Audio Data
    @Published var receivedSamples: [Float] = []
    private var sampleBuffer: [Float] = []
    private let maxBufferSize = 48000 * 4  // 4 seconds at 48kHz

    // MARK: - Callbacks
    var onAudioDataReceived: (([Float]) -> Void)?

    // MARK: - Session
    private var session: WCSession?

    private override init() {
        super.init()

        if WCSession.isSupported() {
            session = WCSession.default
            session?.delegate = self
            session?.activate()
        }
    }

    // MARK: - Public Methods

    /// Send a message to the paired device
    func sendMessage(_ message: [String: Any], replyHandler: (([String: Any]) -> Void)? = nil) {
        guard let session = session, session.isReachable else {
            lastError = "Watch not reachable"
            return
        }

        session.sendMessage(message, replyHandler: replyHandler) { [weak self] error in
            DispatchQueue.main.async {
                self?.lastError = error.localizedDescription
            }
        }
    }

    /// Send raw audio data to the paired device
    func sendAudioData(_ samples: [Float]) {
        guard let session = session, session.isReachable else { return }

        // Convert Float array to Data
        let data = samples.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }

        session.sendMessageData(data, replyHandler: nil) { [weak self] error in
            DispatchQueue.main.async {
                self?.lastError = error.localizedDescription
            }
        }
    }

    /// Request the watch to start recording
    func requestWatchStartRecording() {
        sendMessage(["command": "startRecording"])
    }

    /// Request the watch to stop recording
    func requestWatchStopRecording() {
        sendMessage(["command": "stopRecording"])
    }

    /// Clear received sample buffer
    func clearBuffer() {
        sampleBuffer.removeAll()
        receivedSamples.removeAll()
    }

    /// Get accumulated samples and clear buffer
    func getAccumulatedSamples() -> [Float] {
        let samples = sampleBuffer
        sampleBuffer.removeAll()
        return samples
    }
}

// MARK: - WCSessionDelegate
extension WatchConnectivityManager: WCSessionDelegate {

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            if let error = error {
                self?.lastError = error.localizedDescription
            }
            self?.updateSessionState(session)
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {
        DispatchQueue.main.async { [weak self] in
            self?.isReachable = false
        }
    }

    func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate session
        WCSession.default.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async { [weak self] in
            self?.updateSessionState(session)
        }
    }
    #endif

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { [weak self] in
            self?.isReachable = session.isReachable
        }
    }

    // Receive message data (audio samples)
    func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        // Convert Data back to Float array
        let floatCount = messageData.count / MemoryLayout<Float>.size
        var floats = [Float](repeating: 0, count: floatCount)

        _ = floats.withUnsafeMutableBufferPointer { buffer in
            messageData.copyBytes(to: buffer)
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.isReceivingAudio = true

            // Calculate level for display
            if !floats.isEmpty {
                var rms: Float = 0
                vDSP_rmsqv(floats, 1, &rms, vDSP_Length(floats.count))
                self.receivedAudioLevel = 20 * log10(max(rms, 1e-10))
            }

            // Accumulate samples
            self.sampleBuffer.append(contentsOf: floats)
            if self.sampleBuffer.count > self.maxBufferSize {
                self.sampleBuffer.removeFirst(self.sampleBuffer.count - self.maxBufferSize)
            }

            // Notify callback
            self.onAudioDataReceived?(floats)
        }
    }

    // Receive regular messages
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        DispatchQueue.main.async { [weak self] in
            self?.handleMessage(message)
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any], replyHandler: @escaping ([String : Any]) -> Void) {
        DispatchQueue.main.async { [weak self] in
            self?.handleMessage(message)
            replyHandler(["status": "received"])
        }
    }

    // MARK: - Private Methods

    private func updateSessionState(_ session: WCSession) {
        isReachable = session.isReachable
        #if os(iOS)
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
        #endif
    }

    private func handleMessage(_ message: [String: Any]) {
        if let command = message["command"] as? String {
            switch command {
            case "recordingStarted":
                isReceivingAudio = true
                clearBuffer()
            case "recordingStopped":
                isReceivingAudio = false
            case "error":
                if let errorMessage = message["message"] as? String {
                    lastError = errorMessage
                }
            default:
                break
            }
        }

        if let level = message["audioLevel"] as? Float {
            receivedAudioLevel = level
        }
    }
}

// MARK: - vDSP import
import Accelerate
