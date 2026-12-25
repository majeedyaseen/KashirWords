import SwiftUI

// MARK: - Choice (picture, listening, word recognition, quick and review questions)

struct ChoiceExerciseView: View {
    @ObservedObject var model: LessonPlayModel
    var question: ChoiceQuestion
    var audio: WordAudioPlayer.State
    var replaysLeft: Int?
    var play: (LexiconWord) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var pictures: Bool { question.answer == .picture }

    var body: some View {
        VStack(spacing: KWSpace.xl) {
            prompt
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: KWSpace.m), count: columnCount), spacing: KWSpace.l) {
                ForEach(Array(question.choices.enumerated()), id: \.element.id) { offset, word in
                    // Once answered, a list folds down to the learner's choice and the right one.
                    if pictures || !model.settled || word.id == question.word.id || word.id == model.selectedId {
                        choice(word, position: offset + 1)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
            }
        }
    }

    private var columnCount: Int {
        if typeSize.isAccessibilitySize { return pictures ? 2 : 1 }
        if pictures { return question.choices.count == 3 || question.choices.count > 4 ? 3 : 2 }
        return question.choices.count > 4 ? 2 : 1
    }

    @ViewBuilder private var prompt: some View {
        switch question.prompt {
        case .audio:
            ListenButton(word: question.word, audio: audio, replaysLeft: model.settled ? nil : replaysLeft) { play(question.word) }
                .padding(.vertical, KWSpace.l)
        case .picture:
            WordIllustration(word: question.word, size: 150)
                .padding(.top, KWSpace.xs)
        case .written, .translation:
            WordFaceView(word: question.word, face: question.prompt, font: KWType.display)
                .padding(.horizontal, KWSpace.xl)
                .padding(.vertical, KWSpace.l)
                .frame(maxWidth: .infinity)
                .background { PaperPanel() }
                .accessibilityIdentifier("prompt")
        }
    }

    private func choice(_ word: LexiconWord, position: Int) -> some View {
        let right = model.settled && word.id == question.word.id
        let wrong = model.settled && word.id == model.selectedId && !right
        let tone: CardTone = right ? .correct : wrong ? .wrong : model.settled ? .faded : .plain
        let height: CGFloat = pictures ? 148 : 70
        return Button { model.choose(word.id) } label: {
            // The right card turns over to show the word's other side.
            FlipCard(flipped: right) {
                face(question.answer, word, tone: tone, height: height)
            } back: {
                if pictures {
                    face(.written(nil), word, tone: tone, height: height)
                } else {
                    answerWithPicture(word, tone: tone, height: height)
                }
            }
            .overlay { GoldThread(shown: right) }
        }
        .id(word.id)
        .buttonStyle(ChoicePressStyle())
        // Directly on the button: a wrapping element would leave the button's own node, with the
        // text of both card sides, in the tree.
        .accessibilityLabel(question.answer.spoken(word, position: position))
        .accessibilityValue(right ? "Correct answer" : wrong ? "Not this one" : "")
        .accessibilityIdentifier("choice-\(position)")
        .disabled(model.settled)
        .opacity(tone == .faded ? 0.5 : 1)
        .modifier(AnswerMotion(kind: right && word.id == model.selectedId ? .right : wrong ? .wrong : .none))
        .animation(KW.gentle, value: model.settled)
    }

    private func face(_ face: WordFace, _ word: LexiconWord, tone: CardTone, height: CGFloat) -> some View {
        WordFaceView(word: word, face: face, pictureSize: 96)
            .padding(.horizontal, KWSpace.s)
            .padding(.vertical, KWSpace.s)
            .frame(maxWidth: .infinity, minHeight: height)
            .background { CardSurface(tone: tone) }
    }

    private func answerWithPicture(_ word: LexiconWord, tone: CardTone, height: CGFloat) -> some View {
        HStack(spacing: KWSpace.m) {
            if word.visual != nil { WordIllustration(word: word, size: 52) }
            WordFaceView(word: word, face: question.answer)
        }
        .padding(.vertical, KWSpace.s)
        .padding(.horizontal, KWSpace.xl)
        .frame(maxWidth: .infinity, minHeight: height)
        .background { CardSurface(tone: tone) }
    }
}

