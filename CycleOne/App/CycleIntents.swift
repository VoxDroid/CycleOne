//
//  CycleIntents.swift
//  CycleOne
//

import AppIntents

/// "Log my period in CycleOne", from Siri, Spotlight or the Shortcuts app.
nonisolated struct LogPeriodIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.log_period"
    static let description = IntentDescription("intent.log_period.about")
    /// Health data stays behind the passcode.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = Self.logPeriod(in: AppServices.shared.store)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }

    /// Marks today, and leaves a flow level that is already there alone.
    @MainActor
    static func logPeriod(in store: CycleStore) -> String {
        store.refreshToday()
        store.setPeriodDays([store.today], in: [store.today])
        return L10n["intent.logged"]
    }
}

nonisolated struct NextPeriodIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.next_period"
    static let description = IntentDescription("intent.next_period.about")
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = Self.answer(from: AppServices.shared.store)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }

    @MainActor
    static func answer(from store: CycleStore) -> String {
        store.refreshToday()
        guard let next = store.forecast.next else { return L10n["intent.no_estimate"] }
        return L10n.format("intent.next_answer", next.startRange.text)
    }
}

nonisolated struct CycleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogPeriodIntent(),
            phrases: ["Log my period in \(.applicationName)", "\(.applicationName) period started"],
            shortTitle: "intent.log_period",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: NextPeriodIntent(),
            phrases: ["When is my next period in \(.applicationName)"],
            shortTitle: "intent.next_period",
            systemImageName: "calendar"
        )
    }
}
