//
//  UITestSetup.swift
//  CycleOne
//

#if DEBUG
    import CoreData
    import Foundation
    import UserNotifications

    /// Puts the app in a known state for UI tests and screenshots. Not part of release builds.
    enum UITestSetup {
        enum Argument {
            static let enabled = "-ui-testing"
            static let empty = "-ui-testing-empty"
            static let welcome = "-ui-testing-welcome"
            static let language = "-ui-testing-language"
            static let theme = "-ui-testing-theme"
            static let allSections = "-ui-testing-all-sections"
            static let locked = "-ui-testing-locked"
            static let unusual = "-ui-testing-unusual"
            /// Starts with what the last run left behind.
            static let keep = "-ui-testing-keep"
            /// Takes the storage away once the log is on screen, so that nothing can be saved.
            static let broken = "-ui-testing-broken"
            /// Leaves an old database behind, as if one couldn't be opened.
            static let kept = "-ui-testing-kept"
            /// As if notifications had been switched off for the app.
            static let denied = "-ui-testing-denied"
            static let situation = "-ui-testing-situation"
            static let method = "-ui-testing-method"
        }

        /// iOS offers no way to take a permission back between two tests.
        final class DeniedNotifications: NotificationScheduling {
            func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
                false
            }

            func isDenied() async -> Bool {
                true
            }

            func add(_ request: UNNotificationRequest) async throws {}

            func removeAllPendingNotificationRequests() {}
        }

        /// True for UI tests and for unit tests, which run inside the app.
        static let isTesting = ProcessInfo.processInfo.arguments.contains(Argument.enabled)
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        static func folder(in parent: URL) -> URL {
            let folder = parent.appendingPathComponent("Testing", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }

        static func prepare(arguments: [String], defaults: UserDefaults, context: NSManagedObjectContext) {
            guard arguments.contains(Argument.enabled), !arguments.contains(Argument.keep) else { return }

            func value(after argument: String) -> String? {
                arguments.firstIndex(of: argument)
                    .flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
            }

            for key in defaults.dictionaryRepresentation().keys {
                defaults.removeObject(forKey: key)
            }
            defaults.set(value(after: Argument.language) ?? "en", forKey: AppLanguage.storageKey)
            defaults.set(value(after: Argument.theme) ?? AppTheme.light.rawValue, forKey: ThemeManager.themeKey)
            defaults.set(!arguments.contains(Argument.welcome), forKey: AppSettings.Key.onboarding)
            defaults.set(arguments.contains(Argument.locked), forKey: AppSettings.Key.appLock)
            defaults.set(TemperatureUnit.celsius.rawValue, forKey: AppSettings.Key.temperatureUnit)
            if arguments.contains(Argument.allSections) {
                defaults.set(LogSection.allCases.map(\.rawValue), forKey: AppSettings.Key.sections)
            }

            let repository = LogRepository(context: context)
            repository.deleteEverything()
            if !arguments.contains(Argument.empty), !arguments.contains(Argument.welcome) {
                let isUnusual = arguments.contains(Argument.unusual)
                repository.saveDays(isUnusual ? unusualEntries(today: .today) : sampleEntries(today: .today))
                repository.saveMedication(sampleMedication)
            }
            if let situation = value(after: Argument.situation).flatMap(LifeSituation.init) {
                repository.saveStages([LifeStageItem(situation: situation, start: .today - 11)])
            }
            if let method = value(after: Argument.method).flatMap(BirthControlMethod.init) {
                repository.saveBirthControl([BirthControlPlan(method: method, start: .today - 11)])
            }
        }

        static func finish(
            arguments: [String],
            persistence: PersistenceController,
            storeURL: URL = PersistenceController.defaultStoreURL
        ) {
            if arguments.contains(Argument.kept) {
                let old = storeURL.deletingLastPathComponent().appendingPathComponent("Old.sqlite")
                try? Data("old".utf8).write(to: old)
                _ = PersistenceController.moveAside(old)
            }
            guard arguments.contains(Argument.broken) else { return }
            let coordinator = persistence.container.persistentStoreCoordinator
            coordinator.persistentStores.forEach { try? coordinator.remove($0) }
        }

        static let sampleMedication = MedicationItem(
            id: UUID(uuid: (1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1)),
            name: "Iron",
            detail: "65 mg"
        )

        /// Seven cycles that end twelve days ago, with the ups and downs a real log has.
        static func sampleEntries(today: CalendarDay) -> [DayEntry] {
            let lengths = [29, 28, 31, 27, 29, 30]
            var start = today - (lengths.reduce(0, +) + 11)
            var entries: [DayEntry] = []
            for (index, length) in (lengths + [12]).enumerated() {
                for offset in 0 ..< length {
                    var entry = DayEntry(day: start + offset)
                    addPeriod(to: &entry, offset: offset, cycle: index)
                    addLatePhase(to: &entry, daysLeft: length - offset, isRunning: index == lengths.count)
                    if index == lengths.count {
                        entry.temperature = [36.42, 36.38, 36.45, 36.40, 36.36, 36.41][offset % 6]
                        entry.sleepHours = 7 + Double(offset % 3) * 0.5
                    }
                    if !entry.isEmpty {
                        entries.append(entry)
                    }
                }
                start += length
            }
            return entries
        }

        /// Cycles that vary a lot, long and painful periods, bleeding in between, and a clear rise in temperature.
        static func unusualEntries(today: CalendarDay) -> [DayEntry] {
            let lengths = [19, 38, 20, 40, 19, 37]
            let temperatures = [36.3, 36.4, 36.3, 36.35, 36.3, 36.4, 36.7, 36.75, 36.7]
            var start = today - (lengths.reduce(0, +) + 20)
            var entries: [DayEntry] = []
            for length in lengths + [21] {
                entries += (0 ..< 8).map { offset in
                    DayEntry(day: start + offset, flow: .medium, pain: offset == 0 ? 9 : 2)
                }
                entries.append(DayEntry(day: start + 12, flow: .light))
                start += length
            }
            let firstReading = today - (temperatures.count - 1)
            return entries.filter { $0.day < firstReading } + temperatures.enumerated().map { index, value in
                DayEntry(day: firstReading + index, temperature: value)
            }
        }

        private static func addPeriod(to entry: inout DayEntry, offset: Int, cycle: Int) {
            let flows: [FlowLevel] = [.medium, .heavy, .medium, .light, .light]
            guard offset < flows.count - cycle % 2 else { return }
            entry.flow = flows[offset]
            entry.pain = max(7 - offset * 2 - cycle % 2, 0)
            entry.mood = offset < 2 ? .sad : .calm
            entry.energy = offset < 2 ? .low : .medium
            if offset < 3 { entry.symptoms.insert("cramps") }
            if offset == 1 { entry.symptoms.insert("back_pain") }
            if offset == 0, cycle == 3 { entry.notes = "Started early, stayed home with a hot water bottle." }
        }

        private static func addLatePhase(to entry: inout DayEntry, daysLeft: Int, isRunning: Bool) {
            if isRunning {
                if daysLeft == 1 {
                    entry.mood = .happy
                    entry.energy = .high
                    entry.cervicalFluid = .watery
                }
            } else if (2 ... 4).contains(daysLeft) {
                entry.symptoms.formUnion(["bloating", "irritability"])
                entry.mood = .anxious
            } else if daysLeft == 17 {
                entry.symptoms.insert("headache")
            } else if daysLeft == 14 {
                entry.mood = .happy
                entry.energy = .high
                entry.ovulationTest = .positive
            }
        }
    }
#endif
