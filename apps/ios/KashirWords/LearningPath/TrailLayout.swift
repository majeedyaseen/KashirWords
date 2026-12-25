import SwiftUI

extension PathUnit {
    /// A location is open once any of its lessons can be played; until then it is under mist.
    var isUnlocked: Bool { lessons.contains { $0.availability.isPlayable } }

    var isFinished: Bool { !lessons.isEmpty && lessons.allSatisfy { $0.availability == .completed } }

    func environment(index: Int) -> EnvironmentKind {
        let unit = lessons.first?.unit
        return .forUnit(sceneKey: unit?.sceneKey ?? "", legacyKey: unit?.legacyKey, index: index)
    }
}

extension Array where Element == PathUnit {
    /// These units, except that locations which `earlier` still had under mist stay that way.
    /// Used to show a finished lesson first and the newly opened location second.
    func keepingClosed(from earlier: [PathUnit]) -> [PathUnit] {
        map { unit in
            guard let before = earlier.first(where: { $0.id == unit.id }), !before.isUnlocked, unit.isUnlocked else { return unit }
            return before
        }
    }
}

/// Geometry of the trail through one location: it starts at the horizon, winds past each
/// lesson and leaves at the bottom edge, towards the next location.
struct TrailLayout: Equatable {
    static let baseHeight: CGFloat = 790
    static let lessonSpacing: CGFloat = 170
    /// Where the trail appears between the hills.
    static let horizon: CGFloat = 350

    let size: CGSize
    let start: CGPoint
    let lessons: [CGPoint]
    let end: CGPoint

    static func height(lessonCount: Int) -> CGFloat {
        baseHeight + CGFloat(max(0, lessonCount - 2)) * lessonSpacing
    }

    /// `index` alternates which side the trail leans to first, so locations don't repeat.
    init(width: CGFloat, lessonCount: Int, index: Int) {
        let height = Self.height(lessonCount: lessonCount)
        size = CGSize(width: width, height: height)
        start = CGPoint(x: width * 0.52, y: Self.horizon)
        let firstY = Self.horizon + 118
        lessons = (0..<lessonCount).map { lesson in
            let left = (lesson + index).isMultiple(of: 2)
            return CGPoint(x: width * (left ? 0.29 : 0.70), y: firstY + CGFloat(lesson) * Self.lessonSpacing)
        }
        end = CGPoint(x: width * 0.5, y: height)
    }

    var points: [CGPoint] { [start] + lessons + [end] }

    func path() -> Path { Self.path(through: points) }

    /// Fraction of the trail that is lit: up to the furthest playable lesson, or all of it when
    /// every lesson here is done.
    func litFraction(for states: [LessonMapState]) -> CGFloat {
        guard let last = states.lastIndex(where: { $0 != .locked }) else { return 0 }
        if states.allSatisfy({ $0 == .completed || $0 == .perfect }) { return 1 }
        let lengths = segmentLengths()
        let total = lengths.reduce(0, +)
        guard total > 0 else { return 0 }
        return lengths.prefix(last + 1).reduce(0, +) / total
    }

    private func segmentLengths() -> [CGFloat] {
        zip(points, points.dropFirst()).map { a, b in
            var length: CGFloat = 0
            var previous = a
            for step in 1...24 {
                let t = CGFloat(step) / 24, u = 1 - t
                let midY = (a.y + b.y) / 2
                // Cubic with control points (a.x, midY) and (b.x, midY), as drawn below.
                let x = u * u * u * a.x + 3 * u * u * t * a.x + 3 * u * t * t * b.x + t * t * t * b.x
                let y = u * u * u * a.y + 3 * u * u * t * midY + 3 * u * t * t * midY + t * t * t * b.y
                length += hypot(x - previous.x, y - previous.y)
                previous = CGPoint(x: x, y: y)
            }
            return length
        }
    }

    private static func path(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            let midY = (a.y + b.y) / 2
            path.addCurve(to: b, control1: CGPoint(x: a.x, y: midY), control2: CGPoint(x: b.x, y: midY))
        }
        return path
    }
}

/// The trail as a line, so `.trim` animates when a lesson is finished.
struct TrailShape: Shape {
    var layout: TrailLayout
    func path(in rect: CGRect) -> Path { layout.path() }
}

/// The trail as a ribbon that widens towards the viewer. `progress` draws only the first part.
struct TrailRibbon: Shape {
    var layout: TrailLayout
    var progress: CGFloat = 1
    var inset: CGFloat = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let end = min(max(progress, 0), 1)
        guard end > 0.001 else { return Path() }
        let line = layout.path()
        let count = 90
        var left: [CGPoint] = [], right: [CGPoint] = []
        var previous = layout.start
        for step in 0...count {
            let t = CGFloat(step) / CGFloat(count) * end
            let point = t <= 0 ? layout.start : (line.trimmedPath(from: 0, to: t).currentPoint ?? previous)
            let ahead = step == 0 ? (line.trimmedPath(from: 0, to: 0.01).currentPoint ?? point) : point
            let dx = ahead.x - previous.x, dy = ahead.y - previous.y
            let length = max(hypot(dx, dy), 0.001)
            let depth = (point.y - layout.start.y) / max(layout.end.y - layout.start.y, 1)
            let half = max(1, 4 + 20 * min(1, depth * 1.8) - inset * min(1, depth * 3 + 0.2))
            let normal = CGPoint(x: -dy / length * half, y: dx / length * half)
            left.append(CGPoint(x: point.x + normal.x, y: point.y + normal.y))
            right.append(CGPoint(x: point.x - normal.x, y: point.y - normal.y))
            previous = point
        }
        var path = Path()
        path.addLines(left + right.reversed())
        path.closeSubpath()
        return path
    }
}
