import SwiftUI

/// Displays chord progression history as a scrolling horizontal strip
struct ChordProgressionView: View {
    let chords: [String]
    let currentChord: String
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(chords.enumerated()), id: \.offset) { idx, chord in
                        let isCurrent = (idx == chords.count - 1)
                        Text(chord)
                            .font(.system(size: isCurrent ? 16 : 13,
                                          weight: isCurrent ? .bold : .medium,
                                          design: .rounded))
                            .foregroundStyle(isCurrent ? .white : .white.opacity(0.4))
                            .padding(.horizontal, isCurrent ? 14 : 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isCurrent
                                          ? Color.cyan.opacity(0.3)
                                          : Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isCurrent ? Color.cyan.opacity(0.5) : .clear, lineWidth: 1)
                            )
                            .shadow(color: isCurrent ? .cyan.opacity(0.3) : .clear, radius: 4)
                            .id(idx)
                    }
                }
                .padding(.horizontal, 8)
            }
            .onChange(of: chords.count) { _ in
                withAnimation(.easeOut(duration: 0.3)) {
                    proxy.scrollTo(chords.count - 1, anchor: .trailing)
                }
            }
        }
        .frame(height: 36)
    }
}

/// Displays current session stats: BPM, key, style, beat indicator
struct SessionInfoBar: View {
    let bpm: Double
    let beat: Int
    let intensity: Float
    let styleName: String
    
    var body: some View {
        HStack(spacing: 12) {
            // Beat indicator
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(i == beat
                              ? Color.cyan
                              : Color.white.opacity(0.15))
                        .frame(width: i == beat ? 8 : 5,
                               height: i == beat ? 8 : 5)
                        .animation(.spring(response: 0.12), value: beat)
                }
            }
            
            // BPM
            Text(String(format: "♩%.0f", bpm))
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
            
            Spacer()
            
            // Style badge
            Text(styleName)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.indigo)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(Color.indigo.opacity(0.2))
                )
            
            // Intensity bar
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Float(i) / 5.0 < intensity
                              ? Color.cyan.opacity(Double(0.4 + intensity * 0.6))
                              : Color.white.opacity(0.1))
                        .frame(width: 3, height: CGFloat(6 + i * 2))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.ultraThinMaterial)
                .opacity(0.3)
        )
    }
}
