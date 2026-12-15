import Foundation
import SceneKit
import AVFoundation
import CoreMedia
import Photos
import UIKit
import Combine

@MainActor
final class SBSVideoExporter: ObservableObject {
    @Published var isExporting = false
    @Published var exportProgress: Double = 0.0
    @Published var statusMessage: String?
    
    func exportSBSMovie(controller: SantaFlightController) async {
        guard !isExporting else { return }
        isExporting = true
        exportProgress = 0.0
        statusMessage = "Rendering 3D SBS video & sleigh bells..."
        
        let width = 1920
        let height = 1080
        let eyeWidth = width / 2
        let fps: Int32 = 60
        let duration = controller.totalDuration
        let totalFrames = Int(duration * Double(fps))
        
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Santa3D_SBS_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: tempURL)
        
        do {
            let writer = try AVAssetWriter(outputURL: tempURL, fileType: .mp4)
            
            // 1. Video Input & iOS 27 PixelBufferReceiver
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: 16_000_000,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]
            let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            let videoReceiver = writer.inputPixelBufferReceiver(
                for: videoInput,
                pixelBufferAttributes: nil
            )
            
            // 2. Audio Input & iOS 27 SampleBufferReceiver
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000
            ]
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            let audioReceiver = writer.inputReceiver(for: audioInput)
            
            // Start iOS 27 AVAssetWriter session
            try writer.start()
            writer.startSession(atSourceTime: .zero)
            
            // Write Audio Track
            try await writeAudioTrack(audioReceiver: audioReceiver, duration: duration)
            
            // Render Left & Right Eye 3D Frames
            let leftRenderer = SCNRenderer(device: nil, options: nil)
            leftRenderer.scene = controller.scene
            leftRenderer.pointOfView = controller.leftCameraNode
            
            let rightRenderer = SCNRenderer(device: nil, options: nil)
            rightRenderer.scene = controller.scene
            rightRenderer.pointOfView = controller.rightCameraNode
            
            let eyeSize = CGSize(width: eyeWidth, height: height)
            
            for frameIndex in 0..<totalFrames {
                let progress = Double(frameIndex) / Double(max(1, totalFrames - 1))
                let timeSeconds = progress * duration
                controller.applyFlightState(progress: progress)
                
                let leftImg = leftRenderer.snapshot(atTime: timeSeconds, with: eyeSize, antialiasingMode: .multisampling4X)
                let rightImg = rightRenderer.snapshot(atTime: timeSeconds, with: eyeSize, antialiasingMode: .multisampling4X)
                
                if let pixelBuffer = Self.composeSBSBuffer(
                                    left: leftImg,
                                    right: rightImg,
                                    width: width,
                                    height: height,
                                    pool: nil
                                ) {
                                    let pts = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
                    let readOnlyBuffer = CVReadOnlyPixelBuffer(unsafeBuffer: pixelBuffer)
                                    try await videoReceiver.append(readOnlyBuffer, with: pts)
                                }
                
                if frameIndex % 6 == 0 {
                    exportProgress = progress
                    await Task.yield()
                }
            }
            
            videoReceiver.finish()
            await writer.finishWriting()
            
            statusMessage = "Saving to Photos..."
            try await saveToPhotoLibrary(fileURL: tempURL)
            try? FileManager.default.removeItem(at: tempURL)
            
            exportProgress = 1.0
            statusMessage = "Saved 1080p 3D SBS Movie with Audio!"
        } catch {
            statusMessage = "Export failed: \(error.localizedDescription)"
        }
        
        isExporting = false
    }
    
    private func writeAudioTrack(
        audioReceiver: AVAssetWriterInput.SampleBufferReceiver,
        duration: Double
    ) async throws {
        let sampleRate = 44100
        let totalSamples = Int(duration * Double(sampleRate))
        let chunkSize = 4096
        
        var asbd = AudioStreamBasicDescription(
            mSampleRate: Float64(sampleRate),
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 16,
            mReserved: 0
        )
        
        var formatDesc: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &asbd,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &formatDesc
        )
        guard let formatDesc else { return }
        
        var offset = 0
        while offset < totalSamples {
            let count = min(chunkSize, totalSamples - offset)
            let byteCount = count * 4
            
            var blockBuffer: CMBlockBuffer?
            CMBlockBufferCreateWithMemoryBlock(
                allocator: kCFAllocatorDefault,
                memoryBlock: nil,
                blockLength: byteCount,
                blockAllocator: kCFAllocatorDefault,
                customBlockSource: nil,
                offsetToData: 0,
                dataLength: byteCount,
                flags: 0,
                blockBufferOut: &blockBuffer
            )
            
            if let blockBuffer {
                var dataPtr: UnsafeMutablePointer<Int8>?
                CMBlockBufferGetDataPointer(
                    blockBuffer,
                    atOffset: 0,
                    lengthAtOffsetOut: nil,
                    totalLengthOut: nil,
                    dataPointerOut: &dataPtr
                )
                if let rawPtr = dataPtr {
                    let int16Ptr = UnsafeMutableRawPointer(rawPtr).bindMemory(to: Int16.self, capacity: count * 2)
                    for i in 0..<count {
                        let sampleIdx = Int64(offset + i)
                        let prog = Double(sampleIdx) / Double(totalSamples)
                        let (l, r) = SleighAudioEngine.synthesizeSample(
                            sampleIndex: sampleIdx,
                            progress: prog,
                            sampleRate: Double(sampleRate)
                        )
                        int16Ptr[i * 2] = Int16(max(-32767, min(32767, l * 32767.0)))
                        int16Ptr[i * 2 + 1] = Int16(max(-32767, min(32767, r * 32767.0)))
                    }
                }
                
                var sampleBuffer: CMSampleBuffer?
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 1, timescale: Int32(sampleRate)),
                    presentationTimeStamp: CMTime(value: CMTimeValue(offset), timescale: Int32(sampleRate)),
                    decodeTimeStamp: .invalid
                )
                CMSampleBufferCreateReady(
                    allocator: kCFAllocatorDefault,
                    dataBuffer: blockBuffer,
                    formatDescription: formatDesc,
                    sampleCount: count,
                    sampleTimingEntryCount: 1,
                    sampleTimingArray: &timing,
                    sampleSizeEntryCount: 0,
                    sampleSizeArray: nil,
                    sampleBufferOut: &sampleBuffer
                )
                if let sampleBuffer {
                    let readyBuffer =  CMReadySampleBuffer<CMSampleBuffer.DynamicContent>(unsafeBuffer: sampleBuffer)
                    try await audioReceiver.append(readyBuffer)
                }
            }
            
            offset += count
        }
        
        audioReceiver.finish()
    }
    
    private static func composeSBSBuffer(
        left: UIImage,
        right: UIImage,
        width: Int,
        height: Int,
        pool: CVPixelBufferPool?
    ) -> CVPixelBuffer? {
        var bufferOut: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &bufferOut)
        } else {
            let attrs = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ] as CFDictionary
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32ARGB, attrs, &bufferOut)
        }
        guard let buffer = bufferOut else { return nil }
        
        CVPixelBufferLockBaseAddress(buffer, CVPixelBufferLockFlags(rawValue: 0))
        defer { CVPixelBufferUnlockBaseAddress(buffer, CVPixelBufferLockFlags(rawValue: 0)) }
        
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }
        let halfW = CGFloat(width / 2)
        let fullH = CGFloat(height)
        if let leftCG = left.cgImage {
            ctx.draw(leftCG, in: CGRect(x: 0, y: 0, width: halfW, height: fullH))
        }
        if let rightCG = right.cgImage {
            ctx.draw(rightCG, in: CGRect(x: halfW, y: 0, width: halfW, height: fullH))
        }
        return buffer
    }
    private func saveToPhotoLibrary(fileURL: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw NSError(
                domain: "Santa3D",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Photo Library access denied."]
            )
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileURL)
        }
    }
}
