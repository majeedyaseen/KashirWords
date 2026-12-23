import SwiftUI

/// Earlier call sites describe a mood; each maps onto one of the nine choreographed states.
enum MascotMood: Equatable {
    case happy, excited, thinking, surprised, celebrating, encouraging, gentle
}

/// Sheen, a snow-leopard cub in a saffron pheran with a chinar leaf tucked behind one ear.
/// Drawn and animated natively: shapes, paths and gradients on a small rig, posed by
/// `MascotState.timeline` (anticipation, action, follow-through, settle) plus blinking.
struct SheenMascot: View {
    var state: MascotState
    var size: CGFloat = 168
    var accent: Color = KW.saffron

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    @State private var visible = true

    init(state: MascotState, size: CGFloat = 168, accent: Color = KW.saffron) {
        self.state = state
        self.size = size
        self.accent = accent
    }

    /// Compatibility with mood-based call sites.
    init(mood: MascotMood = .happy, size: CGFloat = 168, waves: Bool = false, accent: Color = KW.saffron) {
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
                SheenRig(pose: state.timeline.stillPose, accent: accent)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !visible)) { context in
                    let elapsed = context.date.timeIntervalSince(started)
                    let blink = MascotBlink.openness(at: context.date.timeIntervalSinceReferenceDate)
                    SheenRig(pose: state.timeline.pose(at: elapsed).with { $0.eyes *= blink }, accent: accent)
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

/// The drawing, in a 200 × 240 rig space. Ground at y = 226.
struct SheenRig: View {
    var pose: MascotPose
    var accent: Color

    private let groundY: CGFloat = 226

    var body: some View {
        ZStack(alignment: .topLeading) {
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
        .frame(width: 200, height: 240, alignment: .topLeading)
    }

    // MARK: Parts

    private var shadow: some View {
        let height = max(0, -pose.lift)
        return Ellipse()
            .fill(KW.ink.opacity(0.16 * (1 - min(height / 90, 0.7))))
            .frame(width: 112 * (1 - min(height / 160, 0.4)), height: 16)
            .position(x: 100, y: groundY + 2)
    }

    private var tail: some View {
        let path = TailShape()
        return ZStack {
            path.stroke(KW.leopardShade, style: StrokeStyle(lineWidth: 21, lineCap: .round))
            path.stroke(KW.leopard, style: StrokeStyle(lineWidth: 17, lineCap: .round))
            path.stroke(KW.rosette.opacity(0.75), style: StrokeStyle(lineWidth: 17, lineCap: .butt, dash: [5, 13], dashPhase: 2))
            path.trim(from: 0.9, to: 1).stroke(KW.rosette, style: StrokeStyle(lineWidth: 17, lineCap: .round))
        }
        .frame(width: 200, height: 240)
        .rotationEffect(.degrees(pose.tail), anchor: UnitPoint(x: 138 / 200, y: 196 / 240))
    }

    private var feet: some View {
        ZStack(alignment: .topLeading) {
            foot.position(x: 80, y: 216 - pose.leftFoot)
            foot.position(x: 120, y: 216 - pose.rightFoot)
        }
        .frame(width: 200, height: 240)
    }

    private var foot: some View {
        Ellipse()
            .fill(LinearGradient(colors: [KW.leopard, KW.leopardShade], startPoint: .top, endPoint: .bottom))
            .frame(width: 36, height: 22)
            .overlay(
                HStack(spacing: 5) {
                    ForEach(0..<2, id: \.self) { _ in Capsule().fill(KW.leopardShade).frame(width: 1.5, height: 6) }
                }
                .offset(y: 4)
            )
    }

    /// Hanging arms sit over the pheran; raised or crossed ones pass in front of the head.
    private func armLayer(_ angle: Double) -> Double { angle < 0 || angle > 75 ? 3 : 1.5 }

    private func arm(left: Bool) -> some View {
        let shoulder = CGPoint(x: left ? 58 : 142, y: 138)
        let angle = left ? pose.leftArm : -pose.rightArm
        return ZStack(alignment: .top) {
            Circle()
                .fill(KW.leopard)
                .overlay(Circle().stroke(KW.leopardShade, lineWidth: 1.5))
                .frame(width: 25, height: 25)
                .offset(y: 45)
            SleeveShape()
                .fill(LinearGradient(colors: [accent, KW.saffronDeep.opacity(0.92)], startPoint: .top, endPoint: .bottom))
                .overlay(SleeveShape().stroke(Color.black.opacity(0.16), lineWidth: 1.2))
                .overlay(alignment: .bottom) { Capsule().fill(KW.gold).frame(width: 27, height: 3.5).offset(y: -4) }
                .frame(width: 32, height: 54)
        }
        .frame(width: 32, height: 72, alignment: .top)
        .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.12))
        .position(x: shoulder.x, y: shoulder.y + 28)
    }

    private var pheran: some View {
        ZStack {
            PheranShape()
                .fill(LinearGradient(colors: [accent, KW.saffronDeep.opacity(0.95)], startPoint: .top, endPoint: .bottom))
            // Tilla (gold thread) embroidery: neckline, placket, hem.
            PheranNeckline().stroke(KW.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            VStack(spacing: 9) {
                ForEach(0..<3, id: \.self) { _ in
                    SparkleShape().fill(KW.gold).frame(width: 7, height: 7)
                }
            }
            .offset(y: 4)
            HemPattern().fill(KW.gold.opacity(0.9))
            PheranShape().stroke(KW.saffronDeep.opacity(0.35), lineWidth: 1.5)
        }
        .frame(width: 132, height: 92)
        .position(x: 100, y: 168)
    }

    private var head: some View {
        ZStack {
            ear(left: true)
            ear(left: false)
            HeadShape()
                .fill(RadialGradient(colors: [Color.white, KW.leopard, KW.leopardShade], center: UnitPoint(x: 0.45, y: 0.3), startRadius: 4, endRadius: 80))
                .overlay(rosettes.clipShape(HeadShape()))
                .overlay(HeadShape().stroke(KW.leopardShade, lineWidth: 1.5))
                .frame(width: 128, height: 108)
            face.offset(x: pose.look * 9, y: -pose.lookUp * 2)
            ChinarLeaf()
                .fill(LinearGradient(colors: [KW.chinar, Color(red: 0.92, green: 0.42, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                .overlay(ChinarLeaf().stroke(Color(red: 0.48, green: 0.13, blue: 0.09), lineWidth: 0.8))
                .frame(width: 34, height: 32)
                .rotationEffect(.degrees(24))
                .offset(x: 46 + pose.look * 3, y: -44)
        }
        .frame(width: 200, height: 160)
        .rotationEffect(.degrees(pose.headTilt), anchor: UnitPoint(x: 0.5, y: 0.85))
        .position(x: 100, y: 84)
    }

    private func ear(left: Bool) -> some View {
        Circle()
            .fill(LinearGradient(colors: [KW.leopardShade, KW.leopard], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().inset(by: 7).fill(KW.blush))
            .overlay(Circle().stroke(KW.rosette.opacity(0.55), lineWidth: 2))
            .frame(width: 38, height: 38)
            .offset(x: (left ? -45 : 45) + pose.look * 3, y: -42 - pose.brows * 3)
    }

    private var rosettes: some View {
        ZStack {
            ForEach(Array(Self.rosetteSpots.enumerated()), id: \.offset) { _, spot in
                Circle()
                    .trim(from: 0.05, to: 0.8)
                    .stroke(KW.rosette.opacity(0.55), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .frame(width: spot.size, height: spot.size)
                    .rotationEffect(.degrees(spot.turn))
                    .offset(x: spot.x + pose.look * 4, y: spot.y)
            }
        }
        .frame(width: 128, height: 108)
    }

    private static let rosetteSpots: [(x: CGFloat, y: CGFloat, size: CGFloat, turn: Double)] = [
        (-30, -38, 10, 20), (-12, -44, 8, 140), (8, -42, 9, 260), (28, -36, 10, 80),
        (-52, -8, 9, 200), (50, -10, 9, 320), (-48, 22, 7, 40), (46, 22, 7, 170)
    ]

    private var face: some View {
        ZStack {
            eye.offset(x: -24, y: -6)
            eye.offset(x: 24, y: -6)
            brow.offset(x: -24, y: -26 - pose.brows * 6).rotationEffect(.degrees(-8 * Double(pose.brows)))
            brow.offset(x: 24, y: -26 - pose.brows * 6).rotationEffect(.degrees(8 * Double(pose.brows)))
            Circle().fill(KW.tulip.opacity(0.22)).frame(width: 18, height: 12).offset(x: -40, y: 16)
            Circle().fill(KW.tulip.opacity(0.22)).frame(width: 18, height: 12).offset(x: 40, y: 16)
            Ellipse().fill(Color.white).frame(width: 50, height: 32).offset(y: 22)
            Whiskers().stroke(KW.stone.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, lineCap: .round)).frame(width: 112, height: 18).offset(y: 21)
            NoseShape().fill(Color(red: 0.78, green: 0.47, blue: 0.47)).frame(width: 14, height: 10).offset(y: 12)
            MouthShape(smile: pose.smile, open: pose.mouthOpen)
                .fill(Color(red: 0.55, green: 0.18, blue: 0.2).opacity(pose.mouthOpen > 0.05 ? 1 : 0))
                .overlay(MouthShape(smile: pose.smile, open: pose.mouthOpen).stroke(KW.rosette, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)))
                .frame(width: 26, height: 16)
                .offset(y: 26)
        }
    }

    private var eye: some View {
        let open = max(pose.eyes, 0.06)
        return ZStack {
            Ellipse().fill(Color(red: 0.13, green: 0.12, blue: 0.15))
            // Sea-green iris glowing in the lower half, as snow leopards have.
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.34, blue: 0.34).opacity(0), Color(red: 0.42, green: 0.74, blue: 0.68)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom))
                .padding(2.5)
            Ellipse().fill(Color(red: 0.08, green: 0.07, blue: 0.1)).frame(width: 11, height: 14)
            Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 4, y: -6)
            Circle().fill(Color.white.opacity(0.75)).frame(width: 3.5, height: 3.5).offset(x: -4, y: 6)
        }
        .frame(width: 24, height: 29)
        .offset(x: pose.look * 2, y: -pose.lookUp * 3)
        .scaleEffect(x: 1, y: open, anchor: .center)
        .opacity(pose.eyes < 0.2 ? 0 : 1)
        .overlay {
            if pose.eyes < 0.2 {
                HappyEyeArc().stroke(KW.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round)).frame(width: 20, height: 9)
            }
        }
    }

    private var brow: some View {
        Capsule().fill(KW.rosette.opacity(0.8)).frame(width: 12, height: 3)
    }

    @ViewBuilder
    private var sparkles: some View {
        if pose.sparkle > 0.01 {
            let radius = 56 + pose.sparkle * 54
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) / 8 * 2 * .pi - .pi / 2
                    SparkleShape()
                        .fill(index.isMultiple(of: 2) ? KW.gold : Color.white)
                        .frame(width: 14, height: 14)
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
                Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: -18, y: 26)
                Circle().fill(Color.white).frame(width: 13, height: 13).offset(x: -8, y: 12)
                Capsule().fill(Color.white).frame(width: 48, height: 30)
                    .overlay(HStack(spacing: 5) { ForEach(0..<3, id: \.self) { _ in Circle().fill(KW.stoneDeep).frame(width: 6, height: 6) } })
            }
            .shadow(color: KW.ink.opacity(0.12), radius: 4, y: 2)
            .opacity(Double(pose.thought))
            .scaleEffect(0.6 + pose.thought * 0.4, anchor: .bottomLeading)
            .position(x: 168, y: 24 + pose.lift)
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

private struct Whiskers: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for side in [CGFloat(-1), 1] {
            for row in 0..<2 {
                let y = rect.minY + rect.height * (0.25 + 0.45 * CGFloat(row))
                path.move(to: CGPoint(x: rect.midX + side * rect.width * 0.24, y: y))
                path.addLine(to: CGPoint(x: rect.midX + side * rect.width * 0.46, y: y + CGFloat(row) * 5 - 3))
            }
        }
        return path
    }
}

private struct PheranNeckline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.04))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.66, y: rect.minY + rect.height * 0.04),
                          control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.3))
        return path
    }
}

private struct HemPattern: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let y = rect.maxY - rect.height * 0.15
        let count = 9
        for index in 0..<count {
            let x = rect.minX + rect.width * (0.1 + 0.8 * CGFloat(index) / CGFloat(count - 1))
            let dip = sin(CGFloat(index) / CGFloat(count - 1) * .pi) * rect.height * 0.08
            path.move(to: CGPoint(x: x, y: y + dip - 3))
            path.addLine(to: CGPoint(x: x + 3, y: y + dip + 2))
            path.addLine(to: CGPoint(x: x - 3, y: y + dip + 2))
            path.closeSubpath()
        }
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
