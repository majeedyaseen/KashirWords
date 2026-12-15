import SwiftUI

enum MascotMood: Equatable {
    case happy
    case excited
    case thinking
    case surprised
    case celebrating
    case encouraging
    case gentle
}

/// Sheen, a small snow sprite in a saffron pheran. Drawn entirely with SwiftUI shapes.
struct SheenMascot: View {
    var mood: MascotMood = .happy
    var size: CGFloat = 168
    var waves: Bool = false
    var accent: Color = KW.saffron

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var celebrateTrigger = 0

    var body: some View {
        let design = mascotArt
            .frame(width: 200, height: 236)
            .scaleEffect(size / 200)
            .frame(width: size, height: size * 1.18)
            .accessibilityLabel(accessibilityName)

        if reduceMotion {
            design
        } else {
            design
                .phaseAnimator([false, true]) { content, phase in
                    content
                        .scaleEffect(x: 1, y: phase ? 0.985 : 1.02, anchor: .bottom)
                        .offset(y: mood == .celebrating && phase ? -8 : 0)
                } animation: { _ in
                    .easeInOut(duration: mood == .celebrating ? 0.45 : 1.7)
                }
                .keyframeAnimator(initialValue: CelebrateHop(), trigger: celebrateTrigger) { content, hop in
                    content.offset(y: hop.y)
                } keyframes: { _ in
                    KeyframeTrack(\.y) {
                        SpringKeyframe(-16, duration: 0.22, spring: .bouncy)
                        SpringKeyframe(0, duration: 0.38, spring: .bouncy)
                    }
                }
                .onAppear {
                    if mood == .celebrating {
                        celebrateTrigger += 1
                    }
                }
                .onChange(of: mood) { _, newMood in
                    if newMood == .celebrating {
                        celebrateTrigger += 1
                    }
                }
        }
    }

    private var accessibilityName: String {
        switch mood {
        case .happy: return "Sheen, smiling"
        case .excited: return "Sheen, excited"
        case .thinking: return "Sheen, thinking"
        case .surprised: return "Sheen, surprised"
        case .celebrating: return "Sheen, celebrating"
        case .encouraging: return "Sheen, encouraging"
        case .gentle: return "Sheen, encouraging another try"
        }
    }

    private var mascotArt: some View {
        ZStack {
            Ellipse()
                .fill(KW.ink.opacity(0.08))
                .frame(width: 120, height: 22)
                .offset(y: 102)

            pheran
            arm(leading: true)
            arm(leading: false)
            head
            ChinarLeaf()
                .fill(
                    LinearGradient(colors: [KW.chinar, Color(red: 0.86, green: 0.36, blue: 0.14)], startPoint: .top, endPoint: .bottom)
                )
                .frame(width: 46, height: 42)
                .rotationEffect(.degrees(-18))
                .offset(x: 8, y: -96)
                .accessibilityHidden(true)
        }
    }

