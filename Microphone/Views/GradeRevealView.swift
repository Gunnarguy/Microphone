//
//  GradeRevealView.swift
//  Microphone
//
//  Dramatic animated grade reveal with haptics and sound
//

import SwiftUI

/// Animated grade reveal like a game show
struct GradeRevealView: View {
    let grade: String
    let clarityImprovement: Float
    let brillianceImprovement: Float
    let onComplete: () -> Void

    @State private var animationPhase: AnimationPhase = .hidden
    @State private var gradeScale: CGFloat = 0.1
    @State private var gradeOpacity: Double = 0
    @State private var glowIntensity: Double = 0
    @State private var rotationDegrees: Double = 0
    @State private var particleOpacity: Double = 0
    @State private var statsOpacity: Double = 0
    @State private var showConfetti = false

    private let haptics = HapticsManager.shared

    enum AnimationPhase {
        case hidden
        case buildUp
        case reveal
        case glow
        case stats
        case complete
    }

    private var gradeColor: Color {
        switch grade {
        case "A+": return .green
        case "A": return .green.opacity(0.9)
        case "B": return .cyan
        case "C": return .yellow
        case "D": return .orange
        default: return .red
        }
    }

    private var gradeEmoji: String {
        switch grade {
        case "A+": return "🏆"
        case "A": return "⭐"
        case "B": return "👍"
        case "C": return "🤔"
        case "D": return "😕"
        default: return "😬"
        }
    }

    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.85)
                .ignoresSafeArea()
                .onTapGesture {
                    if animationPhase == .complete {
                        onComplete()
                    }
                }

            VStack(spacing: 30) {
                // Title
                Text("YOUR RESULT")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .tracking(8)
                    .foregroundColor(.gray)
                    .opacity(animationPhase != .hidden ? 1 : 0)

                // Grade display
                ZStack {
                    // Outer glow rings
                    ForEach(0..<3) { ring in
                        Circle()
                            .stroke(gradeColor.opacity(0.3 - Double(ring) * 0.1), lineWidth: 4)
                            .frame(width: 200 + CGFloat(ring * 30), height: 200 + CGFloat(ring * 30))
                            .scaleEffect(glowIntensity)
                            .opacity(glowIntensity * 0.5)
                    }

                    // Background circle
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [gradeColor.opacity(0.3), gradeColor.opacity(0.1), .clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: 100
                            )
                        )
                        .frame(width: 200, height: 200)
                        .opacity(glowIntensity)

                    // Grade letter
                    Text(grade)
                        .font(.system(size: 120, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [gradeColor, gradeColor.opacity(0.7)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: gradeColor, radius: 20 * glowIntensity)
                        .shadow(color: gradeColor.opacity(0.5), radius: 40 * glowIntensity)
                        .scaleEffect(gradeScale)
                        .opacity(gradeOpacity)
                        .rotationEffect(.degrees(rotationDegrees))

                    // Emoji
                    Text(gradeEmoji)
                        .font(.system(size: 40))
                        .offset(x: 70, y: -70)
                        .scaleEffect(gradeScale)
                        .opacity(gradeOpacity)
                }

                // Stats
                VStack(spacing: 16) {
                    StatRow(
                        label: "Clarity Improvement",
                        value: clarityImprovement,
                        icon: "sparkles"
                    )

                    StatRow(
                        label: "High Frequency Gain",
                        value: brillianceImprovement,
                        icon: "waveform.path.ecg"
                    )
                }
                .opacity(statsOpacity)
                .padding()
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                // Tap to dismiss
                Text("Tap anywhere to continue")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .opacity(animationPhase == .complete ? 0.6 : 0)
            }
            .padding(40)

            // Confetti overlay
            if showConfetti {
                ConfettiView(isActive: $showConfetti)
            }
        }
        .onAppear {
            startAnimation()
        }
    }

    private func startAnimation() {
        // Phase 1: Build-up
        animationPhase = .buildUp
        haptics.recordingPulse()

        // Phase 2: Reveal (after 0.5s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            animationPhase = .reveal
            haptics.gradeReveal(grade: grade)

            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                gradeScale = 1.0
                gradeOpacity = 1.0
            }

            // Quick spin for dramatic effect
            withAnimation(.easeOut(duration: 0.3)) {
                rotationDegrees = 360
            }
        }

        // Phase 3: Glow (after 1s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            animationPhase = .glow

            withAnimation(.easeInOut(duration: 0.5)) {
                glowIntensity = 1.0
            }

            // Trigger confetti for A grades
            if grade.contains("A") {
                showConfetti = true
                haptics.celebration()
            }
        }

        // Phase 4: Stats (after 1.5s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            animationPhase = .stats

            withAnimation(.easeOut(duration: 0.5)) {
                statsOpacity = 1.0
            }
        }

        // Phase 5: Complete (after 2.5s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            animationPhase = .complete
        }
    }
}

/// Stat row for the grade reveal
struct StatRow: View {
    let label: String
    let value: Float
    let icon: String

    private var formattedValue: String {
        let prefix = value >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.1f", value))%"
    }

    private var valueColor: Color {
        if value >= 10 { return .green }
        if value >= 0 { return .cyan }
        if value >= -5 { return .yellow }
        return .red
    }

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.gray)
                .frame(width: 24)

            Text(label)
                .font(.subheadline)
                .foregroundColor(.gray)

            Spacer()

            Text(formattedValue)
                .font(.system(.headline, design: .monospaced))
                .fontWeight(.bold)
                .foregroundColor(valueColor)
        }
    }
}

/// Button to trigger grade reveal
struct RevealGradeButton: View {
    let comparison: SnapshotComparison
    @State private var showReveal = false

    var body: some View {
        Button(action: { showReveal = true }) {
            HStack {
                Image(systemName: "trophy.fill")
                Text("Reveal Your Score")
            }
            .font(.headline)
            .foregroundColor(.black)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [.yellow, .orange],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $showReveal) {
            GradeRevealView(
                grade: comparison.grade,
                clarityImprovement: comparison.clarityImprovement,
                brillianceImprovement: comparison.brillianceImprovement,
                onComplete: { showReveal = false }
            )
        }
    }
}

#Preview {
    GradeRevealView(
        grade: "A+",
        clarityImprovement: 25.5,
        brillianceImprovement: 18.3,
        onComplete: {}
    )
}
