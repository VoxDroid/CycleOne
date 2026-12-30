//
//  ThemeManager.swift
//  CycleOne
//

import Combine
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String {
        rawValue
    }

    var title: String {
        L10n.string("settings.theme.\(rawValue.lowercased())")
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The color of buttons and controls. Bleeding and fertile days keep their own colors whichever is picked.
enum AccentTheme: String, CaseIterable, Identifiable {
    case rose = "Rose"
    case lavender = "Lavender"
    case ocean = "Ocean"
    case sage = "Sage"
    case sunset = "Sunset"

    var id: String {
        rawValue
    }

    var title: String {
        L10n.string("settings.accent.\(rawValue.lowercased())")
    }

    /// Each pair reaches 4.5:1 against the paper background and against `Color.onAccent`.
    var color: Color {
        switch self {
        case .rose: Palette.dynamic(light: 0xB43D56, dark: 0xEC7F95)
        case .lavender: Palette.dynamic(light: 0x7554A8, dark: 0xB79CE4)
        case .ocean: Palette.dynamic(light: 0x23689E, dark: 0x7AB6E8)
        case .sage: Palette.dynamic(light: 0x34735A, dark: 0x86C3A5)
        case .sunset: Palette.dynamic(light: 0xA84A24, dark: 0xF09A74)
        }
    }
}

extension Color {
    /// Text and icons on top of an accent fill.
    static let onAccent = Palette.dynamic(light: 0xFFFFFF, dark: 0x19191C)
}

final class ThemeManager: ObservableObject {
    static let themeKey = "selected_app_theme"
    static let accentKey = "selected_accent_theme"

    private let defaults: UserDefaults

    @Published var selectedTheme: AppTheme {
        didSet { defaults.set(selectedTheme.rawValue, forKey: Self.themeKey) }
    }

    @Published var selectedAccent: AccentTheme {
        didSet { defaults.set(selectedAccent.rawValue, forKey: Self.accentKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedTheme = defaults.string(forKey: Self.themeKey).flatMap(AppTheme.init) ?? .system
        selectedAccent = defaults.string(forKey: Self.accentKey).flatMap(AccentTheme.init) ?? .rose
    }
}
