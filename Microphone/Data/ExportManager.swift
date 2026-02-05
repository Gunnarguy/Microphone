//
//  ExportManager.swift
//  Microphone
//
//  Export test results as images, CSV, and shareable formats
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers
import Combine

// MARK: - Export Format

enum ExportFormat: String, CaseIterable {
    case image = "Image (PNG)"
    case csv = "Data (CSV)"
    case json = "Raw (JSON)"
    case pdf = "Report (PDF)"

    var fileExtension: String {
        switch self {
        case .image: return "png"
        case .csv: return "csv"
        case .json: return "json"
        case .pdf: return "pdf"
        }
    }

    var utType: UTType {
        switch self {
        case .image: return .png
        case .csv: return .commaSeparatedText
        case .json: return .json
        case .pdf: return .pdf
        }
    }
}

// MARK: - Export Data Container

/// All test data that can be exported
struct ExportableTestData: Codable {
    let exportDate: Date
    let deviceName: String
    let deviceModel: String

    // Test Results
    var noiseFloorDbA: Float?
    var sensitivityDbfs: Float?
    var frequencyResponseDb: Float?
    var thdPercent: Float?
    var snrDb: Float?
    var hfRolloffDb: Float?

    // Grades
    var noiseFloorGrade: String?
    var sensitivityGrade: String?
    var frequencyResponseGrade: String?
    var thdGrade: String?
    var snrGrade: String?
    var hfRolloffGrade: String?
    var overallGrade: String?

    // Raw spectrum data
    var spectrumData: [Float]?
    var frequencyBands: [String: Float]?

    // Reference comparison
    var referenceDeviation: Float?
    var healthPercentage: Float?

    /// Generate CSV string
    func toCSV() -> String {
        var lines: [String] = []

        lines.append("Microphone Test Results Export")
        lines.append("Date,\(ISO8601DateFormatter().string(from: exportDate))")
        lines.append("Device,\(deviceName)")
        lines.append("Model,\(deviceModel)")
        lines.append("")
        lines.append("Test,Value,Unit,Grade")

        if let v = noiseFloorDbA {
            lines.append("Noise Floor (A-weighted),\(String(format: "%.1f", v)),dBA,\(noiseFloorGrade ?? "-")")
        }
        if let v = sensitivityDbfs {
            lines.append("Sensitivity (1kHz),\(String(format: "%.1f", v)),dBFS,\(sensitivityGrade ?? "-")")
        }
        if let v = frequencyResponseDb {
            lines.append("Frequency Response,±\(String(format: "%.1f", v)),dB,\(frequencyResponseGrade ?? "-")")
        }
        if let v = thdPercent {
            lines.append("THD+N,\(String(format: "%.2f", v)),%,\(thdGrade ?? "-")")
        }
        if let v = snrDb {
            lines.append("Signal-to-Noise Ratio,\(String(format: "%.0f", v)),dB,\(snrGrade ?? "-")")
        }
        if let v = hfRolloffDb {
            lines.append("HF Response (10kHz),\(String(format: "%.1f", v)),dB,\(hfRolloffGrade ?? "-")")
        }

        lines.append("")
        lines.append("Overall Grade,\(overallGrade ?? "-")")
        if let health = healthPercentage {
            lines.append("Health Score,\(String(format: "%.0f", health))%")
        }

        // Frequency bands
        if let bands = frequencyBands {
            lines.append("")
            lines.append("Frequency Band Analysis")
            lines.append("Band,Level (dB)")
            for (band, level) in bands.sorted(by: { $0.key < $1.key }) {
                lines.append("\(band),\(String(format: "%.1f", level))")
            }
        }

        // Spectrum data
        if let spectrum = spectrumData, !spectrum.isEmpty {
            lines.append("")
            lines.append("Raw Spectrum Data")
            lines.append("Bin,Magnitude (dB)")
            for (i, val) in spectrum.enumerated() {
                lines.append("\(i),\(String(format: "%.2f", val))")
            }
        }

        return lines.joined(separator: "\n")
    }

    /// Generate JSON
    func toJSON() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(self)
    }
}

// MARK: - Export Manager

@MainActor
class ExportManager: ObservableObject {
    static let shared = ExportManager()

    @Published var isExporting = false
    @Published var lastExportURL: URL?
    @Published var exportError: String?