    private var pheran: some View {
        PheranShape()
            .fill(
                LinearGradient(colors: [accent, accent.opacity(0.82)], startPoint: .top, endPoint: .bottom)
            )
            .frame(width: 148, height: 118)
            .overlay(
                PheranShape()
                    .stroke(Color.white.opacity(0.35), lineWidth: 3)
            )
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(KW.gold.opacity(0.9))
                    .frame(width: 54, height: 8)
                    .offset(y: -16)
            }
            .offset(y: 48)
    }

    private func arm(leading: Bool) -> some View {
        let wavingArm = !leading && (waves || mood == .celebrating || mood == .excited)
        return Capsule()
            .fill(accent)
            .frame(width: 18, height: 58)
            .overlay(alignment: .bottom) {
                Circle()
                    .fill(Color(red: 0.98, green: 0.95, blue: 0.92))
                    .frame(width: 20, height: 20)
                    .offset(y: 6)
            }
            .modifier(WaveArm(active: wavingArm && !reduceMotion, base: armAngle(leading: leading)))
            .offset(x: leading ? -62 : 62, y: 36)
    }

    private func armAngle(leading: Bool) -> Double {
        if !leading && (waves || mood == .celebrating || mood == .excited) {
            return mood == .celebrating ? 36 : 28
        }
        return leading ? 16 : -12
    }

    private var head: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [Color.white, Color(red: 0.90, green: 0.95, blue: 0.98)], center: .topLeading, startRadius: 4, endRadius: 90)
                )
                .frame(width: 112, height: 112)
                .overlay(Circle().stroke(Color.white, lineWidth: 4))
            cheeks
            eyes
            mouth
        }
        .offset(y: mood == .thinking ? -6 : (mood == .gentle ? 4 : 0))
        .rotationEffect(.degrees(mood == .thinking ? -8 : (mood == .encouraging ? 6 : 0)))
    }

    private var cheeks: some View {
        HStack(spacing: 48) {
            Circle().fill(Color(red: 0.98, green: 0.62, blue: 0.58).opacity(0.85)).frame(width: 16, height: 12)
            Circle().fill(Color(red: 0.98, green: 0.62, blue: 0.58).opacity(0.85)).frame(width: 16, height: 12)
        }
        .offset(y: 16)
    }

    private var eyes: some View {
        HStack(spacing: 22) {
            eye
            eye
        }
        .offset(x: pupilShift, y: -8)
        .scaleEffect(mood == .surprised ? 1.16 : 1)
    }

    private var eye: some View {
        ZStack {
            if mood == .celebrating {
                HappyEye()
            } else {
                Circle()
                    .fill(KW.ink)
                    .frame(width: 14, height: 14)
                    .overlay(alignment: .topLeading) {
                        Circle().fill(Color.white).frame(width: 5, height: 5).offset(x: 2, y: 2)
                    }
                    .mask(
                        RoundedRectangle(cornerRadius: 8)
                            .frame(width: 16, height: mood == .gentle ? 11 : 16)
                    )
                    .phaseAnimator(reduceMotion ? [false] : [false, false, false, true]) { content, closed in
                        content.scaleEffect(y: closed ? 0.08 : 1, anchor: .center)
                    } animation: { closed in
                        closed ? .easeIn(duration: 0.08) : .easeOut(duration: 0.14)
                    }
            }
        }
        .frame(width: 18, height: 18)
    }

    private var pupilShift: CGFloat {
        switch mood {
        case .thinking: return -6
        case .surprised: return 0
        default: return 0
        }
    }

    @ViewBuilder
    private var mouth: some View {
        switch mood {
        case .surprised:
            Circle()
                .stroke(KW.ink, lineWidth: 3)
                .frame(width: 16, height: 16)
                .offset(y: 24)
        case .gentle:
            Smile(curve: 0.25)
                .stroke(KW.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 28, height: 12)
                .offset(y: 28)
        case .thinking:
            Capsule()
                .fill(KW.ink)
                .frame(width: 16, height: 4)
                .offset(x: 4, y: 26)
        case .excited, .celebrating:
            Smile(curve: 1)
                .stroke(KW.ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .frame(width: 36, height: 18)
                .background(
                    Smile(curve: 1)
                        .fill(Color(red: 0.93, green: 0.45, blue: 0.42))
                        .frame(width: 36, height: 18)
                        .offset(y: 2)
                )
                .offset(y: 24)
        case .encouraging, .happy:
            Smile(curve: 0.7)
                .stroke(KW.ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .frame(width: 34, height: 14)
                .offset(y: 26)
        }
    }
}

private struct CelebrateHop {
    var y: CGFloat = 0
}

private struct WaveArm: ViewModifier {
    var active: Bool
    var base: Double

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { view, phase in
                view.rotationEffect(.degrees(phase ? base + 18 : base - 20), anchor: .top)
            } animation: { _ in
                .easeInOut(duration: 0.42)
            }
        } else {
            content.rotationEffect(.degrees(base), anchor: .top)
        }
    }
}

struct HappyEye: View {
    var body: some View {
        Smile(curve: 0.8)
            .stroke(KW.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .frame(width: 16, height: 8)
    }
}

struct Smile: Shape {
    var curve: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 2))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + 2),
            control: CGPoint(x: rect.midX, y: rect.maxY * curve)
        )
        return path
    }
}

struct PheranShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let neck = rect.width * 0.34
        path.move(to: CGPoint(x: rect.midX - neck / 2, y: rect.minY + 8))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX + neck / 2, y: rect.minY + 8),
            control: CGPoint(x: rect.midX, y: rect.minY - 6)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - 6, y: rect.maxY - 8),
            control: CGPoint(x: rect.maxX, y: rect.midY)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + 6, y: rect.maxY - 8),
            control: CGPoint(x: rect.midX, y: rect.maxY + 10)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.midX - neck / 2, y: rect.minY + 8),
            control: CGPoint(x: rect.minX, y: rect.midY)
        )
        path.closeSubpath()
        return path
    }
}

struct ChinarLeaf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: w * 0.5, y: h * 0.96))
        path.addQuadCurve(to: CGPoint(x: w * 0.18, y: h * 0.62), control: CGPoint(x: w * 0.22, y: h * 0.9))
        path.addQuadCurve(to: CGPoint(x: w * 0.08, y: h * 0.38), control: CGPoint(x: w * 0.0, y: h * 0.55))
        path.addQuadCurve(to: CGPoint(x: w * 0.28, y: h * 0.34), control: CGPoint(x: w * 0.12, y: h * 0.22))
        path.addQuadCurve(to: CGPoint(x: w * 0.32, y: h * 0.06), control: CGPoint(x: w * 0.18, y: h * 0.08))
        path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.28), control: CGPoint(x: w * 0.42, y: h * 0.02))
        path.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.06), control: CGPoint(x: w * 0.58, y: h * 0.02))
        path.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.34), control: CGPoint(x: w * 0.82, y: h * 0.08))
        path.addQuadCurve(to: CGPoint(x: w * 0.92, y: h * 0.38), control: CGPoint(x: w * 0.88, y: h * 0.22))
        path.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.62), control: CGPoint(x: w * 1.0, y: h * 0.55))
        path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.96), control: CGPoint(x: w * 0.78, y: h * 0.9))
        path.closeSubpath()
        return path
    }
}
