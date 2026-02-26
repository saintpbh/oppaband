import AVFoundation
import Combine

/// Manages the 4-track instrument session (Piano, Guitar, Bass, Drum) and the audio mixer.
final class BandEngine: ObservableObject {
    let engine: AVAudioEngine
    
    // Instruments (Samplers)
    let pianoSampler = AVAudioUnitSampler()
    let guitarSampler = AVAudioUnitSampler()
    let bassSampler = AVAudioUnitSampler()
    let drumSampler = AVAudioUnitSampler()
    
    // Mixing Nodes
    let pianoMixer = AVAudioMixerNode()
    let guitarMixer = AVAudioMixerNode()
    let bassMixer = AVAudioMixerNode()
    let drumMixer = AVAudioMixerNode()
    
    // Effects
    let pianoReverb = AVAudioUnitReverb()
    let guitarReverb = AVAudioUnitReverb()
    let drumReverb = AVAudioUnitReverb()
    let bassEQ = AVAudioUnitEQ(numberOfBands: 2)
    
    // Volume controls (UI Binding)
    // masterVolume: 0-10 slider → normalized to 0-1.0 range for mixing
    @Published var masterVolume: Float = 5.0 { didSet { updateMasterVolume() } }
    @Published var pianoVolume: Float = 1.0 { didSet { updateMasterVolume() } }
    @Published var guitarVolume: Float = 1.0 { didSet { updateMasterVolume() } }
    @Published var bassVolume: Float = 1.0 { didSet { updateMasterVolume() } }
    @Published var drumVolume: Float = 1.0 { didSet { updateMasterVolume() } }
    
    // Instrument enabled toggles
    @Published var pianoEnabled = true
    @Published var guitarEnabled = true
    @Published var bassEnabled = true
    @Published var drumEnabled = true
    
    init(engine: AVAudioEngine) {
        self.engine = engine
    }
    // Setup guard
    private var isSetup = false
    
    // Export this mixer so RecordingEngine can route it
    let bandMasterMixer = AVAudioMixerNode()
    
    /// Attaches and connects nodes to the shared AVAudioEngine
    func setup() {
        guard !isSetup else { return }
        isSetup = true
        // Attach samplers
        engine.attach(pianoSampler)
        engine.attach(guitarSampler)
        engine.attach(bassSampler)
        engine.attach(drumSampler)
        
        // Attach mixers
        engine.attach(pianoMixer)
        engine.attach(guitarMixer)
        engine.attach(bassMixer)
        engine.attach(drumMixer)
        engine.attach(bandMasterMixer)
        
        // ── Piano Effects: Large Hall Reverb (35%) ──
        engine.attach(pianoReverb)
        pianoReverb.loadFactoryPreset(.largeHall)
        pianoReverb.wetDryMix = 35
        
        // ── Guitar Effects: Small Room Reverb (20%) ──
        engine.attach(guitarReverb)
        guitarReverb.loadFactoryPreset(.smallRoom)
        guitarReverb.wetDryMix = 20
        
        // ── Drum Effects: No Reverb (Clean/Punchy) ──
        engine.attach(drumReverb)
        drumReverb.loadFactoryPreset(.plate) // Keep attached for routing stability
        drumReverb.wetDryMix = 0             // 0% reverb (No Echo)
        
        // ── Bass Effects: EQ (gentle low boost + high cut) ──
        engine.attach(bassEQ)
        if bassEQ.bands.count >= 2 {
            let lowBand = bassEQ.bands[0]
            lowBand.filterType = .lowShelf
            lowBand.frequency = 80
            lowBand.gain = 2.0  // +2dB bass warmth (was 4dB — too boomy)
            lowBand.bypass = false
            
            let highBand = bassEQ.bands[1]
            highBand.filterType = .highShelf
            highBand.frequency = 1500
            highBand.gain = -5.0  // -5dB high cut for rounder bass
            highBand.bypass = false
        }
        // Connect Piano: Sampler → Reverb → Mixer
        engine.connect(pianoSampler, to: pianoReverb, format: nil)
        engine.connect(pianoReverb, to: pianoMixer, format: nil)
        engine.connect(pianoMixer, to: bandMasterMixer, format: nil)
        
        // Connect Guitar: Sampler → Reverb → Mixer
        engine.connect(guitarSampler, to: guitarReverb, format: nil)
        engine.connect(guitarReverb, to: guitarMixer, format: nil)
        engine.connect(guitarMixer, to: bandMasterMixer, format: nil)
        
        // Connect Bass: Sampler → EQ → Mixer
        engine.connect(bassSampler, to: bassEQ, format: nil)
        engine.connect(bassEQ, to: bassMixer, format: nil)
        engine.connect(bassMixer, to: bandMasterMixer, format: nil)
        
        // Connect Drums: Sampler → Reverb → Mixer
        engine.connect(drumSampler, to: drumReverb, format: nil)
        engine.connect(drumReverb, to: drumMixer, format: nil)
        engine.connect(drumMixer, to: bandMasterMixer, format: nil)
        
        // Default volumes — gentle, accompaniment-level
        let vol = masterVolume / 5.0  // 0-10 → 0-2.0 (slider mid=1.0, max=full blast)
        pianoMixer.outputVolume = pianoVolume * vol
        guitarMixer.outputVolume = guitarVolume * vol
        bassMixer.outputVolume = bassVolume * vol
        drumMixer.outputVolume = drumVolume * vol
        
        engine.mainMixerNode.outputVolume = 1.0  // No limiter — let it rip
        
        loadDefaultInstruments()
    }
    
