import SwiftUI

/// A flat disc in the badge's own colour. Badges still to come are an empty outline.
struct BadgeMedal: View {
    var id: String
    var size: CGFloat = 72
    var earned = true

    var body: some View {
        ZStack {
            if earned { Circle().fill(face) } else { Circle().strokeBorder(KW.ink.opacity(0.25), lineWidth: max(2, size * 0.03)) }
            emblem.fill(KW.ink.opacity(earned ? 1 : 0.35)).frame(width: size * 0.42, height: size * 0.38)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var face: Color {
        switch id {
        case "first-word", "vocabulary-explorer": return BlockTheme(.dalLake).ground
        case "first-lesson", "five-lessons": return BlockTheme(.flowerMeadows).ground
        case "memory-master": return BlockTheme(.himalayanAdventure).ground
        case "kashmiri-champion": return BlockTheme(.chinarGarden).ground
        default: return BlockTheme(.snowyMountains).ground
        }
    }

    private var emblem: AnyShape {
        switch id {
        case "first-word": return AnyShape(SparkleShape())
        case "first-lesson": return AnyShape(ChinarLeaf())
        case "five-lessons": return AnyShape(PeaksGlyph())
        case "vocabulary-explorer": return AnyShape(BookGlyph())
        case "memory-master": return AnyShape(CardsGlyph())
        case "kashmiri-champion": return AnyShape(CrownGlyph())
        default: return AnyShape(StarShape())
        }
    }
}

/// All badges in a grid: earned ones in colour, the others with how far along they are.
struct BadgeShelf: View {
    var badges: [Achievement]
    var profile: LearnerProfile
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 130), spacing: KWSpace.l, alignment: .top)], spacing: KWSpace.xl) {
            ForEach(badges) { badge in
                let earned = profile.achievementIds.contains(badge.id)
                VStack(spacing: KWSpace.s) {
                    BadgeMedal(id: badge.id, size: 84, earned: earned)
                    Text(badge.title).font(KWType.label)
                    Text(badge.detail).font(KWType.caption)
                    if !earned, badge.target > 1 {
                        Text("\(badge.progress(in: profile)) of \(badge.target)").font(KWType.counter).foregroundStyle(KW.ink)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(badge.title). \(badge.detail)")
                .accessibilityValue(earned ? "Earned" : badge.target > 1 ? "\(badge.progress(in: profile)) of \(badge.target)" : "Not earned yet")
            }
        }
    }
}

/// Two mountain peaks.
private struct PeaksGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX + rect.width * 0.36, y: rect.minY + rect.height * 0.08),
                       CGPoint(x: rect.minX + rect.width * 0.56, y: rect.minY + rect.height * 0.5), CGPoint(x: rect.minX + rect.width * 0.7, y: rect.minY + rect.height * 0.3),
                       CGPoint(x: rect.maxX, y: rect.maxY)])
        path.closeSubpath()
        return path
    }
}

/// An open book.
private struct BookGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        for side in [-1.0, 1.0] as [CGFloat] {
            func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { p(0.5 + side * x, y) }
            path.move(to: q(0.03, 0.2))
            path.addQuadCurve(to: q(0.5, 0.1), control: q(0.26, 0))
            path.addLine(to: q(0.5, 0.82))
            path.addQuadCurve(to: q(0.03, 0.94), control: q(0.26, 0.74))
            path.closeSubpath()
        }
        return path
    }
}

/// Two matching cards, one leaning on the other.
private struct CardsGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let card = CGRect(x: -rect.width * 0.2, y: -rect.height * 0.42, width: rect.width * 0.4, height: rect.height * 0.84)
        func placed(_ degrees: Double, _ x: CGFloat) -> Path {
            Path(roundedRect: card, cornerRadius: rect.width * 0.06)
                .applying(CGAffineTransform(rotationAngle: degrees * .pi / 180))
                .applying(CGAffineTransform(translationX: rect.minX + rect.width * x, y: rect.midY))
        }
        let front = placed(9, 0.68)
        let gap = front.strokedPath(StrokeStyle(lineWidth: rect.width * 0.08))
        return placed(-9, 0.32).subtracting(front.union(gap)).union(front)
    }
}
