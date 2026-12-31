//
//  NotificationNotice.swift
//  CycleOne
//

import SwiftUI

/// Says so at the top of a page with reminders when the phone won't show any.
struct NotificationNotice: View {
    @Environment(\.openURL) private var openURL
    let isDenied: Bool

    var body: some View {
        if isDenied {
            Section {
                Text(L10n["reminders.denied"])
                    .foregroundStyle(Palette.danger)
                    .accessibilityIdentifier("Reminders_Denied")
                Button(L10n["reminders.open_settings"], action: openSystemSettings)
                    .accessibilityIdentifier("Reminders_OpenSettings")
            }
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }
}

extension View {
    /// Keeps `isDenied` right while a page is open. The answer changes when iOS asks, which takes the app out of
    /// the foreground for a moment, and in the settings of the phone.
    func watchesNotifications(_ isDenied: Binding<Bool>) -> some View {
        modifier(NotificationWatch(isDenied: isDenied))
    }
}

private struct NotificationWatch: ViewModifier {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.scenePhase) private var scenePhase
    @Binding var isDenied: Bool

    func body(content: Content) -> some View {
        content.task(id: scenePhase) { isDenied = await !store.mayNotify() }
    }
}
