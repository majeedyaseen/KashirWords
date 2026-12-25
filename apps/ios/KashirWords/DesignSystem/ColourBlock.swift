import SwiftUI

/// Each place owns one flat colour. Ink sits on all of them with at least 6:1 contrast.
struct BlockTheme: Equatable, Sendable {
    var ground: Color
    var seed: UInt64

    init(_ kind: EnvironmentKind) {
        switch kind {
        case .flowerMeadows: self.init(ground: Color(kwHex: "A6D854"), seed: 3)
        case .village: self.init(ground: Color(kwHex: "FF9147"), seed: 8)
        case .snowyMountains: self.init(ground: Color(kwHex: "8FC7FF"), seed: 21)
        case .chinarGarden: self.init(ground: Color(kwHex: "FF6B57"), seed: 34)
        case .dalLake: self.init(ground: Color(kwHex: "3CCBB8"), seed: 5)
        case .himalayanAdventure: self.init(ground: Color(kwHex: "B09AFF"), seed: 13)
        }
    }

    private init(ground: Color, seed: UInt64) {
        self.ground = ground
        self.seed = seed
    }

    static let paper = BlockTheme(ground: KW.cream, seed: 43)
}

private struct BlockThemeKey: EnvironmentKey { static let defaultValue = BlockTheme.paper }

extension EnvironmentValues {
    var blockTheme: BlockTheme {
        get { self[BlockThemeKey.self] }
        set { self[BlockThemeKey.self] = newValue }
    }
}

/// A mountain ridge along the top edge, solid below it. The app's signature shape.
struct RangeShape: Shape {
    var seed: UInt64
    /// Height of the highest summit above the solid part, in points.
    var rise: CGFloat = 64

    func path(in rect: CGRect) -> Path {
        var random = SceneRandom(seed)
        let steps = 7
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...steps {
            let peak = step.isMultiple(of: 2)
            let height = peak ? 0.55 + 0.45 * random.next() : 0.05 + 0.3 * random.next()
            let nudge = step == 0 || step == steps ? 0 : (random.next() - 0.5) * 0.09
            path.addLine(to: CGPoint(x: rect.minX + rect.width * (CGFloat(step) / CGFloat(steps) + nudge), y: rect.minY + rise * (1 - height)))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// One very large line. Follows Dynamic Type, and shrinks rather than breaking a word.
struct HeroText: View {
    var text: String
    var lines = 1
    @ScaledMetric private var size: CGFloat

    init(_ text: String, size: CGFloat = 54, lines: Int = 1) {
        self.text = text
        self.lines = lines
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    var body: some View {
        Text(text)
            .font(.system(size: min(size, 96), weight: .black).width(.expanded))
            .tracking(-1)
            .lineLimit(lines)
            .minimumScaleFactor(0.35)
    }
}

extension View {
    /// Keeps the clock readable while content scrolls under it.
    func statusBarScrim() -> some View {
        overlay {
            GeometryReader { geo in
                Rectangle().fill(.ultraThinMaterial).frame(height: geo.safeAreaInsets.top).offset(y: -geo.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
