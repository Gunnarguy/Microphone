//
//  AudioVisualizerView.swift
//  Microphone
//
//  3D audio visualization using SceneKit - MAXED OUT
//

import SwiftUI
import SceneKit

#if os(iOS)
/// 3D audio visualizer using SceneKit - Enhanced with multiple visualization modes
struct AudioVisualizerView: UIViewRepresentable {
    let spectrum: [Float]
    let style: VisualizerStyle

    enum VisualizerStyle {
        case bars
        case circular
        case wave
        case terrain3D
        case particles
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = createScene()
        scnView.backgroundColor = .clear
        scnView.autoenablesDefaultLighting = false  // Custom lighting
        scnView.allowsCameraControl = false
        scnView.antialiasingMode = .multisampling4X
        scnView.isPlaying = true  // Enable continuous rendering
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        updateBars(in: uiView.scene)
    }

    private func createScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.black

        // Camera with dynamic position
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 60
        cameraNode.camera?.zNear = 0.1
        cameraNode.camera?.zFar = 100
        cameraNode.position = SCNVector3(x: 0, y: 8, z: 18)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        cameraNode.name = "camera"
        scene.rootNode.addChildNode(cameraNode)

        // Slow camera orbit animation
        let orbitNode = SCNNode()
        orbitNode.name = "cameraOrbit"
        orbitNode.addChildNode(cameraNode)
        scene.rootNode.addChildNode(orbitNode)