    /// Create exportable data from current test results
    func createExportData(
        noiseFloor: Float?,
        sensitivity: Float?,
        frequencyResponse: Float?,
        thd: Float?,
        snr: Float?,
        hfRolloff: Float?,
        spectrum: [Float]?,
        bands: FrequencyBands?
    ) -> ExportableTestData {
        var data = ExportableTestData(
            exportDate: Date(),
            deviceName: getDeviceName(),
            deviceModel: getDeviceModel()
        )

        data.noiseFloorDbA = noiseFloor
        data.sensitivityDbfs = sensitivity
        data.frequencyResponseDb = frequencyResponse
        data.thdPercent = thd
        data.snrDb = snr
        data.hfRolloffDb = hfRolloff

        // Calculate grades
        if let nf = noiseFloor {
            data.noiseFloorGrade = TestGrade.gradeNoiseFloor(dbA: nf).letter
        }
        if let thd = thd {
            data.thdGrade = TestGrade.gradeTHD(percent: thd).letter
        }
        if let snr = snr {
            data.snrGrade = TestGrade.gradeSNR(db: snr).letter
        }
        if let fr = frequencyResponse {
            data.frequencyResponseGrade = TestGrade.gradeFrequencyResponse(deviationDb: fr).letter
        }
        if let hf = hfRolloff {
            data.hfRolloffGrade = TestGrade.gradeHFRolloff(rolloffDb: hf).letter
        }

        // Overall grade
        var scores: [Float] = []
        if let nf = noiseFloor { scores.append(TestGrade.gradeNoiseFloor(dbA: nf).score) }
        if let thd = thd { scores.append(TestGrade.gradeTHD(percent: thd).score) }
        if let snr = snr { scores.append(TestGrade.gradeSNR(db: snr).score) }
        if let fr = frequencyResponse { scores.append(TestGrade.gradeFrequencyResponse(deviationDb: fr).score) }
        if let hf = hfRolloff { scores.append(TestGrade.gradeHFRolloff(rolloffDb: hf).score) }

        if !scores.isEmpty {
            let avgScore = scores.reduce(0, +) / Float(scores.count)
            data.overallGrade = TestGrade.grade(for: avgScore).letter
            data.healthPercentage = avgScore
        }

        // Spectrum
        data.spectrumData = spectrum
        data.frequencyBands = bands?.asDictionary

        return data
    }

    /// Export to CSV
    func exportCSV(_ data: ExportableTestData) -> URL? {
        let csv = data.toCSV()
        let filename = "mic_test_\(dateString()).csv"
        return saveToFile(data: csv.data(using: .utf8)!, filename: filename)
    }

    /// Export to JSON
    func exportJSON(_ data: ExportableTestData) -> URL? {
        guard let jsonData = data.toJSON() else { return nil }
        let filename = "mic_test_\(dateString()).json"
        return saveToFile(data: jsonData, filename: filename)
    }

    /// Create shareable image of results
    @MainActor
    func createResultsImage(view: some View, size: CGSize = CGSize(width: 400, height: 600)) -> UIImage? {
        #if os(iOS)
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 3.0  // Use standard 3x scale for modern devices
        return renderer.uiImage
        #else
        return nil
        #endif
    }

    // MARK: - Helpers

    private func saveToFile(data: Data, filename: String) -> URL? {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsPath.appendingPathComponent(filename)

        do {
            try data.write(to: fileURL)
            lastExportURL = fileURL
            return fileURL
        } catch {
            exportError = error.localizedDescription
            return nil
        }
    }

    private func dateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        return formatter.string(from: Date())
    }

    private func getDeviceName() -> String {
        #if os(iOS)
        return UIDevice.current.name
        #else
        return Host.current().localizedName ?? "Mac"
        #endif
    }

    private func getDeviceModel() -> String {
        #if os(iOS)
        return UIDevice.current.model
        #else
        return "Mac"
        #endif
    }
}

// MARK: - Exportable Results Card View

struct ExportableResultsCard: View {
    let data: ExportableTestData

    var body: some View {
        VStack(spacing: 16) {
            // Header
            VStack(spacing: 4) {
                Text("Microphone Test Results")
                    .font(.title2.bold())
                Text(data.deviceName)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text(data.exportDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Overall Grade
            if let grade = data.overallGrade, let health = data.healthPercentage {
                VStack(spacing: 8) {
                    Text(grade)
                        .font(.system(size: 60, weight: .bold, design: .rounded))
                        .foregroundColor(TestGrade.grade(for: health).color)
                    Text("Overall Grade")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(Int(health))% Health")
                        .font(.headline)
                }
            }

            Divider()

            // Individual Results
            VStack(spacing: 8) {
                if let nf = data.noiseFloorDbA {
                    ExportResultRow(label: "Noise Floor", value: "\(String(format: "%.1f", nf)) dBA", grade: data.noiseFloorGrade)
                }
                if let sens = data.sensitivityDbfs {
                    ExportResultRow(label: "Sensitivity", value: "\(String(format: "%.1f", sens)) dBFS", grade: data.sensitivityGrade)
                }
                if let fr = data.frequencyResponseDb {
                    ExportResultRow(label: "Freq Response", value: "±\(String(format: "%.1f", fr)) dB", grade: data.frequencyResponseGrade)
                }
                if let thd = data.thdPercent {
                    ExportResultRow(label: "THD+N", value: "\(String(format: "%.2f", thd))%", grade: data.thdGrade)
                }
                if let snr = data.snrDb {
                    ExportResultRow(label: "SNR", value: "\(String(format: "%.0f", snr)) dB", grade: data.snrGrade)
                }
                if let hf = data.hfRolloffDb {
                    ExportResultRow(label: "HF Response", value: "\(String(format: "%.1f", hf)) dB", grade: data.hfRolloffGrade)
                }
            }

            Spacer()

            Text("MicCheck Pro")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(20)
        .background(Color(.systemBackground))
    }
}

struct ExportResultRow: View {
    let label: String
    let value: String
    let grade: String?

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
            if let g = grade {
                Text(g)
                    .font(.caption.bold())
                    .foregroundColor(gradeColor(g))
                    .frame(width: 30)
            }
        }
        .font(.subheadline)
    }

    private func gradeColor(_ grade: String) -> Color {
        switch grade {
        case "A+", "A", "A-": return .green
        case "B+", "B", "B-": return .blue
        case "C+", "C", "C-": return .yellow
        case "D+", "D", "D-": return .orange
        default: return .red
        }
    }
}
