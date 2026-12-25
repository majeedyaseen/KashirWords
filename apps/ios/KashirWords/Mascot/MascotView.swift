import SwiftUI

/// Earlier call sites describe a mood; each maps onto one of the nine choreographed states.
enum MascotMood: Equatable {
    case happy, excited, thinking, surprised, celebrating, encouraging, gentle
}

/// Sheen, a snow-leopard cub in an ink pheran with a mountain ridge along the hem and a chinar leaf
/// behind one ear. Flat shapes with one ink outline, so Sheen reads on every place colour. Posed by
/// `MascotState.timeline` (anticipation, action, follow-through, settle) plus blinking.
struct SheenMascot: View {
    var state: MascotState
    var size: CGFloat = 168
    /// The pheran colour; by default the learner's choice from the environment.
    var accent: Color?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sheenAccent) private var chosenAccent
    @State private var started = Date()
    @State private var visible = true

    init(state: MascotState, size: CGFloat = 168, accent: Color? = nil) {
        self.state = state
        self.size = size
        self.accent = accent
    }

    /// Compatibility with mood-based call sites.
    init(mood: MascotMood = .happy, size: CGFloat = 168, waves: Bool = false, accent: Color? = nil) {
        let state: MascotState
        switch mood {
        case .happy: state = waves ? .waving : .idle
        case .excited: state = .jumping
        case .thinking: state = .thinking
        case .surprised: state = .surprised
        case .celebrating: state = .celebrating
        case .encouraging, .gentle: state = .encouraging
        }
        self.init(state: state, size: size, accent: accent)
    }

    var body: some View {
        Group {
            if reduceMotion {
                SheenRig(pose: state.timeline.stillPose, accent: accent ?? chosenAccent)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !visible)) { context in
                    let elapsed = context.date.timeIntervalSince(started)
                    let blink = MascotBlink.openness(at: context.date.timeIntervalSinceReferenceDate)
                    SheenRig(pose: state.timeline.pose(at: elapsed).with { $0.eyes *= blink }, accent: accent ?? chosenAccent)
                }
            }
        }
        .frame(width: 200, height: 240)
        .scaleEffect(size / 200)
        .frame(width: size, height: size * 1.2)
        .onChange(of: state) { _, _ in started = Date() }
        .onAppear { visible = true; started = Date() }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.accessibilityDescription)
        .accessibilityAddTraits(.isImage)
    }
}

/// The colours a learner can pick for Sheen's pheran. Raw values are saved in the profile.
enum SheenPheran: String, CaseIterable, Identifiable {
    case sheen, lake, pine, chinar

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .sheen: return Color(kwHex: "FF9147")
        case .lake: return Color(kwHex: "3CCBB8")
        case .pine: return Color(kwHex: "A6D854")
        case .chinar: return Color(kwHex: "FF6B57")
        }
    }

    var title: String {
        switch self {
        case .sheen: return "Orange"
        case .lake: return "Teal"
        case .pine: return "Green"
        case .chinar: return "Red"
        }
    }

    init(avatarId: String) { self = SheenPheran(rawValue: avatarId) ?? .sheen }
}

private struct SheenAccentKey: EnvironmentKey { static let defaultValue = SheenPheran.sheen.color }

extension EnvironmentValues {
    /// The pheran colour the learner picked.
    var sheenAccent: Color {
        get { self[SheenAccentKey.self] }
        set { self[SheenAccentKey.self] = newValue }
    }
}

/// Only Sheen's face, for the profile button.
struct SheenFace: View {
    var size: CGFloat = 44
    var accent: Color

