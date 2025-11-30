//
//  swiffitApp.swift
//  swiffit
//
//  Created by Julius Großmann on 24.11.25.
//

import SwiftUI
import FirebaseCore  // 1. NEU: Import hinzufügen

// 2. NEU: Diese Klasse "AppDelegate" hinzufügen (am besten über "struct swiffitApp")
class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
    FirebaseApp.configure()
    return true
  }
}

@main
struct swiffitApp: App {
    // 3. NEU: Diese Zeile verbindet den AppDelegate mit deiner App
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
