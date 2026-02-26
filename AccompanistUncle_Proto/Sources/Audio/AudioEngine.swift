import AVFoundation
import Combine

/// Low-latency audio input engine using AVAudioEngine.
/// Captures microphone PCM data and feeds it to PitchDetector.
final class AudioEngine: ObservableObject {

    // MARK: - Published State

    @Published var isRunning = false
    @Published var inputLevel: Float = 0.0
    @Published var micGain: Float = 3.0 // 1.0 ~ 10.0 (sensitivity multiplier)

    // MARK: - Dependencies

    private let pitchDetector: PitchDetector
    let engine = AVAudioEngine()

    /// Buffer size in frames. 4096 @ 44.1 kHz ≈ 92 ms. 
    /// Increased to support the larger FFT size required for better pitch resolution.
    private let bufferSize: AVAudioFrameCount = 4096

    // MARK: - Init

    init(pitchDetector: PitchDetector) {
        self.pitchDetector = pitchDetector
    }

    // MARK: - Session

    /// Configures the audio session for low-latency recording + playback.
    /// Uses .voiceChat mode for iOS built-in echo cancellation — prevents
    /// speaker output from feeding back into the microphone.
    func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,
                                mode: .voiceChat,  // Echo cancellation ON
                                options: [.defaultToSpeaker, .allowBluetoothA2DP])
        // Request minimal I/O buffer duration (~5.8 ms)
        try session.setPreferredIOBufferDuration(256.0 / 44100.0)
        try session.setActive(true)
    }

    // MARK: - Start / Stop

    func start() throws {
        guard !isRunning else { return }

        try configureSession()

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        // CRITICAL FIX: Remove any existing tap before installing a new one
        // This prevents the "required condition is false: nullptr == Tap()" crash
        // that occurs when start() is called after a stop/restart cycle.
        inputNode.removeTap(onBus: 0)

        // Install a tap to receive PCM float data
        inputNode.installTap(onBus: 0,
                             bufferSize: bufferSize,
                             format: inputFormat) { [weak self] buffer, _ in
            guard let self = self else { return }
            self.processBuffer(buffer)
        }

        engine.prepare()
        try engine.start()

        DispatchQueue.main.async {
            self.isRunning = true
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        DispatchQueue.main.async {
            self.isRunning = false
            self.inputLevel = 0
        }
    }

    // MARK: - Buffer Processing

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameLength = Int(buffer.frameLength)
        let rawSamples = Array(UnsafeBufferPointer(start: channelData[0],
                                                 count: frameLength))

        // Apply mic gain (sensitivity) multiplier
        let gain = micGain
        let samples = rawSamples.map { $0 * gain }

        // Compute RMS for input level meter
        let rms = samples.reduce(0) { $0 + $1 * $1 }
        let level = sqrt(rms / Float(frameLength))

        DispatchQueue.main.async {
            self.inputLevel = level
        }

        // Feed amplified samples to pitch detector
        pitchDetector.analyze(samples: samples,
                              sampleRate: Float(buffer.format.sampleRate))
    }
}
import Foundation
import AVFoundation
import Combine

/// Manages recording and playback of the mixed audio (Band + Vocal).
final class RecordingEngine: ObservableObject {
    
    // MARK: - Published State
    
    @Published var isRecording = false
    @Published var isPlayingRecord = false
    @Published var hasRecord = false
    
    // MARK: - Audio Nodes
    
    private let engine: AVAudioEngine
    private let recordMixer = AVAudioMixerNode()
    let playerNode = AVAudioPlayerNode()
    
    // MARK: - Recording properties
    
    private var audioFile: AVAudioFile?
    private var recordedFileURL: URL?
    private let recordBus: AVAudioNodeBus = 0
    private var isSetup = false
    
    init(engine: AVAudioEngine) {
        self.engine = engine
    }
    
    // MARK: - Setup Routing
    
