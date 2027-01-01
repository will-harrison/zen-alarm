import SwiftUI
import Testing
@testable import ZenAlarm

/// WCAG 2.2, 1.4.3: small text needs a contrast of 4.5 to 1.
@MainActor
struct ContrastTests {
    private func light(_ color: Color, dark: Bool) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).getRed(&red, green: &green, blue: &blue, alpha: nil)
        let linear = [red, green, blue].map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private func contrast(_ a: Color, _ b: Color, dark: Bool) -> Double {
        let pair = [light(a, dark: dark), light(b, dark: dark)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    /// When it rings, its days, and the notes: section 13 gives these their color.
    @Test(arguments: [false, true]) func theSmallGrayWordsCanBeRead(dark: Bool) {
        #expect(contrast(ZenStyle.icon, Color(.secondarySystemGroupedBackground), dark: dark) >= 4.5)
    }

    @Test func theMeasureIsRight() {
        #expect(contrast(.white, .black, dark: false) > 20.9 && contrast(.white, .white, dark: false) == 1)
    }

    @Test(arguments: [false, true]) func whatIsMissingCanBeRead(dark: Bool) {
        for background in [ZenStyle.background, ZenStyle.highlight, Color(.secondarySystemGroupedBackground)] {
            #expect(contrast(ZenStyle.warning, background, dark: dark) >= 4.5)
        }
    }
}