    var body: some View {
        SheenRig(pose: .rest, accent: accent, headOnly: true)
            .scaleEffect(size / 150)
            // The middle of the head sits at (100, 76) in the 200 × 240 rig.
            .offset(y: (120 - 76) * size / 150)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The drawing, in a 200 × 240 rig space. Ground at y = 226.
struct SheenRig: View {
    var pose: MascotPose
    var accent: Color
    var headOnly = false

    private let groundY: CGFloat = 226
    private let line: CGFloat = 5

    var body: some View {
        ZStack(alignment: .topLeading) {
            if headOnly {
                head
            } else {
                shadow
                ZStack(alignment: .topLeading) {
                    tail
                    feet
                    arm(left: true).zIndex(armLayer(pose.leftArm))
                    arm(left: false).zIndex(armLayer(pose.rightArm))
                    pheran.zIndex(1)
                    head.zIndex(2)
                }
                .frame(width: 200, height: 240, alignment: .topLeading)
                .scaleEffect(x: 1 / sqrt(max(pose.squash, 0.5)), y: pose.squash, anchor: UnitPoint(x: 0.5, y: groundY / 240))
                .rotationEffect(.degrees(pose.lean), anchor: UnitPoint(x: 0.5, y: groundY / 240))
                .offset(y: pose.lift)
                sparkles
                thoughtBubble
            }
        }
        .frame(width: 200, height: 240, alignment: .topLeading)
    }

    // MARK: Parts

    private var shadow: some View {
        let height = max(0, -pose.lift)
        return Ellipse()
            .fill(KW.ink.opacity(0.14))
            .frame(width: 116 * (1 - min(height / 120, 0.5)), height: 12)
            .position(x: 100, y: groundY + 3)
    }

    private var tail: some View {
        let path = TailShape()
        return ZStack {
            path.stroke(KW.ink, style: StrokeStyle(lineWidth: 26, lineCap: .round))
            path.stroke(.white, style: StrokeStyle(lineWidth: 16, lineCap: .round))
            path.trim(from: 0.12, to: 0.72).stroke(KW.ink, style: StrokeStyle(lineWidth: 17, lineCap: .butt, dash: [7, 15], dashPhase: 2))
            path.trim(from: 0.84, to: 1).stroke(KW.ink, style: StrokeStyle(lineWidth: 18, lineCap: .round))
        }
        .frame(width: 200, height: 240)
        .rotationEffect(.degrees(pose.tail), anchor: UnitPoint(x: 138 / 200, y: 196 / 240))
    }

    private var feet: some View {
        ZStack(alignment: .topLeading) {
            foot.position(x: 78, y: 215 - pose.leftFoot)
            foot.position(x: 122, y: 215 - pose.rightFoot)
        }
        .frame(width: 200, height: 240)
    }

    private var foot: some View {
        Capsule().fill(.white)
            .overlay(Capsule().strokeBorder(KW.ink, lineWidth: line))
            .frame(width: 42, height: 26)
    }

    /// Hanging arms sit over the pheran; raised or crossed ones pass in front of the head.
    private func armLayer(_ angle: Double) -> Double { angle < 0 || angle > 75 ? 3 : 1.5 }

    private func arm(left: Bool) -> some View {
        let shoulder = CGPoint(x: left ? 58 : 142, y: 138)
        let angle = left ? pose.leftArm : -pose.rightArm
        return ZStack(alignment: .top) {
            Circle().fill(.white)
                .overlay(Circle().strokeBorder(KW.ink, lineWidth: line))
                .frame(width: 32, height: 32)
                .offset(y: 42)
            SleeveShape().fill(KW.ink)
                .overlay(alignment: .bottom) { Rectangle().fill(accent).frame(height: 7).offset(y: -7) }
                .clipShape(SleeveShape())
                .frame(width: 34, height: 54)
        }
        .frame(width: 34, height: 74, alignment: .top)
        .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.12))
        .position(x: shoulder.x, y: shoulder.y + 28)
    }

    private var pheran: some View {
        PheranShape().fill(KW.ink)
            .overlay(alignment: .bottom) { RangeShape(seed: 21, rise: 26).fill(accent).frame(height: 44).offset(y: -8) }
            .overlay(alignment: .bottom) { Rectangle().fill(KW.ink).frame(height: 13) }
            .clipShape(PheranShape())
            .frame(width: 136, height: 94)
            .position(x: 100, y: 168)
    }

