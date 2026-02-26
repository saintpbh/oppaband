import SwiftUI

/// A premium animated waveform that pulses with audio input level and changes color by key.
struct WaveformView: View {
    let level: Float
    let isMinor: Bool
    let isRunning: Bool
    
    @State private var phase: Double = 0
    
    private let timer = Timer.publish(every: 1.0/30.0, on: .main, in: .common).autoconnect()
    
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let midY = h / 2
            let amplitude = CGFloat(min(level * 3.0, 1.0)) * h * 0.35
            
            // Draw 3 layered waves for depth
            for layer in 0..<3 {
                let layerF = CGFloat(layer)
                let layerAlpha = 0.6 - layerF * 0.15
                let layerFreq = 2.5 + layerF * 0.8
                let layerPhase = phase + Double(layer) * 0.7
                let layerAmp = amplitude * (1.0 - layerF * 0.25)
                
                var path = Path()
                path.move(to: CGPoint(x: 0, y: midY))
                
                let step: CGFloat = 2
                var x: CGFloat = 0
                while x <= w {
                    let progress = x / w
                    // Tapered amplitude (fades at edges)
                    let envelope = sin(Double(progress) * .pi)
                    let y = midY + layerAmp * CGFloat(sin(Double(progress) * layerFreq * .pi * 2 + layerPhase)) * CGFloat(envelope)
                    path.addLine(to: CGPoint(x: x, y: y))
                    x += step
                }
                
                // Color based on major/minor key
                let color: Color
                if !isRunning {
                    color = .gray.opacity(0.3)
                } else if isMinor {
                    // Cool tones for minor keys
                    color = Color(
                        hue: 0.6 + layerF * 0.05,
                        saturation: 0.7,
                        brightness: 0.8
                    ).opacity(layerAlpha)
                } else {
                    // Warm tones for major keys
                    color = Color(
                        hue: 0.5 - layerF * 0.05,
                        saturation: 0.6,
                        brightness: 0.9
                    ).opacity(layerAlpha)
                }
                
                context.stroke(path, with: .color(color), lineWidth: 2.5 - layerF * 0.5)
            }
            
            // Glow line at center (ambient)
            var centerLine = Path()
            centerLine.move(to: CGPoint(x: 0, y: midY))
            centerLine.addLine(to: CGPoint(x: w, y: midY))
            context.stroke(centerLine, with: .color(.white.opacity(0.08)), lineWidth: 1)
        }
        .onReceive(timer) { _ in
            let speed = isRunning ? (0.05 + Double(level) * 0.15) : 0.015
            phase += speed
        }
    }
}

/// A pulsing ring that indicates the current beat visually
struct BeatPulseView: View {
    let beatIndex: Int  // 0-3
    let totalBeats: Int
    let intensity: Float
    
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<totalBeats, id: \.self) { i in
                Circle()
                    .fill(i == beatIndex
                          ? Color.cyan.opacity(Double(0.4 + intensity * 0.6))
                          : Color.white.opacity(0.15))
                    .frame(width: i == beatIndex ? 10 : 6,
                           height: i == beatIndex ? 10 : 6)
                    .animation(.spring(response: 0.15), value: beatIndex)
            }
        }
    }
}
