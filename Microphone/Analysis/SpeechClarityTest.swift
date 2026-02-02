//
//  SpeechClarityTest.swift
//  Microphone
//
//  Uses Apple's Speech framework to measure recognition accuracy before/after cleaning
//

import Foundation
import Speech
import AVFoundation
import Combine

/// Result of a speech clarity test
struct SpeechClarityResult: Codable {
    let phrase: String              // Original phrase spoken
    let recognizedText: String      // What was recognized
    let accuracy: Float             // 0-100 match percentage
    let confidence: Float           // Recognition confidence
    let wordAccuracy: Float         // Word-level accuracy
    let processingTime: TimeInterval
    let timestamp: Date
}

/// Tests microphone clarity using speech recognition
@MainActor
class SpeechClarityTest: ObservableObject {
    // MARK: - Published Properties
    @Published var isListening = false
    @Published var currentPhrase: String = ""
    @Published var recognizedText: String = ""
    @Published var accuracy: Float = 0
    @Published var isAuthorized = false
    @Published var errorMessage: String?

    // MARK: - Speech Recognition
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine: AVAudioEngine?

    // MARK: - Test Phrases
    static let testPhrases: [String] = [
        "The quick brown fox jumps over the lazy dog",
        "She sells seashells by the seashore",
        "How much wood would a woodchuck chuck",
        "Peter Piper picked a peck of pickled peppers",
        "Buffalo buffalo Buffalo buffalo buffalo buffalo Buffalo buffalo",
        "The sixth sick sheik's sixth sheep's sick",
        "Sibilant sounds test the highest frequencies"
    ]

    // High-frequency consonant test phrases
    static let sibilantPhrases: [String] = [
        "Sixty-six sick chicks sat on six slim sticks",
        "Fresh French fried fish",
        "Thistle sifter sifted thistles",
        "Swiss wristwatch",
        "The seething sea ceaseth seething"
    ]

    init() {
        Task {
            await checkAuthorization()
        }
    }

    // MARK: - Authorization

    func checkAuthorization() async {
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

        guard speechRecognizer?.isAvailable == true else {
            errorMessage = "Speech recognition is not available on this device"
            return
        }

        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        switch status {
        case .authorized:
            isAuthorized = true
        case .denied:
            errorMessage = "Speech recognition permission denied"
        case .restricted:
            errorMessage = "Speech recognition is restricted on this device"
        case .notDetermined:
            errorMessage = "Speech recognition permission not determined"
        @unknown default:
            errorMessage = "Unknown authorization status"
        }
    }

    // MARK: - Testing

    /// Start a speech clarity test
    func startTest(phrase: String? = nil) {
        guard isAuthorized else {
            errorMessage = "Speech recognition not authorized"
            return
        }

        // Select a phrase
        currentPhrase = phrase ?? Self.testPhrases.randomElement() ?? Self.testPhrases[0]
        recognizedText = ""
        accuracy = 0
        errorMessage = nil

        // Start listening
        startListening()
    }

    /// Start a high-frequency sibilant test
    func startSibilantTest() {
        currentPhrase = Self.sibilantPhrases.randomElement() ?? Self.sibilantPhrases[0]
        startTest(phrase: currentPhrase)
    }

    private func startListening() {
        // Stop any existing recognition
        stopListening()

        audioEngine = AVAudioEngine()
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()

        guard let audioEngine = audioEngine,
              let recognitionRequest = recognitionRequest,
              let speechRecognizer = speechRecognizer else {
            errorMessage = "Failed to initialize speech recognition"
            return
        }

        recognitionRequest.shouldReportPartialResults = true
        recognitionRequest.requiresOnDeviceRecognition = false

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            Task { @MainActor in
                guard let self = self else { return }

                if let error = error {
                    self.errorMessage = error.localizedDescription
                    self.stopListening()
                    return
                }

                if let result = result {
                    self.recognizedText = result.bestTranscription.formattedString
                    self.accuracy = self.calculateAccuracy(
                        expected: self.currentPhrase,
                        recognized: self.recognizedText
                    )

                    if result.isFinal {
                        self.stopListening()
                    }
                }
            }
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
        } catch {
            errorMessage = "Failed to start audio engine: \(error.localizedDescription)"
        }
    }

    func stopListening() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
    }

    // MARK: - Accuracy Calculation

    private func calculateAccuracy(expected: String, recognized: String) -> Float {
        let expectedWords = normalizeText(expected).components(separatedBy: " ")
        let recognizedWords = normalizeText(recognized).components(separatedBy: " ")

        guard !expectedWords.isEmpty else { return 0 }

        // Levenshtein-style matching at word level
        var matchedWords = 0
        var recognizedSet = Set(recognizedWords)

        for word in expectedWords {
            if recognizedSet.contains(word) {
                matchedWords += 1
                recognizedSet.remove(word)
            } else {
                // Check for close matches (fuzzy matching)
                for recWord in recognizedSet {
                    if isSimilar(word, recWord) {
                        matchedWords += 1
                        recognizedSet.remove(recWord)
                        break
                    }
                }
            }
        }

        let accuracy = Float(matchedWords) / Float(expectedWords.count) * 100
        return min(100, accuracy)
    }

    private func normalizeText(_ text: String) -> String {
        return text
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9 ]", with: "", options: .regularExpression)
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private func isSimilar(_ a: String, _ b: String) -> Bool {
        // Simple similarity check - if edit distance is <= 2
        let distance = levenshteinDistance(a, b)
        let maxLen = max(a.count, b.count)
        return maxLen > 0 && Float(distance) / Float(maxLen) < 0.4
    }

    private func levenshteinDistance(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)

        var dist = [[Int]](repeating: [Int](repeating: 0, count: bChars.count + 1), count: aChars.count + 1)

        for i in 0...aChars.count { dist[i][0] = i }
        for j in 0...bChars.count { dist[0][j] = j }

        for i in 1...aChars.count {
            for j in 1...bChars.count {
                if aChars[i-1] == bChars[j-1] {
                    dist[i][j] = dist[i-1][j-1]
                } else {
                    dist[i][j] = min(dist[i-1][j] + 1, dist[i][j-1] + 1, dist[i-1][j-1] + 1)
                }
            }
        }

        return dist[aChars.count][bChars.count]
    }

    /// Generate a full clarity result
    func generateResult() -> SpeechClarityResult {
        return SpeechClarityResult(
            phrase: currentPhrase,
            recognizedText: recognizedText,
            accuracy: accuracy,
            confidence: 0,  // Would need to extract from recognition result
            wordAccuracy: accuracy,
            processingTime: 0,
            timestamp: Date()
        )
    }

    /// Compare before and after clarity
    static func compare(before: SpeechClarityResult, after: SpeechClarityResult) -> Float {
        return after.accuracy - before.accuracy
    }
}
