import SwiftUI

// MARK: - JarvisOS Type Scale

enum JarvisTypography {
    static let title: Font = .title3.weight(.semibold)
    static let headline: Font = .headline.weight(.medium)
    static let body: Font = .body
    static let caption: Font = .caption.weight(.regular)
    static let codeBlock: Font = .system(size: 13, design: .monospaced)
    static let codeSmall: Font = .system(size: 11, design: .monospaced)
    static let toolName: Font = .system(size: 12, design: .monospaced).weight(.medium)
    static let phaseLabel: Font = .caption.weight(.semibold)
    static let timestamp: Font = .system(size: 10, design: .monospaced)

    // Extended scale
    static let micro: Font = .system(size: 9, weight: .regular)
    static let smallCaption: Font = .system(size: 10, weight: .regular)
    static let captionMedium: Font = .system(size: 10, weight: .medium)
    static let footnote: Font = .system(size: 11, weight: .regular)
    static let footnoteMedium: Font = .system(size: 11, weight: .medium)
    static let bodyLarge: Font = .system(size: 13, weight: .regular)
    static let bodyLargeMedium: Font = .system(size: 13, weight: .medium)
    static let subheadline: Font = .system(size: 14, weight: .regular)
    static let subheadlineMedium: Font = .system(size: 14, weight: .semibold)
    static let sectionHeader: Font = .system(size: 20, weight: .semibold)
    static let titleLarge: Font = .system(size: 22, weight: .bold)
    static let display: Font = .system(size: 26, weight: .bold)
    static let hero: Font = .system(size: 44, weight: .bold)

    // Monospaced variants
    static let codeMicro: Font = .system(size: 9, design: .monospaced)
    static let codeFootnote: Font = .system(size: 11, design: .monospaced)
}
