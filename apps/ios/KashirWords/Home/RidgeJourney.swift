import SwiftUI

/// The journey as a range of colour: every unit is a mountain, its lessons are rows on it.
struct RidgeJourney: View {
    var units: [PathUnit]
    var wordsById: [UUID: LexiconWord]
    var showsPlusBadge = false
    /// The unit Sheen stands on, marking where the learner is.
    var companionUnit: UUID?
    var companion: SheenMascot?
    var onPlay: (PathLesson) -> Void

    var body: some View {
        VStack(spacing: -RidgeUnit.rise) {
            ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                RidgeUnit(unit: unit, index: index, previousTitle: index > 0 ? units[index - 1].title : nil,
                          isLast: index == units.count - 1, wordsById: wordsById, showsPlusBadge: showsPlusBadge,
                          companion: unit.id == companionUnit ? companion : nil, onPlay: onPlay)
                    .id(unit.id)
            }
        }
    }
}

private struct RidgeUnit: View {
    static let rise: CGFloat = 72

    var unit: PathUnit
    var index: Int
    var previousTitle: String?
    var isLast: Bool
    var wordsById: [UUID: LexiconWord]
    var showsPlusBadge: Bool
    var companion: SheenMascot?
    var onPlay: (PathLesson) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var explained: UUID?

    private var kind: EnvironmentKind { unit.environment(index: index) }
    private var theme: BlockTheme { BlockTheme(kind) }

    private var picture: LexiconWord? {
        unit.lessons.flatMap(\.lesson.wordIds).lazy.compactMap { wordsById[$0] }.first { $0.visual != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KWSpace.l) {
            HStack(alignment: .center, spacing: KWSpace.m) {
                VStack(alignment: .leading, spacing: 2) {
                    HeroText(unit.title, size: 38)
                    Text(kind.title).font(KWType.bodyStrong)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(unit.title), \(kind.title)")
                .accessibilityValue(unit.isUnlocked ? "" : "Locked. \(unitReason)")
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if unit.isUnlocked {
                    if let companion, !typeSize.isAccessibilitySize {
                        // Sheen stands on the first lesson row.
                        companion.padding(.bottom, -KWSpace.l - 6).padding(.top, -KWSpace.xl)
                    } else if let picture, !typeSize.isAccessibilitySize {
                        WordIllustration(word: picture, size: 84).accessibilityHidden(true)
                    }
                } else {
                    LockGlyph().fill(KW.ink).frame(width: 26, height: 30).accessibilityHidden(true)
                }
            }
            if unit.isUnlocked {
                VStack(spacing: KWSpace.s) {
                    ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { position, lesson in
                        row(lesson, position: position)
                    }
                }
                .transition(.opacity)
            }
        }
        .foregroundStyle(KW.ink)
        .padding(.horizontal, 20)
        .padding(.top, Self.rise + KWSpace.s)
        .padding(.bottom, Self.rise + (isLast ? 130 : KWSpace.xl))
        .background { RangeShape(seed: theme.seed, rise: Self.rise).fill(theme.ground) }
        .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85), value: unit.isUnlocked)
    }

    private func row(_ lesson: PathLesson, position: Int) -> some View {
        let state = lesson.mapState
        let current = state == .available || state == .inProgress
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if state == .locked {
                    withAnimation(reduceMotion ? nil : KW.gentle) { explained = explained == lesson.id ? nil : lesson.id }
                } else {
                    onPlay(lesson)
                }
            } label: {
                HStack(spacing: KWSpace.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lesson.lesson.title).font(KWType.title).multilineTextAlignment(.leading)
                        Text(current ? "\(state.statusText) · \(lesson.lesson.wordIds.count) words" : "\(lesson.lesson.wordIds.count) words")
                            .font(KWType.label)
                    }
                    Spacer(minLength: 0)
                    status(state, stars: lesson.stars)
                }
                .foregroundStyle(current ? KW.cream : KW.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, KWSpace.m)
                .frame(maxWidth: .infinity, minHeight: 72)
                .contentShape(Rectangle())
            }
            .buttonStyle(ChoicePressStyle())
            .accessibilityLabel(LessonMarker.accessibilityLabel(for: lesson))
            .accessibilityHint(state == .locked ? "Explains how to open it" : "Starts the lesson")
            .accessibilityIdentifier("lesson-marker")
            if explained == lesson.id {
                Text(reason(position)).font(KWType.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18).padding(.bottom, KWSpace.l)
            }
        }
        .background { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(current ? AnyShapeStyle(KW.ink) : AnyShapeStyle(Color.white.opacity(0.42))) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    @ViewBuilder private func status(_ state: LessonMapState, stars: Int) -> some View {
        switch state {
        case .locked: LockGlyph().fill(KW.ink).frame(width: 20, height: 23)
        case .available, .inProgress:
            PlayGlyph().fill(KW.ink).frame(width: 15, height: 17).offset(x: 1)
                .frame(width: 44, height: 44).background(theme.ground, in: Circle())
        case .completed, .perfect:
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { StarShape().fill(KW.ink.opacity($0 < stars ? 1 : 0.2)).frame(width: 19, height: 19) }
            }
        }
    }

    private var unitReason: String { previousTitle.map { "Finish \($0) to open it." } ?? "This opens a little later." }

    private func reason(_ position: Int) -> String {
        if unit.lessons[position].availability == .lockedEntitlement {
            return showsPlusBadge ? "Part of Kashir Plus." : "This lesson isn’t open yet."
        }
        if position > 0 { return "Finish “\(unit.lessons[position - 1].lesson.title)” to open this one." }
        return unitReason
    }
}
