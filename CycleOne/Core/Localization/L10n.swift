//
//  L10n.swift
//  CycleOne
//

import Foundation

enum L10n {
    /// Text in the language picked in Settings. Falls back to English, then to the key itself.
    static func string(_ key: String, default defaultValue: String? = nil) -> String {
        let language = AppLanguage.currentSelection()
        return language.localizedString(
            key,
            defaultValue: defaultValue ?? AppLanguage.english.localizedString(key, defaultValue: key)
        )
    }

    static subscript(_ key: String) -> String {
        string(key)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: string(key), locale: AppLanguage.currentSelection().locale, arguments: arguments)
    }

    /// "1 day", "12 days".
    static func days(_ count: Int) -> String {
        count == 1 ? string("common.days_one") : format("common.days_format", count)
    }

    /// Picks the `.one` variant of a key when the count is 1. Languages without a singular repeat the text.
    static func counted(_ key: String, _ count: Int, _ rest: CVarArg...) -> String {
        let pattern = string(count == 1 ? key + ".one" : key)
        return String(
            format: pattern,
            locale: AppLanguage.currentSelection().locale,
            arguments: [count] + rest
        )
    }

    static var locale: Locale {
        AppLanguage.currentSelection().locale
    }

    static func number(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).locale(locale))
    }

    /// "7 hours", "7.5 hours".
    static func hours(_ value: Double) -> String {
        format(
            value == 1 ? "log.sleep_hours.one" : "log.sleep_hours",
            value.formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale))
        )
    }

    /// "Pain: 7 of 10", with the colon the language uses.
    static func labeled(_ label: String, _ value: String) -> String {
        format("common.label_value", label, value)
    }

    /// Puts sentences in a row. Japanese and Chinese don't leave a space between them.
    static func paragraph(_ sentences: [String]) -> String {
        let language = locale.language.languageCode?.identifier ?? ""
        return sentences.joined(separator: ["ja", "zh"].contains(language) ? "" : " ")
    }
}

extension CalendarDay {
    /// "Thursday, 31 December"
    var longText: String {
        formatted(.dateTime.weekday(.wide).month(.wide).day(), locale: L10n.locale)
    }

    /// "Thursday"
    var weekdayText: String {
        formatted(.dateTime.weekday(.wide), locale: L10n.locale)
    }

    /// "31 Dec 2026"
    var mediumText: String {
        formatted(.dateTime.year().month(.abbreviated).day(), locale: L10n.locale)
    }

    /// "31 Dec"
    var shortText: String {
        formatted(.dateTime.month(.abbreviated).day(), locale: L10n.locale)
    }
}

extension ClosedRange<CalendarDay> {
    /// "3 – 9 Jan", joined the way the language joins ranges.
    var text: String {
        guard lowerBound != upperBound else { return lowerBound.shortText }
        // The formatter adds both years when they differ, and near New Year nobody needs them.
        guard lowerBound.components.year == upperBound.components.year else {
            return L10n.format("common.range", lowerBound.shortText, upperBound.shortText)
        }
        let formatter = DateIntervalFormatter()
        formatter.locale = L10n.locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateTemplate = "MMMd"
        return formatter.string(from: lowerBound.date(), to: upperBound.date())
    }
}

extension CalendarMonth {
    /// "December 2026"
    var title: String {
        firstDay.formatted(.dateTime.year().month(.wide), locale: L10n.locale)
    }

    /// "Dec"
    var shortName: String {
        firstDay.formatted(.dateTime.month(.abbreviated), locale: L10n.locale)
    }
}
