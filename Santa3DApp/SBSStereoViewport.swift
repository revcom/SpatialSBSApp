//
//  SBSStereoViewport.swift
//  Santa3DApp
//
//  Created by Robert Crago on 15/12/2026.
//
import SwiftUI
import SceneKit

struct SceneEyeView: UIViewRepresentable {
    let scene: SCNScene
    let pointOfView: SCNNode
    
    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = scene
        scnView.pointOfView = pointOfView
        scnView.backgroundColor = .black
        scnView.antialiasingMode = .multisampling4X
        scnView.isPlaying = true
        scnView.rendersContinuously = true
        return scnView
    }
    
    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.pointOfView = pointOfView
    }
}

struct SBSStereoViewport: View {
    let controller: SantaFlightController
    
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                // Left Eye (compressed horizontally by 50% for Half-SBS 3D TV stretch)
                SceneEyeView(scene: controller.scene, pointOfView: controller.leftCameraNode)
                    .frame(width: geo.size.width / 2.0, height: geo.size.height)
                    .clipped()
                
                // Right Eye
                SceneEyeView(scene: controller.scene, pointOfView: controller.rightCameraNode)
                    .frame(width: geo.size.width / 2.0, height: geo.size.height)
                    .clipped()
            }
            .background(Color.black)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
    }
}
