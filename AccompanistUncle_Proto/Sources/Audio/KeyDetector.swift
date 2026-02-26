import Foundation
import Combine

/// Detects the musical key from a sliding window of recent pitch observations.
/// Uses a Krumhansl-Schmuckler key-finding algorithm variant.
final class KeyDetector: ObservableObject {

    // MARK: - Published State

    @Published var detectedKey: KeyResult = .none

    // MARK: - Configuration

    /// Time window to accumulate pitch observations (seconds)
    private let windowDuration: TimeInterval = 3.0

    /// Minimum number of distinct note observations before estimating key
    private let minObservations = 5

    // MARK: - Pitch History

    private struct PitchObservation {
        let pitchClass: Int   // 0–11
        let timestamp: Date
    }

    private var observations: [PitchObservation] = []
    private let queue = DispatchQueue(label: "keydetector", qos: .userInteractive)

    // MARK: - Krumhansl-Schmuckler Key Profiles

    /// Major key profile (Krumhansl & Kessler, 1982)
    private let majorProfile: [Float] = [
        6.35, 2.23, 3.48, 2.33, 4.38, 4.09,
        2.52, 5.19, 2.39, 3.66, 2.29, 2.88
    ]

    /// Minor key profile (harmonic minor)
    private let minorProfile: [Float] = [
        6.33, 2.68, 3.52, 5.38, 2.60, 3.53,
        2.54, 4.75, 3.98, 2.69, 3.34, 3.17
    ]

    // MARK: - Key Names

    private let keyNames: [String] = [
        "C", "C#", "D", "D#", "E", "F",
        "F#", "G", "G#", "A", "A#", "B"
    ]

    // MARK: - API

    /// Call this whenever a new pitch is detected.
    func addPitch(_ note: NoteInfo) {
        guard note.isValid else { return }

        queue.async { [weak self] in
            guard let self = self else { return }

            let now = Date()
            self.observations.append(PitchObservation(pitchClass: note.pitchClass,
                                                       timestamp: now))

            // Prune old observations outside the window
            let cutoff = now.addingTimeInterval(-self.windowDuration)
            self.observations.removeAll { $0.timestamp < cutoff }

            // Need enough data
            guard self.observations.count >= self.minObservations else { return }

            let result = self.estimateKey()
            DispatchQueue.main.async {
                self.detectedKey = result
            }
        }
    }

    /// Reset state when user stops singing.
    func reset() {
        queue.async { [weak self] in
            self?.observations.removeAll()
            DispatchQueue.main.async { [weak self] in
                self?.detectedKey = .none
            }
        }
    }

    // MARK: - Key Estimation

    private func estimateKey() -> KeyResult {
        // Build pitch class histogram (0–11)
        var histogram = [Float](repeating: 0, count: 12)
        for obs in observations {
            histogram[obs.pitchClass] += 1.0
        }

        // Normalize
        let total = histogram.reduce(0, +)
        guard total > 0 else { return .none }
        histogram = histogram.map { $0 / total }

        var bestKey = ""
        var bestCorrelation: Float = -Float.infinity
        var bestIsMinor = false
        var bestRoot = 0

        // Test all 12 major and 12 minor keys
        for root in 0..<12 {
            // Rotate histogram so this root becomes index 0
            let rotated = rotateHistogram(histogram, by: root)

            let majorCorr = pearsonCorrelation(rotated, majorProfile)
            let minorCorr = pearsonCorrelation(rotated, minorProfile)

            if majorCorr > bestCorrelation {
                bestCorrelation = majorCorr
                bestKey = "\(keyNames[root]) Major"
                bestIsMinor = false
                bestRoot = root
            }
            if minorCorr > bestCorrelation {
                bestCorrelation = minorCorr
                bestKey = "\(keyNames[root]) Minor"
                bestIsMinor = true
                bestRoot = root
            }
        }

        guard bestCorrelation > 0.3 else { return .none }

        // Build the tonic chord for this key
        let tonicChord = buildTonicChord(root: bestRoot, isMinor: bestIsMinor)

        return KeyResult(keyName: bestKey,
                         root: bestRoot,
                         isMinor: bestIsMinor,
                         confidence: bestCorrelation,
                         tonicChord: tonicChord)
    }

    // MARK: - Helpers

    private func rotateHistogram(_ histogram: [Float], by offset: Int) -> [Float] {
        var rotated = [Float](repeating: 0, count: 12)
        for i in 0..<12 {
            rotated[i] = histogram[(i + offset) % 12]
        }
        return rotated
    }

    private func pearsonCorrelation(_ x: [Float], _ y: [Float]) -> Float {
        let n = Float(x.count)
        let sumX = x.reduce(0, +)
        let sumY = y.reduce(0, +)
        let sumXX = zip(x, x).map(*).reduce(0, +)
        let sumYY = zip(y, y).map(*).reduce(0, +)
        let sumXY = zip(x, y).map(*).reduce(0, +)

        let numerator = n * sumXY - sumX * sumY
        let denominator = sqrt((n * sumXX - sumX * sumX) * (n * sumYY - sumY * sumY))

        guard denominator > 0 else { return 0 }
        return numerator / denominator
    }

    /// Build tonic triad chord (I) for the detected key.
    private func buildTonicChord(root: Int, isMinor: Bool) -> ChordInfo {
        let third = isMinor ? (root + 3) % 12 : (root + 4) % 12
        let fifth = (root + 7) % 12

        let chordName = "\(keyNames[root])\(isMinor ? "m" : "")"

        // Use octave 3 for a warm pad sound
        let rootMidi = 48 + root  // C3 = 48
        let thirdMidi = rootMidi + (isMinor ? 3 : 4)
        let fifthMidi = rootMidi + 7

        return ChordInfo(name: chordName,
                         midiNotes: [rootMidi, thirdMidi, fifthMidi],
                         rootPitchClass: root,
                         isMinor: isMinor)
    }
}

// MARK: - Data Types

struct KeyResult: Equatable {
    let keyName: String
    let root: Int
    let isMinor: Bool
    let confidence: Float
    let tonicChord: ChordInfo

    static let none = KeyResult(keyName: "–",
                                 root: 0,
                                 isMinor: false,
                                 confidence: 0,
                                 tonicChord: .none)

    var isValid: Bool { keyName != "–" }
}

struct ChordInfo: Equatable {
    let name: String
    let midiNotes: [Int]
    let rootPitchClass: Int
    let isMinor: Bool

    static let none = ChordInfo(name: "–", midiNotes: [], rootPitchClass: 0, isMinor: false)

    var isValid: Bool { name != "–" }
}
