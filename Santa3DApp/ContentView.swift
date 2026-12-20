//
//  ContentView.swift
//  SpatialSBSApp
//
//  Created by Robert Crago on 15/12/2026.
//
import SwiftUI
import Combine

struct ContentView: View {
    @ObservedObject var controller: SantaFlightController
    @StateObject private var exporter = SBSVideoExporter()
    @StateObject private var audioEngine = SleighAudioEngine()
    @StateObject private var externalDisplay = ExternalDisplayManager.shared
    
    @State private var isPlaying = true
    @State private var isMuted = true
    @State private var progress: Double = 0.0
    @State private var showControls = true
    
    @AppStorage("maxPopOutZ") private var maxPopOutZ: Double = 3.2
    @AppStorage("ipdBaseline") private var ipdBaseline: Double = 0.065
    @AppStorage("convergenceZ") private var convergenceZ: Double = 0.0
    
    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            SBSStereoViewport(controller: controller)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                }
            
            if showControls {
                VStack {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("SANTA 3D SBS")
                                    .font(.headline.bold())
                                    .foregroundStyle(.white)
                                
                                if externalDisplay.isExternalDisplayConnected {
                                    Button {
                                        externalDisplay.isExternalDisplayEnabled.toggle()
                                    } label: {
                                        Label(
                                            externalDisplay.isExternalDisplayEnabled ? "3D TV LIVE" : "3D TV PAUSED",
                                            systemImage: externalDisplay.isExternalDisplayEnabled ? "tv.fill" : "tv.slash"
                                        )
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(
                                            (externalDisplay.isExternalDisplayEnabled ? Color.green : Color.orange).opacity(0.85),
                                            in: Capsule()
                                        )
                                        .foregroundStyle(.white)
                                    }
                                }
                            }
                            Text(externalDisplay.isExternalDisplayConnected
                                 ? "Clean SBS output active on External TV"
                                 : "Half-SBS 16:9 • Tap screen to hide UI")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.7))
                        }
                        
                        Spacer()
                        
                        Button {
                            isMuted.toggle()
                            audioEngine.update(progress: progress, isPlaying: isPlaying && !isMuted)
                        } label: {
                            Image(systemName: isMuted ? "speaker.slash.fill" : "bell.fill")
                                .font(.body.bold())
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Color.white.opacity(0.18), in: Circle())
                        }
                        
                        Button {
                            isPlaying = false
                            audioEngine.update(progress: progress, isPlaying: false)
                            Task {
                                await exporter.exportSBSMovie(controller: controller)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: exporter.isExporting ? "hourglass" : "square.and.arrow.down.fill")
                                Text(exporter.isExporting ? "SAVING..." : "SAVE")
                                    .fontWeight(.bold)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(exporter.isExporting ? Color.orange : Color.red)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                        }
                        .disabled(exporter.isExporting)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    
                    if let status = exporter.statusMessage {
                        HStack(spacing: 10) {
                            if exporter.isExporting {
                                ProgressView(value: exporter.exportProgress)
                                    .tint(.red)
                                    .frame(width: 140)
                            }
                            Text(status)
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    
                    Spacer()
                    
                    VStack(spacing: 10) {
                        HStack(spacing: 14) {
                            Button {
                                if progress >= 0.99 { progress = 0.0 }
                                isPlaying.toggle()
                                audioEngine.update(progress: progress, isPlaying: isPlaying && !isMuted)
                            } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color.white.opacity(0.18), in: Circle())
                            }
                            
                            Button {
                                progress = 0.0
                                controller.applyFlightState(progress: 0.0)
                                isPlaying = true
                                audioEngine.update(progress: 0.0, isPlaying: !isMuted)
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.body.bold())
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color.white.opacity(0.18), in: Circle())
                            }
                            
                            Slider(value: $progress, in: 0.0...1.0) { editing in
                                if editing {
                                    isPlaying = false
                                    audioEngine.update(progress: progress, isPlaying: false)
                                }
                                controller.applyFlightState(progress: progress)
                            }
                            .tint(.red)
                        }
                        
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Max Z Pop-Out: \(String(format: "%.2f", maxPopOutZ))m")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.85))
                                Slider(value: $maxPopOutZ, in: 1.0...4.4)
                                    .tint(.cyan)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("IPD Separation: \(Int(ipdBaseline * 1000))mm")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.85))
                                Slider(value: $ipdBaseline, in: 0.02...0.14)
                                    .tint(.green)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Screen Plane Z: \(String(format: "%.1f", convergenceZ))")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.85))
                                Slider(value: $convergenceZ, in: -3.0...2.0)
                                    .tint(.yellow)
                            }
                        }
                    }
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
            }
        }
        .onAppear {
            syncParameters()
            audioEngine.update(progress: progress, isPlaying: isPlaying && !isMuted)
        }
        .onChange(of: maxPopOutZ) { _, _ in syncParameters() }
        .onChange(of: ipdBaseline) { _, _ in syncParameters() }
        .onChange(of: convergenceZ) { _, _ in syncParameters() }
        .onReceive(timer) { _ in
            guard isPlaying, !exporter.isExporting else { return }
            let step = (1.0 / 60.0) / controller.totalDuration
            progress += step
            if progress >= 1.0 {
                progress = 0.0
            }
            controller.applyFlightState(progress: progress)
            audioEngine.update(progress: progress, isPlaying: !isMuted)
        }
    }
    
    private func syncParameters() {
        controller.maxPopOutZ = Float(maxPopOutZ)
        controller.ipdBaseline = Float(ipdBaseline)
        controller.convergenceZ = Float(convergenceZ)
        controller.applyFlightState(progress: progress)
    }
}

#Preview {
    ContentView(controller: SantaFlightController())
}
