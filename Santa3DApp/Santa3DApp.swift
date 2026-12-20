//
//  Santa3DApp.swift
//  Santa3DApp
//
//  Created by Robert Crago on 15/12/2026.
//
import SwiftUI
import UIKit

@main
struct Santa3DApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var sharedController = AppDelegate.sharedController
    @StateObject private var externalDisplay = ExternalDisplayManager.shared
    
    var body: some Scene {
        WindowGroup {
            Group {
                if #available(iOS 27.0, *) {
                    ContentView(controller: sharedController)
                        .preferredColorScheme(.dark)
                        .sceneAccessory {
                            ExternalNonInteractiveAccessory(isEnabled: $externalDisplay.isExternalDisplayEnabled) {
                                SBSStereoViewport(controller: sharedController)
                                    .ignoresSafeArea()
                                    .background(Color.black)
                                    .persistentSystemOverlays(.hidden)
                            }
                            .onAvailabilityChange { isAvailable in
                                externalDisplay.isExternalDisplayConnected = isAvailable
                            }
                        }
                } else {
                    ContentView(controller: sharedController)
                        .preferredColorScheme(.dark)
                }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    @MainActor static let sharedController = SantaFlightController()
    
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
            let config = UISceneConfiguration(
                name: "External Display",
                sessionRole: connectingSceneSession.role
            )
            config.delegateClass = ExternalDisplaySceneDelegate.self
            return config
        }
        return UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
    }
}
