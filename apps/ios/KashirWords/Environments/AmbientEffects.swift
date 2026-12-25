import SwiftUI

/// Environmental motion drawn in one Canvas per scene: snowfall, drifting chinar leaves,
/// rippling water, floating petals, chimney smoke, drifting mist. Pure function of time, so it
/// costs nothing when paused (Reduce Motion, off screen, locked scene).
enum AmbientEffect: Sendable {
    case snow(density: Int)
    case leaves(count: Int)
    case ripples(top: CGFloat)
    case petals(count: Int)
    case smoke(at: CGPoint)
    case mist(bands: Int)
}

struct AmbientLayer: View {
    var effects: [AmbientEffect]
    var time: Double

    var body: some View {
        Canvas { context, size in
            for effect in effects {
                switch effect {
                case .snow(let density): Self.snow(&context, size, time, density)
                case .leaves(let count): Self.leaves(&context, size, time, count)
                case .ripples(let top): Self.ripples(&context, size, time, top)
                case .petals(let count): Self.petals(&context, size, time, count)
                case .smoke(let point): Self.smoke(&context, size, time, point)
                case .mist(let bands): Self.mist(&context, size, time, bands)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func snow(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ density: Int) {
        var random = SceneRandom(11)
        for _ in 0..<density {
            let x0 = random.next(), speed = 14 + random.next() * 26, r = 1.2 + random.next() * 2.4, phase = random.next() * 10
            let y = (CGFloat(time) * speed + random.next() * size.height).truncatingRemainder(dividingBy: size.height + 10) - 5
            let x = x0 * size.width + sin(CGFloat(time) * 0.8 + phase) * 10
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.85)))
        }
    }

    private static func leaves(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ count: Int) {
        var random = SceneRandom(23)
        let colors = [KW.chinar, Color(red: 0.9, green: 0.42, blue: 0.14), KW.gold]
        for index in 0..<count {
            let x0 = random.next(), speed = 18 + random.next() * 18, leafSize = 9 + random.next() * 8, phase = random.next() * 6
            let travel = size.height + 40
            let y = (CGFloat(time) * speed + random.next() * travel).truncatingRemainder(dividingBy: travel) - 20
            let x = x0 * size.width + sin(CGFloat(time) * 0.9 + phase) * 26
            var leaf = context
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .radians(Double(sin(CGFloat(time) * 1.3 + phase)) * 0.9))
            leaf.scaleBy(x: cos(CGFloat(time) * 1.7 + phase) * 0.4 + 0.6, y: 1)
            leaf.fill(ChinarLeaf().path(in: CGRect(x: -leafSize / 2, y: -leafSize / 2, width: leafSize, height: leafSize)),
                      with: .color(colors[index % colors.count].opacity(0.92)))
        }
    }

    private static func ripples(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ top: CGFloat) {
        var random = SceneRandom(37)
        let waterTop = size.height * top
        // Glints sliding along the surface.
        for _ in 0..<26 {
            let y = waterTop + random.next() * (size.height - waterTop)
            let depth = (y - waterTop) / max(size.height - waterTop, 1)
            let width = 10 + depth * 30
            let x = (random.next() * size.width + CGFloat(time) * (6 + depth * 10)).truncatingRemainder(dividingBy: size.width + width) - width
            let shimmer = 0.15 + 0.25 * (0.5 + 0.5 * sin(CGFloat(time) * 2 + y))
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: 1.6 + depth), cornerRadius: 1), with: .color(.white.opacity(shimmer)))
        }
        // Rings spreading out and fading.
        for index in 0..<3 {
            let cycle = 3.6, offset = Double(index) * 1.2
            let progress = ((time + offset).truncatingRemainder(dividingBy: cycle)) / cycle
            let center = CGPoint(x: size.width * (0.25 + 0.25 * CGFloat(index)), y: waterTop + (size.height - waterTop) * (0.45 + 0.15 * CGFloat(index % 2)))
            let radius = 6 + progress * 34
            context.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius * 0.28, width: radius * 2, height: radius * 0.56)),
                           with: .color(.white.opacity(0.45 * (1 - progress))), lineWidth: 1.2)
        }
    }

    private static func petals(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ count: Int) {
        var random = SceneRandom(41)
        let colors = [Color.white, Color(red: 1, green: 0.8, blue: 0.86), KW.gold]
        for index in 0..<count {
            let speed = 10 + random.next() * 16, phase = random.next() * 6
            let x = (random.next() * size.width + CGFloat(time) * speed).truncatingRemainder(dividingBy: size.width + 20) - 10
            let y = size.height * (0.2 + random.next() * 0.6) + sin(CGFloat(time) * 1.1 + phase) * 14
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 3.5)), with: .color(colors[index % colors.count].opacity(0.85)))
        }
    }

    private static func smoke(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ point: CGPoint) {
        let origin = CGPoint(x: point.x * size.width, y: point.y * size.height)
        for index in 0..<6 {
            let cycle = 4.2
            let progress = ((time + Double(index) * 0.7).truncatingRemainder(dividingBy: cycle)) / cycle
            let radius = 4 + progress * 14
            let x = origin.x + sin(CGFloat(progress) * 3 + CGFloat(index)) * 6 + CGFloat(progress) * 12
            let y = origin.y - CGFloat(progress) * 60
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(.white.opacity(0.5 * (1 - progress))))
        }
    }

    private static func mist(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ bands: Int) {
        for index in 0..<bands {
            let y = size.height * (0.35 + 0.15 * CGFloat(index))
            let width = size.width * 0.9
            let x = (CGFloat(time) * (8 + CGFloat(index) * 4) + CGFloat(index) * 140).truncatingRemainder(dividingBy: size.width + width) - width
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: width, height: 26)), with: .color(.white.opacity(0.22)))
        }
    }
}
