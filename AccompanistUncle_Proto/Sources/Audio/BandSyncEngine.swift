import Foundation
import Combine

/// Professional accompaniment engine that creates musically intelligent backing tracks.
/// Uses diatonic harmony, groove patterns, walking bass, and dynamic arrangement.
final class BandSyncEngine: ObservableObject {
    
    // MARK: - Dependencies
    private let bandEngine: BandEngine
    private let pitchDetector: PitchDetector
    private let audioEngine: AudioEngine
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Published State
    @Published var currentBPM: Double = 90.0 {
        didSet { if isPlaying { rescheduleMetronome() } }
    }
    @Published var isPlaying: Bool = false
    @Published var intensity: Float = 0.0
    @Published var currentChordName: String = "–"
    @Published var currentStyle: StylePreset = .pop
    @Published var chordHistory: [String] = []
    @Published var currentBeat: Int = 0
    @Published var arrangementPhase: ArrangementPhase = .intro
    
    // MARK: - Arrangement Arc (Stage 6)
    enum ArrangementPhase: String {
        case intro   = "Intro"
        case verse   = "Verse"
        case build   = "Build"
        case chorus  = "Chorus"
    }
    
    // MARK: - Musical State
    private var beatTimer: Timer?
    private var subBeatCount: Int = 0
    private var measureCount: Int = 0
    private var lastPeakTime: TimeInterval = Date().timeIntervalSince1970
    private var recentIntervals: [TimeInterval] = []
    private var previousLevel: Float = 0.0
    
    // Stage 1: Listen & Wait
    private var singerMeasureCount: Int = 0  // How many measures singer has actually sung
    
    // Stage 2: Dynamic Sensitivity  
    private var targetIntensity: Float = 0.0
    private var smoothedIntensity: Float = 0.0  // LPF-filtered intensity
    
    // Stage 3: Musical Space
    private var density: Float = 0.0  // 0.0~1.0 how much the band plays
    
    // Stage 5: Rhythmic Feel
    private var swingOffset: TimeInterval = 0.0  // Timing offset for swing
    
    // Stage 7: Fills & Call-Response
    private var lastSilenceStartTime: Date = Date()
    private var isInSilence: Bool = false
    private var fillPlayed: Bool = false  // Only one fill per silence gap
    
    // Stage 4: Voice Leading — previous voicing for smooth movement
    private var previousVoicing: [UInt8] = [60, 64, 67]
    
    // MARK: - Continuity & Momentum
    private let minimumIntensity: Float = 0.08  // Much lower — band truly quiet when singer is quiet
    private let momentumDuration: TimeInterval = 4.0
    private var lastSingTime: Date = Date()
    private var hasEverSung: Bool = false
    private let chordHoldMeasures: Int = 1  // React faster to melody changes
    private var lastChordChangeMeasure: Int = 0
    private var confirmedChordNotes: [UInt8] = [60, 64, 67]
    private var confirmedChordName: String = "C"
    
    // Detected harmonic context
    private var currentKeyRoot: Int = 0
    private var currentKeyIsMinor: Bool = false
    private var currentChordIndex: Int = 0
    private var currentChordRoot: UInt8 = 60
    private var currentChordNotes: [UInt8] = [60, 64, 67]
    private var previousChordRoot: UInt8 = 60
    
    // Notes currently playing (for proper note-off)
    private var activePianoNotes: [UInt8] = []
    private var activeGuitarNotes: [UInt8] = []
    private var activeBassNote: UInt8? = nil
    
    // MARK: - Diatonic Chord Tables (7th chord support)
    private let majorScaleIntervals = [0, 2, 4, 5, 7, 9, 11]
    private let minorScaleIntervals = [0, 2, 3, 5, 7, 8, 10]
    
    // Triad qualities (fallback for rock/simple styles)
    private let majorChordQualities: [ChordQuality] = [.major, .minor, .minor, .major, .major, .minor, .dim]
    private let minorChordQualities: [ChordQuality] = [.minor, .dim, .major, .minor, .minor, .major, .major]
    
    // 7th chord qualities (for jazz/ballad/pop — richer harmony)
    private let major7thQualities: [ChordQuality] = [.maj7, .min7, .min7, .maj7, .dom7, .min7, .min7b5]
    private let minor7thQualities: [ChordQuality] = [.min7, .min7b5, .maj7, .min7, .min7, .maj7, .dom7]
    
    private enum ChordQuality {
        case major, minor, dim
        case maj7, min7, dom7, min7b5  // 7th chords
        
        /// Interval from root to 3rd
        var thirdInterval: UInt8 {
            switch self {
            case .major, .maj7, .dom7: return 4
            case .minor, .min7, .min7b5, .dim: return 3
            }
        }
        
