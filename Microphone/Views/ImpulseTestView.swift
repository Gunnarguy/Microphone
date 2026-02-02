//
//  ImpulseTestView.swift
//  Microphone
//
//  UI for the impulse response (latency) test
//

import SwiftUI

struct ImpulseTestView: View {
    @StateObject private var impulseTest = ImpulseResponseTest()
    @State private var showInfo = false

    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Impulse Response Test")
                        .font(.headline)
                        .foregroundColor(.white)

                    Text("Measures latency and transient response")
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                Spacer()

                Button(action: { showInfo = true }) {
                    Image(systemName: "info.circle")
                        .foregroundColor(.gray)
                }

                Image(systemName: "bolt.fill")
                    .font(.title2)
                    .foregroundColor(.yellow)
            }

            // Countdown or result
            ZStack {
                if impulseTest.countdown > 0 {
                    // Countdown display
                    CountdownView(count: impulseTest.countdown)
                } else if impulseTest.isRunning {
                    // Running indicator
                    RunningIndicator(level: impulseTest.inputLevel)
                } else if let result = impulseTest.lastResult {
                    // Results
                    ImpulseResultView(result: result)
                } else {
                    // Ready state
                    ReadyStateView()
                }
            }
            .frame(height: 150)

            // Test button
            Button(action: {
                if impulseTest.isRunning {
                    impulseTest.cancel()
                } else {
                    impulseTest.runTest()
                }
            }) {
                HStack {
                    Image(systemName: impulseTest.isRunning ? "xmark" : "bolt.fill")
                    Text(impulseTest.isRunning ? "Cancel" : "Run Test")
                }
                .font(.headline)
                .foregroundColor(impulseTest.isRunning ? .white : .black)
                .padding()
                .frame(maxWidth: .infinity)
                .background(impulseTest.isRunning ? Color.red : Color.yellow)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .alert("Impulse Response Test", isPresented: $showInfo) {
            Button("OK") {}
        } message: {
            Text("This test plays a quick 'click' sound and measures how fast it's picked up by the microphone. Lower latency and higher peak amplitude indicate better microphone response.\n\nA blocked microphone may show increased latency or reduced peak levels.")
        }
    }
}

/// Countdown animation
struct CountdownView: View {
    let count: Int

    @State private var scale: CGFloat = 0.5
    @State private var opacity: Double = 0

    var body: some View {
        Text("\(count)")
            .font(.system(size: 80, weight: .black, design: .rounded))
            .foregroundColor(.yellow)
            .scaleEffect(scale)
            .opacity(opacity)
            .onChange(of: count) { oldValue, newValue in
                // Reset animation
                scale = 0.5
                opacity = 0

                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                    scale = 1.0
                    opacity = 1.0
                }
            }
            .onAppear {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                    scale = 1.0
                    opacity = 1.0
                }
            }
    }
}

/// Running test indicator
struct RunningIndicator: View {
    let level: Float

    @State private var rotation: Double = 0

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // Spinning ring
                Circle()
                    .stroke(Color.yellow.opacity(0.3), lineWidth: 4)
                    .frame(width: 80, height: 80)

                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 80, height: 80)
                    .rotationEffect(.degrees(rotation))

                Image(systemName: "waveform")
                    .font(.title)
                    .foregroundColor(.yellow)
            }
            .onAppear {
                withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) {
                    rotation = 360
                }
            }

            Text("Listening for impulse...")
                .font(.subheadline)
                .foregroundColor(.gray)

            // Level meter
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.gray.opacity(0.3))

                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.yellow)
                        .frame(width: max(0, geometry.size.width * CGFloat((level + 60) / 60)))
                }
            }
            .frame(height: 4)
        }
    }
}

/// Ready state before test
struct ReadyStateView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "bolt.circle")
                .font(.system(size: 50))
                .foregroundColor(.gray)

            Text("Ready to test")
                .font(.subheadline)
                .foregroundColor(.gray)

            Text("Make sure your environment is quiet")
                .font(.caption)
                .foregroundColor(.gray.opacity(0.7))
        }
    }
}

/// Impulse test results display
struct ImpulseResultView: View {
    let result: ImpulseTestResult

    private var statusColor: Color {
        if result.latencyMs < 0 { return .red }
        if result.isGood { return .green }
        if result.latencyMs < 50 { return .yellow }
        return .red
    }

    private var statusIcon: String {
        if result.latencyMs < 0 { return "xmark.circle.fill" }
        if result.isGood { return "checkmark.circle.fill" }
        return "exclamationmark.circle.fill"
    }

    var body: some View {
        VStack(spacing: 12) {
            // Status icon
            Image(systemName: statusIcon)
                .font(.system(size: 40))
                .foregroundColor(statusColor)

            if result.latencyMs < 0 {
                Text("No impulse detected")
                    .font(.headline)
                    .foregroundColor(.red)

                Text("Try running the test again in a quieter environment")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            } else {
                // Latency
                HStack(spacing: 20) {
                    VStack {
                        Text(String(format: "%.1f", result.latencyMs))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .foregroundColor(statusColor)
                        Text("ms latency")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    VStack {
                        Text(String(format: "%.1f", result.peakAmplitude))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                        Text("dB peak")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                Text(result.summary)
                    .font(.caption)
                    .foregroundColor(.gray)

                // Detailed stats
                HStack(spacing: 16) {
                    DetailPill(label: "Rise", value: String(format: "%.1fms", result.riseTimeMs))
                    DetailPill(label: "Decay", value: String(format: "%.0fms", result.decayTimeMs))
                    DetailPill(label: "Freq", value: String(format: "%.0fHz", result.frequency))
                }
            }
        }
    }
}

/// Small detail pill
struct DetailPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.1))
        .clipShape(Capsule())
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        ImpulseTestView()
            .padding()
    }
}
