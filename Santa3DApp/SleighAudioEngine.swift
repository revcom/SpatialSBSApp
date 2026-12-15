//
//  SleighAudioEngine.swift
//  Santa3DApp
//
//  Created by Robert Crago on 15/12/2026.
//
import Foundation
import AVFoundation
import Combine

@MainActor
final class SleighAudioEngine: ObservableObject {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let sampleRate: Double = 44100.0
    
    private let stateLock = NSLock()
    private var currentProgress: Double = 0.0
    private var isPlayingAudio: Bool = false
    private var renderSampleIndex: Int64 = 0
    
    init() {
        setupAudioSession()
        setupEngine()
    }
    
    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? session.setActive(true)
    }
    
    private func setupEngine() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            
            self.stateLock.lock()
            let playing = self.isPlayingAudio
            let prog = self.currentProgress
            var sampleIdx = self.renderSampleIndex
            self.stateLock.unlock()
            
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let leftBuf = abl[0].mData!.assumingMemoryBound(to: Float.self)
            let rightBuf = abl[1].mData!.assumingMemoryBound(to: Float.self)
            
            for frame in 0..<Int(frameCount) {
                if playing {
                    let (l, r) = Self.synthesizeSample(sampleIndex: sampleIdx, progress: prog, sampleRate: 44100.0)
                    leftBuf[frame] = l
                    rightBuf[frame] = r
                    sampleIdx += 1
                } else {
                    leftBuf[frame] = 0.0
                    rightBuf[frame] = 0.0
                }
            }
            
            self.stateLock.lock()
            self.renderSampleIndex = sampleIdx
            self.stateLock.unlock()
            
            return noErr
        }
        
        self.sourceNode = node
        engine.attach(node)
        try? engine.connectNode(node, to: engine.mainMixerNode, format: format)
        try? engine.start()
    }
    
    func update(progress: Double, isPlaying: Bool) {
        stateLock.lock()
        self.currentProgress = progress
        self.isPlayingAudio = isPlaying
        stateLock.unlock()
        
        if isPlaying && !engine.isRunning {
            try? engine.start()
        }
    }
    
    nonisolated static func synthesizeSample(sampleIndex: Int64, progress: Double, sampleRate: Double) -> (Float, Float) {
        let t = Double(sampleIndex) / sampleRate
        
        let distanceGain: Double
        if progress <= 0.55 {
            let u = progress / 0.55
            distanceGain = 0.22 + 0.78 * pow(u, 1.3)
        } else {
            let u = (progress - 0.55) / 0.45
            distanceGain = max(0.05, 1.0 - pow(u, 1.4) * 0.85)
        }
        
        let pan: Double = progress <= 0.55 ? 0.0 : min(1.0, ((progress - 0.55) / 0.45) * 1.15)
        let leftPan = cos((pan + 1.0) * Double.pi / 4.0)
        let rightPan = sin((pan + 1.0) * Double.pi / 4.0)
        
        let beatRate = 3.6
        let beatPhase = (t * beatRate).truncatingRemainder(dividingBy: 1.0)
        let shakeEnv = exp(-beatPhase * 14.0) + 0.45 * exp(-max(0.0, beatPhase - 0.22) * 18.0)
        
        let bellFreqs: [Double] = [2637.0, 3136.0, 3951.0, 4698.0, 5587.0]
        var bellSum = 0.0
        for (i, f) in bellFreqs.enumerated() {
            let mod = sin(2.0 * .pi * (f * 1.015) * t) * 0.35
            bellSum += sin(2.0 * .pi * f * t + mod) / Double(i + 1)
        }
        let bells = bellSum * shakeEnv * 0.22
        
        let hash = sin(Double(sampleIndex) * 12.9898) * 43758.5453
        let white = (hash - floor(hash)) * 2.0 - 1.0
        let windMod = 0.5 + 0.5 * sin(2.0 * .pi * 0.25 * t)
        let wind = white * 0.025 * windMod
        
        let mono = (bells + wind) * distanceGain
        let left = Float(max(-0.95, min(0.95, mono * leftPan)))
        let right = Float(max(-0.95, min(0.95, mono * rightPan)))
        return (left, right)
    }
}