        /// Interval from root to 5th
        var fifthInterval: UInt8 {
            switch self {
            case .dim, .min7b5: return 6
            default: return 7
            }
        }
        
        /// Interval from root to 7th (nil for triads)
        var seventhInterval: UInt8? {
            switch self {
            case .maj7: return 11
            case .min7, .min7b5: return 10
            case .dom7: return 10
            case .major, .minor, .dim: return nil
            }
        }
        
        /// Display suffix for chord name
        var displaySuffix: String {
            switch self {
            case .major: return ""
            case .minor: return "m"
            case .dim:   return "dim"
            case .maj7:  return "maj7"
            case .min7:  return "m7"
            case .dom7:  return "7"
            case .min7b5: return "m7♭5"
            }
        }
    }
    
    /// Whether the current style should use 7th chords
    private var use7thChords: Bool {
        if currentStyle == .pop { return density > 0.4 }  // Pop: only when busier
        return currentStyle.uses7thChords
    }
    
    // MARK: - Init
    
    init(bandEngine: BandEngine, pitchDetector: PitchDetector, audioEngine: AudioEngine) {
        self.bandEngine = bandEngine
        self.pitchDetector = pitchDetector
        self.audioEngine = audioEngine
        setupObservers()
    }
    
    // MARK: - Observers
    
    private func setupObservers() {
        audioEngine.$inputLevel
            .receive(on: DispatchQueue.main)
            .sink { [weak self] level in
                self?.processDynamics(level: level)
            }
            .store(in: &cancellables)
    }
    
    private func processDynamics(level: Float) {
        let rawIntensity = min(max(level * 4.0, 0.0), 1.0)
        
        // Track when singer is actually singing (lower threshold so band starts easily)
        if rawIntensity > 0.05 {
            lastSingTime = Date()
            hasEverSung = true
            
            // Stage 7: End silence, allow new fill next time
            if isInSilence {
                isInSilence = false
                fillPlayed = false
            }
        }
        
        // How long since the singer last sang
        let silenceDuration = Date().timeIntervalSince(lastSingTime)
        
        // Stage 7: Detect silence onset for fill opportunities
        if silenceDuration > 0.8 && !isInSilence && hasEverSung {
            isInSilence = true
            lastSilenceStartTime = Date()
        }
        
        // ── Stage 2: Asymmetric LPF ──
        // Fast attack (follow singer UP quickly), very slow release (fade gracefully)
        targetIntensity = rawIntensity
        if targetIntensity > smoothedIntensity {
            // Rising: follow quickly (0.3 coefficient)
            smoothedIntensity = smoothedIntensity * 0.7 + targetIntensity * 0.3
        } else if silenceDuration < momentumDuration {
            // Short silence (breathing): extremely slow decay
            smoothedIntensity = smoothedIntensity * 0.985 + targetIntensity * 0.015
        } else {
            // Long silence: gradual fade
            smoothedIntensity = smoothedIntensity * 0.97 + targetIntensity * 0.03
        }
        
        // Apply minimum intensity floor once singing has begun
        if hasEverSung {
            smoothedIntensity = max(smoothedIntensity, minimumIntensity)
        }
        
        // Expose to UI
        intensity = smoothedIntensity
        
        // ── Stage 3: Density calculation ──
        // density controls how many instruments play and how dense the rhythm is
        density = min(smoothedIntensity * 1.5, 1.0)
        
        // ── Stage 6: Arrangement Arc ──
        updateArrangementPhase()
        
        // ── Stage 1: Singer measure counting ──
        if rawIntensity > 0.15 {
            // Rough: count each ~2 seconds of singing as 1 measure @ 120 BPM
            // (more accurate count happens in playSubBeat)
        }
        
        // BPM estimation via onset detection
        let levelRise = rawIntensity - previousLevel
        previousLevel = rawIntensity
        
        if levelRise > 0.05 && rawIntensity > 0.08 {
            let now = Date().timeIntervalSince1970
            let interval = now - lastPeakTime
            
            if interval > 0.2 && interval < 2.5 {
                recentIntervals.append(interval)
                if recentIntervals.count > 8 { recentIntervals.removeFirst() }
                
                if recentIntervals.count >= 3 {
                    let sorted = recentIntervals.sorted()
                    let medianInterval = sorted[sorted.count / 2]
                    let estimatedBPM = 60.0 / medianInterval
                    let clampedBPM = min(max(estimatedBPM, currentStyle.bpmRange.lowerBound),
                                         currentStyle.bpmRange.upperBound)
                    currentBPM = currentBPM * 0.8 + clampedBPM * 0.2
                }
            }
            lastPeakTime = now
        }
        
        // ── Volume scaling with arrangement phase awareness ──
        let phaseMultiplier: Float
        switch arrangementPhase {
        case .intro:  phaseMultiplier = 0.3
        case .verse:  phaseMultiplier = 0.55
        case .build:  phaseMultiplier = 0.8
        case .chorus: phaseMultiplier = 1.0
        }
        
        let baseVol = smoothedIntensity * phaseMultiplier
        let balance = currentStyle.volumeBalance
        
        bandEngine.drumVolume = max(0.1, baseVol * balance.drums)
        bandEngine.guitarVolume = max(0.05, baseVol * balance.guitar)
        bandEngine.bassVolume = max(0.15, baseVol * balance.bass)
        bandEngine.pianoVolume = max(0.1, baseVol * balance.piano)
    }
    