    /// Configures the fan-out routing to support the recording mix and speaker mix.
    /// - Parameters:
    ///   - inputNode: The microphone input node from AudioEngine
    ///   - bandMasterMixer: The combined instrument mixer from BandEngine
    func setupRouting(inputNode: AVAudioInputNode, bandMasterMixer: AVAudioMixerNode) {
        guard !isSetup else { return }
        isSetup = true
        
        let mainMixer = engine.mainMixerNode
        
        // Attach nodes
        engine.attach(recordMixer)
        engine.attach(playerNode)
        
        // --- Fan-out config ---
        let bandOutputFormat = bandMasterMixer.outputFormat(forBus: 0)
        
        // Disconnect bandMasterMixer first (BandEngine previously connected it to mainMixer)
        engine.disconnectNodeOutput(bandMasterMixer)
        
        let connectionPoint1 = AVAudioConnectionPoint(node: mainMixer, bus: mainMixer.nextAvailableInputBus)
        let connectionPoint2 = AVAudioConnectionPoint(node: recordMixer, bus: recordMixer.nextAvailableInputBus)
        
        engine.connect(bandMasterMixer, to: [connectionPoint1, connectionPoint2], fromBus: 0, format: bandOutputFormat)
        
        // --- Input Voice -> recordMixer ---
        // Vocal goes only to recordMixer, NOT mainMixer (prevents loopback/speaker feedback)
        engine.connect(inputNode, to: recordMixer, format: nil)
        
        // --- RecordMixer -> MainMixer ---
        // Connect recordMixer to mainMixer so the engine treats it as active and processes it,
        // BUT set output volume to 0 so we don't hear the voice feedback through speakers.
        engine.connect(recordMixer, to: mainMixer, format: recordMixer.outputFormat(forBus: 0))
        recordMixer.outputVolume = 0.0
        
        // --- PlayerNode -> MainMixer ---
        // Playback feeds into mainMixer to hear the recorded audio
        engine.connect(playerNode, to: mainMixer, format: nil)
    }
    
    // MARK: - Recording Controls
    
    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    func startRecording() {
        guard !isRecording else { return }
        
        // 엔진 구동 전(라우팅 연결 전)에 녹음이 시도되는 것 방지
        guard isSetup else {
            print("Cannot record before audio routing is securely set up.")
            return
        }
        
        let format = recordMixer.outputFormat(forBus: recordBus)
        let documentURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileName = "UncleBandSession.caf" // use CAF for simple raw writing 
        recordedFileURL = documentURL.appendingPathComponent(fileName)
        
        guard let url = recordedFileURL else { return }
        
        do {
            // Using CAF format
            var settings = format.settings
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            
            let newFile = try AVAudioFile(forWriting: url, settings: settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            self.audioFile = newFile
            
            recordMixer.installTap(onBus: recordBus, bufferSize: 4096, format: format) { [weak self] buffer, time in
                if self?.isRecording == true {
                    do {
                        try self?.audioFile?.write(from: buffer)
                    } catch {
                        print("Error writing to audio file: \(error.localizedDescription)")
                    }
                }
            }
            
            isRecording = true
            hasRecord = false
        } catch {
            print("Failed to create audio file: \(error.localizedDescription)")
        }
    }
    
    func stopRecording() {
        guard isRecording else { return }
        
        isRecording = false
        recordMixer.removeTap(onBus: recordBus)
        audioFile = nil // Close the file
        
        hasRecord = true
    }
    
    // MARK: - Playback Controls
    
    func togglePlayback() {
        if isPlayingRecord {
            stopPlayback()
        } else {
            startPlayback()
        }
    }
    
    func startPlayback() {
        guard !isPlayingRecord, !isRecording, let url = recordedFileURL else { return }
        
        do {
            // 엔진이 멈춰있으면 다시 듣기를 위해 엔진만 가동
            if !engine.isRunning {
                // Session Configuration을 선행해야 SampleRate 미스매치 크래시 방지
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord,
                                        mode: .voiceChat,
                                        options: [.defaultToSpeaker, .allowBluetoothA2DP])
                try session.setActive(true)
                
                try engine.start()
            }
            
            let file = try AVAudioFile(forReading: url)
            playerNode.scheduleFile(file, at: nil) { [weak self] in
                DispatchQueue.main.async {
                    self?.isPlayingRecord = false
                }
            }
            
            playerNode.play()
            isPlayingRecord = true
        } catch {
            print("Failed to play recorded file: \(error.localizedDescription)")
        }
    }
    
    func stopPlayback() {
        guard isPlayingRecord else { return }
        
        playerNode.stop()
        isPlayingRecord = false
    }
}
