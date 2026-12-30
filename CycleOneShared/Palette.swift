//
//  Palette.swift
//  CycleOne
//

import SwiftUI
import UIKit

/// Colors taken from the app icon: warm paper, a deep rose for bleeding and a muted teal for the fertile days.
nonisolated enum Palette {
    static let paper = dynamic(light: 0xF4F4EE, dark: 0x19191C)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x26262A)
    static let sunken = dynamic(light: 0xEAEAE2, dark: 0x323237)
    static let ink = dynamic(light: 0x26262A, dark: 0xF4F4EE)
    /// 4.5:1 or better on both `paper` and `surface`.
    static let inkSoft = dynamic(light: 0x62625E, dark: 0xB4B4AE)
    static let hairline = dynamic(light: 0xDCDCD3, dark: 0x3C3C42)

    static let period = dynamic(light: 0xBD435C, dark: 0xE76F87)
    static let fertile = dynamic(light: 0x54A4A8, dark: 0x5FB2B6)
    /// A darker teal for words, since `fertile` is too light to read on paper.
    static let fertileText = dynamic(light: 0x2B7377, dark: 0x7CC8CC)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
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