// MARK: - Matching (audio matching, drag and drop)

/// Drag a token onto its target, or tap the token and then the target. VoiceOver uses the taps.
struct MatchingExerciseView: View {
    @ObservedObject var model: LessonPlayModel
    var board: MatchingBoard
    var play: (LexiconWord) -> Void

    @Namespace private var pieces
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var held: UUID?
    @State private var drag: CGSize = .zero
    @State private var picked: UUID?
    @State private var hovered: UUID?
    @State private var shaken: UUID?
    @State private var frames: [UUID: CGRect] = [:]

    var body: some View {
        VStack(spacing: KWSpace.xl) {
            LazyVGrid(columns: columns(board.targets.count), spacing: KWSpace.l) {
                ForEach(Array(board.targets.enumerated()), id: \.element.id) { offset, word in target(word, position: offset + 1) }
            }
            LazyVGrid(columns: columns(board.tokens.count), spacing: KWSpace.l) {
                ForEach(Array(board.tokens.enumerated()), id: \.element.id) { offset, word in token(word, position: offset + 1) }
            }
            .zIndex(1)
        }
        .coordinateSpace(name: "board")
        .onPreferenceChange(TargetFrames.self) { value in MainActor.assumeIsolated { frames = value } }
    }

    private func columns(_ count: Int) -> [GridItem] {
        let columns = typeSize.isAccessibilitySize ? 2 : (count == 2 || count == 4 ? 2 : 3)
        return Array(repeating: GridItem(.flexible(), spacing: KWSpace.m), count: columns)
    }

    private func target(_ word: LexiconWord, position: Int) -> some View {
        let done = model.matched.contains(word.id)
        return VStack(spacing: KWSpace.s) {
            WordFaceView(word: word, face: board.targetFace, pictureSize: 88, font: .system(.body, design: .serif, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 94)
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(KW.goldDeep.opacity(done ? 0 : 0.7), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                if done { piece(word, settled: true).matchedGeometryEffect(id: word.id, in: pieces) }
            }
            .frame(height: 54)
        }
        .padding(KWSpace.s)
        .background { CardSurface(tone: done ? .correct : hovered == word.id ? .selected : .plain) }
        .overlay { GoldThread(shown: done) }
        .scaleEffect(hovered == word.id && !done && !reduceMotion ? 1.05 : 1)
        .background(GeometryReader { geo in
            Color.clear.preference(key: TargetFrames.self, value: [word.id: geo.frame(in: .named("board"))])
        })
        .contentShape(Rectangle())
        .onTapGesture { tapTarget(word) }
        .animation(KW.press, value: hovered)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(board.targetFace.spoken(word, position: position))
        .accessibilityValue(done ? "Matched" : "Empty")
        .accessibilityHint(done ? "" : "Places the chosen card here")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tapTarget(word) }
        .accessibilityIdentifier("target-\(position)")
    }