        let orbitAction = SCNAction.repeatForever(
            SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 30)
        )
        orbitNode.runAction(orbitAction)

        // Create 64 main bars with enhanced materials
        let barCount = 64
        let spacing: Float = 0.35
        let totalWidth = Float(barCount) * spacing
        let startX = -totalWidth / 2

        for i in 0..<barCount {
            let height: CGFloat = 0.1
            let bar = SCNBox(width: 0.25, height: height, length: 0.25, chamferRadius: 0.03)

            // Create glossy metallic material
            let material = SCNMaterial()
            let hue = CGFloat(i) / CGFloat(barCount)
            material.diffuse.contents = UIColor(hue: hue, saturation: 0.9, brightness: 1.0, alpha: 1.0)
            material.specular.contents = UIColor.white
            material.shininess = 0.8
            material.emission.contents = UIColor(hue: hue, saturation: 0.7, brightness: 0.4, alpha: 1.0)
            material.metalness.contents = 0.5
            material.roughness.contents = 0.3
            bar.materials = [material]

            let barNode = SCNNode(geometry: bar)
            barNode.name = "bar_\(i)"
            barNode.position = SCNVector3(startX + Float(i) * spacing, 0, 0)
            barNode.pivot = SCNMatrix4MakeTranslation(0, -Float(height) / 2, 0)

            scene.rootNode.addChildNode(barNode)
        }

        // Mirror floor for reflection effect
        let floor = SCNFloor()
        floor.reflectivity = 0.15
        floor.reflectionFalloffEnd = 3
        let floorMaterial = SCNMaterial()
        floorMaterial.diffuse.contents = UIColor(white: 0.05, alpha: 1)
        floorMaterial.specular.contents = UIColor(white: 0.2, alpha: 1)
        floor.materials = [floorMaterial]
        let floorNode = SCNNode(geometry: floor)
        floorNode.position.y = -0.01
        scene.rootNode.addChildNode(floorNode)

        // Add particle emitter at center
        let particleSystem = createParticleSystem()
        let particleNode = SCNNode()
        particleNode.name = "particles"
        particleNode.addParticleSystem(particleSystem)
        particleNode.position = SCNVector3(0, 0.5, 0)
        scene.rootNode.addChildNode(particleNode)

        // Enhanced lighting setup
        setupLighting(scene: scene)

        return scene
    }

    private func createParticleSystem() -> SCNParticleSystem {
        let particles = SCNParticleSystem()
        particles.particleColor = .cyan
        particles.particleColorVariation = SCNVector4(0.3, 0.3, 0.3, 0)
        particles.particleSize = 0.03
        particles.particleSizeVariation = 0.02
        particles.birthRate = 50
        particles.emitterShape = SCNBox(width: 15, height: 0.1, length: 1, chamferRadius: 0)
        particles.birthDirection = .random
        particles.spreadingAngle = 180
        particles.particleVelocity = 2
        particles.particleVelocityVariation = 1
        particles.particleLifeSpan = 3
        particles.particleLifeSpanVariation = 1
        particles.blendMode = .additive
        particles.isAffectedByGravity = false
        particles.acceleration = SCNVector3(0, 0.5, 0)
        return particles
    }

    private func setupLighting(scene: SCNScene) {
        // Ambient light
        let ambientLight = SCNNode()
        ambientLight.light = SCNLight()
        ambientLight.light?.type = .ambient
        ambientLight.light?.color = UIColor(white: 0.15, alpha: 1)
        scene.rootNode.addChildNode(ambientLight)

        // Main spot light from above
        let spotLight = SCNNode()
        spotLight.light = SCNLight()
        spotLight.light?.type = .spot
        spotLight.light?.color = UIColor.white
        spotLight.light?.intensity = 1000
        spotLight.light?.spotInnerAngle = 30
        spotLight.light?.spotOuterAngle = 60
        spotLight.light?.castsShadow = true
        spotLight.light?.shadowRadius = 8
        spotLight.light?.shadowColor = UIColor(white: 0, alpha: 0.5)
        spotLight.position = SCNVector3(0, 15, 5)
        spotLight.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(spotLight)

        // Colored rim lights for dramatic effect
        let leftLight = SCNNode()
        leftLight.light = SCNLight()
        leftLight.light?.type = .omni
        leftLight.light?.color = UIColor.cyan
        leftLight.light?.intensity = 400
        leftLight.position = SCNVector3(-12, 3, 0)
        scene.rootNode.addChildNode(leftLight)

        let rightLight = SCNNode()
        rightLight.light = SCNLight()
        rightLight.light?.type = .omni
        rightLight.light?.color = UIColor.magenta
        rightLight.light?.intensity = 400
        rightLight.position = SCNVector3(12, 3, 0)
        scene.rootNode.addChildNode(rightLight)

        // Front fill light
        let frontLight = SCNNode()
        frontLight.light = SCNLight()
        frontLight.light?.type = .omni
        frontLight.light?.color = UIColor(white: 0.6, alpha: 1)
        frontLight.light?.intensity = 300
        frontLight.position = SCNVector3(0, 2, 10)
        scene.rootNode.addChildNode(frontLight)
    }

    private func updateBars(in scene: SCNScene?) {
        guard let scene = scene else { return }

        let barCount = 64

        // Calculate overall energy for particle system
        var totalEnergy: Float = 0

        for i in 0..<barCount {
            guard let barNode = scene.rootNode.childNode(withName: "bar_\(i)", recursively: false) else { continue }

            // Get spectrum value and normalize
            let spectrumIndex = spectrum.count > 0 ? i * spectrum.count / barCount : 0
            let dbValue = spectrumIndex < spectrum.count ? spectrum[spectrumIndex] : -80
            let normalizedValue = max(0, (dbValue + 80) / 80)  // 0 to 1
            let height = max(0.05, CGFloat(normalizedValue) * 6)

            totalEnergy += normalizedValue

            // Animate height change smoothly
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.03

            if let box = barNode.geometry as? SCNBox {
                box.height = height
            }

            barNode.position.y = Float(height) / 2

            // Update emission intensity based on height
            if let material = barNode.geometry?.firstMaterial {
                let hue = CGFloat(i) / CGFloat(barCount)
                let emissionBrightness = CGFloat(normalizedValue) * 0.6 + 0.1
                material.emission.contents = UIColor(hue: hue, saturation: 0.8, brightness: emissionBrightness, alpha: 1.0)
            }

            SCNTransaction.commit()
        }

        // Update particle system based on energy
        if let particleNode = scene.rootNode.childNode(withName: "particles", recursively: false),
           let particles = particleNode.particleSystems?.first {
            let avgEnergy = totalEnergy / Float(barCount)
            particles.birthRate = CGFloat(avgEnergy * 200 + 20)
            particles.particleVelocity = CGFloat(avgEnergy * 4 + 1)
        }
    }
}

