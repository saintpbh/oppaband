import SwiftUI
import Combine
import UIKit

/// Main view — Band-stage themed UI for vocal accompaniment
struct ContentView: View {

    @StateObject private var coordinator = AudioCoordinator()

    @State private var animateGradient = false
    @State private var hapticEnabled = true
    @State private var pulseBeat = false
    
    // Haptic generators
    private let hapticMedium = UIImpactFeedbackGenerator(style: .medium)
    private let hapticLight = UIImpactFeedbackGenerator(style: .light)
    
    var body: some View {
        ZStack {
            // MARK: - Background
            stageBackground
            
            VStack(spacing: 0) {
                // MARK: - Top: Pitch + Key
                topInfoBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                
                Spacer()
                
                // MARK: - Center: Chord Display (Hero)
                chordHeroSection
                
                Spacer()
                
                // MARK: - Band Section
                bandSection
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                
                // MARK: - Start/Stop + Record
                VStack(spacing: 12) {
                    recordControlBar
                    controlBar
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            
            // MARK: - Session Summary
            if coordinator.showSessionSummary {
                sessionOverlay
            }
        }
    }
    
    // MARK: - Stage Background
    
    private var stageBackground: some View {
        ZStack {
            // Dark stage gradient
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.03, blue: 0.12),
                    Color(red: 0.02, green: 0.02, blue: 0.08)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            
            // Stage spot light glow
            RadialGradient(
                colors: [
                    coordinator.isRunning
                        ? stageColor.opacity(0.12)
                        : Color.purple.opacity(0.04),
                    .clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 400
            )
            .animation(.easeInOut(duration: 1.5), value: coordinator.isRunning)
            
            // Beat pulse ring
            if coordinator.isRunning {
                Circle()
                    .stroke(stageColor.opacity(pulseBeat ? 0.15 : 0.0), lineWidth: 2)
                    .frame(width: pulseBeat ? 350 : 200, height: pulseBeat ? 350 : 200)
                    .animation(.easeOut(duration: 0.4), value: pulseBeat)
                    .position(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height * 0.35)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            hapticMedium.prepare()
            hapticLight.prepare()
        }
        .onChange(of: coordinator.syncEngine.currentBeat) { _, beat in
            // Beat pulse animation
            pulseBeat = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { pulseBeat = false }
            
            guard hapticEnabled && coordinator.isRunning else { return }
            if beat == 0 || beat == 2 {
                hapticMedium.impactOccurred()
            } else {
                hapticLight.impactOccurred()
            }
        }
    }
    
    // Stage color based on current style
    private var stageColor: Color {
        switch coordinator.syncEngine.currentStyle {
        case .ballad:   return .cyan
        case .pop:      return .pink
        case .rock:     return .red
        case .jazz:     return .orange
        case .rnb:      return .purple
        case .bossa:    return .green
        case .acoustic: return .brown
        case .trot:     return .yellow
        case .blues:    return .indigo
        case .funk:     return .mint
        case .worship:  return .white
        case .reggae:   return .green
        }
    }
    
    // MARK: - Top Info Bar
    
    private var topInfoBar: some View {
        HStack(spacing: 12) {
            // Pitch display
            if coordinator.currentNote.isValid {
                HStack(spacing: 6) {
                    Text(coordinator.currentNote.displayName)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .animation(.easeInOut(duration: 0.12), value: coordinator.currentNote.displayName)
                    
                    Text(String(format: "%+.0f¢", coordinator.currentNote.centsOffset))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(centsColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(.white.opacity(0.08))
                )
            }
            
            Spacer()
            
            // Key display
            if coordinator.keyResult.isValid {
                HStack(spacing: 6) {
                    Text("KEY")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                    Text(coordinator.keyResult.keyName)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(stageColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(stageColor.opacity(0.12))
                )
            }
            
            // Beat dots
            if coordinator.isRunning {
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i == coordinator.syncEngine.currentBeat
                                  ? stageColor : .white.opacity(0.15))
                            .frame(width: i == coordinator.syncEngine.currentBeat ? 7 : 4,
                                   height: i == coordinator.syncEngine.currentBeat ? 7 : 4)
                            .animation(.spring(response: 0.1), value: coordinator.syncEngine.currentBeat)
                    }
                }
            }
        }
    }
    
    // MARK: - Chord Hero Section
    
    private var chordHeroSection: some View {
        VStack(spacing: 16) {
            // Chord name — BIG
            ZStack {
                // Background glow
                if coordinator.isChordPlaying {
                    Text(coordinator.currentChordName)
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .foregroundStyle(stageColor.opacity(0.15))
                        .blur(radius: 20)
                }
                
                Text(coordinator.currentChordName)
                    .font(.system(size: coordinator.isChordPlaying ? 72 : 44, weight: .black, design: .rounded))
                    .foregroundStyle(
                        coordinator.isChordPlaying
                        ? LinearGradient(colors: [.white, stageColor.opacity(0.8)],
                                         startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [.white.opacity(0.3)],
                                         startPoint: .top, endPoint: .bottom)
                    )
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3), value: coordinator.currentChordName)
            }
            
            // Playing indicator + waveform
            if coordinator.isRunning {
                WaveformView(
                    level: coordinator.inputLevel,
                    isMinor: coordinator.keyResult.isMinor,
                    isRunning: coordinator.isRunning
                )
                .frame(height: 30)
                .frame(maxWidth: 200)
                .opacity(0.5)
            }
            
            // Confidence
            if coordinator.keyResult.isValid {
                Text(String(format: "신뢰도 %.0f%%", coordinator.keyResult.confidence * 100))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.3))
            }
            