    /// Stage 6: Auto-transition arrangement phases based on measures + intensity
    private func updateArrangementPhase() {
        guard hasEverSung else {
            arrangementPhase = .intro
            return
        }
        
        let avgIntensity = smoothedIntensity
        
        if singerMeasureCount < 4 {
            arrangementPhase = .intro
        } else if singerMeasureCount < 12 {
            arrangementPhase = .verse
        } else if singerMeasureCount < 16 || (avgIntensity > 0.5 && arrangementPhase == .verse) {
            arrangementPhase = .build
        } else {
            arrangementPhase = .chorus
        }
        
        // Allow cycling back: if intensity drops significantly during chorus, go to verse
        if arrangementPhase == .chorus && avgIntensity < 0.2 && singerMeasureCount > 20 {
            arrangementPhase = .verse
            singerMeasureCount = 5  // Reset to verse phase
        }
    }
    
    /// Hermite smooth step function for natural curves
    private func smoothStep(_ x: Float, edge0: Float, edge1: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }
    
    // MARK: - Harmony Engine
    
    /// Determines the best chord to play based on the detected key and current melody note
    private func updateHarmony() {
        let silenceDuration = Date().timeIntervalSince(lastSingTime)
        let keyResult = pitchDetector.detectedNote
        let currentPitch = keyResult.midiNumber > 0 ? keyResult.midiNumber : -1
        
        // STABILITY: During silence, keep the confirmed chord — don't change anything
        if silenceDuration > 0.6 || currentPitch < 0 {
            // Use the last confirmed chord — band continues playing it
            currentChordNotes = confirmedChordNotes
            currentChordName = confirmedChordName
            return
        }
        
        // STABILITY: Don't change chords too frequently (hold for at least N measures)
        let measuresSinceChange = measureCount - lastChordChangeMeasure
        if measuresSinceChange < chordHoldMeasures {
            return  // Keep current chord
        }
        
        // Advance chord progression every measure
        let progressions = currentKeyIsMinor ? currentStyle.minorProgressions : currentStyle.majorProgressions
        let selectedProg = progressions[(measureCount / 2) % progressions.count]
        let measureInPhrase = measureCount % 4
        currentChordIndex = selectedProg[measureInPhrase]
        
        // Get the scale degree intervals
        let scaleIntervals = currentKeyIsMinor ? minorScaleIntervals : majorScaleIntervals
        
        // Select triad or 7th chord quality based on style
        let chordQualities: [ChordQuality]
        if use7thChords {
            chordQualities = currentKeyIsMinor ? minor7thQualities : major7thQualities
        } else {
            chordQualities = currentKeyIsMinor ? minorChordQualities : majorChordQualities
        }
        
        let degreeRoot = (currentKeyRoot + scaleIntervals[currentChordIndex]) % 12
        let quality = chordQualities[currentChordIndex]
        
        // Build chord in octave 3 (MIDI 48-59)
        previousChordRoot = currentChordRoot
        currentChordRoot = UInt8(48 + degreeRoot)
        
        let third = currentChordRoot + quality.thirdInterval
        let fifth = currentChordRoot + quality.fifthInterval
        
        // Build 3 or 4 note voicing
        if let seventhInterval = quality.seventhInterval {
            let seventh = currentChordRoot + seventhInterval
            currentChordNotes = [currentChordRoot, third, fifth, seventh]
        } else {
            currentChordNotes = [currentChordRoot, third, fifth]
        }
        
        // Confirm this chord (lock it for silent periods)
        confirmedChordNotes = currentChordNotes
        lastChordChangeMeasure = measureCount
        
        // Build chord name for display
        let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        currentChordName = "\(noteNames[degreeRoot])\(quality.displaySuffix)"
        confirmedChordName = currentChordName
        
        // If we have live pitch data, try to adapt chord to melody
        if currentPitch > 0 {
            let pitchClass = currentPitch % 12
            adaptChordToMelody(pitchClass: pitchClass, scaleIntervals: scaleIntervals, chordQualities: chordQualities)
        }
    }
    
