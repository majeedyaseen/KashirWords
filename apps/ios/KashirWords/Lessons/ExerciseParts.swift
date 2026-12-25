import SwiftUI

/// Shows one face of a word. A recording is shown as a speaker; playing it is up to the caller.
struct WordFaceView: View {
    var word: LexiconWord
    var face: WordFace
    var pictureSize: CGFloat = 84
    var font: Font = KWType.title

    var body: some View {
        switch face {
        case .picture:
            WordIllustration(word: word, size: pictureSize)
        case .audio:
            Image(systemName: "speaker.wave.2.fill").font(.title2.weight(.bold)).foregroundStyle(KW.pine)
        case .written, .translation:
            let text = word.text(for: face) ?? ""
            Text(text)
                .font(font)
                .foregroundStyle(face == .translation ? KW.ink : KW.pineDeep)
                .multilineTextAlignment(.center)
                // One line per word at most, so a long word shrinks instead of breaking.
                .lineLimit(min(text.split(separator: " ").count, 3))
                .minimumScaleFactor(0.5)
        }
    }
}

extension WordFace {
    /// What VoiceOver says for this face. A picture is described in English, which is what a
    /// sighted learner sees in it; a recording is never spelled out.
    func spoken(_ word: LexiconWord, position: Int) -> String {
        switch self {
        case .picture: return "Picture of \(word.english)"
        case .audio: return "Recording \(position)"
        case .written, .translation: return word.text(for: self) ?? ""
        }
    }
}

enum CardTone: Equatable {
    case plain, selected, correct, wrong, faded

    var fill: [Color] {
        switch self {
        case .plain, .faded: return [Color(red: 1, green: 0.99, blue: 0.96), Color(red: 0.99, green: 0.95, blue: 0.88)]
        case .selected: return [Color(red: 1, green: 0.97, blue: 0.86), Color(red: 1, green: 0.91, blue: 0.68)]
        case .correct: return [Color(red: 0.93, green: 0.98, blue: 0.92), KW.moss]
        case .wrong: return [Color(red: 1, green: 0.95, blue: 0.92), KW.blush]
        }
    }

    var edge: Color {
        switch self {
        case .plain, .faded: return Color(red: 0.86, green: 0.76, blue: 0.62)
        case .selected: return KW.saffron
        case .correct: return KW.pine
        case .wrong: return KW.chinar.opacity(0.6)
        }
    }
}

/// Handmade-paper tile with a thick lower edge, the shared surface of every lesson card.
struct CardSurface: View {
    var tone: CardTone = .plain
    var radius: CGFloat = 20

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(tone.edge).offset(y: 4)
            shape.fill(LinearGradient(colors: tone.fill, startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(tone.edge, lineWidth: tone == .plain || tone == .faded ? 1 : 2.5)
        }
        .shadow(color: KW.ink.opacity(0.12), radius: 6, y: 5)
    }
}

/// Back of memory and discovery cards: walnut with a gold chinar leaf.
struct CardBack: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ZStack {
            shape.fill(KW.walnutDeep).offset(y: 4)
            shape.fill(LinearGradient(colors: [KW.lake, KW.lakeDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(KW.gold.opacity(0.75), style: StrokeStyle(lineWidth: 1.4, dash: [5, 3])).padding(7)
            ChinarLeaf().fill(LinearGradient(colors: [KW.gold, KW.saffron], startPoint: .top, endPoint: .bottom)).frame(width: 38, height: 34)
        }
        .shadow(color: KW.ink.opacity(0.15), radius: 6, y: 5)
    }
}

/// A two-sided card. Turning it swaps sides at the halfway point, with a small lift.
/// With Reduce Motion the sides cross-fade instead.
struct FlipCard<Front: View, Back: View>: View {
    var flipped: Bool
    @ViewBuilder var front: Front
    @ViewBuilder var back: Back
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            ZStack {
                if flipped { back.transition(.opacity) } else { front.transition(.opacity) }
            }
        } else {
            ZStack {
                front.modifier(FlipSide(angle: flipped ? 180 : 0, isBack: false))
                back.modifier(FlipSide(angle: flipped ? 180 : 0, isBack: true))
            }
        }
    }
}

