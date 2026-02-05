//
//  AudioManager.swift
//  Microphone
//
//  Central manager for audio input, recording, and real-time analysis
//

import Foundation
import AVFoundation
import Combine
import Accelerate
import QuartzCore  // For CADisplayLink

/// Recording state for the app
enum RecordingState: Equatable {
    case idle
    case recording(type: SnapshotType)
    case analyzing
}

/// Type of snapshot being recorded
enum SnapshotType: String {
    case before = "Before"
    case after = "After"
}

/// Central audio manager handling all audio I/O
@MainActor
class AudioManager: ObservableObject {
    // MARK: - Published Properties
    @Published var recordingState: RecordingState = .idle
    @Published var inputLevel: Float = -60
    @Published var isEngineRunning: Bool = false
    @Published var selectedInputDevice: String = "Default"
    @Published var availableInputDevices: [String] = []
    @Published var permissionGranted: Bool = false
    @Published var recordingProgress: Float = 0  // 0-1 during recording

    // MARK: - Live Analysis Properties (forwarded from analyzer for SwiftUI reactivity)
    @Published var liveSpectrum: [Float] = []
    @Published var liveMetrics: AudioMetrics = AudioMetrics()
    @Published var liveBands: FrequencyBands = FrequencyBands()

    // MARK: - Smoothed Display Properties (for UI - buttery smooth animations)
    @Published var smoothedLevel: Float = -60
    @Published var smoothedMetrics: AudioMetrics = AudioMetrics()
    @Published var smoothedBands: FrequencyBands = FrequencyBands()
    @Published var smoothedSpectrum: [Float] = []
    @Published var peakHold: Float = -60  // Holds peak for visual reference

    // Display update system - decoupled from audio thread for smooth 120fps updates on ProMotion
    private var displayLink: CADisplayLink?
    private var targetLevel: Float = -60
    private var targetMetrics: AudioMetrics = AudioMetrics()
    private var targetBands: FrequencyBands = FrequencyBands()
    private var targetSpectrum: [Float] = []
    private var lastDisplayLinkTimestamp: CFTimeInterval = 0

    private var peakHoldTimer: Timer?

    // Frame-rate adaptive smoothing - these are base values for 60fps
    // At 120fps, we use sqrt of these to maintain same visual smoothness
    // Lower values = faster response, higher = smoother but more latency
    private let baseLevelSmoothing: Float = 0.65      // Was 0.88 - now ~3x faster response
    private let baseMetricsSmoothing: Float = 0.70    // Was 0.90 - now ~3x faster response
    private let baseSpectrumSmoothing: Float = 0.55   // Was 0.75 - now ~2x faster response

    #if os(iOS)
    /// Maps display names to AVAudioSessionPortDescription for iOS input selection
    private var inputPortMap: [String: AVAudioSessionPortDescription] = [:]
    #endif

    // MARK: - Child Managers
    let analyzer: AudioAnalyzer
    var signalGenerator: SignalGenerator

    // MARK: - Combine
    private var analyzerCancellables = Set<AnyCancellable>()

    // MARK: - Audio Engine
    private var audioEngine: AVAudioEngine?
    private var inputNode: AVAudioInputNode?

    // MARK: - Sample Ring Buffer for Low-Latency FFT
    // Accumulates samples so FFT can run on every buffer callback with sliding window
    private var sampleRingBuffer: [Float] = []
    private let fftWindowSize = 4096  // Need this many samples for good frequency resolution

    // MARK: - Recording
    private var recordingBuffer: [Float] = []
    private var recordingStartTime: Date?
    private let recordingDuration: TimeInterval = 4.0  // 4 seconds
    private var recordingTimer: Timer?

    // MARK: - Callbacks
    var onRecordingComplete: ((SnapshotType, [Float]) -> Void)?

    // MARK: - Constants
    // Buffer size affects latency: 1024 samples @ 48kHz = 21ms latency
    // Smaller = lower latency but more CPU. 1024 is good balance for real-time viz.
    private let bufferSize: AVAudioFrameCount = 1024

