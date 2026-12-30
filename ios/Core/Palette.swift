import UIKit

/// The same colours as on Android.
enum Palette {
    static let accent = color(0xC2183D, 0xFF5F7E)
    static let onAccent = color(0xFFFFFF, 0x1C0A0E)
    static let accentPressed = color(0x9D1030, 0xD94663)
    static let softAccent = color(0xF9DCE2, 0x4B1D28)
    static let onSoftAccent = color(0x5C0A1D, 0xFFD9DF)
    static let back = color(0xF6F7FA, 0x14151A)
    static let card = color(0xFFFFFF, 0x1F2128)
    static let text = color(0x16181D, 0xF1F2F6)
    static let faint = color(0x5B6070, 0xA6ABBA)
    static let line = color(0xDCDFE7, 0x3A3D48)
    static let key = color(0xFFFFFF, 0x3A3D48)
    static let special = color(0xD3D7E1, 0x272A33)
    static let pressed = color(0xC3C8D5, 0x565A68)

    private static func color(_ day: UInt32, _ night: UInt32) -> UIColor {
        UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? night : day) }
    }
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        func part(_ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(red: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}
