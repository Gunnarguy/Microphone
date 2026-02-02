//
//  ConfettiView.swift
//  Microphone
//
//  Physics-based confetti celebration animation
//

import SwiftUI

/// A single confetti particle
struct ConfettiParticle: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var rotation: Double
    var rotationSpeed: Double
    var velocityX: CGFloat
    var velocityY: CGFloat
    var scale: CGFloat
    var color: Color
    var shape: ConfettiShape

    enum ConfettiShape: CaseIterable {
        case circle
        case rectangle
        case triangle
        case star
    }
}

/// Confetti explosion view with physics simulation
struct ConfettiView: View {
    @Binding var isActive: Bool
    let particleCount: Int
    let colors: [Color]
    let duration: Double

    @State private var particles: [ConfettiParticle] = []
    @State private var timer: Timer?

    init(
        isActive: Binding<Bool>,
        particleCount: Int = 100,
        colors: [Color] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink],
        duration: Double = 3.0
    ) {
        self._isActive = isActive
        self.particleCount = particleCount
        self.colors = colors
        self.duration = duration
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(particles) { particle in
                    ConfettiParticleView(particle: particle)
                }
            }
            .onChange(of: isActive) { oldValue, newValue in
                if newValue {
                    startConfetti(in: geometry.size)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func startConfetti(in size: CGSize) {
        // Create particles at the center-top
        particles = (0..<particleCount).map { _ in
            ConfettiParticle(
                x: size.width / 2 + CGFloat.random(in: -50...50),
                y: -20,
                rotation: Double.random(in: 0...360),
                rotationSpeed: Double.random(in: -720...720),
                velocityX: CGFloat.random(in: -300...300),
                velocityY: CGFloat.random(in: -600 ... -200),
                scale: CGFloat.random(in: 0.5...1.5),
                color: colors.randomElement() ?? .cyan,
                shape: ConfettiParticle.ConfettiShape.allCases.randomElement() ?? .rectangle
            )
        }

        // Physics simulation timer
        let startTime = Date()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1/60, repeats: true) { _ in
            let elapsed = Date().timeIntervalSince(startTime)

            if elapsed > duration {
                timer?.invalidate()
                timer = nil
                particles = []
                isActive = false
                return
            }

            // Update physics
            for i in particles.indices {
                // Gravity
                particles[i].velocityY += 15

                // Air resistance
                particles[i].velocityX *= 0.99
                particles[i].velocityY *= 0.99

                // Position update
                particles[i].x += particles[i].velocityX / 60
                particles[i].y += particles[i].velocityY / 60

                // Rotation
                particles[i].rotation += particles[i].rotationSpeed / 60

                // Gentle swaying
                particles[i].velocityX += CGFloat.random(in: -5...5)
            }
        }
    }
}

/// Individual confetti particle rendering
struct ConfettiParticleView: View {
    let particle: ConfettiParticle

    var body: some View {
        Group {
            switch particle.shape {
            case .circle:
                Circle()
                    .fill(particle.color)
                    .frame(width: 8 * particle.scale, height: 8 * particle.scale)
            case .rectangle:
                Rectangle()
                    .fill(particle.color)
                    .frame(width: 10 * particle.scale, height: 6 * particle.scale)
            case .triangle:
                Triangle()
                    .fill(particle.color)
                    .frame(width: 10 * particle.scale, height: 10 * particle.scale)
            case .star:
                Star(points: 5, innerRatio: 0.4)
                    .fill(particle.color)
                    .frame(width: 12 * particle.scale, height: 12 * particle.scale)
            }
        }
        .rotationEffect(.degrees(particle.rotation))
        .position(x: particle.x, y: particle.y)
        .shadow(color: particle.color.opacity(0.5), radius: 2)
    }
}

/// Triangle shape for confetti
struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Star shape for confetti
struct Star: Shape {
    let points: Int
    let innerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) / 2
        let innerRadius = outerRadius * innerRatio

        for i in 0..<(points * 2) {
            let angle = (CGFloat(i) * .pi / CGFloat(points)) - .pi / 2
            let radius = i.isMultiple(of: 2) ? outerRadius : innerRadius
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )

            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}

/// Celebration overlay that can be triggered
struct CelebrationOverlay: View {
    @Binding var showConfetti: Bool
    let grade: String

    var body: some View {
        ZStack {
            if showConfetti {
                // Burst of confetti from multiple points
                ConfettiView(isActive: $showConfetti, particleCount: 150)
            }
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var showConfetti = false

        var body: some View {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack {
                    Button("Celebrate! 🎉") {
                        showConfetti = true
                    }
                    .font(.title)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.cyan)
                    .clipShape(Capsule())
                }

                ConfettiView(isActive: $showConfetti)
            }
        }
    }

    return PreviewWrapper()
}
