import SwiftUI

extension LessonMapState {
    var statusText: String {
        switch self {
        case .locked: return "Locked"
        case .available: return "Ready to play"
        case .inProgress: return "In progress"
        case .completed: return "Completed"
        case .perfect: return "Perfect"
        }
    }

    var faceColors: [Color] {
        switch self {
        case .locked: return [Color(red: 0.74, green: 0.74, blue: 0.76), KW.stone]
        case .available: return [Color(red: 0.98, green: 0.58, blue: 0.22), KW.saffron]
        case .inProgress: return [KW.cream, Color(red: 0.98, green: 0.86, blue: 0.66)]
        case .completed: return [Color(red: 0.16, green: 0.52, blue: 0.43), KW.pine]
        case .perfect: return [Color(red: 1, green: 0.87, blue: 0.45), KW.gold]
        }
    }

    var edgeColor: Color {
        switch self {
        case .locked: return KW.stoneDeep
        case .available, .inProgress: return KW.saffronDeep
        case .completed: return KW.pineDeep
        case .perfect: return KW.goldDeep
        }
    }
}

/// Scalloped medallion, after the edges of Kashmiri papier-mâché plates.
struct ScallopShape: Shape {
    var lobes = 12
    var depth: CGFloat = 0.045

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        let steps = 180
        for step in 0..<steps {
            let angle = Double(step) / Double(steps) * 2 * .pi
            let r = radius * (1 - depth + depth * CGFloat(cos(angle * Double(lobes))))
            let point = CGPoint(x: center.x + r * CGFloat(cos(angle)), y: center.y + r * CGFloat(sin(angle)))
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

/// An uneven river stone, for lessons that are still locked.
struct StoneShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.30, 0.08))
        path.addCurve(to: p(0.98, 0.42), control1: p(0.62, -0.02), control2: p(0.96, 0.08))
        path.addCurve(to: p(0.62, 0.96), control1: p(1.0, 0.76), control2: p(0.86, 0.96))
        path.addCurve(to: p(0.02, 0.58), control1: p(0.28, 0.98), control2: p(0.04, 0.88))
        path.addCurve(to: p(0.30, 0.08), control1: p(0.0, 0.30), control2: p(0.10, 0.14))
        return path
    }
}

/// The marker's face: a thick, pressable medallion. State is carried by shape and glyph as well
/// as colour.
struct LessonMedallion: View {
    var state: LessonMapState
    var size: CGFloat = 78
    var pressed = false

    private var thickness: CGFloat { size * 0.1 }

    private var outline: AnyShape {
        state == .locked ? AnyShape(StoneShape()) : AnyShape(ScallopShape())
    }

    var body: some View {
        ZStack {
            Ellipse().fill(KW.ink.opacity(0.28)).frame(width: size * 0.95, height: size * 0.34).offset(y: size * 0.5).blur(radius: 4)
            outline.fill(state.edgeColor).offset(y: thickness)
            ZStack {
                outline.fill(LinearGradient(colors: state.faceColors, startPoint: .top, endPoint: .bottom))
                if state != .locked {
                    Circle().strokeBorder(innerRim, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5]))
                        .padding(size * 0.09)
                }
                if state == .inProgress {
                    Circle().trim(from: 0, to: 0.5)
                        .stroke(KW.saffron, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(size * 0.1)
                }
                glyph.offset(y: -1)
            }
            .offset(y: pressed ? thickness * 0.8 : 0)
        }
        .frame(width: size, height: size)
    }

    private var innerRim: Color {
        switch state {
        case .inProgress: return KW.saffron.opacity(0.35)
        case .perfect: return KW.goldDeep.opacity(0.7)
        default: return Color.white.opacity(0.6)
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch state {
        case .locked:
            LockGlyph().fill(KW.stoneDeep).frame(width: size * 0.34, height: size * 0.38)
        case .available:
            PlayGlyph().fill(Color.white).frame(width: size * 0.32, height: size * 0.36).offset(x: size * 0.02)
        case .inProgress:
            PlayGlyph().fill(KW.saffronDeep).frame(width: size * 0.28, height: size * 0.32).offset(x: size * 0.02)
        case .completed:
            CheckGlyph().stroke(Color.white, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.38, height: size * 0.34)
        case .perfect:
            CrownGlyph().fill(Color(red: 0.45, green: 0.27, blue: 0.03)).frame(width: size * 0.44, height: size * 0.36)
        }
    }
}

/// Stars earned, drawn with the app's own star.
struct EarnedStars: View {
    var filled: Int
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                StarShape()
                    .fill(index < filled ? KW.gold : Color.white.opacity(0.75))
                    .overlay(StarShape().stroke(index < filled ? KW.goldDeep : KW.stone, style: StrokeStyle(lineWidth: 1, lineJoin: .round)))
                    .frame(width: index == 1 ? size * 1.2 : size, height: index == 1 ? size * 1.2 : size)
                    .offset(y: index == 1 ? -2 : 0)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One lesson on the trail: medallion, state effects, stars and name plate.
struct LessonMarker: View {
    var lesson: PathLesson
    var expanded: Bool
    var namespace: Namespace.ID
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var state: LessonMapState { lesson.mapState }

