//
//  CycleOneApp.swift
//  CycleOne
//

import SwiftUI

@main
struct CycleOneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var services = AppServices.shared

    var body: some Scene {
        WindowGroup {
            RootView(storeState: services.persistence.state)
                .environmentObject(services.store)
                .environmentObject(services.settings)
                .environmentObject(services.theme)
                .environmentObject(services.lock)
        }
    }
}
