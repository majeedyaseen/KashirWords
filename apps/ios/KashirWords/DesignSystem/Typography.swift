import SwiftUI

/// Type scale. Display and titles use the serif design (warm, storybook, echoes hand-lettered
/// Kashmiri signboards); labels and body use rounded for friendliness at small sizes. All styles
/// are relative to text styles, so they follow Dynamic Type. No font files are bundled.
enum KWType {
    static let display = Font.system(.largeTitle, design: .serif, weight: .bold)
    static let title = Font.system(.title2, design: .serif, weight: .bold)
    static let heading = Font.system(.title3, design: .serif, weight: .semibold)
    static let body = Font.system(.body, design: .rounded)
    static let bodyStrong = Font.system(.body, design: .rounded, weight: .semibold)
    static let label = Font.system(.subheadline, design: .rounded, weight: .bold)
    static let caption = Font.system(.caption, design: .rounded, weight: .bold)
    static let counter = Font.system(.headline, design: .rounded, weight: .heavy).monospacedDigit()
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
