//
//  AudioAnalyzer.swift
//  Microphone
//
//  Audio analysis engine using Accelerate framework for FFT and DSP operations
//

import Foundation
import Accelerate
import AVFoundation
import Combine

/// Frequency band definitions for audio analysis
struct FrequencyBands: Equatable {
    var subBass: Float = -80      // 20-60 Hz
    var bass: Float = -80         // 60-250 Hz
    var lowMids: Float = -80      // 250-500 Hz
    var mids: Float = -80         // 500-2000 Hz
    var highMids: Float = -80     // 2000-4000 Hz
    var presence: Float = -80     // 4000-6000 Hz
    var brilliance: Float = -80   // 6000-20000 Hz

    static let bandNames = ["Sub-Bass", "Bass", "Low-Mids", "Mids", "High-Mids", "Presence", "Brilliance"]
    static let bandRanges = ["20-60Hz", "60-250Hz", "250-500Hz", "500-2kHz", "2-4kHz", "4-6kHz", "6-20kHz"]

    var asArray: [Float] {
        [subBass, bass, lowMids, mids, highMids, presence, brilliance]
    }

    var asDictionary: [String: Float] {
        [
            "subBass": subBass,
            "bass": bass,
            "lowMids": lowMids,
            "mids": mids,
            "highMids": highMids,
            "presence": presence,
            "brilliance": brilliance
        ]
    }

    /// How balanced the frequency response is (0 = perfectly flat, higher = more uneven)
    var flatnessDeviation: Float {
        let arr = asArray
        let mean = arr.reduce(0, +) / Float(arr.count)
        let variance = arr.map { pow($0 - mean, 2) }.reduce(0, +) / Float(arr.count)
        return sqrt(variance)
    }

    /// Ratio of low frequencies to high frequencies
    var lowHighRatio: Float {
        let lowAvg = (subBass + bass + lowMids) / 3
        let highAvg = (highMids + presence + brilliance) / 3
        return lowAvg - highAvg
    }
}

/// Comprehensive audio metrics - FULL EXPOSURE of all audio parameters
struct AudioMetrics: Equatable {
    // MARK: - Level Metrics
    var rmsDB: Float = -60              // RMS level in dB (average loudness)
    var peakDB: Float = -60             // Peak level in dB (loudest sample)
    var truePeakDB: Float = -60         // Inter-sample true peak (for digital clipping detection)
    var lufsShortTerm: Float = -60      // Short-term loudness (LUFS/LKFS standard)
    var dynamicRange: Float = 0         // Difference between peak and RMS
    var crestFactor: Float = 0          // Peak to RMS ratio (transient indicator)

    // MARK: - A-Weighted Measurements (Industry Standard)
    var rmsDbA: Float = -60             // A-weighted RMS (human ear response)
    var noiseFloorDbA: Float = -96      // A-weighted noise floor (professional spec)

    // MARK: - Spectral Metrics
    var spectralCentroid: Float = 0     // "Brightness" - center of mass of spectrum (Hz)
    var spectralSpread: Float = 0       // How spread out the frequencies are (Hz)
    var spectralRolloff: Float = 0      // Frequency below which 85% of energy exists (Hz)
    var spectralFlux: Float = 0         // Rate of spectral change (movement/activity)
    var spectralFlatness: Float = 0     // How noise-like vs tonal (0=tonal, 1=noise)
    var spectralSlope: Float = 0        // Overall tilt of spectrum (negative = more bass)
    var spectralKurtosis: Float = 0     // Peakiness of spectrum distribution

    // MARK: - Pitch & Harmonic Metrics
    var fundamentalFreq: Float = 0      // Detected fundamental frequency (Hz)
    var harmonicRatio: Float = 0        // Ratio of harmonic to inharmonic content
    var thd: Float = 0                  // Total Harmonic Distortion %
    var inharmonicity: Float = 0        // Deviation from perfect harmonics

    // MARK: - Distortion Metrics (Professional)
    var thdPlusN: Float = 0             // THD+N (distortion including noise)
    var imd: Float = 0                  // Intermodulation Distortion %
    var clippingRatio: Float = 0        // Percentage of samples near clipping

    // MARK: - Temporal Metrics
    var zeroCrossingRate: Float = 0     // Zero crossings per second (texture indicator)
    var attackTime: Float = 0           // Estimated attack time (ms)
    var decayTime: Float = 0            // Estimated decay time (ms)
    var temporalCentroid: Float = 0     // When energy is concentrated in time