    /// Adjusts chord selection if the melody note strongly suggests a different chord
    private func adaptChordToMelody(pitchClass: Int, scaleIntervals: [Int], chordQualities: [ChordQuality]) {
        let relPitch = (pitchClass - currentKeyRoot + 12) % 12
        
        // Check if current melody note is part of the current chord
        let chordContainsMelody = currentChordNotes.contains { note in
            Int(note) % 12 == pitchClass
        }
        
        // If melody note fits current chord, keep it (good voice leading)
        if chordContainsMelody { return }
        
        // If melody note doesn't fit, find the chord that contains it
        // Prefer chords where the melody is the 3rd or 5th (not root — that sounds too obvious)
        for (degree, interval) in scaleIntervals.enumerated() {
            let chordRoot = (currentKeyRoot + interval) % 12
            let quality = chordQualities[degree]
            let chordThird = (chordRoot + Int(quality.thirdInterval)) % 12
            let chordFifth = (chordRoot + Int(quality.fifthInterval)) % 12
            
            if pitchClass == chordThird || pitchClass == chordFifth {
                // This chord contains our melody note as 3rd or 5th — use it!
                previousChordRoot = currentChordRoot
                currentChordRoot = UInt8(48 + chordRoot)
                
                let third = currentChordRoot + quality.thirdInterval
                let fifth = currentChordRoot + quality.fifthInterval
                
                if let seventhInterval = quality.seventhInterval {
                    let seventh = currentChordRoot + seventhInterval
                    currentChordNotes = [currentChordRoot, third, fifth, seventh]
                } else {
                    currentChordNotes = [currentChordRoot, third, fifth]
                }
                
                let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
                currentChordName = "\(noteNames[chordRoot])\(quality.displaySuffix)"
                return
            }
        }
    }
    
    // MARK: - Key Tracking
    
    /// Updates key root from AudioCoordinator's KeyDetector
    func updateKey(root: Int, isMinor: Bool) {
        if root != currentKeyRoot || isMinor != currentKeyIsMinor {
            currentKeyRoot = root
            currentKeyIsMinor = isMinor
        }
    }
    
    // MARK: - Metronome (8th note resolution)
    
    func toggleSync() {
        isPlaying.toggle()
        if isPlaying {
            resetState()  // Fresh start for new song
            scheduleNextSubBeat()
        } else {
            beatTimer?.invalidate()
            beatTimer = nil
            stopAllNotes()
        }
    }
    
    /// Resets ALL musical state for a fresh start (new song)
    private func resetState() {
        subBeatCount = 0
        measureCount = 0
        singerMeasureCount = 0
        intensity = 0.0
        smoothedIntensity = 0.0
        targetIntensity = 0.0
        density = 0.0
        currentBPM = currentStyle.defaultBPM
        arrangementPhase = .intro
        
        // Reset harmonic state
        currentKeyRoot = 0
        currentKeyIsMinor = false
        currentChordIndex = 0
        currentChordRoot = 60
        currentChordNotes = [60, 64, 67]
        previousChordRoot = 60
        confirmedChordNotes = [60, 64, 67]
        confirmedChordName = "C"
        currentChordName = "–"
        previousVoicing = [60, 64, 67]
        
        // Reset momentum/continuity
        lastSingTime = Date()
        hasEverSung = false
        lastChordChangeMeasure = 0
        
        // Reset BPM tracking
        lastPeakTime = Date().timeIntervalSince1970
        recentIntervals = []
        previousLevel = 0.0
        
        // Reset fill/silence tracking
        isInSilence = false
        fillPlayed = false
        lastSilenceStartTime = Date()
        
        // Clear history
        chordHistory = []
        
        // Clear active notes
        stopAllNotes()
    }
    
    private func rescheduleMetronome() {
        beatTimer?.invalidate()
        scheduleNextSubBeat()
    }
    
    // Stage 5: Swing timing
    private func scheduleNextSubBeat() {
        guard isPlaying else { return }
        let baseInterval = 30.0 / currentBPM  // 8th note duration
        
        // Apply swing: lengthens downbeats, shortens upbeats
        let swing = currentStyle.drumConfig.swingFactor
        let isUpBeat = (subBeatCount % 2) == 1
        let swungInterval: TimeInterval
        if swing > 0 && isUpBeat {
            swungInterval = baseInterval * (1.0 - swing * 0.3)  // Shorter upbeat
        } else if swing > 0 {
            swungInterval = baseInterval * (1.0 + swing * 0.3)  // Longer downbeat
        } else {
            swungInterval = baseInterval
        }
        
        beatTimer = Timer.scheduledTimer(withTimeInterval: swungInterval, repeats: false) { [weak self] _ in
            self?.playSubBeat()
            self?.scheduleNextSubBeat()
        }
    }
    
    // MARK: - Main Playback Engine (All 8 Stages)
    