    private var head: some View {
        ZStack {
            ear(left: true)
            ear(left: false)
            HeadShape().fill(.white)
                .overlay(spots.clipShape(HeadShape()))
                .overlay(HeadShape().stroke(KW.ink, lineWidth: line))
                .frame(width: 132, height: 106)
            face.offset(x: pose.look * 9, y: -pose.lookUp * 2)
            ChinarLeaf().fill(accent)
                .overlay(ChinarLeaf().stroke(KW.ink, style: StrokeStyle(lineWidth: 3.5, lineJoin: .round)))
                .frame(width: 38, height: 36)
                .rotationEffect(.degrees(24))
                .offset(x: 48 + pose.look * 3, y: -44)
        }
        .frame(width: 200, height: 160)
        .rotationEffect(.degrees(pose.headTilt), anchor: UnitPoint(x: 0.5, y: 0.85))
        .position(x: 100, y: 84)
    }

    private func ear(left: Bool) -> some View {
        Circle().fill(KW.ink)
            .overlay(Circle().fill(.white).padding(12))
            .frame(width: 46, height: 46)
            .offset(x: (left ? -46 : 46) + pose.look * 3, y: -40 - pose.brows * 3)
    }

    /// Round spots, never bars: Sheen is a snow leopard, not a tiger.
    private var spots: some View {
        ZStack {
            ForEach(Array(Self.spotMarks.enumerated()), id: \.offset) { _, mark in
                Capsule().fill(KW.ink)
                    .frame(width: mark.width, height: mark.height)
                    .rotationEffect(.degrees(mark.turn))
                    .offset(x: mark.x + pose.look * 4, y: mark.y)
            }
        }
        .frame(width: 132, height: 106)
    }

    private static let spotMarks: [(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, turn: Double)] = [
        (-24, -34, 11, 10, -20), (-8, -44, 10, 9, 0), (3, -31, 12, 10, 10), (19, -40, 10, 9, 20),
        (-58, 0, 9, 9, 0), (-53, 15, 10, 9, 0), (-57, 28, 8, 8, 0), (58, 0, 9, 9, 0), (53, 15, 10, 9, 0), (57, 28, 8, 8, 0)
    ]

    private var face: some View {
        ZStack {
            eye.offset(x: -25, y: -4)
            eye.offset(x: 25, y: -4)
            brow.rotationEffect(.degrees(-10 * Double(pose.brows))).offset(x: -25, y: -23 - pose.brows * 6)
            brow.rotationEffect(.degrees(10 * Double(pose.brows))).offset(x: 25, y: -23 - pose.brows * 6)
            NoseShape().fill(KW.ink)
                .overlay(NoseShape().stroke(KW.ink, style: StrokeStyle(lineWidth: 3, lineJoin: .round)))
                .frame(width: 15, height: 9).offset(y: 14)
            MouthShape(smile: pose.smile, open: pose.mouthOpen)
                .fill(KW.ink.opacity(pose.mouthOpen > 0.05 ? 1 : 0))
                .overlay(MouthShape(smile: pose.smile, open: pose.mouthOpen).stroke(KW.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)))
                .frame(width: 30, height: 17)
                .offset(y: 30)
        }
    }

    @ViewBuilder private var eye: some View {
        if pose.eyes < 0.2 {
            HappyEyeArc().stroke(KW.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round)).frame(width: 21, height: 9)
        } else {
            Ellipse().fill(KW.ink)
                .overlay { Circle().fill(.white).frame(width: 7, height: 7).offset(x: 3.5 + pose.look, y: -6 - pose.lookUp * 2) }
                .frame(width: 20, height: 26)
                .scaleEffect(x: 1, y: pose.eyes)
                .offset(x: pose.look * 2, y: -pose.lookUp * 3)
        }
    }

    /// Brows only show while they say something.
    private var brow: some View {
        Capsule().fill(KW.ink).frame(width: 15, height: 5).opacity(min(1, Double(abs(pose.brows)) * 3))
    }

    @ViewBuilder
    private var sparkles: some View {
        if pose.sparkle > 0.01 {
            let radius = 62 + pose.sparkle * 48
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) / 8 * 2 * .pi - .pi / 2
                    SparkleShape()
                        .fill(index.isMultiple(of: 2) ? KW.ink : Color.white)
                        .frame(width: 18, height: 18)
                        .scaleEffect(1.2 - pose.sparkle * 0.5)
                        .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius * 0.8)
                }
            }
            .opacity(Double(1.1 - pose.sparkle * 0.6))
            .position(x: 100, y: 110 + pose.lift)
        }
    }

    @ViewBuilder
    private var thoughtBubble: some View {
        if pose.thought > 0.01 {
            ZStack {
                Circle().fill(KW.ink).frame(width: 8, height: 8).offset(x: -18, y: 26)
                Circle().fill(KW.ink).frame(width: 12, height: 12).offset(x: -8, y: 14)
                Capsule().fill(KW.ink).frame(width: 52, height: 30)
                    .overlay(HStack(spacing: 5) { ForEach(0..<3, id: \.self) { _ in Circle().fill(.white).frame(width: 7, height: 7) } })
            }
            .opacity(Double(pose.thought))
            .scaleEffect(0.6 + pose.thought * 0.4, anchor: .bottomLeading)
            .position(x: 168, y: 20 + pose.lift)
        }
    }
}

