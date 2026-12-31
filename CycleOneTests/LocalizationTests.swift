//
//  LocalizationTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class LocalizationTests: XCTestCase {
    private let languages = AppLanguage.allCases.filter { $0 != .system }

    override func setUp() async throws {
        L10nTesting.use(.english)
    }

    private func table(_ language: AppLanguage, _ name: String = "Localizable") throws -> [String: String] {
        let url = try XCTUnwrap(language.localizedResourceURL(forResource: name, withExtension: "strings"))
        return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// `%d`, `%@` and friends, in order.
    private func placeholders(in text: String) -> [String] {
        text.matches(of: /%(\d+\$)?[@d]/).map { String($0.output.0) }.sorted()
    }

    func testEveryLanguageHasEveryText() throws {
        let english = try table(.english)
        XCTAssertGreaterThan(english.count, 300)
        for language in languages {
            let texts = try table(language)
            XCTAssertEqual(Set(texts.keys), Set(english.keys), language.rawValue)
            for (key, text) in texts {
                // English puts nothing under the number of the day, Japanese does.
                XCTAssertTrue(!text.isEmpty || key == "today.dial_below", "\(language.rawValue) \(key)")
                XCTAssertEqual(
                    placeholders(in: text).map { $0.suffix(1) },
                    placeholders(in: english[key] ?? "").map { $0.suffix(1) },
                    "\(language.rawValue) \(key)"
                )
            }
        }
    }

    func testTranslationsAreNotLeftInEnglish() throws {
        let english = try table(.english)
        for language in languages where ![.english, .filipino].contains(language) {
            let same = try table(language).filter { key, text in
                english[key] == text && text.contains { $0.isLetter } && !key.hasPrefix("import.source")
            }
            XCTAssertLessThan(same.count, 5, "\(language.rawValue): \(same.keys.sorted())")
        }
    }

    func testThereAreNoEmojis() throws {
        for language in languages {
            for (key, text) in try table(language) {
                let emojis = text.unicodeScalars.filter(\.properties.isEmojiPresentation)
                XCTAssertTrue(emojis.isEmpty, "\(language.rawValue) \(key)")
            }
        }
    }

    func testThingsWithNamesHaveThemInEveryLanguage() {
        for language in languages {
            L10nTesting.use(language)
            var titles: [String] = []
            titles += FlowLevel.allCases.map(\.title)
            titles += Mood.allCases.map(\.title)
            titles += EnergyLevel.allCases.map(\.title)
            titles += CervicalFluid.allCases.map(\.title)
            titles += OvulationTest.allCases.map(\.title)
            titles += Intimacy.allCases.map(\.title)
            titles += PregnancyTest.allCases.map(\.title)
            titles += LifeSituation.allCases.flatMap { [$0.title, $0.about] }
            titles += BirthControlMethod.allCases.map(\.title)
            titles += ImportView.steps.flatMap { [L10n["import.source.\($0)"], L10n["import.steps.\($0)"]] }
            titles += RootView.Tab.allCases.map { L10n["tab.\($0.id)"] }
            titles += LogSection.allCases.map(\.title)
            titles += SymptomCategory.allCases.map(\.title)
            titles += SymptomType.builtIn.map(\.title)
            titles += CyclePhase.allCases.map(\.title)
            titles += CyclePhase.allCases.map(\.explanation)
            titles += AppTheme.allCases.map(\.title)
            titles += AccentTheme.allCases.map(\.title)
            titles += HelpView.topics.map { L10n["help.\($0).title"] }
            titles += HelpView.topics.map { L10n["help.\($0).text"] }
            titles += SourcesView.sources.map { L10n["sources.\($0.id)"] }
            titles += AppLanguage.allCases.map(\.title)
            for title in titles {
                // A missing text shows up as its key, and keys have dots or underscores and no spaces.
                XCTAssertNil(title.wholeMatch(of: /[a-z_]+(\.[a-z_]+)+/), "\(language.rawValue): \(title)")
            }
        }
    }

    func testEveryLanguageHasItsPrivacyPolicyAndSystemTexts() throws {
        for language in languages {
            XCTAssertNotNil(PrivacyPolicyView.url(language: language), language.rawValue)
            XCTAssertNotNil(try table(language, "InfoPlist")["NSFaceIDUsageDescription"], language.rawValue)
        }
    }

    func testSentencesInARow() {
        XCTAssertEqual(L10n.paragraph(["One.", "Two."]), "One. Two.")
        L10nTesting.use(.chineseSimplified)
        XCTAssertEqual(L10n.paragraph(["一。", "二。"]), "一。二。")
    }

    func testHours() {
        XCTAssertEqual(L10n.hours(7), "7 hours")
        XCTAssertEqual(L10n.hours(1), "1 hour")
        XCTAssertEqual(L10n.hours(7.5), "7.5 hours")
        XCTAssertEqual(L10n.labeled("Pain", "3"), "Pain: 3")
        L10nTesting.use(.japanese)
        XCTAssertEqual(L10n.labeled("痛み", "3"), "痛み：3")
    }

    func testPlurals() {
        XCTAssertEqual(L10n.days(1), "1 day")
        XCTAssertEqual(L10n.days(2), "2 days")
        XCTAssertEqual(L10n.counted("today.late", 1), "Period 1 day late")
        XCTAssertEqual(L10n.counted("today.late", 4), "Period 4 days late")
    }

    func testAnUnknownKeyIsShownAsItIs() {
        L10nTesting.use(.japanese)
        XCTAssertEqual(L10n["no.such.key"], "no.such.key")
        XCTAssertEqual(L10n.string("no.such.key", default: "Fallback"), "Fallback")
    }

    func testDatesFollowThePickedLanguage() {
        let day = CalendarDay(year: 2026, month: 12, day: 31)
        XCTAssertEqual(day.longText, "Thursday, December 31")
        XCTAssertEqual(day.shortText, "Dec 31")
        XCTAssertEqual((day ... day).text, "Dec 31")
        XCTAssertTrue((day - 5 ... day).text.hasPrefix("Dec 26"))
        XCTAssertTrue((day - 5 ... day).text.hasSuffix("31"))
        XCTAssertEqual((day - 1 ... day + 3).text, "Dec 30 to Jan 3")
        XCTAssertEqual(day.weekdayText, "Thursday")
        XCTAssertEqual(CalendarMonth(containing: day).title, "December 2026")
        XCTAssertEqual(CalendarMonth(containing: day).shortName, "Dec")
        L10nTesting.use(.japanese)
        XCTAssertEqual(day.shortText, "12月31日")
        XCTAssertEqual(CalendarMonth(containing: day).title, "2026年12月")
    }

    func testPickingALanguage() {
        XCTAssertEqual(AppLanguage.fromStoredValue(nil), .system)
        XCTAssertEqual(AppLanguage.fromStoredValue("xx"), .system)
        XCTAssertEqual(AppLanguage.fromStoredValue("ko"), .korean)
        XCTAssertEqual(AppLanguage.system.bundle, .main)
        XCTAssertEqual(AppLanguage.system.locale.language.languageCode?.identifier, "en")
        XCTAssertEqual(AppLanguage.korean.locale.language.languageCode?.identifier, "ko")
        XCTAssertEqual(AppLanguage.allCases.map(\.id).count, 7)
    }
}
