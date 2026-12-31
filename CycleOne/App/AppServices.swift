//
//  AppServices.swift
//  CycleOne
//

import Combine
import Foundation

extension UserDefaults {
    /// Where the app keeps its settings. UI tests get a place of their own, so running them on a phone that's
    /// in daily use changes nothing there.
    static let app = settings(isTesting: TestRun.isOn)

    static func settings(isTesting: Bool) -> UserDefaults {
        isTesting ? UserDefaults(suiteName: "ui-testing") ?? .standard : .standard
    }
}

enum TestRun {
    // True for UI tests and for unit tests, which run inside the app. Never true in a release.
    #if DEBUG
        static let isOn = UITestSetup.isTesting
    #else
        static let isOn = false
    #endif
}

/// The long-lived objects of the app, made once and shared by the window and by Shortcuts.
final class AppServices: ObservableObject {
    static let shared = AppServices(persistence: PersistenceController(url: PersistenceController.defaultStoreURL))

    let persistence: PersistenceController
    let settings: AppSettings
    let theme: ThemeManager
    let store: CycleStore
    let lock: AppLock

    init(
        persistence: PersistenceController,
        defaults: UserDefaults = .app,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) {
        var notifications = NotificationService()
        #if DEBUG
            UITestSetup.prepare(arguments: arguments, defaults: defaults, context: persistence.context)
            if arguments.contains(UITestSetup.Argument.denied) {
                notifications = NotificationService(center: UITestSetup.DeniedNotifications())
            }
        #endif
        self.persistence = persistence
        settings = AppSettings(defaults: defaults)
        theme = ThemeManager(defaults: defaults)
        store = CycleStore(context: persistence.context, settings: settings, notifications: notifications)
        // Someone who updates from 1.0 has a log already. The questions for beginners could only spoil it.
        if !store.entries.isEmpty { settings.hasSeenOnboarding = true }
        lock = AppLock(isLocked: settings.usesAppLock)
        // Exports from the last visit have been shared by now.
        TemporaryFiles.clear()
        #if DEBUG
            UITestSetup.finish(arguments: arguments, persistence: persistence)
        #endif
    }
}
