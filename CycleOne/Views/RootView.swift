//
//  RootView.swift
//  CycleOne
//

import SwiftUI

/// Decides what is on screen: the lock, the welcome, or the four tabs.
struct RootView: View {
    enum Tab: Hashable {
        case today, calendar, insights, settings
    }

    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.system.rawValue
    let storeState: PersistenceController.State
    @State private var tab = Tab.today
    @State private var showsRecoveryNotice: Bool

    init(storeState: PersistenceController.State) {
        self.storeState = storeState
        _showsRecoveryNotice = State(initialValue: storeState != .ready)
    }

    var body: some View {
        ZStack {
            if settings.usesAppLock, lock.isLocked {
                LockView()
            } else if !settings.hasSeenOnboarding {
                WelcomeView()
            } else {
                tabs
            }
            // iOS keeps a picture of the screen for the app switcher. This keeps the log out of it.
            if settings.usesAppLock, scenePhase != .active {
                Palette.paper.ignoresSafeArea()
            }
        }
        .tint(theme.selectedAccent.color)
        .preferredColorScheme(theme.selectedTheme.colorScheme)
        .environment(\.locale, AppLanguage.fromStoredValue(languageCode).locale)
        .onChange(of: scenePhase) { _, phase in sceneChanged(to: phase) }
        .alert(L10n["common.save_failed"], isPresented: $store.saveFailed) {
            Button(L10n["common.ok"]) {}
        }
        .sheet(isPresented: $showsRecoveryNotice) {
            RecoveryView(state: storeState)
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            TodayView()
                .tabItem { Label(L10n["tab.today"], systemImage: "circle.dashed") }
                .tag(Tab.today)
            CalendarView()
                .tabItem { Label(L10n["tab.calendar"], systemImage: "calendar") }
                .tag(Tab.calendar)
            InsightsView()
                .tabItem { Label(L10n["tab.insights"], systemImage: "chart.xyaxis.line") }
                .tag(Tab.insights)
            SettingsView()
                .tabItem { Label(L10n["tab.settings"], systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        // Rebuilds every screen in the new language as soon as it's picked.
        .id(languageCode)
    }

    private func sceneChanged(to phase: ScenePhase) {
        switch phase {
        case .active: store.refreshToday()
        case .background where settings.usesAppLock: lock.lock()
        default: break
        }
    }
}

struct LockView: View {
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasAsked = false

    var body: some View {
        VStack(spacing: 28) {
            CycleRing(model: RingModel(length: 28, periodLength: 6), markedOffset: 0)
                .frame(width: 140, height: 140)
            Button(L10n["lock.unlock"], action: unlock)
                .buttonStyle(FilledButtonStyle())
                .frame(maxWidth: 240)
                .accessibilityIdentifier("Lock_Unlock")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .paperBackground()
        .onChange(of: scenePhase, initial: true) { _, phase in ask(in: phase) }
    }

    /// Asks once each time the app comes to the front. It locks in the background, where iOS refuses to ask,
    /// and asking again after a cancel would trap someone who wants to leave.
    private func ask(in phase: ScenePhase) {
        if phase == .background {
            hasAsked = false
        } else if phase == .active, !hasAsked {
            hasAsked = true
            unlock()
        }
    }

    private func unlock() {
        Task { await lock.unlock() }
    }
}

/// Tells someone plainly when their data couldn't be opened, and where it is.
struct RecoveryView: View {
    @Environment(\.dismiss) private var dismiss
    let state: PersistenceController.State

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L10n["recovery.title"])
                .font(.title2.bold())
            Text(Self.text(for: state))
            Spacer()
            ForEach(Self.files(for: state), id: \.self) { file in
                ShareLink(item: file) {
                    Label(L10n["recovery.share"], systemImage: "square.and.arrow.up")
                }
                .buttonStyle(QuietButtonStyle())
            }
            Button(L10n["common.ok"]) { dismiss() }
                .buttonStyle(FilledButtonStyle())
        }
        .foregroundStyle(Palette.ink)
        .padding(24)
        .paperBackground()
        .presentationDetents([.medium, .large])
    }

    static func text(for state: PersistenceController.State) -> String {
        if case let .unavailable(reason) = state {
            return L10n["recovery.unavailable"] + "\n\n" + reason
        }
        return L10n["recovery.started_fresh"]
    }

    static func files(for state: PersistenceController.State) -> [URL] {
        guard case let .startedFresh(folder) = state else { return [] }
        return [folder.appendingPathComponent("CycleOne.sqlite")]
    }
}