    @ViewBuilder private func token(_ word: LexiconWord, position: Int) -> some View {
        if model.matched.contains(word.id) {
            Color.clear.frame(height: 58)
        } else {
            let lifted = held == word.id
            piece(word, settled: false)
                .frame(height: 58)
                .background { CardSurface(tone: lifted || picked == word.id ? .selected : .plain, radius: 16) }
                .matchedGeometryEffect(id: word.id, in: pieces)
                .modifier(AnswerMotion(kind: shaken == word.id ? .wrong : .none))
                .rotationEffect(.degrees(lifted && !reduceMotion ? max(-8, min(8, drag.width / 14)) : 0))
                .scaleEffect(lifted && !reduceMotion ? 1.1 : 1)
                .offset(lifted ? drag : .zero)
                .zIndex(lifted ? 2 : 0)
                .contentShape(Rectangle())
                .onTapGesture { pick(word) }
                .highPriorityGesture(dragging(word))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(board.tokenFace.spoken(word, position: position))
                .accessibilityValue(picked == word.id ? "Chosen" : "")
                .accessibilityHint("Chooses this card. Then choose where it goes.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { pick(word) }
                .accessibilityIdentifier("token-\(position)")
        }
    }

    private func piece(_ word: LexiconWord, settled: Bool) -> some View {
        // A matched recording shows the word it said.
        let face: WordFace = settled && board.tokenFace == .audio
            ? (board.targetFace == .picture ? .written(nil) : (word.visual == nil ? .audio : .picture))
            : board.tokenFace
        return WordFaceView(word: word, face: face, pictureSize: 46, font: KWType.heading)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
    }

    private func dragging(_ word: LexiconWord) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("board"))
            .onChanged { value in
                guard !model.settled, held == nil || held == word.id else { return }
                if held == nil {
                    withAnimation(KW.press) { held = word.id }
                    shaken = nil
                    if board.tokenFace == .audio { play(word) }
                }
                drag = value.translation
                hovered = target(at: value.location)
            }
            .onEnded { value in
                guard held == word.id else { return }
                let landed = target(at: value.location)
                hovered = nil
                if let landed { drop(word, on: landed) }
                withAnimation(reduceMotion ? nil : KW.gentle) { held = nil; drag = .zero }
            }
    }

    private func target(at point: CGPoint) -> UUID? {
        frames.first { !model.matched.contains($0.key) && $0.value.insetBy(dx: -8, dy: -8).contains(point) }?.key
    }

    private func pick(_ word: LexiconWord) {
        guard !model.settled else { return }
        shaken = nil
        withAnimation(KW.press) { picked = word.id }
        if board.tokenFace == .audio { play(word) }
    }

    private func tapTarget(_ word: LexiconWord) {
        guard let token = picked.flatMap({ id in board.tokens.first { $0.id == id } }) else { return }
        drop(token, on: word.id)
    }

    private func drop(_ word: LexiconWord, on target: UUID) {
        withAnimation(reduceMotion ? nil : KW.gentle) {
            if model.match(token: word.id, target: target) {
                picked = nil
                if board.tokenFace != .audio { play(word) }
            } else if !model.matched.contains(target) {
                shaken = word.id
            }
        }
    }
}

private struct TargetFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

// MARK: - Memory

struct MemoryExerciseView: View {
    @ObservedObject var model: LessonPlayModel
    var challenge: MemoryChallenge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let count = challenge.cards.count
        let columns = typeSize.isAccessibilitySize ? 2 : count == 4 ? 2 : count > 12 ? 4 : 3
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: KWSpace.m), count: columns), spacing: KWSpace.l) {
            ForEach(Array(challenge.cards.enumerated()), id: \.element.id) { offset, card in
                cardView(card, position: offset + 1, height: count > 12 ? 92 : 132)
            }
        }
        // Leave a mismatched pair up long enough to remember it.
        .task(id: model.hasOpenMismatch) {
            guard model.hasOpenMismatch else { return }
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            withAnimation(KW.gentle) { model.turnBackMismatch() }
        }
    }

    private func cardView(_ card: MemoryCard, position: Int, height: CGFloat) -> some View {
        let paired = model.matched.contains(card.wordId)
        let up = paired || model.faceUp.contains(card.id)
        return Button { withAnimation(.easeInOut(duration: 0.42)) { model.flip(card.id) } } label: {
            FlipCard(flipped: up) {
                CardBack().frame(height: height).accessibilityHidden(true)
            } back: {
                WordFaceView(word: card.word, face: card.face, pictureSize: height * 0.62, font: KWType.heading)
                    .padding(6)
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                    .background { CardSurface(tone: paired ? .correct : .plain) }
            }
            .overlay { GoldThread(shown: paired) }
        }
        .buttonStyle(ChoicePressStyle())
        .accessibilityLabel(up ? card.face.spoken(card.word, position: position) : "Card \(position), face down")
        .accessibilityValue(paired ? "Matched" : "")
        .accessibilityIdentifier("card-\(position)")
        .disabled(up || model.hasOpenMismatch || model.settled)
        .modifier(AnswerMotion(kind: paired ? .right : up && model.hasOpenMismatch ? .wrong : .none))
    }
}

