import Foundation

/// Represents a detected musical note with octave and tuning offset.
struct NoteInfo: Equatable {
    let name: String        // e.g. "C", "C#", "D" ...
    let octave: Int         // e.g. 4
    let midiNumber: Int     // 0–127
    let centsOffset: Float  // -50 ... +50 deviation from perfect pitch
    let pitchClass: Int     // 0=C, 1=C#, ... 11=B
    let frequency: Float

    var displayName: String {
        "\(name)\(octave)"
    }

    var isSharp: Bool {
        name.contains("#")
    }

    static let none = NoteInfo(name: "–", octave: 0, midiNumber: 0,
                                centsOffset: 0, pitchClass: 0, frequency: 0)

    var isValid: Bool {
        name != "–"
    }
}

/// Converts frequency → MIDI note number → note name.
enum NoteConverter {

    static let noteNames: [String] = [
        "C", "C#", "D", "D#", "E", "F",
        "F#", "G", "G#", "A", "A#", "B"
    ]

    /// A4 = 440 Hz reference
    static let a4Frequency: Float = 440.0
    static let a4MidiNumber: Int = 69

    /// Convert frequency (Hz) → NoteInfo
    static func frequencyToNote(_ frequency: Float) -> NoteInfo {
        guard frequency > 0 else { return .none }

        // MIDI note number (fractional)
        let midiFloat = 69.0 + 12.0 * log2(Double(frequency) / 440.0)
        let midiNumber = Int(round(midiFloat))

        guard midiNumber >= 0, midiNumber <= 127 else { return .none }

        // Cents offset from nearest note
        let centsOffset = Float((midiFloat - Double(midiNumber)) * 100.0)

        // Note name & octave
        let pitchClass = ((midiNumber % 12) + 12) % 12  // 0=C
        let octave = (midiNumber / 12) - 1
        let name = noteNames[pitchClass]

        return NoteInfo(name: name,
                        octave: octave,
                        midiNumber: midiNumber,
                        centsOffset: centsOffset,
                        pitchClass: pitchClass,
                        frequency: frequency)
    }

    /// Convert MIDI note number → frequency
    static func midiToFrequency(_ midi: Int) -> Float {
        Float(440.0 * pow(2.0, Double(midi - 69) / 12.0))
    }

    /// Get the frequency of a specific note name and octave
    static func noteToFrequency(name: String, octave: Int) -> Float? {
        guard let index = noteNames.firstIndex(of: name) else { return nil }
        let midi = (octave + 1) * 12 + index
        return midiToFrequency(midi)
    }
}