            // Chord progression history
            if coordinator.isRunning && !coordinator.syncEngine.chordHistory.isEmpty {
                ChordProgressionView(
                    chords: coordinator.syncEngine.chordHistory,
                    currentChord: coordinator.currentChordName
                )
            }
        }
    }
    
    // MARK: - Band Section
    
    private var bandSection: some View {
        VStack(spacing: 10) {
            // Genre picker — scrollable 2 rows
            genrePicker
            
            // Instrument toggles + info
            HStack(spacing: 8) {
                instrumentPill(icon: "🥁", name: "드럼",
                              isOn: Binding(
                                  get: { coordinator.bandEngine.drumEnabled },
                                  set: { coordinator.bandEngine.drumEnabled = $0 }
                              ),
                              color: .orange)
                instrumentPill(icon: "🎹", name: "피아노",
                              isOn: Binding(
                                  get: { coordinator.bandEngine.pianoEnabled },
                                  set: { coordinator.bandEngine.pianoEnabled = $0 }
                              ),
                              color: .cyan)
                instrumentPill(icon: "🎸", name: "베이스",
                              isOn: Binding(
                                  get: { coordinator.bandEngine.bassEnabled },
                                  set: { coordinator.bandEngine.bassEnabled = $0 }
                              ),
                              color: .purple)
                instrumentPill(icon: "🎸", name: "기타",
                              isOn: Binding(
                                  get: { coordinator.bandEngine.guitarEnabled },
                                  set: { coordinator.bandEngine.guitarEnabled = $0 }
                              ),
                              color: .green)
            }
            .opacity(coordinator.isRunning ? 1.0 : 0.3)
            
            // BPM / Phase / Volume / Haptic controls in one row
            if coordinator.isRunning {
                HStack(spacing: 8) {
                    // BPM badge
                    Text(String(format: "♩%.0f", coordinator.syncEngine.currentBPM))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.06)))
                    
                    // Phase badge
                    Text(coordinator.syncEngine.arrangementPhase.rawValue)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(phaseColor(coordinator.syncEngine.arrangementPhase))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(phaseColor(coordinator.syncEngine.arrangementPhase).opacity(0.15))
                        )
                    
                    Spacer()
                    
                    // Haptic toggle
                    Button {
                        hapticEnabled.toggle()
                    } label: {
                        Image(systemName: hapticEnabled ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                            .font(.system(size: 11))
                            .foregroundStyle(hapticEnabled ? stageColor : .white.opacity(0.3))
                            .padding(6)
                            .background(Circle().fill(.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Volume slider (compact)
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
                Slider(value: Binding(
                    get: { coordinator.bandEngine.masterVolume },
                    set: { coordinator.bandEngine.masterVolume = $0 }
                ), in: 0...10.0, step: 0.5)
                .tint(stageColor.opacity(0.7))
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .padding(.horizontal, 4)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .opacity(0.3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        )
    }
    
    // MARK: - Genre Picker
    
    private var genrePicker: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 6)
        return LazyVGrid(columns: columns, spacing: 5) {
            ForEach(StylePreset.allCases) { style in
                let isSelected = coordinator.syncEngine.currentStyle == style
                Button {
                    coordinator.syncEngine.currentStyle = style
                } label: {
                    VStack(spacing: 1) {
                        Text(style.icon)
                            .font(.system(size: 14))
                        Text(style.rawValue)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.4))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected
                                  ? genreColor(style).opacity(0.45)
                                  : .white.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isSelected
                                    ? genreColor(style).opacity(0.7)
                                    : .clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
                .animation(.easeInOut(duration: 0.2), value: isSelected)
            }
        }
    }
    
    private func genreColor(_ style: StylePreset) -> Color {
        switch style {
        case .ballad:   return .cyan
        case .pop:      return .pink
        case .rock:     return .red
        case .jazz:     return .orange
        case .rnb:      return .purple
        case .bossa:    return .green
        case .acoustic: return .brown
        case .trot:     return .yellow
        case .blues:    return .indigo
        case .funk:     return .mint
        case .worship:  return .white
        case .reggae:   return .green
        }
    }
    
    // MARK: - Instrument Pill
    
    private func instrumentPill(icon: String, name: String, isOn: Binding<Bool>, color: Color) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            VStack(spacing: 2) {
                Text(icon)
                    .font(.system(size: 18))
                Text(name)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(isOn.wrappedValue ? color : .white.opacity(0.3))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isOn.wrappedValue ? color.opacity(0.2) : .white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isOn.wrappedValue ? color.opacity(0.5) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: isOn.wrappedValue)
    }
    
    // MARK: - Record Control Bar
    
    private var recordControlBar: some View {
        HStack(spacing: 16) {
            // Record Button
            Button {
                coordinator.recordingEngine.toggleRecording()
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(coordinator.isRecording ? Color.red : Color.red.opacity(0.5))
                        .frame(width: 12, height: 12)
                        // Simple blink effect when recording
                        .opacity(coordinator.isRecording && pulseBeat ? 0.3 : 1.0)
                    
                    Text(coordinator.isRecording ? "녹음 중지" : "녹음")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(coordinator.isRecording ? Color.red.opacity(0.3) : .white.opacity(0.1))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(coordinator.isRecording ? Color.red : .clear, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(coordinator.isPlayingRecord || !coordinator.isRunning) // Disable recording while playing or stopped
            .opacity(coordinator.isPlayingRecord || !coordinator.isRunning ? 0.5 : 1.0)
            
            // Playback Button (Only show if we have a recording and we are stopped)
            if coordinator.hasRecord && !coordinator.isRecording {
                Button {
                    coordinator.recordingEngine.togglePlayback()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: coordinator.isPlayingRecord ? "stop.fill" : "play.fill")
                            .font(.system(size: 14))
                        Text(coordinator.isPlayingRecord ? "재생 중지" : "다시 듣기")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(coordinator.isPlayingRecord ? stageColor.opacity(0.4) : .white.opacity(0.1))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(coordinator.isPlayingRecord ? stageColor : .clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(coordinator.isRunning) // Disable playback while live engine is running 
                .opacity(coordinator.isRunning ? 0.5 : 1.0)
            }
        }
    }
    
    // MARK: - Control Bar
    
    private var controlBar: some View {
        HStack(spacing: 16) {
            // Mic sensitivity (compact)
            HStack(spacing: 4) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
                Slider(value: Binding(
                    get: { coordinator.audioEngine.micGain },
                    set: { coordinator.audioEngine.micGain = $0 }
                ), in: 1.0...10.0, step: 0.5)
                .tint(.orange.opacity(0.6))
                .frame(maxWidth: 80)
            }
            
            // Start / Stop
            Button(action: coordinator.toggleEngine) {
                HStack(spacing: 8) {
                    Image(systemName: coordinator.isRunning ? "stop.fill" : "mic.fill")
                        .font(.system(size: 14))
                    Text(coordinator.isRunning ? "중지" : "시작")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(width: 140, height: 48)
                .background(
                    Capsule()
                        .fill(coordinator.isRunning
                              ? Color.red.opacity(0.7)
                              : stageColor.opacity(0.7))
                )
                .shadow(color: coordinator.isRunning
                        ? .red.opacity(0.3) : stageColor.opacity(0.3),
                        radius: 10, y: 3)
            }
            .buttonStyle(.plain)
            
            // Status / input level
            if coordinator.isRunning {
                InputLevelView(level: coordinator.inputLevel)
                    .frame(width: 50, height: 6)
            } else {
                Text("대기")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.3))
                    .frame(width: 50)
            }
        }
    }
    
    // MARK: - Session Overlay
    
    private var sessionOverlay: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { coordinator.showSessionSummary = false }
            
            VStack(spacing: 20) {
                Text("🎵 세션 리포트")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                
                VStack(spacing: 14) {
                    sessionRow("⏱", "연주 시간", formatDuration(coordinator.sessionDuration))
                    sessionRow("🎶", "감지된 키", coordinator.sessionKeyName)
                    sessionRow("⬆️", "최고음", coordinator.sessionHighestNote)
                    sessionRow("⬇️", "최저음", coordinator.sessionLowestNote)
                    sessionRow("🎹", "코드 수", "\(coordinator.sessionChordCount)")
                }
                
                Button {
                    coordinator.showSessionSummary = false
                } label: {
                    Text("확인")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(stageColor.opacity(0.6))
                        )
                }
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(.white.opacity(0.15), lineWidth: 1)
            )
            .padding(.horizontal, 32)
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
            .transition(.scale.combined(with: .opacity))
            .animation(.spring(response: 0.4), value: coordinator.showSessionSummary)
        }
    }
    
    // MARK: - Helpers
    
    private func sessionRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack {
            Text(icon).font(.system(size: 18))
            Text(label)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }
    
    private func phaseColor(_ phase: BandSyncEngine.ArrangementPhase) -> Color {
        switch phase {
        case .intro:  return .blue
        case .verse:  return .teal
        case .build:  return .orange
        case .chorus: return .pink
        }
    }
    
    private var centsColor: Color {
        let abs = abs(coordinator.currentNote.centsOffset)
        if abs < 10 { return .green }
        if abs < 25 { return .yellow }
        return .orange
    }
}

// MARK: - Cents Bar

struct CentsBarView: View {
    let cents: Float

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.1))
                Rectangle()
                    .fill(.white.opacity(0.3))
                    .frame(width: 2)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                Circle()
                    .fill(indicatorColor)
                    .frame(width: 12, height: 12)
                    .position(
                        x: geo.size.width / 2 + CGFloat(cents / 50.0) * geo.size.width / 2,
                        y: geo.size.height / 2
                    )
                    .shadow(color: indicatorColor.opacity(0.5), radius: 4)
            }
        }
    }

    private var indicatorColor: Color {
        let abs = abs(cents)
        if abs < 10 { return .green }
        if abs < 25 { return .yellow }
        return .orange
    }
}

// MARK: - Input Level

struct InputLevelView: View {
    let level: Float

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.1))
                Capsule()
                    .fill(LinearGradient(
                        colors: [.green, .yellow, .red],
                        startPoint: .leading, endPoint: .trailing
                    ))
                    .frame(width: max(0, geo.size.width * CGFloat(min(level * 5, 1.0))))
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