    // MARK: - Noise & Quality Metrics
    var noiseFloorDB: Float = -96       // Estimated noise floor
    var snr: Float = 0                  // Signal to Noise Ratio (dB)
    var clarityScore: Float = 0         // Overall clarity (0-100)
    var qualityScore: Float = 0         // Overall quality assessment (0-100)

    // MARK: - Professional Mic Specs
    var equivalentInputNoise: Float = 0 // EIN (dBA) - industry standard
    var maxSPLBeforeClip: Float = 0     // Estimated max SPL handling
    var selfNoiseDB: Float = -96        // Mic self-noise estimate

    // MARK: - Frequency Bands
    var bands: FrequencyBands = FrequencyBands()

    // MARK: - Waveform Statistics
    var waveformPeakPositive: Float = 0
    var waveformPeakNegative: Float = 0
    var dcOffset: Float = 0             // DC bias in the signal
    var samplesPeakCount: Int = 0       // Number of samples at/near peak (clipping indicator)
}

/// Real-time audio analyzer using vDSP FFT
@MainActor
class AudioAnalyzer: ObservableObject {
    // MARK: - Published Properties
    @Published var spectrum: [Float] = []
    @Published var smoothedSpectrum: [Float] = []
    @Published var metrics: AudioMetrics = AudioMetrics()
    @Published var isAnalyzing: Bool = false
    @Published var waveform: [Float] = []           // Raw waveform for oscilloscope
    @Published var spectrumHistory: [[Float]] = []  // For 3D waterfall (last N frames)

    // MARK: - FFT Configuration
    let fftSize: Int = 4096
    private var fftSetup: vDSP_DFT_Setup?
    private var window: [Float] = []
    private var sampleRate: Float = 48000

    // For temporal analysis
    private var previousSpectrum: [Float] = []
    private var previousRMS: Float = -60
    private var noiseFloorEstimate: Float = -60
    private var aWeightedNoiseFloor: Float = -60
    private let spectrumHistorySize = 60  // Keep 60 frames for waterfall

    // Smoothing factor for spectrum display (lower = faster response)
    private let smoothingFactor: Float = 0.4  // Was 0.7 - now 2x faster

    // MARK: - A-Weighting Curve (IEC 61672-1:2013)
    // Pre-calculated A-weighting coefficients for common frequencies
    // A(f) = 20*log10(Ra(f)) where Ra(f) = (12194² × f⁴) / ((f²+20.6²)(f²+12194²)√((f²+107.7²)(f²+737.9²)))
    private static let aWeightTable: [(freq: Float, weight: Float)] = [
        (10, -70.4), (12.5, -63.4), (16, -56.7), (20, -50.5), (25, -44.7),
        (31.5, -39.4), (40, -34.6), (50, -30.2), (63, -26.2), (80, -22.5),
        (100, -19.1), (125, -16.1), (160, -13.4), (200, -10.9), (250, -8.6),
        (315, -6.6), (400, -4.8), (500, -3.2), (630, -1.9), (800, -0.8),
        (1000, 0.0), (1250, 0.6), (1600, 1.0), (2000, 1.2), (2500, 1.3),
        (3150, 1.2), (4000, 1.0), (5000, 0.5), (6300, -0.1), (8000, -1.1),
        (10000, -2.5), (12500, -4.3), (16000, -6.6), (20000, -9.3)
    ]

    init() {
        setupFFT()
    }

    deinit {
        if let setup = fftSetup {
            vDSP_DFT_DestroySetup(setup)
        }
    }

    // MARK: - Setup

    private func setupFFT() {
        // Create FFT setup for the specified size
        fftSetup = vDSP_DFT_zop_CreateSetup(
            nil,
            vDSP_Length(fftSize),
            .FORWARD
        )

        // Create Hanning window for better frequency resolution
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        // Initialize spectrum arrays
        spectrum = [Float](repeating: -80, count: fftSize / 2)
        smoothedSpectrum = [Float](repeating: -80, count: fftSize / 2)
    }

    func setSampleRate(_ rate: Float) {
        sampleRate = rate
    }

    // MARK: - Analysis

    /// Process an audio buffer and update all metrics
    func analyze(buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }

