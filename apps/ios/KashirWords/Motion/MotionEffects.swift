import SwiftUI

struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 8
    var shakes: CGFloat

    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = travel * sin(shakes * .pi * 2)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

struct FloatY: ViewModifier {
    var active: Bool
    var distance: CGFloat = 7

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { view, phase in
                view.offset(y: phase ? -distance : distance)
            } animation: { _ in
                .easeInOut(duration: 2.6)
            }
        } else {
            content
        }
    }
}

struct PulseRing: ViewModifier {
    var active: Bool
    var color: Color

    func body(content: Content) -> some View {
        if active {
            content.overlay {
                Circle()
                    .stroke(color.opacity(0.45), lineWidth: 4)
                    .phaseAnimator([false, true]) { ring, phase in
                        ring.scaleEffect(phase ? 1.18 : 0.92).opacity(phase ? 0.15 : 0.7)
                    } animation: { _ in
                        .easeInOut(duration: 1.15)
                    }
            }
        } else {
            content
        }
    }
}

struct ConfettiBurst: View {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    @State private var playing = true

    private let pieces: [ConfettiPiece] = ConfettiPiece.make(count: 36)

    var body: some View {
        if active && playing && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { context, size in
                    let elapsed = timeline.date.timeIntervalSince(started)
                    guard elapsed < 3.4 else { return }
                    for piece in pieces {
                        let time = elapsed - piece.delay
                        guard time > 0 else { continue }
                        let progress = time / 2.8
                        let x = piece.x * size.width + piece.drift * progress
                        let y = -20 + progress * (size.height + 40) + sin(time * 4) * 8
                                                var mark = context
                        mark.translateBy(x: x, y: y)
                        mark.rotate(by: .radians(piece.spin * time))
                        // Tumbling chinar leaves and almond petals, in Kashmir's colours.
                        mark.scaleBy(x: 1, y: 0.35 + 0.65 * abs(cos(time * 2.4 + piece.spin)))
                        let shape = piece.wide
                            ? ChinarLeaf().path(in: CGRect(x: -9, y: -8, width: 18, height: 16))
                            : Path(ellipseIn: CGRect(x: -4, y: -6, width: 8, height: 12))
                        mark.fill(shape, with: .color(palette[piece.colorIndex]))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .seconds(3.4))
                playing = false
            }
        }
    }

    private var palette: [Color] {
        [KW.saffron, KW.gold, KW.pine, KW.lake, KW.chinar]
    }
}

private struct ConfettiPiece {
    var x: Double
    var drift: Double
    var delay: Double
    var spin: Double
    var colorIndex: Int
    var wide: Bool

    static func make(count: Int) -> [ConfettiPiece] {
        var pieces: [ConfettiPiece] = []
        pieces.reserveCapacity(count)
        for index in 0..<count {
            var generator = SeededGenerator(seed: UInt64(index + 1) &* 97)
            let x = Double(generator.next() % 10_000) / 10_000
            let drift = Double(generator.next() % 10_000) / 10_000
            let delay = Double(generator.next() % 10_000) / 10_000
            let spin = Double(generator.next() % 10_000) / 10_000
            let colorIndex = Int(generator.next() % 5)
            pieces.append(ConfettiPiece(
                x: x,
                drift: drift * 80 - 40,
                delay: delay * 0.35,
                spin: spin * 6,
                colorIndex: colorIndex,
                wide: index.isMultiple(of: 2)
            ))
        }
        return pieces
    }
}

struct AudioBars: View {
    var playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(Color.white)
                    .frame(width: 5, height: playing && !reduceMotion ? 18 : 8)
                    .scaleEffect(y: playing && !reduceMotion ? 1 : 0.55, anchor: .center)
                    .animation(
                        playing && !reduceMotion
                            ? .easeInOut(duration: 0.35).repeatForever(autoreverses: true).delay(Double(index) * 0.08)
                            : .default,
                        value: playing
                    )
            }
        }
        .frame(height: 22)
        .accessibilityHidden(true)
    }
}
