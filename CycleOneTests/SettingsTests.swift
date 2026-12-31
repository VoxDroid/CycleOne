//
//  SettingsTests.swift
//  CycleOneTests
//

@testable import CycleOne
import SwiftUI
import XCTest

@MainActor
final class SettingsTests: XCTestCase {
    private var defaults = UserDefaults.standard

    override func setUp() async throws {
        L10nTesting.use(.english)
        defaults = try XCTUnwrap(UserDefaults(suiteName: "settings-" + UUID().uuidString))
    }

    func testANewInstall() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.showsPredictions)
        XCTAssertTrue(settings.showsFertility)
        XCTAssertEqual(settings.cycleDefaults, CycleDefaults())
        XCTAssertEqual(settings.visibleSections, LogSection.shownByDefault)
        XCTAssertFalse(settings.usesAppLock)
        XCTAssertFalse(settings.hasSeenOnboarding)
        XCTAssertFalse(settings.hidesWidgetDetails)
        XCTAssertEqual(settings.reminders, ReminderSettings())
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedTheme, .system)
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedAccent, .ink)
        XCTAssertNil(settings.lastBackup)
    }

    func testEverythingIsRemembered() {
        let settings = AppSettings(defaults: defaults)
        settings.showsPredictions = false
        settings.showsFertility = false
        settings.cycleDefaults = CycleDefaults(cycleLength: 31, periodLength: 4, lutealLength: 12)
        settings.visibleSections = [.flow, .sleep]
        settings.temperatureUnit = .fahrenheit
        settings.usesAppLock = true
        settings.hasSeenOnboarding = true
        settings.hidesWidgetDetails = true
        let reminders = ReminderSettings(
            beforePeriod: true, daysBeforePeriod: 3, beforeFertileWindow: true, whenLate: true,
            dailyLog: true, backup: true, isDiscreet: false, minutes: 61, dailyLogMinutes: 1300
        )
        settings.reminders = reminders
        settings.lastBackup = TestWorld.today
        let theme = ThemeManager(defaults: defaults)
        theme.selectedTheme = .dark
        theme.selectedAccent = .ocean

        let again = AppSettings(defaults: defaults)
        XCTAssertFalse(again.showsPredictions)
        XCTAssertFalse(again.showsFertility)
        XCTAssertEqual(again.cycleDefaults, CycleDefaults(cycleLength: 31, periodLength: 4, lutealLength: 12))
        XCTAssertEqual(again.visibleSections, [.flow, .sleep])
        XCTAssertEqual(again.temperatureUnit, .fahrenheit)
        XCTAssertTrue(again.usesAppLock)
        XCTAssertTrue(again.hasSeenOnboarding)
        XCTAssertTrue(again.hidesWidgetDetails)
        XCTAssertEqual(again.reminders, reminders)
        XCTAssertEqual(again.lastBackup, TestWorld.today)
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedTheme, .dark)
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedAccent, .ocean)
    }

    /// The names and values CycleOne 1.0 wrote, so nobody's choices are lost in the update.
    func testChoicesFromVersionOneAreKept() {
        defaults.set(false, forKey: "showFertility")
        defaults.set(true, forKey: "remindBeforePeriod")
        defaults.set(2, forKey: "daysBeforePeriod")
        defaults.set(32, forKey: "defaultCycleLength")
        defaults.set("Dark", forKey: "selected_app_theme")
        defaults.set("Sage", forKey: "selected_accent_theme")
        let settings = AppSettings(defaults: defaults)
        XCTAssertFalse(settings.showsFertility)
        XCTAssertTrue(settings.reminders.beforePeriod)
        XCTAssertEqual(settings.reminders.daysBeforePeriod, 2)
        XCTAssertEqual(settings.cycleDefaults.cycleLength, 32)
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedTheme, .dark)
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedAccent, .sage)
    }

    func testFlowCanNeverBeHidden() {
        defaults.set(["mood", "nonsense"], forKey: "visibleLogSections")
        XCTAssertEqual(AppSettings(defaults: defaults).visibleSections, [.flow, .mood])
    }

    func testThemes() {
        XCTAssertNil(AppTheme.system.colorScheme)
        XCTAssertEqual(AppTheme.light.colorScheme, .light)
        XCTAssertEqual(AppTheme.dark.colorScheme, .dark)
        XCTAssertEqual(AppTheme.allCases.map(\.interfaceStyle), [.unspecified, .light, .dark])
    }

    // MARK: Temperature

    func testTemperatureUnits() {
        XCTAssertEqual(AppSettings.localTemperatureUnit(for: Locale(identifier: "en_US")), .fahrenheit)
        XCTAssertEqual(AppSettings.localTemperatureUnit(for: Locale(identifier: "fil_PH")), .celsius)
        XCTAssertEqual(TemperatureUnit.celsius.text(36.5), "36.50 °C")
        XCTAssertEqual(TemperatureUnit.fahrenheit.text(37), "98.60 °F")
    }

    func testReadingTypedTemperatures() throws {
        XCTAssertEqual(TemperatureUnit.celsius.parse("36,6"), 36.6)
        XCTAssertEqual(TemperatureUnit.celsius.parse(" 36.6 "), 36.6)
        XCTAssertEqual(try XCTUnwrap(TemperatureUnit.fahrenheit.parse("98.6")), 37, accuracy: 0.001)
        for text in ["", "abc", "98.6", "20", "43"] {
            XCTAssertNil(TemperatureUnit.celsius.parse(text), text)
        }
    }

    // MARK: Colors

    /// WCAG contrast of two colors in one appearance.
    private func contrast(_ first: Color, _ second: Color, _ traits: UITraitCollection) -> Double {
        func luminance(_ color: Color) -> Double {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            UIColor(color).resolvedColor(with: traits)
                .getRed(&red, green: &green, blue: &blue, alpha: nil)
            let linear = [red, green, blue].map { part -> Double in
                part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let pair = [luminance(first), luminance(second)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    private let appearances = [UIUserInterfaceStyle.light, .dark].flatMap { style in
        [UIAccessibilityContrast.normal, .high].map { contrast in
            UITraitCollection {
                $0.userInterfaceStyle = style
                $0.accessibilityContrast = contrast
            }
        }
    }

    /// WCAG AA asks for 4.5:1 for text and 3:1 for shapes that carry meaning.
    func testEverythingCanBeReadInEveryAppearance() {
        let tints = [Palette.mood, Palette.energy, Palette.bodySigns, Palette.mind, Palette.digestion,
                     Palette.fertileText, Palette.period, Palette.danger]
        for traits in appearances {
            for background in [Palette.paper, Palette.surface, Palette.sunken] {
                XCTAssertGreaterThanOrEqual(contrast(Palette.ink, background, traits), 7)
                XCTAssertGreaterThanOrEqual(contrast(Palette.inkSoft, background, traits), 4.5)
            }
            for tint in tints {
                XCTAssertGreaterThanOrEqual(contrast(tint, Palette.surface, traits), 4.5)
                XCTAssertGreaterThanOrEqual(contrast(Palette.onTint, tint, traits), 4.5)
            }
            for accent in AccentTheme.allCases {
                XCTAssertGreaterThanOrEqual(contrast(accent.color, Palette.paper, traits), 4.5, accent.rawValue)
                XCTAssertGreaterThanOrEqual(contrast(Palette.onTint, accent.color, traits), 4.5, accent.rawValue)
            }
            XCTAssertGreaterThanOrEqual(contrast(Palette.fertile, Palette.surface, traits), 3)
        }
    }
}

@MainActor
final class ModelTests: XCTestCase {
    /// These numbers are in people's databases and backups.
    func testStoredValuesNeverChange() {
        XCTAssertEqual(FlowLevel.allCases.map(\.rawValue), [0, 4, 1, 2, 3])
        XCTAssertEqual(FlowLevel.allCases.map(\.intensity), [0, 1, 2, 3, 4])
        XCTAssertEqual(FlowLevel.allCases.map(\.isBleeding), [false, false, true, true, true])
        XCTAssertEqual(Mood.allCases.map(\.rawValue), [0, 5, 1, 2, 3, 4])
        XCTAssertEqual(EnergyLevel.allCases.map(\.rawValue), [0, 1, 2])
        XCTAssertEqual(CervicalFluid.allCases.map(\.rawValue), [1, 2, 3, 4, 5])
        XCTAssertEqual(OvulationTest.allCases.map(\.rawValue), [1, 2])
        XCTAssertEqual(Intimacy.allCases.map(\.rawValue), [1, 2, 3])
        XCTAssertEqual(PregnancyTest.allCases.map(\.rawValue), [1, 2])
        XCTAssertEqual(LifeSituation.allCases.map(\.rawValue), [
            "tracking", "conceiving", "pregnant", "postpartum", "perimenopause", "no_periods",
        ])
        XCTAssertEqual(BirthControlMethod.allCases.map(\.id), [
            "pill", "patch", "ring", "injection", "implant", "hormonal_iud", "copper_iud",
        ])
    }

    func testIdentifiersAreUnique() {
        XCTAssertEqual(Set(SymptomType.builtIn.map(\.id)).count, SymptomType.builtIn.count)
        XCTAssertEqual(Set(FlowLevel.allCases.map(\.id)).count, 5)
        XCTAssertEqual(Set(Mood.allCases.map(\.id)).count, 6)
        XCTAssertEqual(Set(EnergyLevel.allCases.map(\.id)).count, 3)
        XCTAssertEqual(Set(CervicalFluid.allCases.map(\.id)).count, 5)
        XCTAssertEqual(Set(OvulationTest.allCases.map(\.id)).count, 2)
        XCTAssertEqual(Set(Intimacy.allCases.map(\.id)).count, 3)
        XCTAssertEqual(Set(LogSection.allCases.map(\.id)).count, 13)
        XCTAssertEqual(Set(PregnancyTest.allCases.map(\.id)).count, 2)
        XCTAssertEqual(Set(SymptomCategory.allCases.map(\.id)).count, 4)
        XCTAssertEqual(Set(TemperatureUnit.allCases.map(\.id)).count, 2)
        XCTAssertEqual(DayEntry(day: CalendarDay(number: 7)).id, CalendarDay(number: 7))
    }

    func testUnknownCategoriesBecomeOther() {
        XCTAssertEqual(SymptomCategory.stored("Digestion"), .digestion)
        XCTAssertEqual(SymptomCategory.stored("Made up"), .other)
        XCTAssertEqual(SymptomCategory.stored(nil), .other)
    }

    func testAnEntryIsEmptyUntilSomethingIsLogged() {
        var entry = DayEntry(day: CalendarDay(number: 1))
        XCTAssertTrue(entry.isEmpty)
        entry.intimacy = .solo
        XCTAssertFalse(entry.isEmpty)
    }

    // MARK: Putting two days together

    private let day = CalendarDay(number: 7)

    /// The log keeps an edit for as long as it's open. Meanwhile a widget or Siri can change the same day.
    func testAnOpenEditOnlyChangesWhatWasTouched() {
        let before = DayEntry(day: day, pain: 2, symptoms: ["cramps", "acne"], notes: "Morning")
        var after = before
        after.pain = nil
        after.mood = .calm
        after.symptoms = ["acne", "nausea"]
        var now = before
        now.flow = .heavy
        now.symptoms.insert("headache")
        now.notes = "Changed elsewhere"
        XCTAssertEqual(now.applying(changesFrom: before, to: after), DayEntry(
            day: day, flow: .heavy, mood: .calm, symptoms: ["acne", "nausea", "headache"], notes: "Changed elsewhere"
        ))
        after.answeredFlow = FlowLevel.none
        XCTAssertTrue(now.applying(changesFrom: before, to: after).saidNoFlow)
    }

    func testJoiningTwoLogsOfADayLosesNeither() {
        let one = DayEntry(
            day: day, flow: .light, pain: 3, mood: .sad, energy: .low, symptoms: ["cramps"], temperature: 36.5,
            ignoresTemperature: true, notes: "One"
        )
        let two = DayEntry(
            day: day, flow: .heavy, pain: 1, symptoms: ["acne"], cervicalFluid: .dry, ovulationTest: .negative,
            pregnancyTest: .positive, intimacy: .solo, birthControlDone: true, sleepHours: 7, notes: "Two"
        )
        let joined = DayEntry(
            day: day, flow: .heavy, pain: 3, mood: .sad, energy: .low, symptoms: ["cramps", "acne"], temperature: 36.5,
            ignoresTemperature: true, cervicalFluid: .dry, ovulationTest: .negative, pregnancyTest: .positive,
            intimacy: .solo, birthControlDone: true, sleepHours: 7, notes: "One\nTwo"
        )
        XCTAssertEqual(one.merged(with: two), joined)
        XCTAssertEqual(one.merged(with: one), one)
        let nothing = DayEntry(day: day, saidNoFlow: true)
        XCTAssertTrue(nothing.merged(with: DayEntry(day: day)).saidNoFlow)
        XCTAssertFalse(nothing.merged(with: two).saidNoFlow)
    }

    // MARK: Icons

    /// Each choice has its own drawing, and each drawing is really in the app.
    func testEveryIconExists() {
        let choices: [[any Illustrated]] = [
            FlowLevel.allCases, Mood.allCases, EnergyLevel.allCases, CervicalFluid.allCases, OvulationTest.allCases,
            PregnancyTest.allCases, Intimacy.allCases, SymptomType.builtIn, BirthControlMethod.allCases,
            LifeSituation.allCases, CyclePhase.allCases, LogSection.allCases,
        ]
        for group in choices {
            XCTAssertEqual(Set(group.map(\.icon)).count, group.count, "\(group.first?.icon ?? "")")
        }
        let own = SymptomType(id: "x", name: "Mine", category: .other, isCustom: true)
        for name in choices.joined().map(\.icon) + [own.icon] {
            for (part, missing) in [("line", HandIcon.withoutLine), ("accent", HandIcon.withoutAccent)] {
                let image = UIImage(named: HandIcon.asset(name, part))
                XCTAssertEqual(image == nil, missing.contains(name), "\(name).\(part)")
            }
        }
        for tab in RootView.Tab.allCases {
            XCTAssertNotNil(UIImage(named: "Icons/tab.\(tab.id).line"), tab.id)
        }
        XCTAssertTrue(choices.joined().allSatisfy { UIColor($0.tint).cgColor.alpha == 1 })
    }

    func testWhatIsHereWinsOverAnotherApp() {
        let day = TestWorld.today
        let mine = DayEntry(day: day, pain: 0, temperature: 36.6, notes: "mine")
        var theirs = DayEntry(day: day, flow: .light, pain: 5, temperature: 38, ignoresTemperature: true)
        theirs.notes = String(repeating: "a", count: 490)
        XCTAssertEqual(mine.filled(from: theirs), DayEntry(
            day: day, flow: .light, pain: 0, temperature: 36.6, notes: "mine"
        ))
        let empty = DayEntry(day: day).filled(from: theirs)
        XCTAssertEqual(empty.notes, theirs.notes)
        XCTAssertTrue(empty.ignoresTemperature)
    }

    func testTheBackupReminderCountsFromItsFirstDay() {
        let world = TestWorld()
        XCTAssertNil(world.settings.backupAnchor)
        world.settings.remindToBackUp(true, from: TestWorld.today - 40)
        XCTAssertEqual(AppSettings(defaults: world.defaults).backupAnchor, TestWorld.today - 40)
        world.settings.lastBackup = TestWorld.today - 3
        XCTAssertEqual(world.settings.backupAnchor, TestWorld.today - 3)
        world.settings.remindToBackUp(false, from: TestWorld.today)
        XCTAssertFalse(world.settings.reminders.backup)
    }
}
