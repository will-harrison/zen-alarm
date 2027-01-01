import SwiftUI

/// Fonts carried over from the Expo version: Montserrat for titles and section
/// headers (uppercase, 50% opacity), Gabarito for everything else.
/// All sizes scale with Dynamic Type.
extension Font {
    static func zen(_ style: Font.TextStyle, semibold: Bool = false) -> Font {
        .custom(semibold ? "Gabarito-SemiBold" : "Gabarito-Regular", size: style.zenSize, relativeTo: style)
    }

    static func zen(size: CGFloat, semibold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(semibold ? "Gabarito-SemiBold" : "Gabarito-Regular", size: size, relativeTo: style)
    }

    static func zenTitle(_ size: CGFloat, relativeTo style: Font.TextStyle = .footnote) -> Font {
        .custom("Montserrat-Regular", size: size, relativeTo: style)
    }
}

extension Font.TextStyle {
    var zenSize: CGFloat {
        switch self {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }
}

/// Section header in the original "Title" style: Montserrat, uppercase, 50% opacity.
struct ZenHeader: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.zenTitle(13))
            .tracking(0.6)
            .foregroundStyle(ZenStyle.text.opacity(0.5))
    }
}

// MARK: Numbers in Inconsolata

extension Font {
    /// Inconsolata, for numbers shown on their own (times, durations, countdowns).
    static func zenMono(_ style: Font.TextStyle, semibold: Bool = false) -> Font {
        .custom(semibold ? "Inconsolata-SemiBold" : "Inconsolata-Regular", size: style.zenSize, relativeTo: style)
    }

    static func zenMono(size: CGFloat, semibold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(semibold ? "Inconsolata-SemiBold" : "Inconsolata-Regular", size: size, relativeTo: style)
    }
}

extension Text {
    /// Text whose numbers (and times like "3:00 AM") are set in Inconsolata while
    /// the words keep the surrounding font. Pass the same style as the `.font` you apply.
    init(monoNumbers string: String, style: Font.TextStyle = .body, semibold: Bool = false) {
        self.init(monoNumbers: AttributedString(string), style: style, semibold: semibold)
    }

    init(monoNumbers text: AttributedString, style: Font.TextStyle = .body, semibold: Bool = false) {
        var attributed = text
        for range in String(text.characters).ranges(of: /\d+(?:[:.]\d+)*(?:\s(?:AM|PM))?/) {
            if let r = Range(range, in: attributed) {
                attributed[r].font = .zenMono(style, semibold: semibold)
            }
        }
        self.init(attributed)
    }
}
