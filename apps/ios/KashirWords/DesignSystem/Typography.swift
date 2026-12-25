import SwiftUI

/// Type scale: one sans family, black and wide when it speaks, plain when it explains. All
/// styles are relative to text styles, so they follow Dynamic Type. No font files are bundled.
enum KWType {
    static let display = Font.system(.largeTitle, weight: .black).width(.expanded)
    /// Kashmiri words and answers: the loudest thing after a hero line.
    static let word = Font.system(.title2, weight: .black).width(.expanded)
    static let title = Font.system(.title3, weight: .heavy)
    static let heading = Font.system(.title3, weight: .bold)
    static let body = Font.system(.body, weight: .medium)
    static let bodyStrong = Font.system(.body, weight: .bold)
    static let label = Font.system(.subheadline, weight: .semibold)
    static let caption = Font.system(.caption, weight: .bold)
    static let counter = Font.system(.headline, weight: .heavy).monospacedDigit()
}

/// Spacing scale (points).
enum KWSpace {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// Minimum touch target (HIG).
    static let touch: CGFloat = 44
}
