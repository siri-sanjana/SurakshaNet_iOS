//
//  AudioPipeline.swift
//  SurakshaNet
//
//  Audio processing pipeline with MFCC feature extraction and TFLite model
//

import Foundation
import AVFoundation
import Accelerate
import TensorFlowLite

class AudioPipeline {
    
    // MARK: - Properties
    private let sampleRate: Double = 16000
    private let bufferSize: Int = 1024
    private let hopLength: Int = 512
    private let nMfcc: Int = 13
    private let nFft: Int = 2048
    
    private var audioEngine: AVAudioEngine?
    private var audioModel: Interpreter?
    private var audioBuffer: [Float] = []
    
    // MARK: - Initialization
    init() {
        setupAudioEngine()
        loadAudioModel()
    }
    
    // MARK: - Setup
    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()

        // Configure audio session
        let audioSession = AVAudioSession.sharedInstance()
        do {
            // Prefer playAndRecord to ensure stable mic capture on device
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .allowBluetooth, .defaultToSpeaker])
            try audioSession.setPreferredSampleRate(sampleRate)
            try audioSession.setPreferredIOBufferDuration(0.02)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("Failed to setup audio session: \(error)")
        }

        guard let inputNode = audioEngine?.inputNode else { return }
        let inputFormat = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(bufferSize), format: inputFormat) { [weak self] buffer, _ in
            self?.processAudioBuffer(buffer)
        }
        audioEngine?.prepare()
    }
    
    private func loadAudioModel() {
        // Load TFLite model for emotion recognition
        // This would load your actual audio_emotion.tflite model
        do {
            guard let modelPath = Bundle.main.path(forResource: "audio_emotion", ofType: "tflite") else {
                print("Audio model not found")
                return
            }
            
            audioModel = try Interpreter(modelPath: modelPath)
            try audioModel?.allocateTensors()
            
            print("Audio model loaded successfully")
        } catch {
            print("Failed to load audio model: \(error)")
        }
    }
    
    // MARK: - Audio Processing
    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        
        let channelDataValue = channelData.pointee
        let channelDataArray = Array(UnsafeBufferPointer(start: channelDataValue, count: Int(buffer.frameLength)))
        
        // Add to buffer
        audioBuffer.append(contentsOf: channelDataArray)
        
        // Process when we have enough samples
        if audioBuffer.count >= nFft {
            processAudioFrame()
            audioBuffer.removeFirst(hopLength)
        }
    }
    
    private func processAudioFrame() {
        guard audioBuffer.count >= nFft else { return }
        
        let frame = Array(audioBuffer.prefix(nFft))
        
        // Extract MFCC features
        let mfccFeatures = extractMFCC(from: frame)
        
        // Run emotion recognition
        let emotions: [String: Float]
        if audioModel != nil {
            emotions = predictEmotion(from: mfccFeatures)
        } else {
            emotions = predictEmotionHeuristic(from: frame)
        }
        
        // Notify delegate
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .audioEmotionDetected,
                object: nil,
                userInfo: ["emotions": emotions]
            )
        }
    }
    
    // MARK: - MFCC Feature Extraction
    private func extractMFCC(from audioFrame: [Float]) -> [Float] {
        // Pre-emphasis filter
        let preEmphasis: Float = 0.97
        var emphasizedSignal = [Float](repeating: 0, count: audioFrame.count)
        
        for i in 1..<audioFrame.count {
            emphasizedSignal[i] = audioFrame[i] - preEmphasis * audioFrame[i-1]
        }
        emphasizedSignal[0] = audioFrame[0]
        
        // Apply Hamming window
        let windowedSignal = applyHammingWindow(to: emphasizedSignal)
        
        // Compute FFT
        let fftMagnitudes = computeFFT(magnitudes: windowedSignal)
        
        // Apply mel filterbank
        let melEnergies = applyMelFilterbank(to: fftMagnitudes)
        
        // Compute log
        let logEnergies = melEnergies.map { log(max($0, 1e-10)) }
        
        // Compute DCT
        let mfcc = computeDCT(logEnergies)
        
        return Array(mfcc.prefix(nMfcc))
    }
    
    private func applyHammingWindow(to signal: [Float]) -> [Float] {
        var windowedSignal = [Float](repeating: 0, count: signal.count)
        
        vDSP_hamm_window(&windowedSignal, vDSP_Length(signal.count), 0)
        vDSP_vmul(signal, 1, windowedSignal, 1, &windowedSignal, 1, vDSP_Length(signal.count))
        
        return windowedSignal
    }
    
    private func computeFFT(magnitudes: [Float]) -> [Float] {
        let log2n = vDSP_Length(log2(Float(magnitudes.count)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return [] }
        var real = magnitudes
        var imag = [Float](repeating: 0, count: magnitudes.count)
        var magnitudesOut = [Float](repeating: 0, count: magnitudes.count/2)
        real.withUnsafeMutableBufferPointer { rBuf in
            imag.withUnsafeMutableBufferPointer { iBuf in
                var complex = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                vDSP_fft_zrip(fftSetup, &complex, 1, log2n, FFTDirection(kFFTDirection_Forward))
                vDSP_zvmags(&complex, 1, &magnitudesOut, 1, vDSP_Length(magnitudes.count/2))
            }
        }
        vDSP_destroy_fftsetup(fftSetup)
        return magnitudesOut
    }
    
    private func applyMelFilterbank(to fftMagnitudes: [Float]) -> [Float] {
        let melFilterBank = createMelFilterBank(numFilters: 26, fftSize: nFft)
        var filteredEnergies = [Float](repeating: 0, count: 26)
        
        vDSP_mmul(fftMagnitudes, 1, melFilterBank.flatMap { $0 }, 1, &filteredEnergies, 1,
                  vDSP_Length(26), vDSP_Length(1), vDSP_Length(fftMagnitudes.count))
        
        return filteredEnergies
    }
    
    private func createMelFilterBank(numFilters: Int, fftSize: Int) -> [[Float]] {
        let lowFreq: Float = 0
        let highFreq: Float = Float(sampleRate) / 2
        
        let melLow = 2595 * log10(1 + lowFreq / 700)
        let melHigh = 2595 * log10(1 + highFreq / 700)
        
        let melPoints = (0...numFilters + 1).map { i in
            melLow + (melHigh - melLow) * Float(i) / Float(numFilters + 1)
        }
        
        let hzPoints = melPoints.map { 700 * (pow(10, $0 / 2595) - 1) }
        let binPoints = hzPoints.map { Int(Float(fftSize + 1) * $0 / Float(sampleRate)) }
        
        var filterBank = Array(repeating: Array(repeating: Float(0), count: fftSize / 2 + 1), count: numFilters)
        
        for i in 0..<numFilters {
            let left = binPoints[i]
            let center = binPoints[i + 1]
            let right = binPoints[i + 2]
            
            for j in left..<center {
                filterBank[i][j] = Float(j - left) / Float(center - left)
            }
            for j in center..<right {
                filterBank[i][j] = Float(right - j) / Float(right - center)
            }
        }
        
        return filterBank
    }
    
    private func computeDCT(_ logEnergies: [Float]) -> [Float] {
        let N = logEnergies.count
        var result = [Float](repeating: 0, count: N)
        let factor = Float.pi / Float(N)
        for k in 0..<N {
            var sum: Float = 0
            for n in 0..<N {
                sum += logEnergies[n] * cos(factor * Float(n + 1/2) * Float(k))
            }
            result[k] = sum
        }
        return result
    }
    
    // MARK: - Emotion Recognition
    private func predictEmotion(from mfccFeatures: [Float]) -> [String: Float] {
        guard let interpreter = audioModel else {
            // Model not available; use heuristic
            return ["normal": 0.8, "fear": 0.1, "panic": 0.1, "angry": 0.0]
        }
        
        do {
            // Copy MFCC features to input tensor
            let inputData = mfccFeatures.withUnsafeBufferPointer { Data(buffer: $0) }
            try interpreter.copy(inputData, toInputAt: 0)
            
            // Run inference
            try interpreter.invoke()
            
            // Get output
            let output = try interpreter.output(at: 0)
            let probabilities = output.data.withUnsafeBytes {
                Array(UnsafeBufferPointer<Float>(start: $0.bindMemory(to: Float.self).baseAddress, count: 4))
            }
            
            return [
                "normal": probabilities[0],
                "fear": probabilities[1],
                "panic": probabilities[2],
                "angry": probabilities[3]
            ]
            
        } catch {
            print("Emotion prediction error: \(error)")
            return ["normal": 0.7, "fear": 0.2, "panic": 0.1, "angry": 0.0]
        }
    }
    
    private func predictEmotionHeuristic(from frame: [Float]) -> [String: Float] {
        // Basic heuristic using RMS energy, zero-crossing rate, and spectral centroid
        let N = frame.count
        var energy: Float = 0
        for x in frame { energy += x * x }
        let rms = sqrt(energy / Float(N))
        var zeroCrossings = 0
        for i in 1..<N { if (frame[i] >= 0) != (frame[i-1] >= 0) { zeroCrossings += 1 } }
        let zcr = Float(zeroCrossings) / Float(N)
        // Spectral centroid
        let mags = computeFFT(magnitudes: frame)
        var weightedSum: Float = 0
        var sumMag: Float = 0
        for i in 0..<mags.count { let f = Float(i) * Float(sampleRate) / Float(2*mags.count); weightedSum += mags[i] * f; sumMag += mags[i] }
        let centroid = sumMag > 0 ? weightedSum / sumMag : 0
        // Map to probabilities
        let fear = min(1.0, max(0.0, (centroid / 3000.0) * 0.6 + (zcr * 0.8)))
        let panic = min(1.0, max(0.0, (rms * 10.0) * 0.8 + (centroid / 4000.0) * 0.4))
        var normal = max(0.0, 1.0 - (fear + panic))
        if normal < 0 { normal = 0 }
        let total = max(0.0001, normal + fear + panic)
        return [
            "normal": normal / total,
            "fear": fear / total,
            "panic": panic / total,
            "angry": 0.0
        ]
    }
    
    // MARK: - Control Methods
    func startAudioProcessing() {
        guard let engine = audioEngine else { return }
        if engine.isRunning { return }
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 17.0, *) {
            Task { let granted = await AVAudioApplication.requestRecordPermission(); if !granted { print("Mic permission denied"); return } }
        } else {
            if session.recordPermission != .granted {
                session.requestRecordPermission { granted in if !granted { print("Mic permission denied") } }
            }
        }
        do {
            try session.setActive(true)
            try engine.start()
            print("Audio processing started")
        } catch {
            print("Failed to start audio engine: \(error)")
        }
    }
    
    func stopAudioProcessing() {
        audioEngine?.stop()
        audioBuffer.removeAll()
        print("Audio processing stopped")
    }
    var hasModel: Bool { audioModel != nil }
}

// MARK: - Notification Names

extension Notification.Name {
    static let audioEmotionDetected = Notification.Name("AudioEmotionDetected")
}