    private func playSubBeat() {
        let subBeatInMeasure = subBeatCount % 8
        let beatInMeasure = subBeatInMeasure / 2
        let isDownBeat = subBeatInMeasure % 2 == 0
        
        // Update harmony at the start of each measure
        if subBeatInMeasure == 0 {
            updateHarmony()
            measureCount += 1
            
            // Stage 1: Count measures where singer is actually singing
            if smoothedIntensity > 0.15 {
                singerMeasureCount += 1
            }
            
            // Append to chord history (keep last 8)
            if currentChordName != "–" {
                chordHistory.append(currentChordName)
                if chordHistory.count > 8 { chordHistory.removeFirst() }
            }
        }
        
        // REAL-TIME melody tracking: on every downbeat, check if melody
        // suggests a chord change (makes the band feel responsive to singing)
        if isDownBeat && subBeatInMeasure != 0 {
            let pitch = pitchDetector.detectedNote
            if pitch.midiNumber > 0 {
                let pitchClass = Int(pitch.midiNumber) % 12
                let scaleIntervals = currentKeyIsMinor ? minorScaleIntervals : majorScaleIntervals
                let chordQualities: [ChordQuality]
                if use7thChords {
                    chordQualities = currentKeyIsMinor ? minor7thQualities : major7thQualities
                } else {
                    chordQualities = currentKeyIsMinor ? minorChordQualities : majorChordQualities
                }
                adaptChordToMelody(pitchClass: pitchClass, scaleIntervals: scaleIntervals, chordQualities: chordQualities)
            }
        }
        
        // Update beat counter for UI
        if isDownBeat {
            currentBeat = beatInMeasure
        }
        
        // ── Stage 1: Listen & Wait ──
        // Don't play anything until singer has been detected
        guard hasEverSung else {
            subBeatCount += 1
            return
        }
        
        // Velocity scaling based on smoothed intensity + arrangement phase
        let velScale = max(0.4, min(smoothedIntensity * 1.5 + 0.2, 1.0))
        
        // Per-instrument velocity scale using genre volume balance
        let balance = currentStyle.volumeBalance
        let drumVelScale = velScale * balance.drums
        let bassVelScale = velScale * balance.bass
        let pianoVelScale = velScale * balance.piano
        let guitarVelScale = velScale * balance.guitar
        
        // ── Stage 1: Progressive instrument entry ──
        let drumAllowed = true
        let bassAllowed = measureCount >= 1 || arrangementPhase != .intro
        let pianoAllowed = measureCount >= 2 || arrangementPhase == .build || arrangementPhase == .chorus
        let guitarAllowed = measureCount >= 3 || arrangementPhase == .chorus
        
        // ALL instruments play on their OWN rhythm patterns (defined in StylePreset).
        // No artificial time-splitting — let each instrument's pattern create natural interplay.
        
        // 1. DRUMS
        if drumAllowed {
            playDrums(subBeat: subBeatInMeasure, velScale: drumVelScale)
        }
        
        // 2. BASS (locks with drum kick for cohesion)
        if bassAllowed {
            playBass(subBeat: subBeatInMeasure, beatInMeasure: beatInMeasure, isDownBeat: isDownBeat, velScale: bassVelScale)
        }
        
        // 3. PIANO (follows its own comp pattern from StylePreset)
        if pianoAllowed {
            playPiano(subBeat: subBeatInMeasure, beatInMeasure: beatInMeasure, isDownBeat: isDownBeat, velScale: pianoVelScale)
        }
        
        // 4. GUITAR (follows its own strum pattern from StylePreset)
        if guitarAllowed {
            playGuitar(subBeat: subBeatInMeasure, beatInMeasure: beatInMeasure, isDownBeat: isDownBeat, velScale: guitarVelScale)
        }
        
        // ── Stage 7: Fill during singer silence ──
        if isInSilence && !fillPlayed && subBeatInMeasure == 0 {
            let silenceLen = Date().timeIntervalSince(lastSilenceStartTime)
            if silenceLen > 1.0 && silenceLen < 3.0 {
                playFill()
                fillPlayed = true
            }
        }
        
        subBeatCount += 1
    }
    
    // MARK: - Stage 7: Fill Pattern
    
