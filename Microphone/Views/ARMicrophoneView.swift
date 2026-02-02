//
//  ARMicrophoneView.swift
//  Microphone
//
//  AR visualization showing audio levels in augmented reality
//

import SwiftUI
import ARKit
import RealityKit
import Combine
import Accelerate
import AVFoundation

#if !targetEnvironment(simulator)

struct ARMicrophoneView: View {
    @StateObject private var arManager = ARMicrophoneManager()
    @State private var showAR = false

    var body: some View {
        VStack {
            if showAR {
                ARViewContainer(manager: arManager)
                    .ignoresSafeArea()
                    .overlay(alignment: .bottom) {
                        VStack {
                            // Level display
                            Text("\(arManager.currentLevel, specifier: "%.1f") dB")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .padding()
                                .background(.ultraThinMaterial)
                                .cornerRadius(12)

                            Button("Close AR View") {
                                showAR = false
                                arManager.stop()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.bottom, 50)
                    }
            } else {
                arPreviewView
            }
        }
    }

    private var arPreviewView: some View {
        VStack(spacing: 20) {
            Image(systemName: "arkit")
                .font(.system(size: 80))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.purple, .blue],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Text("AR Audio Visualizer")
                .font(.title.bold())

            Text("See your audio levels in augmented reality!\nPoint your camera at a flat surface.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Button {
                showAR = true
                arManager.start()
            } label: {
                Label("Start AR Experience", systemImage: "camera.fill")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(16)
            }
            .padding(.horizontal, 40)
        }
        .padding()
    }
}

struct ARViewContainer: UIViewRepresentable {
    let manager: ARMicrophoneManager

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)

        // Configure AR session
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .automatic

        arView.session.run(config)

        // Add coaching overlay
        let coachingOverlay = ARCoachingOverlayView()
        coachingOverlay.session = arView.session
        coachingOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        coachingOverlay.goal = .horizontalPlane
        arView.addSubview(coachingOverlay)

        // Setup manager with ARView
        manager.setupARView(arView)

        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}

@MainActor
class ARMicrophoneManager: NSObject, ObservableObject {
    @Published var currentLevel: Float = -60
    @Published var isRunning = false

    private var arView: ARView?
    private var audioAnchor: AnchorEntity?
    private var sphereEntity: ModelEntity?
    private var barEntities: [ModelEntity] = []

    private var audioEngine: AVAudioEngine?
    private var displayLink: CADisplayLink?

    private var magnitudes: [Float] = Array(repeating: 0, count: 12)

    func start() {
        setupAudio()
        isRunning = true
    }

    func stop() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        displayLink?.invalidate()
        isRunning = false
    }

    func setupARView(_ arView: ARView) {
        self.arView = arView

        // Create anchor for audio visualization
        let anchor = AnchorEntity(plane: .horizontal)
        self.audioAnchor = anchor

        // Create central sphere
        let sphereMesh = MeshResource.generateSphere(radius: 0.05)
        let sphereMaterial = SimpleMaterial(color: .systemBlue, isMetallic: true)
        let sphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
        sphere.position = SIMD3(0, 0.1, 0)
        self.sphereEntity = sphere
        anchor.addChild(sphere)

        // Create frequency bars around the sphere
        for i in 0..<12 {
            let angle = Float(i) * (2 * .pi / 12)
            let radius: Float = 0.15

            let boxMesh = MeshResource.generateBox(width: 0.02, height: 0.01, depth: 0.02)

            let hue = Float(i) / 12.0
            let color = UIColor(hue: CGFloat(hue), saturation: 0.8, brightness: 1.0, alpha: 1.0)
            let material = SimpleMaterial(color: color, isMetallic: false)

            let bar = ModelEntity(mesh: boxMesh, materials: [material])
            bar.position = SIMD3(
                cos(angle) * radius,
                0.1,
                sin(angle) * radius
            )

            barEntities.append(bar)
            anchor.addChild(bar)
        }

        arView.scene.addAnchor(anchor)

        // Start display link for updates
        displayLink = CADisplayLink(target: self, selector: #selector(updateVisualization))
        displayLink?.add(to: .main, forMode: .common)
    }

    private func setupAudio() {
        audioEngine = AVAudioEngine()

        guard let engine = audioEngine else { return }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.processAudio(buffer: buffer)
        }

        do {
            try engine.start()
        } catch {
            print("AR Audio engine failed: \(error)")
        }
    }

    private func processAudio(buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData, count: count))

        // Calculate RMS for level
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(count))
        let level = 20 * log10(max(rms, 1e-10))

        // Simple band analysis
        let bandSize = count / 12
        var newMagnitudes: [Float] = []

        for i in 0..<12 {
            let start = i * bandSize
            let end = min(start + bandSize, count)
            let band = Array(samples[start..<end])

            var bandRMS: Float = 0
            vDSP_rmsqv(band, 1, &bandRMS, vDSP_Length(band.count))
            let bandMag = max(0, 1 + 20 * log10(max(bandRMS, 1e-10)) / 60)
            newMagnitudes.append(bandMag)
        }

        Task { @MainActor in
            self.currentLevel = level
            self.magnitudes = newMagnitudes
        }
    }

    @objc private func updateVisualization() {
        guard isRunning else { return }

        // Animate central sphere
        let scale = 1 + (currentLevel + 60) / 60 * 0.5
        sphereEntity?.scale = SIMD3(repeating: max(0.5, min(2, scale)))

        // Animate bars
        for (i, bar) in barEntities.enumerated() {
            let magnitude = i < magnitudes.count ? magnitudes[i] : 0
            let height = max(0.01, magnitude * 0.15)

            // Scale the bar height
            bar.scale = SIMD3(1, Float(height) * 10, 1)
            bar.position.y = Float(height) / 2 + 0.05
        }
    }
}

#else

// Simulator fallback
struct ARMicrophoneView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "arkit")
                .font(.system(size: 80))
                .foregroundColor(.gray)

            Text("AR Not Available")
                .font(.title.bold())

            Text("AR features require a physical device with ARKit support.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
        }
        .padding()
    }
}

#endif

#Preview {
    ARMicrophoneView()
}
