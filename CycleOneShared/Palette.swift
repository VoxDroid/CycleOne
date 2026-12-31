//
//  Palette.swift
//  CycleOneShared
//

import SwiftUI
import UIKit

/// Colors taken from the app icon: warm paper, a deep rose for bleeding and a muted teal for the fertile days.
/// Rose means bleeding and nothing else, so it's never used for a button or a warning.
nonisolated enum Palette {
    static let paper = dynamic(light: 0xF4F4EE, dark: 0x19191C)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x26262A)
    static let sunken = dynamic(light: 0xEDEDE6, dark: 0x34343A)
    static let ink = dynamic(light: 0x26262A, dark: 0xF4F4EE)
    /// 4.5:1 or better on `paper`, `surface` and `sunken`, and 7:1 with Increase Contrast.
    static let inkSoft = dynamic(light: 0x5E5E5A, dark: 0xB9B9B3, strongLight: 0x45453F, strongDark: 0xE2E2DC)
    static let hairline = dynamic(light: 0xDCDCD3, dark: 0x3F3F46, strongLight: 0x8A8A82, strongDark: 0x8E8E96)

    static let period = dynamic(light: 0xBD435C, dark: 0xE76F87, strongLight: 0x9C2A44, strongDark: 0xFF9DB0)
    /// Reaches 3:1 on `surface`, as shapes and lines have to.
    static let fertile = dynamic(light: 0x3F8E93, dark: 0x5FB2B6, strongLight: 0x1F6367, strongDark: 0x8ADADE)
    /// A darker teal for words.
    static let fertileText = dynamic(light: 0x2B7377, dark: 0x7CC8CC)
    static let danger = dynamic(light: 0xC4262E, dark: 0xFF8A85)

    // One tint for each part of the log, all 4.5:1 on `surface` and against `onTint`.
    static let mood = dynamic(light: 0x9A6216, dark: 0xE9B35C)
    static let energy = dynamic(light: 0x667025, dark: 0xC0CB72)
    static let bodySigns = dynamic(light: 0xA85539, dark: 0xF09C7E)
    static let mind = dynamic(light: 0x6A5E91, dark: 0xB9ABE6)
    static let digestion = dynamic(light: 0x4A7253, dark: 0x93C49E)

    /// Words and icons on a tint or an accent.
    static let onTint = dynamic(light: 0xFFFFFF, dark: 0x19191C)

    static func dynamic(light: UInt32, dark: UInt32, strongLight: UInt32? = nil, strongDark: UInt32? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let isStrong = traits.accessibilityContrast == .high
            return traits.userInterfaceStyle == .dark
                ? UIColor(hex: isStrong ? strongDark ?? dark : dark)
                : UIColor(hex: isStrong ? strongLight ?? light : light)
        })
    }
}

nonisolated extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
