import SwiftUI
import Combine

/// Coordinates AudioEngine, PitchDetector, KeyDetector, and BandEngine.
/// ChordPlayer (sine wave) is DISABLED — all accompaniment now goes through BandEngine (SoundFont).
final class AudioCoordinator: ObservableObject {

    // MARK: - Published (UI bindings)

    @Published var isRunning = false
    @Published var inputLevel: Float = 0.0
    @Published var currentNote: NoteInfo = .none
    @Published var keyResult: KeyResult = .none
    @Published var currentChordName: String = "–"
    @Published var isChordPlaying = false
    @Published var showSessionSummary = false
    
    // Recording State
    @Published var isRecording = false
    @Published var isPlayingRecord = false
    @Published var hasRecord = false
    
    // Session stats
    @Published var sessionDuration: TimeInterval = 0
    @Published var sessionHighestNote: String = "–"
    @Published var sessionLowestNote: String = "–"
    @Published var sessionKeyName: String = "–"
    @Published var sessionChordCount: Int = 0
    
    private var sessionStartTime: Date?
    private var highestMidi: Int = 0
    private var lowestMidi: Int = 127

    // MARK: - Modules

    let pitchDetector = PitchDetector()
    let keyDetector = KeyDetector()
    let audioEngine: AudioEngine
    let bandEngine: BandEngine
    let syncEngine: BandSyncEngine
    let recordingEngine: RecordingEngine

    // MARK: - Subscriptions

    private var cancellables = Set<AnyCancellable>()

    // MARK: - Silence tracking

    private var lastNoteTime = Date.distantPast
    private var silenceCheckTimer: Timer?

    // MARK: - Init

    init() {
        let ae = AudioEngine(pitchDetector: pitchDetector)
        let be = BandEngine(engine: ae.engine)
        let se = BandSyncEngine(bandEngine: be, pitchDetector: pitchDetector, audioEngine: ae)
        let re = RecordingEngine(engine: ae.engine)
        
        self.audioEngine = ae
        self.bandEngine = be
        self.syncEngine = se
        self.recordingEngine = re
        
        setupBindings()
    }

    deinit {
        silenceCheckTimer?.invalidate()
    }

    // MARK: - Bindings

    private func setupBindings() {
        // Forward audio engine state
        audioEngine.$isRunning
            .receive(on: RunLoop.main)
            .assign(to: &$isRunning)

        audioEngine.$inputLevel
            .receive(on: RunLoop.main)
            .assign(to: &$inputLevel)

        // Forward pitch updates → KeyDetector
        pitchDetector.$detectedNote
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self = self else { return }
                self.currentNote = note
                if note.isValid {
                    self.lastNoteTime = Date()
                    self.keyDetector.addPitch(note)
                    
                    // Track session vocal range
                    let midi = Int(note.midiNumber)
                    if midi > self.highestMidi { self.highestMidi = midi }
                    if midi < self.lowestMidi { self.lowestMidi = midi }
                }
            }
            .store(in: &cancellables)

        // Forward key estimation → update display (no more ChordPlayer)
        keyDetector.$detectedKey
            .receive(on: RunLoop.main)
            .sink { [weak self] key in
                guard let self = self else { return }
                self.keyResult = key
                if key.isValid {
                    // Feed key info to band sync engine for smart chord selection
                    self.syncEngine.updateKey(root: key.root, isMinor: key.isMinor)
                    self.isChordPlaying = true
                }
            }
            .store(in: &cancellables)
        
        // Forward sync engine chord name to UI
        syncEngine.$currentChordName
            .receive(on: RunLoop.main)
            .assign(to: &$currentChordName)
            
        // Forward recording engine state
        recordingEngine.$isRecording
            .receive(on: RunLoop.main)
            .assign(to: &$isRecording)
            
        recordingEngine.$isPlayingRecord
            .receive(on: RunLoop.main)
            .assign(to: &$isPlayingRecord)
            
        recordingEngine.$hasRecord
            .receive(on: RunLoop.main)
            .assign(to: &$hasRecord)
    }

    // MARK: - Controls

    func toggleEngine() {
        if isRunning {
            stopEngine()
        } else {
            startEngine()
        }
    }

    private func startEngine() {
        do {
            bandEngine.setup()
            recordingEngine.setupRouting(inputNode: audioEngine.engine.inputNode, bandMasterMixer: bandEngine.bandMasterMixer)
            try audioEngine.start()
            
            // Reset session stats
            sessionStartTime = Date()
            highestMidi = 0
            lowestMidi = 127
            showSessionSummary = false
            
            // Auto-start band sync when engine starts
            if !syncEngine.isPlaying {
                syncEngine.toggleSync()
            }
            
            startSilenceMonitor()
        } catch {
            print("❌ Failed to start audio: \(error)")
        }
    }

    private func stopEngine() {
        silenceCheckTimer?.invalidate()
        silenceCheckTimer = nil
        
        // Auto-stop recording if active to prevent orphaned recording sessions
        if recordingEngine.isRecording {
            recordingEngine.stopRecording()
        }
        
        // Compute session stats before clearing
        if let start = sessionStartTime {
            sessionDuration = Date().timeIntervalSince(start)
        }
        if highestMidi > 0 && highestMidi < 128 {
            let info = NoteConverter.frequencyToNote(NoteConverter.midiToFrequency(highestMidi))
            sessionHighestNote = info.displayName
        }
        if lowestMidi < 127 && lowestMidi >= 0 {
            let info = NoteConverter.frequencyToNote(NoteConverter.midiToFrequency(lowestMidi))
            sessionLowestNote = info.displayName
        }
        sessionKeyName = keyResult.isValid ? keyResult.keyName : "–"
        sessionChordCount = syncEngine.chordHistory.count

        audioEngine.stop()
        keyDetector.reset()
        if syncEngine.isPlaying { syncEngine.toggleSync() }

        currentNote = .none
        keyResult = .none
        currentChordName = "–"
        isChordPlaying = false
        
        // Show summary if we had a real session
        if sessionDuration > 3 {
            showSessionSummary = true
        }
    }

    // MARK: - Silence Monitor

    /// Periodically checks if the singer has stopped.
    private func startSilenceMonitor() {
        silenceCheckTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) {
            [weak self] _ in
            guard let self = self, self.isRunning else { return }

            let elapsed = Date().timeIntervalSince(self.lastNoteTime)
            if elapsed > 2.0 {
                // Singer stopped — band will naturally quiet down via intensity tracking
                self.isChordPlaying = false
                self.currentChordName = "–"
            }
        }
    }
}
