import SwiftUI

/// Shows one face of a word. A recording is shown as a speaker; playing it is up to the caller.
struct WordFaceView: View {
    var word: LexiconWord
    var face: WordFace
    var pictureSize: CGFloat = 84
    var font: Font = KWType.word

    var body: some View {
        switch face {
        case .picture:
            WordIllustration(word: word, size: pictureSize)
        case .audio:
            Image(systemName: "speaker.wave.2.fill").font(.title2.weight(.bold)).foregroundStyle(KW.ink)
        case .written, .translation:
            let text = word.text(for: face) ?? ""
            Text(text)
                .font(font)
                .foregroundStyle(KW.ink)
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

    var fill: Color {
        switch self {
        case .plain, .faded: return .white
        case .selected: return Color(kwHex: "FFE08A")
        case .correct: return Color(kwHex: "C9F7C5")
        case .wrong: return Color(kwHex: "FFD9D2")
        }
    }
}

/// The flat tile every answer sits on.
struct CardSurface: View {
    var tone: CardTone = .plain
    var radius: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tone.fill)
    }
}

/// Back of a memory card: ink, with the place's own ridge.
struct CardBack: View {
    @Environment(\.blockTheme) private var theme

    var body: some View {
        KW.ink
            .overlay(alignment: .bottom) { RangeShape(seed: theme.seed, rise: 30).fill(KW.cream.opacity(0.16)).frame(height: 56) }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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

/// An ink line drawn around the right answer.
struct GoldThread: View {
    var shown: Bool
    var radius: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: radius - 2, style: .continuous)
            .inset(by: 2)
            .trim(from: 0, to: shown ? 1 : 0)
            .stroke(KW.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: shown)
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
            .padding(.horizontal, 32)
            .frame(minHeight: 76)
            .background(KW.ink, in: Capsule())
        }
        .buttonStyle(ChoicePressStyle())
        .disabled(replaysLeft == 0)
        .opacity(replaysLeft == 0 ? 0.55 : 1)
        .accessibilityLabel("Play the Kashmiri word")
        .accessibilityValue(audio == .unavailable ? "The recording did not play" : replaysLeft.map { "\($0) replays left" } ?? "")
        .accessibilityIdentifier("listen")
    }
}