    var body: some View {
        Button(action: action) {
            // Label is drawn by the style, which needs the pressed state.
            Text(lesson.lesson.title)
        }
        .buttonStyle(MarkerStyle(lesson: lesson, expanded: expanded, namespace: namespace, reduceMotion: reduceMotion))
        .accessibilityLabel(Self.accessibilityLabel(for: lesson))
        .accessibilityHint(state == .locked ? "Explains how to unlock it" : "Opens the lesson card")
        .accessibilityIdentifier("lesson-marker")
    }

    static func accessibilityLabel(for lesson: PathLesson) -> String {
        let title = lesson.lesson.title
        switch lesson.mapState {
        case .locked: return "\(title), locked"
        case .available: return "\(title), ready to play"
        case .inProgress: return "\(title), in progress"
        case .completed: return "\(title), completed with \(lesson.stars) \(lesson.stars == 1 ? "star" : "stars")"
        case .perfect: return "\(title), perfect, all 3 stars"
        }
    }
}

private struct MarkerStyle: ButtonStyle {
    var lesson: PathLesson
    var expanded: Bool
    var namespace: Namespace.ID
    var reduceMotion: Bool

    private var state: LessonMapState { lesson.mapState }

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            if state == .available || state == .inProgress {
                GlowPulse(animated: !reduceMotion && !expanded)
            }
            if !expanded {
                LessonMedallion(state: state, pressed: configuration.isPressed)
                    .matchedGeometryEffect(id: lesson.id, in: namespace)
                    .modifier(StateChangePop(state: state, enabled: !reduceMotion))
            }
            if state == .perfect { Twinkles(animated: !reduceMotion) }
        }
        .frame(width: 96, height: 96)
        .overlay(alignment: .top) {
            VStack(spacing: 3) {
                if state == .completed || state == .perfect { EarnedStars(filled: lesson.stars) }
                Text(lesson.lesson.title)
                    .font(KWType.caption)
                    .foregroundStyle(KW.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(KW.cream.opacity(state == .locked ? 0.8 : 0.96), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .frame(width: 150)
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .offset(y: 100)
        }
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : KW.press, value: configuration.isPressed)
        .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// Soft light under the lesson that is waiting to be played.
private struct GlowPulse: View {
    var animated: Bool

    var body: some View {
        let glow = Circle()
            .fill(RadialGradient(colors: [KW.gold.opacity(0.9), KW.gold.opacity(0)], center: .center, startRadius: 26, endRadius: 66))
            .frame(width: 132, height: 132)
        if animated {
            glow.phaseAnimator([false, true]) { view, bright in
                view.scaleEffect(bright ? 1.12 : 0.92).opacity(bright ? 1 : 0.6)
            } animation: { _ in .easeInOut(duration: 1.3) }
        } else {
            glow
        }
    }
}

private struct Twinkles: View {
    var animated: Bool
    private static let spots: [CGPoint] = [CGPoint(x: -40, y: -30), CGPoint(x: 42, y: -20), CGPoint(x: 34, y: 34)]

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let sparkle = SparkleShape().fill(Color.white).shadow(color: KW.goldDeep, radius: 2)
                    .frame(width: index == 0 ? 18 : 13, height: index == 0 ? 18 : 13)
                Group {
                    if animated {
                        sparkle.phaseAnimator([0, 1, 2]) { view, phase in
                            view.scaleEffect(phase == index ? 1.15 : 0.35).opacity(phase == index ? 1 : 0.35)
                        } animation: { _ in .easeInOut(duration: 0.7) }
                    } else {
                        sparkle
                    }
                }
                .offset(x: Self.spots[index].x, y: Self.spots[index].y)
            }
        }
        .allowsHitTesting(false)
    }
}

/// When a lesson changes state on the map: squash (anticipation), leap with a spin, land, settle.
private struct StateChangePop: ViewModifier {
    var state: LessonMapState
    var enabled: Bool

    private struct Values { var scaleX: CGFloat = 1; var scaleY: CGFloat = 1; var lift: CGFloat = 0; var spin: Double = 0 }

    func body(content: Content) -> some View {
        if enabled {
            content.keyframeAnimator(initialValue: Values(), trigger: state) { view, value in
                view.scaleEffect(x: value.scaleX, y: value.scaleY, anchor: .bottom)
                    .rotation3DEffect(.degrees(value.spin), axis: (x: 0, y: 1, z: 0))
                    .offset(y: value.lift)
            } keyframes: { _ in
                KeyframeTrack(\.scaleX) {
                    CubicKeyframe(1.14, duration: 0.16); CubicKeyframe(0.92, duration: 0.2)
                    CubicKeyframe(1.12, duration: 0.24); SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.scaleY) {
                    CubicKeyframe(0.8, duration: 0.16); CubicKeyframe(1.12, duration: 0.2)
                    CubicKeyframe(0.86, duration: 0.24); SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    LinearKeyframe(0, duration: 0.16); CubicKeyframe(-34, duration: 0.22); CubicKeyframe(0, duration: 0.22)
                }
                KeyframeTrack(\.spin) {
                    LinearKeyframe(0, duration: 0.16); CubicKeyframe(360, duration: 0.44)
                }
            }
        } else {
            content
        }
    }
}
