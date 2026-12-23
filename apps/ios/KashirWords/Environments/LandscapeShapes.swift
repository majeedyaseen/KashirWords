import SwiftUI

/// Deterministic pseudo-random numbers for scenery, so a scene looks the same every launch.
struct SceneRandom {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return CGFloat(state % 10_000) / 10_000
    }
}

/// A mountain ridge across the full width. `baseline` and `height` are fractions of the rect.
struct RidgeShape: Shape {
    var seed: UInt64
    var peaks: Int = 6
    var baseline: CGFloat = 0.7
    var height: CGFloat = 0.4
    var smooth = false

    func path(in rect: CGRect) -> Path {
        var random = SceneRandom(seed)
        let count = max(peaks * 2, 2)
        var points: [CGPoint] = []
        for index in 0...count {
            let x = rect.minX + rect.width * CGFloat(index) / CGFloat(count) + (index == 0 || index == count ? 0 : (random.next() - 0.5) * rect.width / CGFloat(count) * 0.6)
            let isPeak = index.isMultiple(of: 2) == false
            let rise = isPeak ? height * (0.55 + random.next() * 0.45) : height * (0.1 + random.next() * 0.3)
            points.append(CGPoint(x: x, y: rect.minY + rect.height * (baseline - rise)))
        }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: points[0])
        for index in points.indices.dropFirst() {
            if smooth {
                let previous = points[index - 1], current = points[index]
                path.addQuadCurve(to: CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2), control: previous)
                if index == points.count - 1 { path.addLine(to: current) }
            } else {
                path.addLine(to: points[index])
            }
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Gentle rolling hills.
struct HillShape: Shape {
    var seed: UInt64
    var baseline: CGFloat
    var height: CGFloat = 0.08
    var waves: Int = 3

    func path(in rect: CGRect) -> Path {
        RidgeShape(seed: seed, peaks: waves, baseline: baseline, height: height, smooth: true).path(in: rect)
    }
}

/// Everything below a horizon line.
struct BelowLine: Shape {
    var y: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY + rect.height * y, width: rect.width, height: rect.height * (1 - y)))
    }
}

/// Snow mountains with lit and shaded faces and a ragged snowline on every peak.
/// `baseline` and `height` are fractions of the frame; everything below the baseline is rock.
struct AlpineRange: View, Equatable {
    var seed: UInt64
    var peaks: Int
    var baseline: CGFloat
    var height: CGFloat
    var light: Color
    var shade: Color
    /// How far down each peak the snow reaches (0…1).
    var snow: CGFloat = 0.45

    var body: some View {
        Canvas { context, size in
            var random = SceneRandom(seed)
            let floor = size.height * baseline
            let spacing = size.width / CGFloat(peaks)
            // Taller peaks first, so lower ones overlap them.
            let summits = (0...peaks).map { index -> CGPoint in
                let rise = height * (index.isMultiple(of: 2) ? 0.62 + random.next() * 0.2 : 0.82 + random.next() * 0.18)
                return CGPoint(x: spacing * (CGFloat(index) + (random.next() - 0.5) * 0.5), y: floor - rise * size.height)
            }.sorted { $0.y < $1.y }
            context.fill(Path(CGRect(x: 0, y: floor - 1, width: size.width, height: size.height - floor + 1)), with: .color(shade))
            for summit in summits {
                let rise = floor - summit.y
                let spreadLeft = spacing * (0.95 + random.next() * 0.3), spreadRight = spacing * (0.95 + random.next() * 0.3)
                let foot = summit.x + (random.next() - 0.3) * spacing * 0.35
                let left = edge(from: summit, to: CGPoint(x: summit.x - spreadLeft, y: floor), &random)
                let right = edge(from: summit, to: CGPoint(x: summit.x + spreadRight, y: floor), &random)
                let ridge = edge(from: summit, to: CGPoint(x: foot, y: floor), &random)
                context.fill(polygon(left + ridge.reversed()), with: .color(light))
                context.fill(polygon(ridge + right.reversed()), with: .color(shade))
                // Snow: the top of each face, ending in ragged tongues.
                let line = summit.y + rise * snow
                var lit = context
                lit.clip(to: tongues(line, size, rise, &random))
                lit.fill(polygon(left + ridge.reversed()), with: .color(.white))
                lit.fill(polygon(ridge + right.reversed()), with: .color(KW.snowShadow))
            }
        }
        .accessibilityHidden(true)
    }

    private func edge(from a: CGPoint, to b: CGPoint, _ random: inout SceneRandom) -> [CGPoint] {
        (0...6).map { step in
            let t = CGFloat(step) / 6
            let wobble = step == 0 || step == 6 ? 0 : (random.next() - 0.5) * abs(b.y - a.y) * 0.07
            return CGPoint(x: a.x + (b.x - a.x) * t + wobble, y: a.y + (b.y - a.y) * t)
        }
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private func tongues(_ line: CGFloat, _ size: CGSize, _ rise: CGFloat, _ random: inout SceneRandom) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: -20, y: -20))
        path.addLine(to: CGPoint(x: size.width + 20, y: -20))
        var x = size.width + 20, down = false
        while x > -20 {
            path.addLine(to: CGPoint(x: x, y: line + (down ? 1 : -1) * rise * (0.04 + random.next() * 0.1)))
            down.toggle()
            x -= max(6, rise * 0.09)
        }
        path.addLine(to: CGPoint(x: -20, y: line))
        path.closeSubpath()
        return path
    }
}