/// ULTRA 3D Terrain Visualizer - Spectrum history as 3D landscape
struct Terrain3DVisualizerView: UIViewRepresentable {
    let spectrum: [Float]
    @Binding var spectrumHistory: [[Float]]

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = createTerrainScene()
        scnView.backgroundColor = .clear
        scnView.allowsCameraControl = true  // Allow user rotation
        scnView.antialiasingMode = .multisampling4X
        scnView.isPlaying = true
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        updateTerrain(in: uiView.scene)
    }

    private func createTerrainScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.black

        // Camera
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 50
        cameraNode.position = SCNVector3(x: 0, y: 12, z: 20)
        cameraNode.look(at: SCNVector3(0, 0, -5))
        scene.rootNode.addChildNode(cameraNode)

        // Create terrain mesh placeholder
        let terrainNode = SCNNode()
        terrainNode.name = "terrain"
        scene.rootNode.addChildNode(terrainNode)

        // Lighting
        let ambientLight = SCNNode()
        ambientLight.light = SCNLight()
        ambientLight.light?.type = .ambient
        ambientLight.light?.color = UIColor(white: 0.3, alpha: 1)
        scene.rootNode.addChildNode(ambientLight)

        let spotLight = SCNNode()
        spotLight.light = SCNLight()
        spotLight.light?.type = .spot
        spotLight.light?.color = UIColor.white
        spotLight.light?.intensity = 1500
        spotLight.position = SCNVector3(0, 20, 10)
        spotLight.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(spotLight)

        return scene
    }

    private func updateTerrain(in scene: SCNScene?) {
        guard let scene = scene,
              let terrainNode = scene.rootNode.childNode(withName: "terrain", recursively: false) else { return }

        // Remove old terrain
        terrainNode.childNodes.forEach { $0.removeFromParentNode() }

        // Build terrain from spectrum history
        let rows = min(30, spectrumHistory.count)
        let cols = 32

        for row in 0..<rows {
            let historyIndex = spectrumHistory.count - 1 - row
            guard historyIndex >= 0 && historyIndex < spectrumHistory.count else { continue }
            let rowSpectrum = spectrumHistory[historyIndex]

            for col in 0..<cols {
                let spectrumIndex = rowSpectrum.count > 0 ? col * rowSpectrum.count / cols : 0
                let dbValue = spectrumIndex < rowSpectrum.count ? rowSpectrum[spectrumIndex] : -80
                let height = max(0, (dbValue + 80) / 80) * 4

                let box = SCNBox(width: 0.4, height: CGFloat(height) + 0.05, length: 0.4, chamferRadius: 0.02)

                let hue = CGFloat(col) / CGFloat(cols)
                let brightness = CGFloat(height / 4) * 0.6 + 0.3
                let material = SCNMaterial()
                material.diffuse.contents = UIColor(hue: hue, saturation: 0.85, brightness: brightness, alpha: 1.0)
                material.emission.contents = UIColor(hue: hue, saturation: 0.7, brightness: brightness * 0.5, alpha: 1.0)
                box.materials = [material]

                let node = SCNNode(geometry: box)
                let x = Float(col - cols / 2) * 0.5
                let z = Float(row) * -0.5
                node.position = SCNVector3(x, Float(height) / 2, z)

                terrainNode.addChildNode(node)
            }
        }
    }
}

