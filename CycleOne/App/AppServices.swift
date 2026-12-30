//
//  AppServices.swift
//  CycleOne
//

import Combine
import Foundation

/// The long-lived objects of the app, made once and shared by the window and by Shortcuts.
final class AppServices: ObservableObject {
    static let shared = AppServices(persistence: .shared)

    let persistence: PersistenceController
    let settings: AppSettings
    let theme: ThemeManager
    let store: CycleStore
    let lock: AppLock

    init(
        persistence: PersistenceController,
        defaults: UserDefaults = .standard,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) {
        #if DEBUG
            UITestSetup.prepare(arguments: arguments, defaults: defaults, context: persistence.context)
        #endif
        self.persistence = persistence
        settings = AppSettings(defaults: defaults)
        theme = ThemeManager(defaults: defaults)
        store = CycleStore(context: persistence.context, settings: settings)
        lock = AppLock(isLocked: settings.usesAppLock)
    }
}