private struct FlipSide: ViewModifier, Animatable {
    var angle: Double
    var isBack: Bool

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        // The unseen side is not in the tree at all. Hiding it with opacity still left its text,
        // which can be the answer, readable by assistive technologies.
        if (angle < 90) != isBack {
            content
                .rotation3DEffect(.degrees(isBack ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .scaleEffect(1 + 0.08 * sin(angle * .pi / 180))
                .transition(.identity)
        }
    }
}

/// Gold thread sewn around a card, then a few sparkles: the mark of a right answer.
struct GoldThread: View {
    var shown: Bool
    var radius: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius - 4, style: .continuous)
                .inset(by: 6)
                .trim(from: 0, to: shown ? 1 : 0)
                .stroke(KW.goldDeep, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [7, 4]))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.6).delay(0.12), value: shown)
            GeometryReader { geo in
                ForEach(0..<4, id: \.self) { index in
                    let left = index % 2 == 0, top = index < 2
                    SparkleShape()
                        .fill(KW.gold)
                        .frame(width: index % 3 == 0 ? 20 : 14, height: index % 3 == 0 ? 20 : 14)
                        .scaleEffect(shown ? 1 : 0.01)
                        .position(x: left ? 4 : geo.size.width - 4, y: top ? 4 : geo.size.height - 2)
                        .animation(reduceMotion ? nil : KW.bouncy.delay(0.45 + Double(index) * 0.07), value: shown)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Right answer: dip, leap, settle. Wrong answer: a small shake of the head.
struct AnswerMotion: ViewModifier {
    enum Kind { case none, right, wrong }
    var kind: Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Pose { var scale = 1.0, lift = 0.0, sway = 0.0 }

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: Pose(), trigger: kind) { view, pose in
                view.scaleEffect(pose.scale).offset(x: pose.sway, y: pose.lift)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(kind == .right ? 0.92 : 1, duration: 0.12)
                    SpringKeyframe(kind == .right ? 1.07 : 1, duration: 0.24, spring: .bouncy)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(kind == .right ? 3 : 0, duration: 0.12)
                    CubicKeyframe(kind == .right ? -12 : 0, duration: 0.2)
                    SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                }
                KeyframeTrack(\.sway) {
                    CubicKeyframe(kind == .wrong ? -6 : 0, duration: 0.09)
                    CubicKeyframe(kind == .wrong ? 6 : 0, duration: 0.12)
                    CubicKeyframe(kind == .wrong ? -3 : 0, duration: 0.11)
                    CubicKeyframe(0, duration: 0.12)
                }
            }
        }
    }
}

/// Plays a word's recording, with an optional limit on replays while the question is open.
struct ListenButton: View {
    var word: LexiconWord
    var audio: WordAudioPlayer.State
    var replaysLeft: Int?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: audio == .unavailable ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.title3.weight(.bold))
                if audio == .unavailable {
                    Text("Try again").font(KWType.label)
                } else {
                    AudioBars(playing: audio == .playing)
                }
                if let replaysLeft { Text("\(replaysLeft)").font(KWType.counter) }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 26)
            .frame(minHeight: 64)
            .background {
                Capsule().fill(KW.pineDeep).offset(y: 4)
                Capsule().fill(LinearGradient(colors: [Color(red: 0.12, green: 0.45, blue: 0.38), KW.pine], startPoint: .top, endPoint: .bottom))
            }
        }
        .buttonStyle(ChoicePressStyle())
        .disabled(replaysLeft == 0)
        .opacity(replaysLeft == 0 ? 0.55 : 1)
        .accessibilityLabel("Play the Kashmiri word")
        .accessibilityValue(audio == .unavailable ? "The recording did not play" : replaysLeft.map { "\($0) replays left" } ?? "")
        .accessibilityIdentifier("listen")
    }
}