    private func updateMasterVolume() {
        let vol = masterVolume / 5.0  // 0-10 → 0-2.0
        pianoMixer.outputVolume = pianoVolume * vol
        guitarMixer.outputVolume = guitarVolume * vol
        bassMixer.outputVolume = bassVolume * vol
        drumMixer.outputVolume = drumVolume * vol
    }
    
    private func loadDefaultInstruments() {
        let sfURL: URL? = Bundle.main.url(forResource: "default 2", withExtension: "sf2")
            ?? Bundle.main.url(forResource: "default 2", withExtension: "sf2", subdirectory: "Resources")
            ?? Bundle.main.url(forResource: "default", withExtension: "sf2")
            ?? Bundle.main.url(forResource: "default", withExtension: "sf2", subdirectory: "Resources")
        
        guard let url = sfURL else {
            print("⚠️ BandEngine WARNING: No .sf2 soundfont found in bundle.")
            return
        }
        
        do {
            // Optimized SF2 programs for professional sound:
            // Piano: Program 1 (Bright Acoustic Piano) — clearer in mix
            // Guitar: Program 26 (Steel Acoustic Guitar) — warmer tone
            // Bass: Program 34 (Finger Bass) — rounder, more musical
            // Drums: Program 0 (Standard Kit)
            try pianoSampler.loadSoundBankInstrument(at: url, program: 1, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            try guitarSampler.loadSoundBankInstrument(at: url, program: 26, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            try bassSampler.loadSoundBankInstrument(at: url, program: 34, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            try drumSampler.loadSoundBankInstrument(at: url, program: 0, bankMSB: UInt8(kAUSampler_DefaultPercussionBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            print("✅ BandEngine: Loaded SF2 with pro programs from \(url.lastPathComponent)")
        } catch {
            print("❌ BandEngine error loading SF2: \(error)")
        }
    }
    
    // MARK: - Preview Utilities (quick sound check)
    
    func previewPiano() {
        let notes: [UInt8] = [60, 64, 67]
        notes.forEach { pianoSampler.startNote($0, withVelocity: 127, onChannel: 0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            notes.forEach { self.pianoSampler.stopNote($0, onChannel: 0) }
        }
    }
    
    func previewGuitar() {
        let notes: [UInt8] = [40, 47, 52, 55, 59, 64]
        for (i, note) in notes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.03) {
                self.guitarSampler.startNote(note, withVelocity: 127, onChannel: 0)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            notes.forEach { self.guitarSampler.stopNote($0, onChannel: 0) }
        }
    }
    
    func previewBass() {
        bassSampler.startNote(40, withVelocity: 127, onChannel: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.bassSampler.stopNote(40, onChannel: 0)
        }
    }
    
    func previewDrum() {
        drumSampler.startNote(36, withVelocity: 127, onChannel: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.drumSampler.stopNote(36, onChannel: 0)
        }
    }
}