        let frameLength = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameLength))

        analyze(samples: samples)
    }

    /// Process raw float samples
    func analyze(samples: [Float]) {
        guard samples.count >= fftSize else { return }

        // Take the most recent fftSize samples
        let startIndex = max(0, samples.count - fftSize)
        var inputSamples = Array(samples[startIndex..<startIndex + fftSize])

        // Apply window function
        vDSP_vmul(inputSamples, 1, window, 1, &inputSamples, 1, vDSP_Length(fftSize))

        // Perform FFT
        let newSpectrum = performFFT(on: inputSamples)

        // Smooth the spectrum for display
        if smoothedSpectrum.count == newSpectrum.count {
            for i in 0..<newSpectrum.count {
                smoothedSpectrum[i] = smoothingFactor * smoothedSpectrum[i] + (1 - smoothingFactor) * newSpectrum[i]
            }
        } else {
            smoothedSpectrum = newSpectrum
        }

        spectrum = newSpectrum

        // Store waveform for oscilloscope (downsampled)
        waveform = downsampleWaveform(inputSamples, targetSize: 256)

        // Update spectrum history for 3D waterfall
        spectrumHistory.append(newSpectrum)
        if spectrumHistory.count > spectrumHistorySize {
            spectrumHistory.removeFirst()
        }

        // Calculate ALL metrics - FULL EXPOSURE
        var newMetrics = AudioMetrics()

        // Level metrics
        newMetrics.rmsDB = calculateRMS(inputSamples)
        newMetrics.peakDB = calculatePeak(inputSamples)
        newMetrics.truePeakDB = calculateTruePeak(inputSamples)
        newMetrics.dynamicRange = newMetrics.peakDB - newMetrics.rmsDB
        newMetrics.crestFactor = newMetrics.dynamicRange

        // Waveform statistics
        let waveStats = calculateWaveformStats(inputSamples)
        newMetrics.waveformPeakPositive = waveStats.positive
        newMetrics.waveformPeakNegative = waveStats.negative
        newMetrics.dcOffset = waveStats.dcOffset
        newMetrics.samplesPeakCount = waveStats.clippingCount

        // Spectral metrics
        newMetrics.spectralCentroid = calculateSpectralCentroid(spectrum)
        newMetrics.spectralSpread = calculateSpectralSpread(spectrum, centroid: newMetrics.spectralCentroid)
        newMetrics.spectralRolloff = calculateSpectralRolloff(spectrum)
        newMetrics.spectralFlux = calculateSpectralFlux(spectrum)
        newMetrics.spectralFlatness = calculateSpectralFlatness(spectrum)
        newMetrics.spectralSlope = calculateSpectralSlope(spectrum)
        newMetrics.spectralKurtosis = calculateSpectralKurtosis(spectrum)

        // Temporal metrics
        newMetrics.zeroCrossingRate = calculateZeroCrossingRate(inputSamples)
        let temporalMetrics = calculateTemporalMetrics(inputSamples)
        newMetrics.attackTime = temporalMetrics.attack
        newMetrics.decayTime = temporalMetrics.decay
        newMetrics.temporalCentroid = temporalMetrics.centroid

        // Pitch and harmonic analysis
        let harmonicMetrics = calculateHarmonicMetrics(spectrum)
        newMetrics.fundamentalFreq = harmonicMetrics.fundamental
        newMetrics.harmonicRatio = harmonicMetrics.ratio
        newMetrics.thd = harmonicMetrics.thd
        newMetrics.inharmonicity = harmonicMetrics.inharmonicity

        // Noise and quality
        newMetrics.noiseFloorDB = updateNoiseFloorEstimate(newMetrics.rmsDB)
        newMetrics.snr = newMetrics.peakDB - newMetrics.noiseFloorDB

        // Frequency bands
        newMetrics.bands = calculateBands(spectrum)

        // A-weighted measurements (Industry Standard - IEC 61672)
        let aWeightedSpectrum = applyAWeighting(spectrum)
        newMetrics.rmsDbA = calculateRMSFromSpectrum(aWeightedSpectrum)
        newMetrics.noiseFloorDbA = updateAWeightedNoiseFloor(newMetrics.rmsDbA)

        // Professional metrics
        newMetrics.thdPlusN = calculateTHDPlusN(spectrum, fundamentalBin: binForFrequency(harmonicMetrics.fundamental))
        newMetrics.clippingRatio = Float(waveStats.clippingCount) / Float(inputSamples.count) * 100
        newMetrics.equivalentInputNoise = newMetrics.noiseFloorDbA  // EIN approximation
        newMetrics.selfNoiseDB = min(newMetrics.noiseFloorDB, noiseFloorEstimate)

        // Max SPL estimate (based on current headroom)
        newMetrics.maxSPLBeforeClip = estimateMaxSPL(currentPeak: newMetrics.peakDB)

        // Overall scores
        newMetrics.clarityScore = calculateClarityScore(newMetrics)
        newMetrics.qualityScore = calculateQualityScore(newMetrics)

        // Store for next frame comparison
        previousSpectrum = spectrum
        previousRMS = newMetrics.rmsDB

        metrics = newMetrics
        isAnalyzing = true
    }

    // MARK: - Waveform Processing

    private func downsampleWaveform(_ samples: [Float], targetSize: Int) -> [Float] {
        let step = samples.count / targetSize
        guard step > 0 else { return samples }

        var result = [Float](repeating: 0, count: targetSize)
        for i in 0..<targetSize {
            let start = i * step
            let end = min(start + step, samples.count)
            var maxVal: Float = 0
            vDSP_maxmgv(Array(samples[start..<end]), 1, &maxVal, vDSP_Length(end - start))
            result[i] = samples[start + step/2]  // Use center sample, keep sign
        }
        return result
    }

    // MARK: - FFT

    private func performFFT(on buffer: [Float]) -> [Float] {
        guard let fftSetup = fftSetup else { return [] }

        let realInput = buffer
        let imagInput = [Float](repeating: 0, count: fftSize)
        var realOutput = [Float](repeating: 0, count: fftSize)
        var imagOutput = [Float](repeating: 0, count: fftSize)

        // Perform DFT
        vDSP_DFT_Execute(fftSetup, realInput, imagInput, &realOutput, &imagOutput)

        // Calculate magnitudes (squared)
        var magnitudes = [Float](repeating: 0, count: fftSize / 2)

        realOutput.withUnsafeBufferPointer { realPtr in
            imagOutput.withUnsafeBufferPointer { imagPtr in
                var splitComplex = DSPSplitComplex(
                    realp: UnsafeMutablePointer(mutating: realPtr.baseAddress!),
                    imagp: UnsafeMutablePointer(mutating: imagPtr.baseAddress!)
                )
                vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(fftSize / 2))
            }
        }

        // Normalize by FFT size (amplitude normalization, not power)
        // This keeps magnitudes in a reasonable range relative to input amplitude
        var normFactor = 1.0 / Float(fftSize)
        vDSP_vsmul(magnitudes, 1, &normFactor, &magnitudes, 1, vDSP_Length(fftSize / 2))

        // Take square root to get amplitude (since zvmags gives squared magnitudes)
        var count = Int32(fftSize / 2)
        vvsqrtf(&magnitudes, magnitudes, &count)

        // Convert to dB scale (amplitude, so 20*log10)
        var dbMagnitudes = [Float](repeating: 0, count: fftSize / 2)
        var epsilon: Float = 1e-10  // Prevent log(0)

        // Add small value to prevent log of zero
        vDSP_vsadd(magnitudes, 1, &epsilon, &magnitudes, 1, vDSP_Length(fftSize / 2))

        // Convert to dB (amplitude reference)
        var zeroRef: Float = 1.0
        vDSP_vdbcon(magnitudes, 1, &zeroRef, &dbMagnitudes, 1, vDSP_Length(fftSize / 2), 0)

        // Clamp to reasonable range
        var minDB: Float = -96
        var maxDB: Float = 0
        vDSP_vclip(dbMagnitudes, 1, &minDB, &maxDB, &dbMagnitudes, 1, vDSP_Length(fftSize / 2))

        return dbMagnitudes
    }

    // MARK: - Metrics Calculations

    private func calculateRMS(_ buffer: [Float]) -> Float {
        var rms: Float = 0
        vDSP_rmsqv(buffer, 1, &rms, vDSP_Length(buffer.count))
        // Clamp to -96 dB (16-bit noise floor) - values below this are digital silence
        return max(20 * log10(max(rms, 1e-10)), -96)
    }

    private func calculatePeak(_ buffer: [Float]) -> Float {
        var peak: Float = 0
        vDSP_maxmgv(buffer, 1, &peak, vDSP_Length(buffer.count))
        // Clamp to -96 dB (16-bit noise floor)
        return max(20 * log10(max(peak, 1e-10)), -96)
    }

    private func calculateSpectralCentroid(_ spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        let binWidth = sampleRate / Float(fftSize)
        var weightedSum: Float = 0
        var totalMagnitude: Float = 0

        for i in 0..<spectrum.count {
            let frequency = Float(i) * binWidth
            let magnitude = pow(10, spectrum[i] / 20)  // Convert from dB
            weightedSum += frequency * magnitude
            totalMagnitude += magnitude
        }

        return totalMagnitude > 0 ? weightedSum / totalMagnitude : 0
    }

    private func calculateZeroCrossingRate(_ buffer: [Float]) -> Float {
        var crossings = 0
        for i in 1..<buffer.count {
            if (buffer[i] >= 0 && buffer[i-1] < 0) || (buffer[i] < 0 && buffer[i-1] >= 0) {
                crossings += 1
            }
        }
        return Float(crossings) * sampleRate / Float(buffer.count)
    }

    private func calculateBands(_ spectrum: [Float]) -> FrequencyBands {
        let binWidth = sampleRate / Float(fftSize)

        func bandEnergy(from: Float, to: Float) -> Float {
            let startBin = max(0, Int(from / binWidth))
            let endBin = min(Int(to / binWidth), spectrum.count - 1)
            guard startBin < endBin else { return -80 }

            var sum: Float = 0
            let bandSlice = Array(spectrum[startBin...endBin])
            vDSP_sve(bandSlice, 1, &sum, vDSP_Length(bandSlice.count))
            return sum / Float(bandSlice.count)
        }

        return FrequencyBands(
            subBass: bandEnergy(from: 20, to: 60),
            bass: bandEnergy(from: 60, to: 250),
            lowMids: bandEnergy(from: 250, to: 500),
            mids: bandEnergy(from: 500, to: 2000),
            highMids: bandEnergy(from: 2000, to: 4000),
            presence: bandEnergy(from: 4000, to: 6000),
            brilliance: bandEnergy(from: 6000, to: 20000)
        )
    }

    private func calculateClarityScore(_ bands: FrequencyBands) -> Float {
        // Clarity is primarily determined by high frequency response
        // A clean port will have stronger brilliance and presence

        let highFreqAvg = (bands.presence + bands.brilliance) / 2
        let lowFreqAvg = (bands.bass + bands.lowMids) / 2

        // Calculate ratio (higher = more clarity)
        let ratio = highFreqAvg - lowFreqAvg

        // Normalize to 0-100 scale
        // Assuming ratio ranges from -40 to +10
        let normalized = (ratio + 40) / 50 * 100
        return min(100, max(0, normalized))
    }

    private func calculateClarityScore(_ metrics: AudioMetrics) -> Float {
        // Multi-factor clarity score
        let highFreqAvg = (metrics.bands.presence + metrics.bands.brilliance) / 2
        let lowFreqAvg = (metrics.bands.bass + metrics.bands.lowMids) / 2
        let freqRatio = (highFreqAvg - lowFreqAvg + 40) / 50 * 40  // 0-40 points

        let flatnessBonus = max(0, 30 - metrics.bands.flatnessDeviation)  // 0-30 points
        let snrBonus = min(30, max(0, metrics.snr / 2))  // 0-30 points

        return min(100, max(0, freqRatio + flatnessBonus + snrBonus))
    }

    private func calculateQualityScore(_ metrics: AudioMetrics) -> Float {
        var score: Float = 0

        // SNR contribution (0-25 points)
        score += min(25, max(0, metrics.snr / 3))

        // Dynamic range contribution (0-25 points)
        score += min(25, max(0, metrics.dynamicRange * 2))

        // Frequency balance (0-25 points)
        let flatness = metrics.bands.flatnessDeviation
        score += max(0, 25 - flatness)

        // Clarity contribution (0-25 points)
        score += metrics.clarityScore / 4

        return min(100, max(0, score))
    }

    // MARK: - Advanced Spectral Analysis

    private func calculateSpectralSpread(_ spectrum: [Float], centroid: Float) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        let binWidth = sampleRate / Float(fftSize)
        var weightedVariance: Float = 0
        var totalMagnitude: Float = 0

        for i in 0..<spectrum.count {
            let frequency = Float(i) * binWidth
            let magnitude = pow(10, spectrum[i] / 20)
            let deviation = frequency - centroid
            weightedVariance += magnitude * deviation * deviation
            totalMagnitude += magnitude
        }

        return totalMagnitude > 0 ? sqrt(weightedVariance / totalMagnitude) : 0
    }

    private func calculateSpectralRolloff(_ spectrum: [Float], percentile: Float = 0.85) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        let binWidth = sampleRate / Float(fftSize)

        // Convert from dB to linear and sum
        let linearMagnitudes = spectrum.map { pow(10, $0 / 20) }
        var totalEnergy: Float = 0
        vDSP_sve(linearMagnitudes, 1, &totalEnergy, vDSP_Length(linearMagnitudes.count))

        let threshold = totalEnergy * percentile
        var cumulative: Float = 0

        for i in 0..<spectrum.count {
            cumulative += linearMagnitudes[i]
            if cumulative >= threshold {
                return Float(i) * binWidth
            }
        }

        return sampleRate / 2
    }

    private func calculateSpectralFlux(_ spectrum: [Float]) -> Float {
        guard !previousSpectrum.isEmpty && previousSpectrum.count == spectrum.count else {
            return 0
        }

        var flux: Float = 0
        for i in 0..<spectrum.count {
            let diff = spectrum[i] - previousSpectrum[i]
            flux += diff * diff
        }

        return sqrt(flux / Float(spectrum.count))
    }

    private func calculateSpectralFlatness(_ spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        // Convert from dB to linear
        let linear = spectrum.map { pow(10, $0 / 20) }

        // Geometric mean / Arithmetic mean
        var sum: Float = 0
        var logSum: Float = 0

        for val in linear {
            sum += val
            logSum += log(max(val, 1e-10))
        }

        let n = Float(linear.count)
        let arithmeticMean = sum / n
        let geometricMean = exp(logSum / n)

        return arithmeticMean > 0 ? geometricMean / arithmeticMean : 0
    }

    private func calculateSpectralSlope(_ spectrum: [Float]) -> Float {
        guard spectrum.count > 1 else { return 0 }

        let n = Float(spectrum.count)
        var sumX: Float = 0
        var sumY: Float = 0
        var sumXY: Float = 0
        var sumX2: Float = 0

        for i in 0..<spectrum.count {
            let x = Float(i)
            let y = spectrum[i]
            sumX += x
            sumY += y
            sumXY += x * y
            sumX2 += x * x
        }

        let denominator = n * sumX2 - sumX * sumX
        guard denominator != 0 else { return 0 }

        return (n * sumXY - sumX * sumY) / denominator
    }

    private func calculateSpectralKurtosis(_ spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return 0 }

        var mean: Float = 0
        vDSP_meanv(spectrum, 1, &mean, vDSP_Length(spectrum.count))

        var variance: Float = 0
        var fourthMoment: Float = 0

        for val in spectrum {
            let diff = val - mean
            variance += diff * diff
            fourthMoment += diff * diff * diff * diff
        }

        let n = Float(spectrum.count)
        variance /= n
        fourthMoment /= n

        let stdDev = sqrt(variance)
        guard stdDev > 0 else { return 0 }

        return (fourthMoment / (variance * variance)) - 3  // Excess kurtosis
    }

    // MARK: - Waveform Analysis

    private func calculateWaveformStats(_ buffer: [Float]) -> (positive: Float, negative: Float, dcOffset: Float, clippingCount: Int) {
        var maxPos: Float = 0
        var maxNeg: Float = 0
        var sum: Float = 0
        var clipping = 0

        for sample in buffer {
            if sample > maxPos { maxPos = sample }
            if sample < maxNeg { maxNeg = sample }
            sum += sample
            if abs(sample) > 0.99 { clipping += 1 }
        }

        let dc = sum / Float(buffer.count)
        return (positive: maxPos, negative: maxNeg, dcOffset: dc, clippingCount: clipping)
    }

    private func calculateTruePeak(_ buffer: [Float]) -> Float {
        // Simple oversampling approximation for true peak
        var maxPeak: Float = 0
        vDSP_maxmgv(buffer, 1, &maxPeak, vDSP_Length(buffer.count))

        // Check inter-sample peaks (simplified)
        for i in 1..<buffer.count {
            let interpolated = (buffer[i] + buffer[i-1]) / 2
            if abs(interpolated) > maxPeak {
                maxPeak = abs(interpolated)
            }
        }

        // Clamp to -96 dB (16-bit noise floor)
        return max(20 * log10(max(maxPeak, 1e-10)), -96)
    }

    // MARK: - Temporal Analysis

    private func calculateTemporalMetrics(_ buffer: [Float]) -> (attack: Float, decay: Float, centroid: Float) {
        // Calculate envelope
        let windowSize = 64
        var envelope = [Float]()

        for i in stride(from: 0, to: buffer.count - windowSize, by: windowSize) {
            var rms: Float = 0
            vDSP_rmsqv(Array(buffer[i..<i+windowSize]), 1, &rms, vDSP_Length(windowSize))
            envelope.append(rms)
        }

        guard !envelope.isEmpty else { return (0, 0, 0) }

        // Find peak position
        var peakIdx: vDSP_Length = 0
        var peakVal: Float = 0
        vDSP_maxvi(envelope, 1, &peakVal, &peakIdx, vDSP_Length(envelope.count))

        // Estimate attack (10% to 90% of peak)
        let threshold10 = peakVal * 0.1
        let threshold90 = peakVal * 0.9
        var attackStart = 0
        var attackEnd = Int(peakIdx)

        for i in 0..<Int(peakIdx) {
            if envelope[i] >= threshold10 && attackStart == 0 {
                attackStart = i
            }
            if envelope[i] >= threshold90 {
                attackEnd = i
                break
            }
        }

        let attackSamples = (attackEnd - attackStart) * windowSize
        let attackMs = Float(attackSamples) / sampleRate * 1000

        // Temporal centroid
        var weightedSum: Float = 0
        var totalEnergy: Float = 0
        for i in 0..<envelope.count {
            weightedSum += Float(i) * envelope[i]
            totalEnergy += envelope[i]
        }
        let centroidRatio = totalEnergy > 0 ? weightedSum / totalEnergy / Float(envelope.count) : 0.5

        return (attack: attackMs, decay: 0, centroid: centroidRatio)
    }

    // MARK: - Harmonic Analysis

    private func calculateHarmonicMetrics(_ spectrum: [Float]) -> (fundamental: Float, ratio: Float, thd: Float, inharmonicity: Float) {
        guard !spectrum.isEmpty else { return (0, 0, 0, 0) }

        let binWidth = sampleRate / Float(fftSize)

        // Find fundamental (strongest peak in vocal range 80-400 Hz)
        let minBin = Int(80 / binWidth)
        let maxBin = min(Int(400 / binWidth), spectrum.count - 1)

        var peakBin = minBin
        var peakVal: Float = -100

        for i in minBin...maxBin {
            if spectrum[i] > peakVal {
                peakVal = spectrum[i]
                peakBin = i
            }
        }

        let fundamental = Float(peakBin) * binWidth

        // Calculate THD (sum of harmonics vs fundamental)
        let fundamentalPower = pow(10, peakVal / 10)
        var harmonicPower: Float = 0

        for harmonic in 2...8 {
            let harmonicBin = peakBin * harmonic
            if harmonicBin < spectrum.count {
                harmonicPower += pow(10, spectrum[harmonicBin] / 10)
            }
        }

        let thd = fundamentalPower > 0 ? sqrt(harmonicPower / fundamentalPower) * 100 : 0

        // Harmonic ratio (harmonic energy vs total)
        var totalPower: Float = 0
        for val in spectrum {
            totalPower += pow(10, val / 10)
        }

        let harmonicRatio = totalPower > 0 ? (fundamentalPower + harmonicPower) / totalPower : 0

        return (fundamental: fundamental, ratio: harmonicRatio, thd: thd, inharmonicity: 0)
    }

    // MARK: - Noise Analysis

    private func updateNoiseFloorEstimate(_ currentRMS: Float) -> Float {
        // Track minimum RMS over time as noise floor estimate
        if currentRMS < noiseFloorEstimate || noiseFloorEstimate == -60 {
            noiseFloorEstimate = currentRMS
        } else {
            // Slowly drift up if we haven't seen quiet in a while
            noiseFloorEstimate = noiseFloorEstimate * 0.9999 + currentRMS * 0.0001
        }
        return noiseFloorEstimate
    }

    private func updateAWeightedNoiseFloor(_ currentDbA: Float) -> Float {
        if currentDbA < aWeightedNoiseFloor || aWeightedNoiseFloor == -60 {
            aWeightedNoiseFloor = currentDbA
        } else {
            aWeightedNoiseFloor = aWeightedNoiseFloor * 0.9999 + currentDbA * 0.0001
        }
        return aWeightedNoiseFloor
    }

    // MARK: - A-Weighting (IEC 61672 Standard)

    /// Apply A-weighting curve to spectrum (mimics human ear frequency response)
    private func applyAWeighting(_ spectrum: [Float]) -> [Float] {
        guard !spectrum.isEmpty else { return spectrum }

        var weighted = [Float](repeating: -96, count: spectrum.count)
        let binWidth = sampleRate / Float(fftSize)

        for i in 0..<spectrum.count {
            let freq = Float(i) * binWidth
            let aWeight = aWeightingForFrequency(freq)
            weighted[i] = spectrum[i] + aWeight
        }

        return weighted
    }

    /// Get A-weighting coefficient for a specific frequency
    /// Based on IEC 61672-1:2013 standard
    private func aWeightingForFrequency(_ freq: Float) -> Float {
        guard freq > 0 else { return -100 }

        // A-weighting formula: Ra(f) = 12194² × f⁴ / ((f²+20.6²)(f²+12194²)√((f²+107.7²)(f²+737.9²)))
        let f2 = freq * freq
        let numerator = pow(12194.0, 2) * pow(freq, 4)
        let d1 = f2 + pow(20.6, 2)
        let d2 = sqrt((f2 + pow(107.7, 2)) * (f2 + pow(737.9, 2)))
        let d3 = f2 + pow(12194.0, 2)
        let denominator = d1 * d2 * d3

        guard denominator > 0 else { return -100 }

        let ra = Float(numerator / denominator)
        let aWeight = 20 * log10(ra) + 2.0  // +2dB correction factor

        return max(-100, min(20, aWeight))
    }

    /// Calculate RMS from A-weighted spectrum
    private func calculateRMSFromSpectrum(_ spectrum: [Float]) -> Float {
        guard !spectrum.isEmpty else { return -96 }

        // Sum power across all bins
        var totalPower: Float = 0
        for val in spectrum {
            totalPower += pow(10, val / 10)
        }

        return 10 * log10(max(totalPower / Float(spectrum.count), 1e-10))
    }

    // MARK: - Professional Metrics

    /// Calculate THD+N (Total Harmonic Distortion plus Noise)
    private func calculateTHDPlusN(_ spectrum: [Float], fundamentalBin: Int) -> Float {
        guard fundamentalBin > 0 && fundamentalBin < spectrum.count else { return 0 }

        // Fundamental power
        let fundamentalPower = pow(10, spectrum[fundamentalBin] / 10)

        // Total power (entire spectrum)
        var totalPower: Float = 0
        for val in spectrum {
            totalPower += pow(10, val / 10)
        }

        // THD+N = sqrt((total - fundamental) / total) * 100
        let noisePlusDistortion = totalPower - fundamentalPower
        guard totalPower > 0 else { return 0 }

        return sqrt(max(0, noisePlusDistortion) / totalPower) * 100
    }

    /// Estimate maximum SPL the mic can handle before clipping
    private func estimateMaxSPL(currentPeak: Float) -> Float {
        // iPhone mics typically handle ~120 dB SPL
        // Headroom = 0 dBFS - currentPeak
        let headroom = -currentPeak

        // Typical iPhone mic sensitivity: -26 dBFS at 94 dB SPL
        // So max SPL ≈ 94 + headroom + 26
        return 94 + headroom + 26
    }

    // MARK: - Frequency Helpers

    /// Get frequency for a given bin index
    func frequencyForBin(_ bin: Int) -> Float {
        return Float(bin) * sampleRate / Float(fftSize)
    }

    /// Get bin index for a given frequency
    func binForFrequency(_ frequency: Float) -> Int {
        return Int(frequency * Float(fftSize) / sampleRate)
    }
}