// MARK: - Shapes

private struct HeadShape: Shape {
    func path(in rect: CGRect) -> Path {
        // A broad, slightly flat-topped leopard head with full cheeks.
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.52),
                      control1: CGPoint(x: rect.minX + w * 0.86, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.22))
        path.addCurve(to: CGPoint(x: rect.minX + w * 0.5, y: rect.maxY),
                      control1: CGPoint(x: rect.maxX, y: rect.minY + h * 0.86), control2: CGPoint(x: rect.minX + w * 0.78, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.52),
                      control1: CGPoint(x: rect.minX + w * 0.22, y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.minY + h * 0.86))
        path.addCurve(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY),
                      control1: CGPoint(x: rect.minX, y: rect.minY + h * 0.22), control2: CGPoint(x: rect.minX + w * 0.14, y: rect.minY))
        return path
    }
}

private struct PheranShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.06))
        path.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.76, y: rect.minY + h * 0.06), control: CGPoint(x: rect.midX, y: rect.minY - h * 0.06))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - h * 0.1), control: CGPoint(x: rect.minX + w * 0.95, y: rect.minY + h * 0.3))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - h * 0.1), control: CGPoint(x: rect.midX, y: rect.maxY + h * 0.08))
        path.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.06), control: CGPoint(x: rect.minX + w * 0.05, y: rect.minY + h * 0.3))
        path.closeSubpath()
        return path
    }
}

private struct SleeveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.minY + rect.height * 0.14))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.minY + rect.height * 0.14), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.08))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 3))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 3), control: CGPoint(x: rect.midX, y: rect.maxY + 3))
        path.closeSubpath()
        return path
    }
}

private struct TailShape: Shape {
    func path(in rect: CGRect) -> Path {
        // A long, thick snow-leopard tail curling up behind the right side.
        var path = Path()
        path.move(to: CGPoint(x: 138, y: 200))
        path.addCurve(to: CGPoint(x: 186, y: 150), control1: CGPoint(x: 176, y: 214), control2: CGPoint(x: 194, y: 184))
        path.addCurve(to: CGPoint(x: 166, y: 112), control1: CGPoint(x: 180, y: 126), control2: CGPoint(x: 160, y: 128))
        return path
    }
}

private struct NoseShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.4))
        path.closeSubpath()
        return path
    }
}

private struct HappyEyeArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.6))
        return path
    }
}

/// Mouth: `smile` bends the lips, `open` drops the jaw (an O when not smiling).
struct MouthShape: Shape {
    var smile: CGFloat
    var open: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(smile, open) }
        set { smile = newValue.first; open = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let corner = rect.height * (0.35 - smile * 0.3)
        let left = CGPoint(x: rect.minX + rect.width * (0.12 + (1 - smile) * open * 0.18), y: rect.minY + corner)
        let right = CGPoint(x: rect.maxX - rect.width * (0.12 + (1 - smile) * open * 0.18), y: rect.minY + corner)
        let upper = rect.minY + rect.height * (0.35 + smile * 0.25) - open * rect.height * 0.25
        let lower = rect.minY + rect.height * (0.35 + smile * 0.45) + open * rect.height * 0.75
        var path = Path()
        path.move(to: left)
        path.addQuadCurve(to: right, control: CGPoint(x: rect.midX, y: upper))
        path.addQuadCurve(to: left, control: CGPoint(x: rect.midX, y: max(lower, upper + 1)))
        path.closeSubpath()
        return path
    }
}
