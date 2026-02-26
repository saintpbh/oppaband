import Accelerate
import Foundation
import Combine

/// Real-time pitch detection using FFT (Accelerate) + Harmonic Product Spectrum.
/// Extracts the fundamental frequency from PCM audio samples.
final class PitchDetector: ObservableObject {

    // MARK: - Published State

    @Published var detectedFrequency: Float = 0.0
    @Published var detectedNote: NoteInfo = .none
    @Published var confidence: Float = 0.0

    // MARK: - FFT Configuration

    /// FFT length (power of 2). 4096 gives ~10.7 Hz resolution at 44.1 kHz.
    private let fftSize = 4096
    private let log2n: vDSP_Length

    // Vocal range filter (expanded)
    private let minFrequency: Float = 60.0   // ~B1
    private let maxFrequency: Float = 1300.0 // ~E6

    // HPS downsampling orders
    private let hpsOrder = 4

    // Smoothing
    private var frequencyHistory: [Float] = []
    private let historySize = 5

    // Minimum amplitude threshold — balanced to prevent feedback but detect voice
    private let amplitudeThreshold: Float = 0.005

    // MARK: - Cached FFT Resources (created once, reused every frame)
    private let fftSetup: FFTSetup
    private var realp: [Float]
    private var imagp: [Float]
    private var magnitudes: [Float]
    private var windowed: [Float]
    private var window: [Float]

    // MARK: - Init

    init() {
        self.log2n = vDSP_Length(log2(Double(fftSize)))
        
        // Create FFT setup ONCE (was previously created/destroyed every analyze() call!)
        self.fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        
        // Pre-allocate reusable buffers
        let halfN = fftSize / 2
        self.realp = [Float](repeating: 0, count: halfN)
        self.imagp = [Float](repeating: 0, count: halfN)
        self.magnitudes = [Float](repeating: 0, count: halfN)
        self.windowed = [Float](repeating: 0, count: fftSize)
        self.window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&self.window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }
    
    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    // MARK: - Analysis

    func analyze(samples: [Float], sampleRate: Float) {
        guard samples.count >= fftSize else { return }

        let segment = Array(samples.suffix(fftSize))

        // Check amplitude
        var rms: Float = 0
        vDSP_rmsqv(segment, 1, &rms, vDSP_Length(fftSize))
        guard rms > amplitudeThreshold else {
            publishSilence()
            return
        }

        // Apply Hann window (reuse pre-allocated buffers)
        vDSP_vmul(segment, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        let halfN = fftSize / 2
        
        // Zero out reusable buffers
        realp.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        imagp.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        magnitudes.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }

        // Forward FFT (using cached fftSetup)
        realp.withUnsafeMutableBufferPointer { realPtr in
            imagp.withUnsafeMutableBufferPointer { imagPtr in
                var splitComplex = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                
                windowed.withUnsafeBufferPointer { ptr in
                    ptr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &splitComplex, 1, vDSP_Length(halfN))
                    }
                }
                
                vDSP_fft_zrip(fftSetup, &splitComplex, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // Convert to dB-like scale
        var one: Float = 1.0
        vDSP_vdbcon(magnitudes, 1, &one, &magnitudes, 1, vDSP_Length(halfN), 0)

        // Apply frequency range filter
        let binResolution = sampleRate / Float(fftSize)
        let minBin = Int(minFrequency / binResolution)
        
        // HPS requires evaluating harmonics up to hpsOrder * fundamental.
        // We evaluate HPS within the bounds, but we need full spectrum for the downsampling.
        let evalMaxBin = min(Int(maxFrequency / binResolution), (halfN - 1) / hpsOrder)

        guard minBin < evalMaxBin else { return }

        let hpsLength = evalMaxBin - minBin
        guard hpsLength > 0 else {
            publishSilence()
            return
        }

        var hps = Array(magnitudes[minBin..<(minBin + hpsLength)])

        for order in 2...hpsOrder {
            for i in 0..<hpsLength {
                let fundamentalBin = minBin + i
                let harmonicBin = fundamentalBin * order
                if harmonicBin < halfN {
                    // Additively combine magnitudes (dB domain)
                    hps[i] += magnitudes[harmonicBin]
                }
            }
        }

        // Find peak in HPS
        var peakValue: Float = 0
        var peakIndex: vDSP_Length = 0
        vDSP_maxvi(hps, 1, &peakValue, &peakIndex, vDSP_Length(hpsLength))

        let peakFrequency = (Float(peakIndex) + Float(minBin)) * binResolution

        // Confidence based on SNR
        var mean: Float = 0
        vDSP_meanv(hps, 1, &mean, vDSP_Length(hpsLength))
        let snr = mean > 0 ? peakValue / mean : 0
        
        // Lowered SNR requirement for higher, breathier female vocals
        let conf = min(max((snr - 1.5) / 6.0, 0), 1.0) 

        guard conf > 0.25, peakFrequency >= minFrequency, peakFrequency <= maxFrequency else {
            publishSilence()
            return
        }

        // Smooth frequency
        frequencyHistory.append(peakFrequency)
        if frequencyHistory.count > historySize {
            frequencyHistory.removeFirst()
        }
        let smoothedFreq = medianFilter(frequencyHistory)

        let noteInfo = NoteConverter.frequencyToNote(smoothedFreq)

        DispatchQueue.main.async { [weak self] in
            self?.detectedFrequency = smoothedFreq
            self?.detectedNote = noteInfo
            self?.confidence = conf
        }
    }

    // MARK: - Helpers

    private func publishSilence() {
        frequencyHistory.removeAll()
        DispatchQueue.main.async { [weak self] in
            self?.detectedFrequency = 0
            self?.detectedNote = .none
            self?.confidence = 0
        }
    }

    private func medianFilter(_ values: [Float]) -> Float {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2.0
        } else {
            return sorted[mid]
        }
    }
}
