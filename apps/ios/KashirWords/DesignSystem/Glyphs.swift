import SwiftUI

// Custom glyphs drawn as shapes, so the world's iconography is part of the art direction rather
// than SF Symbols. Each is resolution-independent and works as a fill or a stroke.

/// A rounded five-point star.
struct StarShape: Shape {
    var points = 5
    var innerRatio: CGFloat = 0.48

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * innerRatio
        var path = Path()
        for index in 0..<(points * 2) {
            let radius = index.isMultiple(of: 2) ? outer : inner
            let angle = Double(index) * .pi / Double(points) - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

/// Four-point sparkle used for XP and twinkles.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let w = rect.width / 2, h = rect.height / 2
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - h))
        path.addQuadCurve(to: CGPoint(x: c.x + w, y: c.y), control: CGPoint(x: c.x + w * 0.18, y: c.y - h * 0.18))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + h), control: CGPoint(x: c.x + w * 0.18, y: c.y + h * 0.18))
        path.addQuadCurve(to: CGPoint(x: c.x - w, y: c.y), control: CGPoint(x: c.x - w * 0.18, y: c.y + h * 0.18))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - h), control: CGPoint(x: c.x - w * 0.18, y: c.y - h * 0.18))
        return path
    }
}

/// Rounded play triangle, optically centred.
struct PlayGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.insetBy(dx: rect.width * 0.12, dy: rect.height * 0.06)
        var path = Path()
        path.move(to: CGPoint(x: inset.minX + inset.width * 0.12, y: inset.minY))
        path.addLine(to: CGPoint(x: inset.maxX, y: inset.midY))
        path.addLine(to: CGPoint(x: inset.minX + inset.width * 0.12, y: inset.maxY))
        path.closeSubpath()
        return path.strokedPath(StrokeStyle(lineWidth: rect.width * 0.12, lineJoin: .round)).union(path)
    }
}

/// Hand-drawn check mark (stroke it).
struct CheckGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.midY + rect.height * 0.04))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.40, y: rect.maxY - rect.height * 0.16),
                          control: CGPoint(x: rect.minX + rect.width * 0.26, y: rect.midY + rect.height * 0.18))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.1, y: rect.minY + rect.height * 0.16),
                          control: CGPoint(x: rect.midX + rect.width * 0.12, y: rect.midY - rect.height * 0.12))
        return path
    }
}

/// Padlock: shackle + body with keyhole (fill).
struct LockGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX + rect.width * 0.14, y: rect.minY + rect.height * 0.44, width: rect.width * 0.72, height: rect.height * 0.52)
        var path = Path(roundedRect: body, cornerRadius: rect.width * 0.12)
        var shackle = Path()
        shackle.addArc(center: CGPoint(x: rect.midX, y: body.minY), radius: rect.width * 0.24,
                       startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addPath(shackle.strokedPath(StrokeStyle(lineWidth: rect.width * 0.12, lineCap: .round)))
        let hole = Path(ellipseIn: CGRect(x: rect.midX - rect.width * 0.07, y: body.midY - rect.height * 0.08, width: rect.width * 0.14, height: rect.width * 0.14))
        return path.subtracting(hole)
    }
}

/// Small crown for perfect lessons.
struct CrownGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let base = rect.maxY - rect.height * 0.14
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: base))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.28))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.1))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.3, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.28))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: base))
        path.closeSubpath()
        path.addRoundedRect(in: CGRect(x: rect.minX + rect.width * 0.08, y: rect.maxY - rect.height * 0.12, width: rect.width * 0.84, height: rect.height * 0.12),
                            cornerSize: CGSize(width: 2, height: 2))
        return path
    }
}

/// A chinar (plane-tree) leaf: five pointed lobes, the emblem of Kashmir's autumn.
struct ChinarLeaf: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.move(to: p(0.5, 0.98))
        path.addLine(to: p(0.47, 0.80))
        path.addQuadCurve(to: p(0.10, 0.78), control: p(0.28, 0.88))
        path.addLine(to: p(0.22, 0.66))
        path.addLine(to: p(0.0, 0.46))
        path.addQuadCurve(to: p(0.26, 0.42), control: p(0.12, 0.40))
        path.addLine(to: p(0.20, 0.16))
        path.addQuadCurve(to: p(0.40, 0.30), control: p(0.32, 0.20))
        path.addLine(to: p(0.5, 0.0))
        path.addLine(to: p(0.60, 0.30))
        path.addQuadCurve(to: p(0.80, 0.16), control: p(0.68, 0.20))
        path.addLine(to: p(0.74, 0.42))
        path.addQuadCurve(to: p(1.0, 0.46), control: p(0.88, 0.40))
        path.addLine(to: p(0.78, 0.66))
        path.addLine(to: p(0.90, 0.78))
        path.addQuadCurve(to: p(0.53, 0.80), control: p(0.72, 0.88))
        path.closeSubpath()
        return path
    }
}
