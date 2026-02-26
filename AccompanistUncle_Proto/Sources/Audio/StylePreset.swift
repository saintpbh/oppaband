import Foundation

/// Musical genre style presets that configure the band's playing behavior.
/// Each style defines drum patterns, BPM range, bass style, comp style, and instrument balance.
enum StylePreset: String, CaseIterable, Identifiable {
    case ballad   = "발라드"
    case pop      = "팝"
    case rock     = "록"
    case jazz     = "재즈"
    case rnb      = "R&B"
    case bossa    = "보사노바"
    case acoustic = "어쿠스틱"
    case trot     = "트로트"
    case blues    = "블루스"
    case funk     = "펑크"
    case worship  = "워십"
    case reggae   = "레게"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .ballad:   return "🎹"
        case .pop:      return "🎤"
        case .rock:     return "🎸"
        case .jazz:     return "🎷"
        case .rnb:      return "🎵"
        case .bossa:    return "🌴"
        case .acoustic: return "🪕"
        case .trot:     return "🇰🇷"
        case .blues:    return "🎺"
        case .funk:     return "🕺"
        case .worship:  return "✝️"
        case .reggae:   return "🏝️"
        }
    }
    
    var defaultBPM: Double {
        switch self {
        case .ballad:   return 72
        case .pop:      return 110
        case .rock:     return 130
        case .jazz:     return 95
        case .rnb:      return 85
        case .bossa:    return 120
        case .acoustic: return 100
        case .trot:     return 120
        case .blues:    return 85
        case .funk:     return 110
        case .worship:  return 76
        case .reggae:   return 75
        }
    }
    
    var bpmRange: ClosedRange<Double> {
        switch self {
        case .ballad:   return 55...95
        case .pop:      return 90...140
        case .rock:     return 110...170
        case .jazz:     return 70...130
        case .rnb:      return 65...105
        case .bossa:    return 100...140
        case .acoustic: return 75...135
        case .trot:     return 95...145
        case .blues:    return 65...115
        case .funk:     return 95...135
        case .worship:  return 60...100
        case .reggae:   return 55...95
        }
    }
    
    // MARK: - Genre-Specific Behavior Flags
    
    /// Use ride cymbal instead of hihat for time-keeping
    var usesRideCymbal: Bool {
        switch self {
        case .jazz, .blues, .bossa: return true
        default: return false
        }
    }
    
    /// Use cross-stick (rimshot) instead of snare in quiet passages
    var usesCrossStick: Bool {
        switch self {
        case .ballad, .bossa, .worship, .acoustic: return true
        default: return false
        }
    }
    
    /// Use open hihat on syncopated beats at high energy
    var usesOpenHihat: Bool {
        switch self {
        case .rock, .pop, .funk, .reggae: return true
        default: return false
        }
    }
    
    /// Automatically use 7th chord voicings
    var uses7thChords: Bool {
        switch self {
        case .jazz, .rnb, .bossa, .blues, .funk: return true
        case .ballad, .worship: return true
        case .pop: return false  // Only when density > 0.4 (handled in engine)
        case .rock, .trot, .acoustic, .reggae: return false
        }
    }
    
    /// Guitar is the lead instrument (louder, more prominent)
    var isGuitarLead: Bool {
        switch self {
        case .acoustic, .reggae, .rock, .funk: return true
        default: return false
        }
    }
    
    /// Piano is the lead instrument (arpeggio/pad role)
    var isPianoLead: Bool {
        switch self {
        case .worship, .ballad, .jazz, .rnb: return true
        default: return false
        }
    }
    
    // MARK: - Drum Configuration
    
    struct DrumConfig {
        let patterns: [[(kick: UInt8, snare: UInt8, hihat: UInt8)]]
        let fillPattern: [(kick: UInt8, snare: UInt8, hihat: UInt8)]
        let fillFrequency: Int
        let swingFactor: Double  // 0.0 = straight, 0.5 = full swing
    }
    
    var drumConfig: DrumConfig {
        switch self {
        case .ballad:
            return DrumConfig(
                patterns: [
                    [(kick: 80, snare:  0, hihat: 40),
                     (kick:  0, snare:  0, hihat: 30),
                     (kick:  0, snare: 60, hihat: 40),
                     (kick:  0, snare:  0, hihat: 30),
                     (kick: 60, snare:  0, hihat: 40),
                     (kick:  0, snare:  0, hihat: 30),
                     (kick:  0, snare: 50, hihat: 40),
                     (kick:  0, snare:  0, hihat: 35)],
                ],
                fillPattern: [
                    (kick: 70, snare:  0, hihat: 30),
                    (kick:  0, snare: 50, hihat:  0),
                    (kick:  0, snare: 55, hihat:  0),
                    (kick:  0, snare: 60, hihat:  0),
                    (kick:  0, snare: 65, hihat: 25),
                    (kick:  0, snare: 70, hihat:  0),
                    (kick: 60, snare: 75, hihat:  0),
                    (kick: 70, snare:  0, hihat: 45)],
                fillFrequency: 8,
                swingFactor: 0.0
            )
        case .pop:
            return DrumConfig(
                patterns: [
                    [(kick:100, snare:  0, hihat: 70),
                     (kick:  0, snare:  0, hihat: 50),
                     (kick:  0, snare: 95, hihat: 70),
                     (kick:  0, snare:  0, hihat: 50),
                     (kick: 90, snare:  0, hihat: 70),
                     (kick:  0, snare:  0, hihat: 50),
                     (kick:  0, snare: 95, hihat: 70),
                     (kick: 70, snare:  0, hihat: 50)],
                    [(kick:100, snare:  0, hihat: 75),
                     (kick:  0, snare:  0, hihat: 45),
                     (kick:  0, snare: 90, hihat: 70),
                     (kick: 80, snare:  0, hihat: 45),
                     (kick:  0, snare:  0, hihat: 70),
                     (kick:  0, snare: 40, hihat: 45),
                     (kick: 90, snare: 95, hihat: 70),
                     (kick:  0, snare:  0, hihat: 50)],
                ],
                fillPattern: [
                    (kick:100, snare:  0, hihat: 70),
                    (kick:  0, snare: 80, hihat:  0),
                    (kick:  0, snare: 85, hihat:  0),
                    (kick:  0, snare: 90, hihat:  0),
                    (kick:  0, snare: 95, hihat: 50),
                    (kick:  0, snare:100, hihat:  0),
                    (kick:100, snare:110, hihat:  0),
                    (kick:110, snare:  0, hihat: 90)],
                fillFrequency: 4,
                swingFactor: 0.0
            )
        case .rock:
            return DrumConfig(
                patterns: [
                    [(kick:120, snare:  0, hihat: 90),
                     (kick:  0, snare:  0, hihat: 70),
                     (kick:  0, snare:110, hihat: 90),
                     (kick:  0, snare:  0, hihat: 70),
                     (kick:110, snare:  0, hihat: 90),
                     (kick:100, snare:  0, hihat: 70),
                     (kick:  0, snare:110, hihat: 90),
                     (kick:  0, snare:  0, hihat: 80)],
                    [(kick:120, snare:  0, hihat: 85),
                     (kick:100, snare:  0, hihat: 65),
                     (kick:  0, snare:110, hihat: 85),
                     (kick:  0, snare:  0, hihat: 65),
                     (kick:110, snare:  0, hihat: 85),
                     (kick:100, snare: 50, hihat: 65),
                     (kick:  0, snare:115, hihat: 85),
                     (kick: 90, snare:  0, hihat: 70)],
                ],
                fillPattern: [
                    (kick:110, snare:  0, hihat: 80),
                    (kick:  0, snare: 90, hihat:  0),
                    (kick:  0, snare: 95, hihat:  0),
                    (kick:  0, snare:100, hihat:  0),
                    (kick:100, snare:105, hihat: 60),
                    (kick:  0, snare:110, hihat:  0),
                    (kick:110, snare:120, hihat:  0),
                    (kick:120, snare:  0, hihat:100)],
                fillFrequency: 4,
                swingFactor: 0.0
            )
        case .jazz:
            return DrumConfig(
                patterns: [
                    // Swing ride pattern
                    [(kick: 70, snare:  0, hihat: 80),
                     (kick:  0, snare:  0, hihat: 30),
                     (kick:  0, snare:  0, hihat: 65),
                     (kick:  0, snare: 40, hihat: 30),
                     (kick: 60, snare:  0, hihat: 80),
                     (kick:  0, snare:  0, hihat: 30),
                     (kick:  0, snare: 35, hihat: 65),
                     (kick:  0, snare:  0, hihat: 35)],
                ],
                fillPattern: [
                    (kick: 60, snare:  0, hihat: 70),
                    (kick:  0, snare: 50, hihat:  0),
                    (kick:  0, snare: 55, hihat: 30),
                    (kick:  0, snare: 60, hihat:  0),
                    (kick:  0, snare: 65, hihat: 30),
                    (kick:  0, snare: 70, hihat:  0),
                    (kick: 50, snare: 75, hihat: 30),
                    (kick: 65, snare:  0, hihat: 70)],
                fillFrequency: 8,
                swingFactor: 0.33
            )
        case .rnb:
            return DrumConfig(
                patterns: [
                    // 16-beat R&B groove: hihat on every sub-beat, soft kick pattern
                    [(kick: 85, snare:  0, hihat: 55),
                     (kick:  0, snare:  0, hihat: 40),
                     (kick:  0, snare: 70, hihat: 55),
                     (kick:  0, snare:  0, hihat: 40),
                     (kick: 70, snare:  0, hihat: 55),
                     (kick:  0, snare:  0, hihat: 40),
                     (kick:  0, snare: 65, hihat: 55),
                     (kick: 60, snare:  0, hihat: 45)],
                ],
                fillPattern: [
                    (kick: 75, snare:  0, hihat: 40),
                    (kick:  0, snare: 55, hihat: 35),
                    (kick:  0, snare: 58, hihat:  0),
                    (kick:  0, snare: 62, hihat: 35),
                    (kick:  0, snare: 65, hihat:  0),
                    (kick:  0, snare: 70, hihat: 35),
                    (kick: 60, snare: 75, hihat:  0),
                    (kick: 70, snare:  0, hihat: 55)],
                fillFrequency: 8,
                swingFactor: 0.1
            )
        case .bossa:
            return DrumConfig(
                patterns: [
                    // Bossa nova: rim click pattern, subtle hihat (shaker feel)
                    [(kick: 65, snare:  0, hihat: 45),
                     (kick:  0, snare:  0, hihat: 35),
                     (kick:  0, snare: 45, hihat: 45),
                     (kick:  0, snare:  0, hihat: 35),
                     (kick:  0, snare:  0, hihat: 45),
                     (kick: 55, snare:  0, hihat: 35),
                     (kick:  0, snare: 45, hihat: 45),
                     (kick:  0, snare:  0, hihat: 40)],
                ],
                fillPattern: [
                    (kick: 60, snare:  0, hihat: 40),
                    (kick:  0, snare: 40, hihat: 30),
                    (kick:  0, snare: 42, hihat:  0),
                    (kick:  0, snare: 45, hihat: 30),
                    (kick:  0, snare: 48, hihat:  0),
                    (kick:  0, snare: 50, hihat: 30),
                    (kick: 50, snare: 55, hihat:  0),
                    (kick: 60, snare:  0, hihat: 50)],
                fillFrequency: 8,
                swingFactor: 0.15
            )
        case .acoustic:
            return DrumConfig(
                patterns: [
                    // Minimal: kick on 1 and 3, light hihat only
                    [(kick: 70, snare:  0, hihat: 35),
                     (kick:  0, snare:  0, hihat: 25),
                     (kick:  0, snare: 50, hihat: 35),
                     (kick:  0, snare:  0, hihat: 25),
                     (kick: 55, snare:  0, hihat: 35),
                     (kick:  0, snare:  0, hihat: 25),
                     (kick:  0, snare: 45, hihat: 35),
                     (kick:  0, snare:  0, hihat: 25)],
                ],
                fillPattern: [
                    (kick: 60, snare:  0, hihat: 30),
                    (kick:  0, snare: 40, hihat:  0),
                    (kick:  0, snare: 42, hihat:  0),
                    (kick:  0, snare: 45, hihat:  0),
                    (kick:  0, snare: 48, hihat: 25),
                    (kick:  0, snare: 50, hihat:  0),
                    (kick: 50, snare: 55, hihat:  0),
                    (kick: 55, snare:  0, hihat: 40)],
                fillFrequency: 8,
                swingFactor: 0.0
            )
        case .trot:
            return DrumConfig(
                patterns: [
                    // 뽕짝 리듬: strong kick-snare alternation, steady hihat
                    [(kick:100, snare:  0, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick:  0, snare: 90, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick: 95, snare:  0, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick:  0, snare: 90, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55)],
                    // Variation with syncopated kick
                    [(kick:100, snare:  0, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick:  0, snare: 90, hihat: 65),
                     (kick: 75, snare:  0, hihat: 55),
                     (kick:  0, snare:  0, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick: 90, snare: 85, hihat: 65),
                     (kick:  0, snare:  0, hihat: 55)],
                ],
                fillPattern: [
                    (kick: 90, snare:  0, hihat: 60),
                    (kick:  0, snare: 70, hihat:  0),
                    (kick:  0, snare: 75, hihat:  0),
                    (kick:  0, snare: 80, hihat:  0),
                    (kick:  0, snare: 85, hihat: 50),
                    (kick:  0, snare: 90, hihat:  0),
                    (kick: 85, snare: 95, hihat:  0),
                    (kick: 95, snare:  0, hihat: 75)],
                fillFrequency: 4,
                swingFactor: 0.0
            )
        case .blues:
            return DrumConfig(
                patterns: [
                    // Shuffle blues: triplet feel on ride, kick-snare swap
                    [(kick: 80, snare:  0, hihat: 75),
                     (kick:  0, snare:  0, hihat: 35),
                     (kick:  0, snare:  0, hihat: 60),
                     (kick:  0, snare: 75, hihat: 35),
                     (kick: 70, snare:  0, hihat: 75),
                     (kick:  0, snare:  0, hihat: 35),
                     (kick:  0, snare: 70, hihat: 60),
                     (kick:  0, snare:  0, hihat: 40)],
                ],
                fillPattern: [
                    (kick: 70, snare:  0, hihat: 65),
                    (kick:  0, snare: 55, hihat:  0),
                    (kick:  0, snare: 60, hihat: 30),
                    (kick:  0, snare: 65, hihat:  0),
                    (kick:  0, snare: 70, hihat: 30),
                    (kick:  0, snare: 75, hihat:  0),
                    (kick: 60, snare: 80, hihat: 30),
                    (kick: 75, snare:  0, hihat: 70)],
                fillFrequency: 4,
                swingFactor: 0.4
            )
        case .funk:
            return DrumConfig(
                patterns: [
                    // Tight funk: 16th-note hihat, syncopated kick
                    [(kick:110, snare:  0, hihat: 80),
                     (kick:  0, snare:  0, hihat: 55),
                     (kick:  0, snare:105, hihat: 80),
                     (kick: 80, snare:  0, hihat: 55),
                     (kick:  0, snare:  0, hihat: 80),
                     (kick:  0, snare: 45, hihat: 55),
                     (kick:100, snare:100, hihat: 80),
                     (kick:  0, snare:  0, hihat: 60)],
                    // Funk variation: ghost notes
                    [(kick:110, snare:  0, hihat: 80),
                     (kick:  0, snare: 30, hihat: 55),
                     (kick:  0, snare:100, hihat: 80),
                     (kick:  0, snare: 30, hihat: 55),
                     (kick: 95, snare:  0, hihat: 80),
                     (kick: 80, snare: 30, hihat: 55),
                     (kick:  0, snare:105, hihat: 80),
                     (kick:  0, snare: 35, hihat: 60)],
                ],
                fillPattern: [
                    (kick:100, snare:  0, hihat: 70),
                    (kick:  0, snare: 80, hihat:  0),
                    (kick:  0, snare: 85, hihat: 50),
                    (kick:  0, snare: 90, hihat:  0),
                    (kick: 90, snare: 95, hihat: 50),
                    (kick:  0, snare:100, hihat:  0),
                    (kick:100, snare:110, hihat: 50),
                    (kick:110, snare:  0, hihat: 90)],
                fillFrequency: 4,
                swingFactor: 0.05
            )
        case .worship:
            return DrumConfig(
                patterns: [
                    // Very gentle: only kick on 1,3 and soft hihat
                    [(kick: 60, snare:  0, hihat: 30),
                     (kick:  0, snare:  0, hihat: 20),
                     (kick:  0, snare: 40, hihat: 30),
                     (kick:  0, snare:  0, hihat: 20),
                     (kick: 50, snare:  0, hihat: 30),
                     (kick:  0, snare:  0, hihat: 20),
                     (kick:  0, snare: 35, hihat: 30),
                     (kick:  0, snare:  0, hihat: 20)],
                ],
                fillPattern: [
                    (kick: 50, snare:  0, hihat: 25),
                    (kick:  0, snare: 35, hihat:  0),
                    (kick:  0, snare: 38, hihat:  0),
                    (kick:  0, snare: 40, hihat:  0),
                    (kick:  0, snare: 42, hihat: 20),
                    (kick:  0, snare: 45, hihat:  0),
                    (kick: 45, snare: 50, hihat:  0),
                    (kick: 55, snare:  0, hihat: 35)],
                fillFrequency: 8,
                swingFactor: 0.0
            )
        case .reggae:
            return DrumConfig(
                patterns: [
                    // One-drop: kick+snare together on beat 3 only, steady hihat
                    [(kick:  0, snare:  0, hihat: 60),
                     (kick:  0, snare:  0, hihat: 45),
                     (kick:  0, snare:  0, hihat: 60),
                     (kick:  0, snare:  0, hihat: 45),
                     (kick: 95, snare: 85, hihat: 60),
                     (kick:  0, snare:  0, hihat: 45),
                     (kick:  0, snare:  0, hihat: 60),
                     (kick:  0, snare:  0, hihat: 50)],
                ],
                fillPattern: [
                    (kick:  0, snare:  0, hihat: 50),
                    (kick:  0, snare: 50, hihat:  0),
                    (kick:  0, snare: 55, hihat:  0),
                    (kick:  0, snare: 60, hihat:  0),
                    (kick: 75, snare: 65, hihat: 40),
                    (kick:  0, snare: 70, hihat:  0),
                    (kick: 70, snare: 75, hihat:  0),
                    (kick: 80, snare:  0, hihat: 65)],
                fillFrequency: 8,
                swingFactor: 0.0
            )
        }
    }
    
    // MARK: - Bass Style
    
    enum BassStyle { case sustained, walking, driving, syncopated, staccato, octave, fingerpick }
    
    var bassStyle: BassStyle {
        switch self {
        case .ballad:   return .sustained
        case .pop:      return .syncopated
        case .rock:     return .driving
        case .jazz:     return .walking
        case .rnb:      return .octave       // Octave jumps (neo-soul)
        case .bossa:    return .fingerpick   // Root-5th alternation
        case .acoustic: return .sustained
        case .trot:     return .driving      // Strong root-5th
        case .blues:    return .walking      // 12-bar walking
        case .funk:     return .staccato     // Slap-style staccato
        case .worship:  return .sustained    // Whole-note pads
        case .reggae:   return .staccato     // Short punchy notes
        }
    }
    
    // MARK: - Piano Comp Style
    
    /// Which 8th-note positions the piano plays on (0-7)
    var pianoCompBeats: [Int] {
        switch self {
        case .ballad:   return [0, 4]              // Beats 1,3 (sparse)
        case .pop:      return [0, 3, 6]           // Charleston feel
        case .rock:     return [0, 2, 4, 6]        // Every quarter note
        case .jazz:     return [1, 3, 5, 7]        // Off-beats (comping)
        case .rnb:      return [0, 2, 5, 7]        // Neo-soul pattern
        case .bossa:    return [0, 4]              // Beats 1,3 only
        case .acoustic: return [0, 1, 2, 3, 4, 5, 6, 7]  // Arpeggio all 8th notes
        case .trot:     return [0, 4]              // Strong beats 1,3
        case .blues:    return [0, 2, 4, 6]        // Boogie pattern
        case .funk:     return [0, 4]              // Minimal, with kick
        case .worship:  return [0, 1, 2, 3, 4, 5, 6, 7]  // Arpeggio (pad)
        case .reggae:   return [2, 6]              // Off-beats = skank!
        }
    }
    
    // MARK: - Guitar Strum Pattern
    
    /// (subBeat, isUpstrum, velocityBase)
    var guitarStrumPattern: [(subBeat: Int, isUp: Bool, velocity: Float)] {
        switch self {
        case .ballad:
            return [(0, false, 70), (4, false, 55)]
        case .pop:
            return [(0, false, 95), (2, false, 80), (3, true, 70), (5, true, 60), (6, false, 75)]
        case .rock:
            return [(0, false, 110), (1, true, 80), (2, false, 100), (3, true, 75),
                    (4, false, 105), (5, true, 80), (6, false, 95), (7, true, 70)]
        case .jazz:
            return [(1, false, 65), (3, true, 55), (5, false, 60), (7, true, 50)]
        case .rnb:
            // 16th-note muted strum
            return [(0, false, 60), (1, true, 40), (3, true, 50), (4, false, 55),
                    (5, true, 40), (7, true, 45)]
        case .bossa:
            // Classic bossa nova fingerpick: down-up-up-down-up
            return [(0, false, 65), (2, true, 50), (3, true, 55),
                    (4, false, 60), (6, true, 50)]
        case .acoustic:
            // Fingerpicking arpeggio: single notes per sub-beat
            return [(0, false, 75), (1, true, 55), (2, false, 65), (3, true, 50),
                    (4, false, 70), (5, true, 55), (6, false, 60), (7, true, 50)]
        case .trot:
            // Straight strum every beat
            return [(0, false, 85), (2, false, 75), (4, false, 80), (6, false, 70)]
        case .blues:
            // Shuffle strum
            return [(0, false, 80), (2, false, 65), (4, false, 75), (6, true, 60)]
        case .funk:
            // 16th-note chopping: all sub-beats, upstrokes emphasized
            return [(0, false, 90), (1, true, 80), (2, false, 85), (3, true, 80),
                    (4, false, 90), (5, true, 80), (6, false, 85), (7, true, 75)]
        case .worship:
            // Very gentle, beats 2 and 4 only
            return [(2, false, 50), (6, false, 45)]
        case .reggae:
            // Reggae skank: OFF-beats only!
            return [(2, true, 85), (6, true, 80)]
        }
    }
    
    // MARK: - Volume Balance
    
    struct VolumeBalance {
        let piano: Float
        let guitar: Float
        let bass: Float
        let drums: Float
    }
    
    var volumeBalance: VolumeBalance {
        switch self {
        case .ballad:   return VolumeBalance(piano: 1.0, guitar: 0.4, bass: 0.7, drums: 0.4)
        case .pop:      return VolumeBalance(piano: 0.8, guitar: 0.8, bass: 0.9, drums: 0.8)
        case .rock:     return VolumeBalance(piano: 0.5, guitar: 1.0, bass: 1.0, drums: 1.0)
        case .jazz:     return VolumeBalance(piano: 1.0, guitar: 0.6, bass: 0.8, drums: 0.5)
        case .rnb:      return VolumeBalance(piano: 0.9, guitar: 0.5, bass: 0.8, drums: 0.6)
        case .bossa:    return VolumeBalance(piano: 0.7, guitar: 0.9, bass: 0.7, drums: 0.4)
        case .acoustic: return VolumeBalance(piano: 0.5, guitar: 1.0, bass: 0.6, drums: 0.3)
        case .trot:     return VolumeBalance(piano: 0.7, guitar: 0.7, bass: 0.9, drums: 0.8)
        case .blues:    return VolumeBalance(piano: 0.9, guitar: 0.7, bass: 0.8, drums: 0.6)
        case .funk:     return VolumeBalance(piano: 0.4, guitar: 1.0, bass: 1.0, drums: 0.9)
        case .worship:  return VolumeBalance(piano: 1.0, guitar: 0.4, bass: 0.5, drums: 0.3)
        case .reggae:   return VolumeBalance(piano: 0.5, guitar: 0.9, bass: 1.0, drums: 0.6)
        }
    }
    
    // MARK: - Chord Progressions
    
    var majorProgressions: [[Int]] {
        switch self {
        case .ballad:   return [[0, 3, 4, 0], [0, 5, 3, 4]]
        case .pop:      return [[0, 4, 5, 3], [0, 5, 3, 4]]
        case .rock:     return [[0, 3, 4, 0], [0, 3, 4, 3]]
        case .jazz:     return [[0, 5, 1, 4], [0, 1, 4, 0]]        // ii-V-I
        case .rnb:      return [[0, 5, 1, 4], [0, 3, 5, 4]]        // ii-V-I + vi-IV
        case .bossa:    return [[0, 5, 1, 4], [0, 3, 1, 4]]        // Bossa ii-V-I
        case .acoustic: return [[0, 4, 5, 3], [0, 3, 4, 0]]        // Canon progression
        case .trot:     return [[0, 3, 4, 0], [0, 4, 3, 4]]        // Simple I-IV-V-I
        case .blues:    return [[0, 0, 3, 3], [0, 4, 3, 4]]        // 12-bar blues (4-bar chunks)
        case .funk:     return [[0, 0, 0, 0], [0, 3, 0, 0]]        // Funk vamp (stay on I)
        case .worship:  return [[0, 4, 5, 3], [0, 3, 5, 4]]        // I-V-vi-IV
        case .reggae:   return [[0, 3, 0, 4], [0, 3, 4, 0]]        // I-IV-I-V
        }
    }
    
    var minorProgressions: [[Int]] {
        switch self {
        case .ballad:   return [[0, 3, 4, 0], [0, 5, 6, 4]]
        case .pop:      return [[0, 5, 6, 4], [0, 3, 6, 4]]
        case .rock:     return [[0, 3, 4, 0], [0, 6, 3, 4]]
        case .jazz:     return [[0, 1, 4, 0], [0, 3, 6, 4]]
        case .rnb:      return [[0, 5, 6, 4], [0, 3, 1, 4]]
        case .bossa:    return [[0, 1, 4, 0], [0, 5, 6, 4]]
        case .acoustic: return [[0, 5, 6, 4], [0, 3, 4, 0]]
        case .trot:     return [[0, 3, 4, 0], [0, 6, 4, 0]]
        case .blues:    return [[0, 0, 3, 3], [0, 4, 3, 4]]
        case .funk:     return [[0, 0, 0, 0], [0, 3, 0, 0]]
        case .worship:  return [[0, 5, 6, 4], [0, 3, 5, 4]]
        case .reggae:   return [[0, 3, 0, 4], [0, 6, 3, 4]]
        }
    }
}
