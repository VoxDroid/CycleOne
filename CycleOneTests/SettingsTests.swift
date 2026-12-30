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
        XCTAssertEqual(ThemeManager(defaults: defaults).selectedAccent, .rose)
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
            dailyLog: true, isDiscreet: false, minutes: 61, dailyLogMinutes: 1300
        )
        settings.reminders = reminders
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
    private func contrast(_ first: Color, _ second: Color, _ style: UIUserInterfaceStyle) -> Double {
        func luminance(_ color: Color) -> Double {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                .getRed(&red, green: &green, blue: &blue, alpha: nil)
            let linear = [red, green, blue].map { part -> Double in
                part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let pair = [luminance(first), luminance(second)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    func testTextCanBeReadInBothAppearances() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            for background in [Palette.paper, Palette.surface] {
                for text in [Palette.ink, Palette.inkSoft, Palette.fertileText] {
                    XCTAssertGreaterThanOrEqual(contrast(text, background, style), 4.5)
                }
                for accent in AccentTheme.allCases {
                    XCTAssertGreaterThanOrEqual(contrast(accent.color, background, style), 4.5, accent.rawValue)
                }
            }
            XCTAssertGreaterThanOrEqual(contrast(.onAccent, Palette.period, style), 4.5)
            for accent in AccentTheme.allCases {
                XCTAssertGreaterThanOrEqual(contrast(.onAccent, accent.color, style), 4.5, accent.rawValue)
            }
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
    }

    func testIdentifiersAreUnique() {
        XCTAssertEqual(Set(SymptomType.builtIn.map(\.id)).count, 22)
        XCTAssertEqual(Set(FlowLevel.allCases.map(\.id)).count, 5)
        XCTAssertEqual(Set(Mood.allCases.map(\.id)).count, 6)
        XCTAssertEqual(Set(EnergyLevel.allCases.map(\.id)).count, 3)
        XCTAssertEqual(Set(EnergyLevel.allCases.map(\.icon)).count, 3)
        XCTAssertEqual(Set(CervicalFluid.allCases.map(\.id)).count, 5)
        XCTAssertEqual(Set(OvulationTest.allCases.map(\.id)).count, 2)
        XCTAssertEqual(Set(Intimacy.allCases.map(\.id)).count, 3)
        XCTAssertEqual(Set(LogSection.allCases.map(\.id)).count, 11)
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
}