// MARK: - Word building

struct BuildExerciseView: View {
    @ObservedObject var model: LessonPlayModel
    var challenge: WordBuildChallenge

    var body: some View {
        VStack(spacing: KWSpace.xl) {
            VStack(spacing: KWSpace.s) {
                WordIllustration(word: challenge.word, size: 110)
                Text(challenge.word.english).font(KWType.heading).foregroundStyle(KW.ink)
            }
            HStack(spacing: KWSpace.s) {
                ForEach(challenge.solution.indices, id: \.self) { slot in
                    Text(model.placed.indices.contains(slot) ? model.placed[slot].text : " ")
                        .font(KWType.title)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(KW.pineDeep)
                        .frame(maxWidth: 76, minHeight: 58)
                        .background { CardSurface(tone: model.settled ? .correct : .plain, radius: 14) }
                }
            }
            .overlay { GoldThread(shown: model.settled).padding(-8) }
            .modifier(AnswerMotion(kind: model.settled ? .right : model.feedback == .tryAgain && model.placed.isEmpty ? .wrong : .none))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your word")
            .accessibilityValue(model.placed.isEmpty ? "Empty" : model.placed.map(\.text).joined())
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: KWSpace.s)], spacing: KWSpace.m) {
                ForEach(challenge.tiles) { tile in
                    let used = model.placed.contains(tile)
                    Button { withAnimation(KW.press) { model.place(tile) } } label: {
                        Text(tile.text)
                            .font(KWType.heading)
                            .foregroundStyle(KW.ink)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background { CardSurface(radius: 14) }
                    }
                    .buttonStyle(ChoicePressStyle())
                    .disabled(used || model.settled)
                    .opacity(used || model.settled ? 0.35 : 1)
                    .accessibilityLabel("Tile \(tile.text)")
                }
            }
            if !model.settled {
                HStack(spacing: KWSpace.xl) {
                    Button("Undo") { withAnimation(KW.press) { model.removeLastTile() } }
                        .disabled(model.placed.isEmpty)
                        .opacity(model.placed.isEmpty ? 0.5 : 1)
                    Button("Show me") { withAnimation(KW.gentle) { model.revealWord() } }
                }
                .font(KWType.bodyStrong)
                .foregroundStyle(KW.pineDeep)
                .frame(minHeight: KWSpace.touch)
            }
        }
    }
}

// MARK: - Discovery

/// A new word arrives face down, then turns over as its recording plays.
struct DiscoveryView: View {
    var word: LexiconWord
    var audio: WordAudioPlayer.State
    var hasAudio: Bool
    var play: () -> Void
    @State private var revealed = false

    var body: some View {
        VStack(spacing: KWSpace.xl) {
            FlipCard(flipped: revealed) {
                CardBack().frame(width: 270, height: 300)
            } back: {
                VStack(spacing: KWSpace.m) {
                    if word.visual != nil { WordIllustration(word: word, size: 140).accessibilityHidden(true) }
                    WordFaceView(word: word, face: .written(nil), font: KWType.display)
                    WordFaceView(word: word, face: .translation, font: KWType.heading)
                }
                .padding(KWSpace.l)
                .frame(minWidth: 270, minHeight: 300)
                .background { CardSurface(radius: 24) }
            }
            .overlay { GoldThread(shown: revealed, radius: 24) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(word.preferredForm ?? ""). It means \(word.english).")
            .accessibilityIdentifier("new-word")
            if hasAudio { ListenButton(word: word, audio: audio, action: play) }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.6)) { revealed = true }
            play()
        }
    }
}
