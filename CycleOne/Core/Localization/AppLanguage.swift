//
//  AppLanguage.swift
//  CycleOne
//

import Foundation

/// The language picked in Settings. Apart from `system`, raw values are the names of the `.lproj` folders.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case filipino = "fil"
    case japanese = "ja"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"
    case korean = "ko"

    static let storageKey = "selected_app_language"

    var id: String {
        rawValue
    }

    var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }

    /// Each language in its own words, so it can be found by someone who can't read the current one.
    var title: String {
        switch self {
        case .system: L10n["settings.language.system"]
        case .english: "English"
        case .filipino: "Filipino"
        case .japanese: "日本語"
        case .chineseSimplified: "简体中文"
        case .chineseTraditional: "繁體中文"
        case .korean: "한국어"
        }
    }

    static func fromStoredValue(_ rawValue: String?) -> AppLanguage {
        rawValue.flatMap(AppLanguage.init) ?? .system
    }

    static func currentSelection(userDefaults: UserDefaults = .standard) -> AppLanguage {
        fromStoredValue(userDefaults.string(forKey: storageKey))
    }

    var bundle: Bundle {
        let path = self == .system ? nil : Bundle.main.path(forResource: rawValue, ofType: "lproj")
        return path.flatMap(Bundle.init(path:)) ?? .main
    }

    func localizedResourceURL(forResource name: String, withExtension fileExtension: String) -> URL? {
        bundle.url(forResource: name, withExtension: fileExtension)
    }

    func localizedString(_ key: String, defaultValue: String) -> String {
        bundle.localizedString(forKey: key, value: defaultValue, table: nil)
    }
}
