import AlarmKit
import SwiftUI
import UIKit

/// Carried with every alarm so the Live Activity knows what it is showing.
struct ZenMetadata: AlarmMetadata {
    enum Kind: String, Codable, Hashable, Sendable { case alarm, timer, zen }
    var kind: Kind
    var label: String
    /// Wake-up set ID as a string, so the Live Activity can offer "I'm up".
    var wakeSetID: String?
}

/// Theme colors carried over from the Expo version (app/constants/theme.ts).
enum ZenStyle {
    /// Fill color for buttons and selected controls, both modes (#0a7ea4).
    static let accent = Color(hex: 0x0A7EA4)
    /// Tint for text and icons: #0a7ea4 in light mode, white in dark mode.
    static let tint = Color.dynamic(light: 0x0A7EA4, dark: 0xFFFFFF)
    static let text = Color.dynamic(light: 0x11181C, dark: 0xECEDEE)
    static let background = Color.dynamic(light: 0xFFFFFF, dark: 0x151718)
    static let icon = Color.dynamic(light: 0x687076, dark: 0x9BA1A6)
    static let snoozeColor = Color(hex: 0xF59E0B)
    static let stopColor = Color(hex: 0xDC2626)

    static let snoozeButton = AlarmButton(text: "Snooze", textColor: snoozeColor, systemImageName: "zzz")
    static let pauseButton = AlarmButton(text: "Pause", textColor: .white, systemImageName: "pause.fill")
    static let resumeButton = AlarmButton(text: "Resume", textColor: .white, systemImageName: "play.fill")
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}
