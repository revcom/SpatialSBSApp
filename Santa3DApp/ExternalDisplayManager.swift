//
//  ExternalDisplayManager.swift
//  Santa3DApp
//
//  Created by Robert Crago on 15/12/2026.
//
import SwiftUI
import UIKit
import Combine

@MainActor
final class ExternalDisplayManager: ObservableObject {
    static let shared = ExternalDisplayManager()
    
    @Published var isExternalDisplayConnected: Bool = false
    @Published var isExternalDisplayEnabled: Bool = true
}

final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        
        let externalView = SBSStereoViewport(controller: AppDelegate.sharedController)
            .ignoresSafeArea()
            .background(Color.black)
            .persistentSystemOverlays(.hidden)
        
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: externalView)
        self.window = window
        window.makeKeyAndVisible()
        
        Task { @MainActor in
            ExternalDisplayManager.shared.isExternalDisplayConnected = true
        }
    }
    
    func sceneDidDisconnect(_ scene: UIScene) {
        Task { @MainActor in
            ExternalDisplayManager.shared.isExternalDisplayConnected = false
        }
    }
}
