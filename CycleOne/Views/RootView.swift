//
//  RootView.swift
//  CycleOne
//

import SwiftUI

/// Decides what is on screen: the welcome or the four tabs, with the lock above everything.
struct RootView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case today, calendar, insights, settings

        var id: String {
            rawValue
        }
    }

    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.storageKey, store: .app) private var languageCode = AppLanguage.system.rawValue
    let storeState: PersistenceController.State
    @State private var tab: Tab
    @State private var showsRecoveryNotice: Bool
    @State private var isTelling: Bool
    @State private var scene: UIWindowScene?
    @State private var shield: PrivacyShield

    init(storeState: PersistenceController.State) {
        self.storeState = storeState
        _tab = State(initialValue: .today)
        _showsRecoveryNotice = State(initialValue: storeState != .ready)
        _isTelling = State(initialValue: false)
        _shield = State(initialValue: PrivacyShield())
    }

    private var isShielded: Bool {
        settings.usesAppLock && (lock.isLocked || scenePhase != .active)
    }

    var body: some View {
        content
            .background(SceneFinder { found in
                scene = found
                updateShield()
            })
            .tint(theme.selectedAccent.color)
            .preferredColorScheme(theme.selectedTheme.colorScheme)
            .environment(\.locale, AppLanguage.fromStoredValue(languageCode).locale)
            .onChange(of: isShielded, initial: true) { updateShield() }
            .onChange(of: scenePhase, initial: true) { _, phase in sceneChanged(to: phase) }
            // Widgets and waiting reminders carry words, so they change language too.
            .onChange(of: languageCode) { store.recalculate() }
            .onChange(of: store.trouble, initial: true) { _, trouble in isTelling = trouble != nil }
            .alert(L10n[store.trouble?.messageKey ?? "common.save_failed"], isPresented: $isTelling) {
                Button(L10n["common.try_again"], action: store.tryAgain)
                Button(L10n["common.cancel"], role: .cancel, action: store.dropTrouble)
            }
            .sheet(isPresented: $showsRecoveryNotice) {
                RecoveryView(state: storeState)
            }
    }

    @ViewBuilder
    private var content: some View {
        if settings.usesAppLock, !lock.wasOpened {
            Palette.paper.ignoresSafeArea()
        } else if !settings.hasSeenOnboarding {
            WelcomeView()
        } else {
            tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            ForEach(Tab.allCases) { tab in
                page(tab)
                    .tabItem { Label(L10n["tab.\(tab.rawValue)"], image: "Icons/tab.\(tab.rawValue).line") }
                    .tag(tab)
            }
        }
        .overlay(alignment: .bottom) {
            if let step = store.undo {
                UndoBar(step: step)
                    .padding(.bottom, 62)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // Rebuilds every screen in the new language as soon as it's picked.
        .id(languageCode)
    }

    @ViewBuilder
    private func page(_ tab: Tab) -> some View {
        switch tab {
        case .today: TodayView()
        case .calendar: CalendarView()
        case .insights: InsightsView()
        case .settings: SettingsView()
        }
    }

    private func updateShield() {
        shield.update(isShown: isShielded, style: theme.selectedTheme.interfaceStyle, in: scene) {
            ShieldView(lock: lock, tint: theme.selectedAccent.color)
        }
    }

    private func sceneChanged(to phase: ScenePhase) {
        switch phase {
        case .active:
            store.refreshToday()
            Task { await lock.askOnce() }
        case .background where settings.usesAppLock: lock.lock()
        default: break
        }
    }
}

/// Offers to take back the last change for a few seconds.
struct UndoBar: View {
    @EnvironmentObject private var store: CycleStore
    let step: CycleStore.UndoStep
    /// Long enough to notice and reach. VoiceOver users get more time.
    static let seconds = 6.0

    var body: some View {
        HStack(spacing: 16) {
            Text(Self.text(for: step))
                .foregroundStyle(Palette.onTint)
            Button(L10n["common.undo"], action: store.takeBack)
                .fontWeight(.bold)
                .foregroundStyle(Palette.onTint)
                .underline()
                .frame(minHeight: 44)
                .accessibilityIdentifier("Undo")
        }
        .font(.subheadline)
        .padding(.horizontal, 18)
        .background(Palette.ink, in: .capsule)
        .padding(.horizontal, 20)
        .task(id: step.id) {
            AccessibilityNotification.Announcement(Self.text(for: step)).post()
            let extra = UIAccessibility.isVoiceOverRunning ? 3.0 : 1.0
            try? await Task.sleep(for: .seconds(Self.seconds * extra))
            if !Task.isCancelled { store.forgetUndo() }
        }
    }

    static func text(for step: CycleStore.UndoStep) -> String {
        step.before.count == 1
            ? L10n.format("undo.day", step.before[0].day.shortText)
            : L10n.format("undo.days", step.before.count)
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
            ScrollView {
                Text(Self.text(for: state))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(L10n["common.ok"]) { dismiss() }
                .buttonStyle(FilledButtonStyle())
        }
        .foregroundStyle(Palette.ink)
        .padding(24)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    static func text(for state: PersistenceController.State) -> String {
        if case let .unavailable(reason) = state {
            return L10n["recovery.unavailable"] + "\n\n" + reason
        }
        return L10n["recovery.started_fresh"]
    }
}