    // Debounce for route changes to prevent cascading restarts
    private var lastRouteChangeTime: Date = .distantPast
    private let routeChangeDebounceInterval: TimeInterval = 0.5  // 500ms debounce
    private var isHandlingRouteChange = false
    private var setupRetryCount = 0
    private let maxSetupRetries = 3

    init() {
        self.analyzer = AudioAnalyzer()
        self.signalGenerator = SignalGenerator()

        // Forward analyzer updates to target values (not directly to display)
        setupAnalyzerBindings()

        // Start display link for smooth 60fps interpolation
        startDisplayLink()

        Task {
            await checkPermission()
        }
    }

    deinit {
        displayLink?.invalidate()
    }

    // MARK: - Display Link (up to 120fps on ProMotion displays)

    private func startDisplayLink() {
        displayLink = CADisplayLink(target: DisplayLinkTarget(self), selector: #selector(DisplayLinkTarget.update))
        // Support ProMotion displays (120Hz on iPhone 13 Pro+, iPad Pro)
        // Will fall back to 60Hz on standard displays
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        displayLink?.add(to: .main, forMode: .common)
    }

    /// Called at display refresh rate (60-120fps) to smoothly interpolate display values
    func updateDisplayValues() {
        // Calculate frame-rate adaptive smoothing factors
        // At higher frame rates, we need stronger smoothing to maintain same visual speed
        // Using pow(base, 60/actualFPS) to scale appropriately
        guard let displayLink = displayLink else { return }

        let actualFPS = 1.0 / (displayLink.targetTimestamp - displayLink.timestamp)
        let fpsRatio = Float(60.0 / max(30.0, min(120.0, actualFPS)))

        // Adjust smoothing: at 120fps, sqrt of base factor; at 60fps, base factor
        let levelFactor = pow(baseLevelSmoothing, fpsRatio)
        let metricsFactor = pow(baseMetricsSmoothing, fpsRatio)
        let spectrumFactor = pow(baseSpectrumSmoothing, fpsRatio)

        // Smooth level
        smoothedLevel = levelFactor * smoothedLevel + (1 - levelFactor) * targetLevel

        // Smooth metrics - all fields for comprehensive display
        var sm = smoothedMetrics

        // Level Metrics
        sm.rmsDB = metricsFactor * sm.rmsDB + (1 - metricsFactor) * targetMetrics.rmsDB
        sm.peakDB = metricsFactor * sm.peakDB + (1 - metricsFactor) * targetMetrics.peakDB
        sm.truePeakDB = metricsFactor * sm.truePeakDB + (1 - metricsFactor) * targetMetrics.truePeakDB
        sm.lufsShortTerm = metricsFactor * sm.lufsShortTerm + (1 - metricsFactor) * targetMetrics.lufsShortTerm
        sm.dynamicRange = metricsFactor * sm.dynamicRange + (1 - metricsFactor) * targetMetrics.dynamicRange
        sm.crestFactor = metricsFactor * sm.crestFactor + (1 - metricsFactor) * targetMetrics.crestFactor

        // Spectral Metrics
        sm.spectralCentroid = metricsFactor * sm.spectralCentroid + (1 - metricsFactor) * targetMetrics.spectralCentroid
        sm.spectralSpread = metricsFactor * sm.spectralSpread + (1 - metricsFactor) * targetMetrics.spectralSpread
        sm.spectralRolloff = metricsFactor * sm.spectralRolloff + (1 - metricsFactor) * targetMetrics.spectralRolloff
        sm.spectralFlux = metricsFactor * sm.spectralFlux + (1 - metricsFactor) * targetMetrics.spectralFlux
        sm.spectralFlatness = metricsFactor * sm.spectralFlatness + (1 - metricsFactor) * targetMetrics.spectralFlatness
        sm.spectralSlope = metricsFactor * sm.spectralSlope + (1 - metricsFactor) * targetMetrics.spectralSlope
        sm.spectralKurtosis = metricsFactor * sm.spectralKurtosis + (1 - metricsFactor) * targetMetrics.spectralKurtosis

        // Pitch/Harmonic Metrics
        sm.fundamentalFreq = metricsFactor * sm.fundamentalFreq + (1 - metricsFactor) * targetMetrics.fundamentalFreq
        sm.harmonicRatio = metricsFactor * sm.harmonicRatio + (1 - metricsFactor) * targetMetrics.harmonicRatio
        sm.thd = metricsFactor * sm.thd + (1 - metricsFactor) * targetMetrics.thd
        sm.inharmonicity = metricsFactor * sm.inharmonicity + (1 - metricsFactor) * targetMetrics.inharmonicity

        // Temporal Metrics
        sm.zeroCrossingRate = metricsFactor * sm.zeroCrossingRate + (1 - metricsFactor) * targetMetrics.zeroCrossingRate
        sm.attackTime = metricsFactor * sm.attackTime + (1 - metricsFactor) * targetMetrics.attackTime
        sm.decayTime = metricsFactor * sm.decayTime + (1 - metricsFactor) * targetMetrics.decayTime
        sm.temporalCentroid = metricsFactor * sm.temporalCentroid + (1 - metricsFactor) * targetMetrics.temporalCentroid

        // Noise/Quality Metrics
        sm.noiseFloorDB = metricsFactor * sm.noiseFloorDB + (1 - metricsFactor) * targetMetrics.noiseFloorDB
        sm.snr = metricsFactor * sm.snr + (1 - metricsFactor) * targetMetrics.snr
        sm.clarityScore = metricsFactor * sm.clarityScore + (1 - metricsFactor) * targetMetrics.clarityScore
        sm.qualityScore = metricsFactor * sm.qualityScore + (1 - metricsFactor) * targetMetrics.qualityScore

        // A-Weighted Measurements (Industry Standard)
        sm.rmsDbA = metricsFactor * sm.rmsDbA + (1 - metricsFactor) * targetMetrics.rmsDbA
        sm.noiseFloorDbA = metricsFactor * sm.noiseFloorDbA + (1 - metricsFactor) * targetMetrics.noiseFloorDbA

        // Professional Distortion Metrics
        sm.thdPlusN = metricsFactor * sm.thdPlusN + (1 - metricsFactor) * targetMetrics.thdPlusN
        sm.imd = metricsFactor * sm.imd + (1 - metricsFactor) * targetMetrics.imd
        sm.clippingRatio = metricsFactor * sm.clippingRatio + (1 - metricsFactor) * targetMetrics.clippingRatio

        // Professional Mic Specs
        sm.equivalentInputNoise = metricsFactor * sm.equivalentInputNoise + (1 - metricsFactor) * targetMetrics.equivalentInputNoise
        sm.maxSPLBeforeClip = metricsFactor * sm.maxSPLBeforeClip + (1 - metricsFactor) * targetMetrics.maxSPLBeforeClip
        sm.selfNoiseDB = metricsFactor * sm.selfNoiseDB + (1 - metricsFactor) * targetMetrics.selfNoiseDB

        // Waveform Stats
        sm.waveformPeakPositive = metricsFactor * sm.waveformPeakPositive + (1 - metricsFactor) * targetMetrics.waveformPeakPositive
        sm.waveformPeakNegative = metricsFactor * sm.waveformPeakNegative + (1 - metricsFactor) * targetMetrics.waveformPeakNegative
        sm.dcOffset = metricsFactor * sm.dcOffset + (1 - metricsFactor) * targetMetrics.dcOffset

        // Copy non-smoothable fields
        sm.bands = smoothedBands  // Bands are smoothed separately
        sm.samplesPeakCount = targetMetrics.samplesPeakCount

        smoothedMetrics = sm

        // Smooth bands
        var sb = smoothedBands
        sb.subBass = metricsFactor * sb.subBass + (1 - metricsFactor) * targetBands.subBass
        sb.bass = metricsFactor * sb.bass + (1 - metricsFactor) * targetBands.bass
        sb.lowMids = metricsFactor * sb.lowMids + (1 - metricsFactor) * targetBands.lowMids
        sb.mids = metricsFactor * sb.mids + (1 - metricsFactor) * targetBands.mids
        sb.highMids = metricsFactor * sb.highMids + (1 - metricsFactor) * targetBands.highMids
        sb.presence = metricsFactor * sb.presence + (1 - metricsFactor) * targetBands.presence
        sb.brilliance = metricsFactor * sb.brilliance + (1 - metricsFactor) * targetBands.brilliance
        smoothedBands = sb

        // Smooth spectrum (each bin independently)
        if !targetSpectrum.isEmpty {
            if smoothedSpectrum.count != targetSpectrum.count {
                smoothedSpectrum = targetSpectrum
            } else {
                for i in 0..<smoothedSpectrum.count {
                    smoothedSpectrum[i] = spectrumFactor * smoothedSpectrum[i] + (1 - spectrumFactor) * targetSpectrum[i]
                }
            }
        }
    }

    private func setupAnalyzerBindings() {
        analyzer.$spectrum
            .receive(on: DispatchQueue.main)
            .sink { [weak self] spectrum in
                self?.liveSpectrum = spectrum
                self?.targetSpectrum = spectrum  // Set target for interpolation
            }
            .store(in: &analyzerCancellables)

        analyzer.$metrics
            .receive(on: DispatchQueue.main)
            .sink { [weak self] metrics in
                guard let self = self else { return }
                self.liveMetrics = metrics
                self.liveBands = metrics.bands

                // Set targets for smooth interpolation
                self.targetLevel = self.inputLevel
                self.targetMetrics = metrics
                self.targetBands = metrics.bands

                // Update peak hold
                self.updatePeakHold()
            }
            .store(in: &analyzerCancellables)
    }

    private func updatePeakHold() {
        // Peak hold - track maximum and decay slowly
        if inputLevel > peakHold {
            peakHold = inputLevel
            // Reset decay timer
            peakHoldTimer?.invalidate()
            let capturedLevel = inputLevel
            peakHoldTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.peakHold = capturedLevel
                }
            }
        }
    }

    // MARK: - Permissions

    func checkPermission() async {
        #if os(macOS)
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            permissionGranted = true
            setupAudioEngine()
            startEngine()  // Auto-start for live feedback
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            permissionGranted = granted
            if granted {
                setupAudioEngine()
                startEngine()  // Auto-start for live feedback
            }
        default:
            permissionGranted = false
        }
        #else
        // iOS 17+
        if #available(iOS 17.0, *) {
            let status = AVAudioApplication.shared.recordPermission
            switch status {
            case .granted:
                permissionGranted = true
                setupAudioSession()
                setupAudioEngine()
                startEngine()  // Auto-start for live feedback
            case .undetermined:
                AVAudioApplication.requestRecordPermission { granted in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.permissionGranted = granted
                        if granted {
                            self.setupAudioSession()
                            self.setupAudioEngine()
                            self.startEngine()  // Auto-start for live feedback
                        }
                    }
                }
            default:
                permissionGranted = false
            }
        } else {
            // iOS < 17
            let session = AVAudioSession.sharedInstance()
            switch session.recordPermission {
            case .granted:
                permissionGranted = true
                setupAudioSession()
                setupAudioEngine()
                startEngine()  // Auto-start for live feedback
            case .undetermined:
                session.requestRecordPermission { granted in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.permissionGranted = granted
                        if granted {
                            self.setupAudioSession()
                            self.setupAudioEngine()
                            self.startEngine()  // Auto-start for live feedback
                        }
                    }
                }
            default:
                permissionGranted = false
            }
        }
        #endif
    }

    // MARK: - iOS Audio Session

    #if os(iOS)
    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // Use playAndRecord with defaultToSpeaker so test tones play through speaker
            // allowBluetoothA2DP allows Bluetooth input devices
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try session.setActive(true, options: [])

            // Listen for route changes
            NotificationCenter.default.removeObserver(self, name: AVAudioSession.routeChangeNotification, object: nil)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleRouteChange),
                name: AVAudioSession.routeChangeNotification,
                object: nil
            )

            // Listen for interruptions (phone calls, alarms, etc.)
            NotificationCenter.default.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleInterruption),
                name: AVAudioSession.interruptionNotification,
                object: nil
            )

            // Listen for media services reset (rare but catastrophic)
            NotificationCenter.default.removeObserver(self, name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleMediaServicesReset),
                name: AVAudioSession.mediaServicesWereResetNotification,
                object: nil
            )
        } catch {
            print("Failed to set up audio session: \(error)")
        }
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        Task { @MainActor [weak self] in
            guard let self = self else { return }

            switch type {
            case .began:
                // Interruption started (phone call, etc.) - pause gracefully
                print("Audio interrupted - pausing")
                self.stopEngine()

            case .ended:
                // Interruption ended - check if we should resume
                if let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                    if options.contains(.shouldResume) {
                        print("Audio interruption ended - resuming")
                        self.handleInputDeviceChange() // Full restart to be safe
                    }
                }

            @unknown default:
                break
            }
        }
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
        // Media services were reset - need complete rebuild
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            print("Media services reset - rebuilding audio")

            // Clear everything
            self.audioEngine?.stop()
            if let input = self.inputNode {
                input.removeTap(onBus: 0)
            }
            self.audioEngine = nil
            self.inputNode = nil
            self.sampleRingBuffer = []
            self.isEngineRunning = false

            // Small delay then rebuild
            try? await Task.sleep(nanoseconds: 200_000_000) // 200ms
            self.setupAudioSession()
            self.setupAudioEngine()
            self.startEngine()
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }

        Task { @MainActor [weak self] in
            guard let self = self else { return }

            // Debounce: skip if we recently handled a route change or currently handling one
            let now = Date()
            guard !self.isHandlingRouteChange,
                  now.timeIntervalSince(self.lastRouteChangeTime) > self.routeChangeDebounceInterval else {
                return
            }

            print("Audio route changed: \\(reason.rawValue)")

            switch reason {
            case .newDeviceAvailable, .oldDeviceUnavailable:
                // Physical device changed - need to restart audio engine
                self.handleInputDeviceChange()

            case .override, .routeConfigurationChange:
                // System override or config change - restart engine
                self.handleInputDeviceChange()

            case .wakeFromSleep:
                // May need to restart after wake
                self.handleInputDeviceChange()

            case .noSuitableRouteForCategory:
                // No input available - stop engine gracefully
                self.stopEngine()
                self.updateAvailableDevices()

            case .categoryChange:
                // Category change is usually triggered by our own code (setCategory)
                // Just update device list, don't restart to avoid infinite loop
                self.updateAvailableDevices()

            default:
                // For other reasons, just update the device list
                self.updateAvailableDevices()
            }
        }
    }

    /// Handle input device change by properly restarting the audio engine
    private func handleInputDeviceChange() {
        // Set debounce flags
        isHandlingRouteChange = true
        lastRouteChangeTime = Date()

        let wasRunning = isEngineRunning

        // Stop and tear down existing engine
        if isEngineRunning {
            audioEngine?.stop()
            isEngineRunning = false
        }

        // Remove existing tap to prevent issues
        if let input = inputNode {
            input.removeTap(onBus: 0)
        }

        // Clear references
        audioEngine = nil
        inputNode = nil

        // Clear ring buffer to prevent stale data
        sampleRingBuffer = []

        // Small delay to let the system settle
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000) // 200ms - give system time to settle

            // Re-setup audio session with new route
            self.setupAudioSession()

            // Setup new engine
            self.setupAudioEngine()

            // Restart if was running
            if wasRunning {
                self.startEngine()
            }

            // Update device list
            self.updateAvailableDevices()

            print("Audio engine restarted with new input: \(self.selectedInputDevice)")

            // Clear handling flag after everything is done
            self.isHandlingRouteChange = false
        }
    }

    /// Select a specific input device on iOS
    func selectInputDevice(_ deviceName: String) {
        guard let port = inputPortMap[deviceName] else { return }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setPreferredInput(port)
            selectedInputDevice = deviceName

            // Restart engine to use new input
            if isEngineRunning {
                stopEngine()
                setupAudioEngine()
                startEngine()
            }
        } catch {
            print("Failed to set preferred input: \(error)")
        }
    }
    #endif

    // MARK: - Audio Engine Setup

    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()
        guard let engine = audioEngine else { return }

        inputNode = engine.inputNode
        guard let input = inputNode else { return }

        // Get the current input format - this may have changed after device switch
        let format = input.outputFormat(forBus: 0)

        // Validate format - must have valid sample rate and channel count
        guard format.sampleRate > 0, format.channelCount > 0 else {
            print("Invalid audio format - sample rate: \(format.sampleRate), channels: \(format.channelCount)")
            // Schedule a retry after a short delay, but limit retries
            if setupRetryCount < maxSetupRetries {
                setupRetryCount += 1
                Task {
                    try? await Task.sleep(nanoseconds: 300_000_000) // 300ms
                    if !self.isEngineRunning {
                        self.setupAudioEngine()
                        self.startEngine()
                    }
                }
            } else {
                print("Max setup retries reached, giving up")
                setupRetryCount = 0
            }
            return
        }

        // Reset retry count on success
        setupRetryCount = 0

        analyzer.setSampleRate(Float(format.sampleRate))
        print("Audio format: \(format.sampleRate) Hz, \(format.channelCount) channels")

        // Install tap for audio analysis
        input.installTap(onBus: 0, bufferSize: bufferSize, format: format) { [weak self] buffer, _ in
            self?.processAudioBufferSync(buffer)
        }

        updateAvailableDevices()
    }

    // MARK: - Engine Control

    func startEngine() {
        guard let engine = audioEngine, !isEngineRunning else { return }

        do {
            #if os(iOS)
            // Ensure audio session is active before starting engine
            try AVAudioSession.sharedInstance().setActive(true, options: [])
            #endif

            try engine.start()
            isEngineRunning = true
            setupRetryCount = 0  // Reset on successful start
            print("Audio engine started successfully")
        } catch {
            print("Failed to start audio engine: \\(error)")

            // Only attempt recovery if we haven't exceeded retries
            if setupRetryCount < maxSetupRetries {
                setupRetryCount += 1
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 500ms

                    // Try rebuilding from scratch
                    if !self.isEngineRunning && !self.isHandlingRouteChange {
                        print("Attempting audio recovery (attempt \\(self.setupRetryCount))...")
                        self.setupAudioSession()
                        self.setupAudioEngine()
                        if let engine = self.audioEngine {
                            try? engine.start()
                            if engine.isRunning {
                                self.isEngineRunning = true
                                self.setupRetryCount = 0
                            }
                        }
                    }
                }
            } else {
                print("Max recovery attempts reached")
                setupRetryCount = 0
            }
        }
    }

    func stopEngine() {
        if let input = inputNode {
            input.removeTap(onBus: 0)
        }
        audioEngine?.stop()
        isEngineRunning = false
    }

    // MARK: - Audio Processing

    nonisolated private func processAudioBufferSync(_ buffer: AVAudioPCMBuffer) {
        // Called from audio thread - extract data and dispatch to main
        guard let channelData = buffer.floatChannelData else { return }
        let frameLength = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameLength))

        Task { @MainActor [weak self] in
            self?.handleSamples(samples)
        }
    }

    private func handleSamples(_ samples: [Float]) {
        // Calculate input level immediately from new samples (no latency)
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
        inputLevel = max(20 * log10(max(rms, 1e-10)), -96)

        // Append to ring buffer for sliding window FFT
        sampleRingBuffer.append(contentsOf: samples)

        // Keep only the most recent samples needed for FFT
        if sampleRingBuffer.count > fftWindowSize {
            sampleRingBuffer.removeFirst(sampleRingBuffer.count - fftWindowSize)
        }

        // Analyze with sliding window - runs on EVERY buffer callback now
        // This gives us ~47 FFT updates per second (48000/1024) instead of ~12 (48000/4096)
        if sampleRingBuffer.count >= fftWindowSize {
            analyzer.analyze(samples: sampleRingBuffer)
        }

        // If recording, accumulate samples
        if case .recording = recordingState {
            recordingBuffer.append(contentsOf: samples)

            // Update progress
            if let startTime = recordingStartTime {
                let elapsed = Date().timeIntervalSince(startTime)
                recordingProgress = Float(min(elapsed / recordingDuration, 1.0))
            }
        }
    }

    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }

        let frameLength = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameLength))

        // Update input level
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
        inputLevel = max(20 * log10(max(rms, 1e-10)), -96)

        // Analyze if engine is running
        analyzer.analyze(samples: samples)

        // If recording, accumulate samples
        if case .recording = recordingState {
            recordingBuffer.append(contentsOf: samples)

            // Update progress
            if let startTime = recordingStartTime {
                let elapsed = Date().timeIntervalSince(startTime)
                recordingProgress = Float(min(elapsed / recordingDuration, 1.0))
            }
        }
    }

    // MARK: - Recording

    func startRecording(type: SnapshotType) {
        guard case .idle = recordingState else { return }

        recordingBuffer = []
        recordingStartTime = Date()
        recordingState = .recording(type: type)
        recordingProgress = 0

        // Start engine if not running
        if !isEngineRunning {
            startEngine()
        }

        // Auto-stop after duration
        recordingTimer = Timer.scheduledTimer(withTimeInterval: recordingDuration, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor [weak self] in
                self?.stopRecording()
            }
        }
    }

    func stopRecording() {
        recordingTimer?.invalidate()
        recordingTimer = nil

        guard case .recording(let type) = recordingState else { return }

        recordingState = .analyzing

        // Process the recorded buffer
        let capturedSamples = recordingBuffer
        recordingBuffer = []
        recordingProgress = 1.0

        // Notify callback
        onRecordingComplete?(type, capturedSamples)

        // Return to idle after brief delay
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000)  // 0.5s
            recordingState = .idle
            recordingProgress = 0
        }
    }

    // MARK: - Device Management

    func updateAvailableDevices() {
        #if os(macOS)
        availableInputDevices = getInputDevices().map { $0.name }
        if let defaultDevice = availableInputDevices.first {
            selectedInputDevice = defaultDevice
        }
        #else
        // Get available inputs from AVAudioSession
        let session = AVAudioSession.sharedInstance()
        inputPortMap = [:]
        availableInputDevices = []

        if let inputs = session.availableInputs {
            for input in inputs {
                let displayName = input.portName
                inputPortMap[displayName] = input
                availableInputDevices.append(displayName)
            }
        }

        // Set current input as selected
        if let currentInput = session.currentRoute.inputs.first {
            selectedInputDevice = currentInput.portName
        } else if let firstDevice = availableInputDevices.first {
            selectedInputDevice = firstDevice
        }
        #endif
    }

    #if os(macOS)
    private func getInputDevices() -> [(id: AudioDeviceID, name: String)] {
        var devices: [(id: AudioDeviceID, name: String)] = []

        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        )

        guard status == noErr else { return devices }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)

        status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &deviceIDs
        )

        guard status == noErr else { return devices }

        for deviceID in deviceIDs {
            // Check if device has input
            var inputAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: 0
            )

            var streamSize: UInt32 = 0
            status = AudioObjectGetPropertyDataSize(deviceID, &inputAddress, 0, nil, &streamSize)

            if status == noErr && streamSize > 0 {
                // Get device name
                var nameAddress = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDeviceNameCFString,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )

                var name: Unmanaged<CFString>?
                var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)

                status = AudioObjectGetPropertyData(deviceID, &nameAddress, 0, nil, &nameSize, &name)

                if status == noErr, let cfName = name?.takeUnretainedValue() {
                    devices.append((id: deviceID, name: cfName as String))
                }
            }
        }

        return devices
    }
    #endif
}

// MARK: - Display Link Target (bridges CADisplayLink to MainActor)

/// Helper class to bridge CADisplayLink callback to AudioManager
/// CADisplayLink requires an @objc compatible target
private class DisplayLinkTarget {
    private weak var audioManager: AudioManager?

    init(_ audioManager: AudioManager) {
        self.audioManager = audioManager
    }

    @objc func update() {
        Task { @MainActor in
            self.audioManager?.updateDisplayValues()
        }
    }
}
