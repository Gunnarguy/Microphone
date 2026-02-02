//
//  NoiseClassifier.swift
//  Microphone
//
//  Uses Apple's Sound Analysis framework to classify background noise
//

import Foundation
import SoundAnalysis
import AVFoundation
import Combine

/// A detected sound classification
struct SoundClassification: Identifiable {
    let id = UUID()
    let identifier: String
    let displayName: String
    let confidence: Double
    let timestamp: Date

    var confidencePercentage: Int {
        Int(confidence * 100)
    }

    var icon: String {
        switch identifier.lowercased() {
        case let id where id.contains("speech"):
            return "person.wave.2"
        case let id where id.contains("music"):
            return "music.note"
        case let id where id.contains("noise") || id.contains("static"):
            return "waveform.path"
        case let id where id.contains("silence"):
            return "speaker.slash"
        case let id where id.contains("wind"):
            return "wind"
        case let id where id.contains("vehicle") || id.contains("car"):
            return "car"
        case let id where id.contains("dog") || id.contains("bark"):
            return "dog"
        case let id where id.contains("cat"):
            return "cat"
        case let id where id.contains("bird"):
            return "bird"
        case let id where id.contains("water"):
            return "drop"
        case let id where id.contains("keyboard") || id.contains("typing"):
            return "keyboard"
        case let id where id.contains("door"):
            return "door.left.hand.open"
        case let id where id.contains("alarm"):
            return "bell"
        case let id where id.contains("phone"):
            return "phone"
        default:
            return "waveform"
        }
    }
}

/// Classifies environmental sounds using Apple's built-in model
@MainActor
class NoiseClassifier: NSObject, ObservableObject {
    @Published var isListening = false
    @Published var currentClassifications: [SoundClassification] = []
    @Published var classificationHistory: [SoundClassification] = []
    @Published var dominantSound: SoundClassification?
    @Published var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var analyzer: SNAudioStreamAnalyzer?
    private var analysisQueue = DispatchQueue(label: "com.microphone.soundanalysis")

    private var classificationRequest: SNClassifySoundRequest?

    override init() {
        super.init()
        setupClassificationRequest()
    }

    private func setupClassificationRequest() {
        do {
            // Use Apple's built-in sound classifier
            classificationRequest = try SNClassifySoundRequest(classifierIdentifier: .version1)
            classificationRequest?.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48000)
            classificationRequest?.overlapFactor = 0.5
        } catch {
            print("Failed to create classification request: \(error)")
            errorMessage = "Sound classification not available on this device"
        }
    }

    func startListening() {
        guard !isListening else { return }
        guard let request = classificationRequest else {
            errorMessage = "Sound classification not available"
            return
        }

        audioEngine = AVAudioEngine()

        guard let engine = audioEngine else { return }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        // Create analyzer
        analyzer = SNAudioStreamAnalyzer(format: format)

        do {
            try analyzer?.add(request, withObserver: self)
        } catch {
            print("Failed to add request: \(error)")
            errorMessage = "Failed to start sound analysis"
            return
        }

        // Install tap
        let analysisQueue = self.analysisQueue
        let analyzer = self.analyzer
        inputNode.installTap(onBus: 0, bufferSize: 8192, format: format) { buffer, time in
            analysisQueue.async {
                analyzer?.analyze(buffer, atAudioFramePosition: time.sampleTime)
            }
        }

        do {
            try engine.start()
            isListening = true
            errorMessage = nil
        } catch {
            print("Failed to start audio engine: \(error)")
            errorMessage = "Failed to start audio capture"
        }
    }

    func stopListening() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        analyzer?.removeAllRequests()
        isListening = false
    }

    private func formatDisplayName(_ identifier: String) -> String {
        identifier
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}

extension NoiseClassifier: SNResultsObserving {
    nonisolated func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let classificationResult = result as? SNClassificationResult else { return }

        // Helper function for formatting (nonisolated)
        func formatName(_ identifier: String) -> String {
            identifier
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
        }

        // Get top classifications
        let topClassifications = classificationResult.classifications
            .filter { $0.confidence > 0.1 }  // Filter low confidence
            .sorted { $0.confidence > $1.confidence }
            .prefix(5)

        let classifications = topClassifications.map { classification in
            SoundClassification(
                identifier: classification.identifier,
                displayName: formatName(classification.identifier),
                confidence: classification.confidence,
                timestamp: Date()
            )
        }

        Task { @MainActor in
            self.currentClassifications = Array(classifications)

            if let top = classifications.first {
                self.dominantSound = top

                // Add to history if significantly different
                if self.classificationHistory.isEmpty ||
                   self.classificationHistory.last?.identifier != top.identifier {
                    self.classificationHistory.append(top)

                    // Keep last 50 entries
                    if self.classificationHistory.count > 50 {
                        self.classificationHistory.removeFirst()
                    }
                }
            }
        }
    }

    nonisolated func request(_ request: SNRequest, didFailWithError error: Error) {
        Task { @MainActor in
            self.errorMessage = "Classification error: \(error.localizedDescription)"
        }
    }
}
