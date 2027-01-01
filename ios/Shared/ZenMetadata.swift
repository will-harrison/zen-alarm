import AlarmKit
import SwiftUI
import UIKit

/// Carried with every alarm so the Live Activity knows what it is showing.
struct ZenMetadata: AlarmMetadata {
    enum Kind: String, Codable, Hashable, Sendable { case alarm, timer, zen }
    var kind: Kind
    var label: String
    /// Wake-up set ID as a string, so the Live Activity can offer "I'm awake".
    var wakeSetID: String?
}

/// Light mode uses the Tally palette (will-harrison/tally, index.html :root);
/// dark mode keeps the original Expo theme (app/constants/theme.ts).
enum ZenStyle {
    /// Fill for buttons and selected controls: Tally navy / Expo #0a7ea4.
    static let accent = Color.dynamic(light: 0x1D3A5A, dark: 0x0A7EA4)
    /// Tint for text and icons: Tally link blue / white.
    static let tint = Color.dynamic(light: 0x2A6FB0, dark: 0xFFFFFF)
    static let text = Color.dynamic(light: 0x1F2A37, dark: 0xECEDEE)
    static let background = Color.dynamic(light: 0xF7F8FA, dark: 0x151718)
    static let icon = Color.dynamic(light: 0x6B7583, dark: 0x9BA1A6)
    static let success = Color.dynamic(light: 0x4C8A1A, dark: 0x6FB43A)
    /// Highlight panel (Tally's hero band) for the snooze banner.
    static let highlight = Color.dynamic(light: 0xCDD5EA, dark: 0x1F2A37)
    /// Fixed color for system alerts and the Live Activity (shown on light and dark).
    static let alertTint = Color(hex: 0x2A6FB0)
    static let snoozeColor = Color(hex: 0xF59E0B)
    /// Small words that say what's wrong or missing. System orange is too pale to read on white.
    static let warning = Color.dynamic(light: 0x8F4700, dark: 0xF59E0B)
    static let stopColor = Color.dynamic(light: 0xB4462F, dark: 0xDC2626)
    /// Sleep zones, quiet to restless: one hue that stands out more from the row with more noise.
    static let zones = [Color.dynamic(light: 0x85B3DD, dark: 0x1F5F78), Color.dynamic(light: 0x2A6FB0, dark: 0x3FA0C4),
                        Color.dynamic(light: 0x1D3A5A, dark: 0xB5E3F5)]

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