/// Circular 3D visualizer - Enhanced with glow
struct CircularVisualizerView: UIViewRepresentable {
    let spectrum: [Float]

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = createCircularScene()
        scnView.backgroundColor = .clear
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.isPlaying = true
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        updateCircularBars(in: uiView.scene)
    }

    private func createCircularScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.black

        // Camera
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(x: 0, y: 10, z: 10)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cameraNode)

        // Create circular bars
        let barCount = 64
        let radius: Float = 4.0

        for i in 0..<barCount {
            let angle = Float(i) / Float(barCount) * Float.pi * 2

            let bar = SCNCylinder(radius: 0.12, height: 0.1)

            let hue = CGFloat(i) / CGFloat(barCount)
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(hue: hue, saturation: 0.9, brightness: 1.0, alpha: 1.0)
            material.emission.contents = UIColor(hue: hue, saturation: 0.8, brightness: 0.5, alpha: 1.0)
            material.metalness.contents = 0.6
            bar.materials = [material]

            let barNode = SCNNode(geometry: bar)
            barNode.name = "bar_\(i)"

            let x = cos(angle) * radius
            let z = sin(angle) * radius
            barNode.position = SCNVector3(x, 0, z)
            barNode.eulerAngles.z = Float.pi / 2
            barNode.eulerAngles.y = -angle

            scene.rootNode.addChildNode(barNode)
        }

        // Center orb
        let orb = SCNSphere(radius: 1.5)
        let orbMaterial = SCNMaterial()
        orbMaterial.diffuse.contents = UIColor.black
        orbMaterial.emission.contents = UIColor.cyan
        orbMaterial.transparency = 0.7
        orb.materials = [orbMaterial]
        let orbNode = SCNNode(geometry: orb)
        orbNode.name = "centerOrb"
        scene.rootNode.addChildNode(orbNode)

        // Rotating container
        let containerNode = SCNNode()
        containerNode.name = "container"
        for child in scene.rootNode.childNodes where child.name?.starts(with: "bar_") == true {
            child.removeFromParentNode()
            containerNode.addChildNode(child)
        }
        scene.rootNode.addChildNode(containerNode)

        let rotationAction = SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 15))
        containerNode.runAction(rotationAction)

        // Lighting
        let ambientLight = SCNNode()
        ambientLight.light = SCNLight()
        ambientLight.light?.type = .ambient
        ambientLight.light?.color = UIColor(white: 0.2, alpha: 1)
        scene.rootNode.addChildNode(ambientLight)

        let spotLight = SCNNode()
        spotLight.light = SCNLight()
        spotLight.light?.type = .spot
        spotLight.light?.color = UIColor.white
        spotLight.light?.intensity = 1200
        spotLight.position = SCNVector3(0, 15, 0)
        spotLight.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(spotLight)

        return scene
    }

    private func updateCircularBars(in scene: SCNScene?) {
        guard let scene = scene else { return }

        let barCount = 64
        var totalEnergy: Float = 0

        // Find container
        let container = scene.rootNode.childNode(withName: "container", recursively: false) ?? scene.rootNode

        for i in 0..<barCount {
            guard let barNode = container.childNode(withName: "bar_\(i)", recursively: false) else { continue }

            let spectrumIndex = spectrum.count > 0 ? i * spectrum.count / barCount : 0
            let dbValue = spectrumIndex < spectrum.count ? spectrum[spectrumIndex] : -80
            let normalizedValue = max(0, (dbValue + 80) / 80)
            let height = max(0.1, CGFloat(normalizedValue) * 3)

            totalEnergy += normalizedValue

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.03

            if let cylinder = barNode.geometry as? SCNCylinder {
                cylinder.height = height
            }

            // Update emission
            if let material = barNode.geometry?.firstMaterial {
                let hue = CGFloat(i) / CGFloat(barCount)
                material.emission.contents = UIColor(hue: hue, saturation: 0.8, brightness: CGFloat(normalizedValue) * 0.7 + 0.2, alpha: 1.0)
            }

            SCNTransaction.commit()
        }

        // Pulse center orb based on energy
        if let orbNode = scene.rootNode.childNode(withName: "centerOrb", recursively: false) {
            let avgEnergy = totalEnergy / Float(barCount)
            let scale = 1 + avgEnergy * 0.5

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.05
            orbNode.scale = SCNVector3(scale, scale, scale)

            if let material = orbNode.geometry?.firstMaterial {
                let brightness = CGFloat(avgEnergy) * 0.8 + 0.2
                material.emission.contents = UIColor(hue: 0.5, saturation: 0.8, brightness: brightness, alpha: 1.0)
            }
            SCNTransaction.commit()
        }
    }
}
#endif

/// SwiftUI wrapper for 3D visualizer selection
struct AudioVisualizerContainer: View {
    let spectrum: [Float]
    @State private var visualizerType: VisualizerType = .bars3D
    @State private var spectrumHistory: [[Float]] = []

    enum VisualizerType: String, CaseIterable {
        case bars2D = "2D Bars"
        case bars3D = "3D Bars"
        case circular = "Circular"
        case waterfall = "Waterfall"
    }

    var body: some View {
        VStack(spacing: 12) {
            // Type selector
            Picker("Visualizer", selection: $visualizerType) {
                ForEach(VisualizerType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)

            // Visualizer
            Group {
                switch visualizerType {
                case .bars2D:
                    SpectrumView(spectrum: spectrum)
                case .bars3D:
                    #if os(iOS)
                    AudioVisualizerView(spectrum: spectrum, style: .bars)
                    #else
                    SpectrumView(spectrum: spectrum)
                    #endif
                case .circular:
                    #if os(iOS)
                    CircularVisualizerView(spectrum: spectrum)
                    #else
                    SpectrumView(spectrum: spectrum)
                    #endif
                case .waterfall:
                    WaterfallSpectrogramView(spectrum: spectrum)
                }
            }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .onChange(of: spectrum) { oldValue, newValue in
            // Maintain spectrum history for 3D terrain
            spectrumHistory.append(newValue)
            if spectrumHistory.count > 60 {
                spectrumHistory.removeFirst()
            }
        }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        AudioVisualizerContainer(
            spectrum: (0..<2048).map { _ in Float.random(in: -60...0) }
        )
        .padding()
    }
}