    private func playFill() {
        // Choose fill type based on arrangement phase
        if density > 0.6 && bandEngine.drumEnabled {
            // Drum tom fill: descending toms
            let tomNotes: [UInt8] = [50, 47, 45, 43]  // High tom → Floor tom
            for (i, tom) in tomNotes.enumerated() {
                let vel = UInt8(min(Float(65 + i * 8) * smoothedIntensity, 100))
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.1) { [weak self] in
                    self?.bandEngine.drumSampler.startNote(tom, withVelocity: vel, onChannel: 9)
                }
            }
        } else {
            // Piano arpeggio fill: chord tones upward
            guard bandEngine.pianoEnabled else { return }
            let notes = currentChordNotes
            for (i, note) in notes.enumerated() {
                let fillNote = note + 12
                let vel = UInt8(min(Float(50 + i * 10) * smoothedIntensity, 90))
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.08) { [weak self] in
                    self?.bandEngine.pianoSampler.startNote(fillNote, withVelocity: vel, onChannel: 0)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        self?.bandEngine.pianoSampler.stopNote(fillNote, onChannel: 0)
                    }
                }
            }
        }
    }
    
    // MARK: - Drum Patterns (Stage 3: density-aware, expanded percussion)
    
    private func playDrums(subBeat: Int, velScale: Float) {
        guard bandEngine.drumEnabled else { return }
        
        let drumCfg = currentStyle.drumConfig
        let isFillMeasure = (measureCount % drumCfg.fillFrequency == drumCfg.fillFrequency - 1) && subBeat >= 4
        
        let pattern: [(kick: UInt8, snare: UInt8, hihat: UInt8)]
        if isFillMeasure {
            pattern = drumCfg.fillPattern
        } else {
            let patternIdx = (measureCount / 2) % drumCfg.patterns.count
            pattern = drumCfg.patterns[patternIdx]
        }
        
        let hit = pattern[subBeat]
        
        // Stage 3: In low density, only play on strong beats
        if density < 0.3 {
            if subBeat % 2 == 0 && hit.hihat > 0 {
                let vel = UInt8(min(Float(hit.hihat) * velScale * 0.5, 80))
                let cymbalNote: UInt8 = currentStyle.usesRideCymbal ? 51 : 42
                bandEngine.drumSampler.startNote(cymbalNote, withVelocity: vel, onChannel: 9)
            }
            return
        }
        
        // Stage 3: Medium density — kick and hihat only
        if density < 0.6 {
            if hit.kick > 0 {
                let vel = UInt8(min(Float(hit.kick) * velScale * 0.7, 100))
                bandEngine.drumSampler.startNote(36, withVelocity: vel, onChannel: 9)
            }
            if hit.hihat > 0 {
                let vel = UInt8(min(Float(hit.hihat) * velScale * 0.6, 90))
                let cymbalNote: UInt8 = currentStyle.usesRideCymbal ? 51 : 42
                bandEngine.drumSampler.startNote(cymbalNote, withVelocity: vel, onChannel: 9)
            }
            return
        }
        
        // Full density — all drums with extended percussion
        
        // KICK
        if hit.kick > 0 {
            let vel = UInt8(min(Float(hit.kick) * velScale, 127))
            bandEngine.drumSampler.startNote(36, withVelocity: vel, onChannel: 9)
        }
        
        // SNARE (or cross-stick for gentle styles)
        if hit.snare > 0 {
            let snareNote: UInt8
            let snareVel: UInt8
            
            if currentStyle.usesCrossStick && arrangementPhase == .verse && subBeat % 4 != 2 {
                // Cross-stick (37) for gentle ghost notes
                snareNote = 37
                snareVel = UInt8(min(Float(hit.snare) * velScale * 0.35, 55))
            } else if currentStyle.usesCrossStick && subBeat % 4 != 2 {
                // Ghost note on regular snare
                snareNote = 38
                snareVel = UInt8(min(Float(hit.snare) * velScale * 0.4, 60))
            } else {
                snareNote = 38
                snareVel = UInt8(min(Float(hit.snare) * velScale, 127))
            }
            bandEngine.drumSampler.startNote(snareNote, withVelocity: snareVel, onChannel: 9)
        }
        
        // CYMBAL: hihat(42) / ride(51) / open hihat(46)
        if hit.hihat > 0 {
            let cymbalNote: UInt8
            let vel = UInt8(min(Float(hit.hihat) * velScale, 127))
            
            if currentStyle.usesRideCymbal {
                // Ride cymbal as primary time-keeping
                cymbalNote = 51
            } else if currentStyle.usesOpenHihat && subBeat == 3 && density > 0.7 {
                // Syncopated open hihat at high energy
                cymbalNote = 46
            } else {
                cymbalNote = 42  // Closed hihat (default)
            }
            bandEngine.drumSampler.startNote(cymbalNote, withVelocity: vel, onChannel: 9)
        }
        
        // CRASH: beat 1 of chorus measures (every 4th measure)
        if subBeat == 0 && arrangementPhase == .chorus && measureCount % 4 == 0 {
            let crashVel = UInt8(min(90.0 * velScale, 110))
            bandEngine.drumSampler.startNote(49, withVelocity: crashVel, onChannel: 9)
        }
    }
    
    // MARK: - Bass Patterns (Stage 8: lock with kick)
    
    private func playBass(subBeat: Int, beatInMeasure: Int, isDownBeat: Bool, velScale: Float) {
        guard bandEngine.bassEnabled else { return }
        
        // Stop previous bass note
        if let prev = activeBassNote {
            bandEngine.bassSampler.stopNote(prev, onChannel: 0)
            activeBassNote = nil
        }
        
        let bassRoot = UInt8(Int(currentChordRoot) % 12 + 36)
        let bassFifth = bassRoot + 7
        let bassOctave = bassRoot + 12
        let approachNote = bassRoot > 36 ? bassRoot - 1 : bassRoot + 1
        
        var noteToPlay: UInt8? = nil
        var velocity: UInt8 = 0
        
        // Stage 3: In low density, only play root on beat 1
        if density < 0.3 {
            if subBeat == 0 {
                noteToPlay = bassRoot
                velocity = UInt8(min(Float(70) * velScale, 100))
            }
        }
        // Medium density: root-fifth pattern
        else if density < 0.6 {
            switch subBeat {
            case 0:
                noteToPlay = bassRoot
                velocity = UInt8(min(Float(85) * velScale, 110))
            case 4:
                noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                velocity = UInt8(min(Float(70) * velScale, 100))
            default: break
            }
        }
        // Full density: style-specific bass
        else {
            switch currentStyle.bassStyle {
            case .sustained:
                // Long notes, root-fifth
                if subBeat == 0 {
                    noteToPlay = bassRoot
                    velocity = UInt8(min(Float(90) * velScale, 115))
                } else if subBeat == 4 {
                    noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                    velocity = UInt8(min(Float(70) * velScale, 100))
                }
            case .walking:
                // Chromatic walking bass (jazz/blues)
                switch subBeat {
                case 0: noteToPlay = bassRoot; velocity = UInt8(min(Float(90) * velScale, 110))
                case 2: noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                        velocity = UInt8(min(Float(75) * velScale, 100))
                case 4: noteToPlay = bassOctave > 60 ? bassRoot : bassOctave
                        velocity = UInt8(min(Float(80) * velScale, 105))
                case 6: noteToPlay = approachNote
                        velocity = UInt8(min(Float(70) * velScale, 95))
                default: break
                }
            case .driving:
                // Rock/trot: steady 8th notes alternating root-fifth
                if isDownBeat {
                    noteToPlay = (subBeat == 0 || subBeat == 4) ? bassRoot : bassFifth > 60 ? bassFifth - 12 : bassFifth
                    velocity = UInt8(min(Float(100) * velScale, 120))
                }
            case .syncopated:
                // Pop: root with syncopation
                switch subBeat {
                case 0: noteToPlay = bassRoot; velocity = UInt8(min(Float(95) * velScale, 115))
                case 3: noteToPlay = bassRoot; velocity = UInt8(min(Float(65) * velScale, 85))
                case 4: noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                        velocity = UInt8(min(Float(80) * velScale, 105))
                case 6: noteToPlay = approachNote
                        velocity = UInt8(min(Float(60) * velScale, 80))
                default: break
                }
            case .octave:
                // R&B: octave jumps (neo-soul feel)
                switch subBeat {
                case 0: noteToPlay = bassRoot; velocity = UInt8(min(Float(90) * velScale, 115))
                case 2: noteToPlay = bassOctave > 60 ? bassRoot : bassOctave
                        velocity = UInt8(min(Float(70) * velScale, 95))
                case 4: noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                        velocity = UInt8(min(Float(80) * velScale, 105))
                case 7: noteToPlay = bassRoot; velocity = UInt8(min(Float(55) * velScale, 75))
                default: break
                }
            case .staccato:
                // Funk/reggae: short punchy notes
                switch subBeat {
                case 0: noteToPlay = bassRoot; velocity = UInt8(min(Float(100) * velScale, 120))
                case 3: noteToPlay = bassRoot; velocity = UInt8(min(Float(70) * velScale, 90))
                case 4: noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                        velocity = UInt8(min(Float(85) * velScale, 105))
                default: break
                }
            case .fingerpick:
                // Bossa: gentle root-fifth alternation
                switch subBeat {
                case 0: noteToPlay = bassRoot; velocity = UInt8(min(Float(75) * velScale, 95))
                case 4: noteToPlay = bassFifth > 60 ? bassFifth - 12 : bassFifth
                        velocity = UInt8(min(Float(60) * velScale, 85))
                default: break
                }
            }
        }
        
        if let note = noteToPlay, velocity > 0 {
            bandEngine.bassSampler.startNote(note, withVelocity: velocity, onChannel: 0)
            activeBassNote = note
        }
    }
    
    // MARK: - Piano Comping (Stage 4: voice leading, Stage 3: density-aware)
    
    private func playPiano(subBeat: Int, beatInMeasure: Int, isDownBeat: Bool, velScale: Float) {
        guard bandEngine.pianoEnabled else { return }
        
        // Stage 3: density-based comp rhythm
        let compBeats = currentStyle.pianoCompBeats
        guard compBeats.contains(subBeat) else { return }
        
        // Additional density gate: fewer notes when quiet
        if density < 0.4 && subBeat != 0 { return }
        
        // Stop previous notes
        for note in activePianoNotes {
            bandEngine.pianoSampler.stopNote(note, onChannel: 0)
        }
        
        // Stage 4: Voice leading — find closest voicing to previous
        let voicing = makeSmartVoicing()
        let velocityBase: Float = subBeat == 0 ? 85 : 65
        let velocity = UInt8(min(velocityBase * velScale, 110))
        
        for note in voicing {
            bandEngine.pianoSampler.startNote(note, withVelocity: velocity, onChannel: 0)
        }
        activePianoNotes = voicing
        previousVoicing = voicing
    }
    
    /// Stage 4: Smart voice leading — finds the inversion closest to the previous voicing
    /// Supports both 3-note (triad) and 4-note (7th chord) voicings
    private func makeSmartVoicing() -> [UInt8] {
        let notes = currentChordNotes
        guard notes.count >= 3 else { return notes }
        
        // Generate inversions based on chord size
        var inversions: [[UInt8]] = []
        
        if notes.count == 4 {
            // 4-note chord: root, 3rd, 5th, 7th
            let (r, t, f, s) = (notes[0], notes[1], notes[2], notes[3])
            inversions = [
                [r, t, f, s],                       // Root position
                [t, f, s, r + 12],                   // 1st inversion
                [f, s, r + 12, t + 12],              // 2nd inversion
                [s, r + 12, t + 12, f + 12],         // 3rd inversion
            ]
        } else {
            // 3-note chord: root, 3rd, 5th
            let (r, t, f) = (notes[0], notes[1], notes[2])
            inversions = [
                [r, t, f],
                [t, f, r + 12],
                [f, r + 12, t + 12],
            ]
        }
        
        // Find the inversion closest to the previous voicing (minimum total distance)
        var bestInversion = inversions[0]
        var bestDistance = Int.max
        
        for inv in inversions {
            // Compare as many notes as overlap between inv and previousVoicing
            let compareCount = min(inv.count, previousVoicing.count)
            let distance = (0..<compareCount).reduce(0) { sum, i in
                sum + abs(Int(inv[i]) - Int(previousVoicing[i]))
            }
            if distance < bestDistance {
                bestDistance = distance
                bestInversion = inv
            }
        }
        
        return bestInversion
    }
    
    // MARK: - Guitar Strumming (Stage 3: density-aware, Stage 8: interlock with piano)
    
    private func playGuitar(subBeat: Int, beatInMeasure: Int, isDownBeat: Bool, velScale: Float) {
        guard bandEngine.guitarEnabled else { return }
        
        // Check if this subBeat matches the style's strum pattern
        let strumPattern = currentStyle.guitarStrumPattern
        guard let strum = strumPattern.first(where: { $0.subBeat == subBeat }) else { return }
        
        // Stage 3: density gate
        if density < 0.5 && subBeat != 0 { return }
        
        // Stop previous guitar notes
        for note in activeGuitarNotes {
            bandEngine.guitarSampler.stopNote(note, onChannel: 0)
        }
        
        // Build guitar voicing (open string style, octave 3-4)
        let root = currentChordNotes[0]
        let third = currentChordNotes[1]
        let fifth = currentChordNotes[2]
        let guitarNotes: [UInt8] = [root, fifth, third + 12, root + 12]
        
        let velocity = UInt8(min(strum.velocity * velScale, 110))
        
        // Strum direction affects timing
        let strumDelay = strum.isUp ? 0.015 : 0.02
        let orderedNotes = strum.isUp ? guitarNotes.reversed() : Array(guitarNotes)
        
        for (i, note) in orderedNotes.enumerated() {
            if i == 0 {
                bandEngine.guitarSampler.startNote(note, withVelocity: velocity, onChannel: 0)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * strumDelay) { [weak self] in
                    self?.bandEngine.guitarSampler.startNote(note, withVelocity: velocity, onChannel: 0)
                }
            }
        }
        activeGuitarNotes = guitarNotes
    }
    
    // MARK: - Cleanup
    
    private func stopAllNotes() {
        for note in activePianoNotes {
            bandEngine.pianoSampler.stopNote(note, onChannel: 0)
        }
        for note in activeGuitarNotes {
            bandEngine.guitarSampler.stopNote(note, onChannel: 0)
        }
        if let bass = activeBassNote {
            bandEngine.bassSampler.stopNote(bass, onChannel: 0)
        }
        activePianoNotes = []
        activeGuitarNotes = []
        activeBassNote = nil
    }
}

