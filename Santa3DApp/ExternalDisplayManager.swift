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
    @Published var isExternalDisplayConnected = false
    private var externalWindow: UIWindow?
    private weak var controller: SantaFlightController?
    private var observers: [NSObjectProtocol] = []
    
    func bind(controller: SantaFlightController) {
        self.controller = controller
        
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene,
               windowScene.session.role == .windowExternalDisplayNonInteractive {
                attachExternalWindow(to: windowScene)
            }
        }
        
        let connectObs = NotificationCenter.default.addObserver(
            forName: UIScene.willConnectNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let windowScene = notification.object as? UIWindowScene,
                  windowScene.session.role == .windowExternalDisplayNonInteractive else { return }
            MainActor.assumeIsolated {
                self?.attachExternalWindow(to: windowScene)
            }
        }
        
        let disconnectObs = NotificationCenter.default.addObserver(
            forName: UIScene.didDisconnectNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let windowScene = notification.object as? UIWindowScene,
                  windowScene.session.role == .windowExternalDisplayNonInteractive else { return }
            MainActor.assumeIsolated {
                self?.detachExternalWindow()
            }
        }
        
        observers = [connectObs, disconnectObs]
    }
    
    private func attachExternalWindow(to windowScene: UIWindowScene) {
        guard let controller else { return }
        let window = UIWindow(windowScene: windowScene)
        let tvRootView = SBSStereoViewport(controller: controller)
            .ignoresSafeArea()
            .background(Color.black)
        window.rootViewController = UIHostingController(rootView: tvRootView)
        window.isHidden = false
        self.externalWindow = window
        self.isExternalDisplayConnected = true
    }
    
    private func detachExternalWindow() {
        externalWindow?.isHidden = true
        externalWindow = nil
        isExternalDisplayConnected = false
    }
}
