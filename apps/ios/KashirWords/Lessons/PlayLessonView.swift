import SwiftUI
import UIKit

struct PlayLessonView: View {
    var pathLesson: PathLesson
    @ObservedObject var session: LearningSession
    @Binding var route: PathLesson?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var audio = WordAudioPlayer()
    @Namespace private var choiceSpace

    @State private var activities: [PlayActivity] = []
    @State private var index = 0
    @State private var answers: [LessonAnswer] = []
    @State private var outcome: LessonOutcome?
    @State private var nextAfter: PathLesson?
    @State private var prepared = false
    @State private var confirmExit = false
    @State private var roundSettled = false
    @State private var selectedId: UUID?
    @State private var shake: CGFloat = 0
    @State private var mood: MascotMood = .happy
    @State private var hearts = 5
    @State private var memoryPerfect = false
    @State private var placed: [BuildTile] = []
    @State private var buildMisses = 0
    @State private var faceUp: [String] = []
    @State private var matched: Set<UUID> = []
    @State private var mismatches = 0
    @State private var memoryLock = false
    @State private var quickIndex = 0
    @State private var quickRemaining = 0

    private var lesson: CurriculumLesson { pathLesson.lesson }
    private var activity: PlayActivity? {
        activities.indices.contains(index) ? activities[index] : nil
    }

    var body: some View {
        ZStack {
            KashmirBackdrop()
            VStack(spacing: 14) {
                topBar
                progressBar
                if let outcome {
                    CelebrationView(
                        outcome: outcome,
                        lessonTitle: lesson.title,
                        words: lessonWords,
                        showAchievements: session.content.features.badges,
                        nextTitle: nextAfter?.lesson.title,
                        onNext: {
                            if let nextAfter {
                                route = nextAfter
                            } else {
                                dismiss()
                            }
                        },
                        onPath: { dismiss() }
                    )
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                } else if let activity {
                    ScrollView {
                        VStack(spacing: 16) {
                            mascotRow
                            activityBody(activity)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                    }
                    if roundSettled {
                        continueBar
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                } else {
                    ProgressView("Preparing the lesson")
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(.bottom, 8)
            if confirmExit {
                exitCover
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: prepareIfNeeded)
        .task {
            // Lesson-on-demand: fetch this lesson's audio (and the next lesson's) if a downloaded
            // package needs it. Bundled content returns at once.
            session.startLesson(lesson.id)
            await session.prepareAssets(for: lesson.id)
        }
        .onChange(of: index) { _, _ in
            beginRound(autoplay: true)
        }
        .onChange(of: quickIndex) { _, _ in
            beginRound(autoplay: true)
        }
        .task(id: timerToken) {
            await runQuickTimer()
        }
    }

    private var lessonWords: [LexiconWord] {
        lesson.wordIds.compactMap { session.content.wordsById[$0] }
    }

    private var timerToken: String {
        "\(index)#\(quickIndex)#\(roundSettled)"
    }

    private var topBar: some View {
        HStack {
            Button {
                confirmExit = true
            } label: {
                Image(systemName: "xmark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(KW.ink)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.92), in: Circle())
            }
            .accessibilityLabel("Leave lesson")
            Spacer()
            Text(lesson.title)
                .font(.headline)
                .lineLimit(1)
            Spacer()
            if session.content.features.hearts {
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(KW.chinar)
                    Text("\(hearts)")
                        .font(.headline)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.92), in: Capsule())
                .accessibilityLabel("\(hearts) hearts")
            } else {
                Text("\(min(index + 1, max(activities.count, 1)))/\(max(activities.count, 1))")
                    .font(.headline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.92), in: Capsule())
                    .accessibilityLabel("Question \(index + 1) of \(activities.count)")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var progressBar: some View {
        GeometryReader { geo in
            let fraction = activities.isEmpty ? 0 : Double(index) / Double(activities.count)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.7))
                Capsule()
                    .fill(LinearGradient(colors: [KW.saffron, KW.gold], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(12, geo.size.width * (outcome == nil ? fraction : 1)))
            }
        }
        .frame(height: 14)
        .padding(.horizontal, 20)
        .animation(reduceMotion ? nil : KW.gentle, value: index)
        .accessibilityLabel("Lesson progress")
    }

    private var mascotRow: some View {
        HStack(spacing: 12) {
            SheenMascot(mood: mood, size: 92, accent: KW.saffron)
            Text(promptLine)
                .font(.title3.weight(.bold))
                .foregroundStyle(KW.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var promptLine: String {
        guard let activity else { return "Let’s play" }
        switch activity {
        case .choice(let exercise, let review):
            if review { return "A word you know" }
            switch exercise.kind {
            case .listenChooseVisual: return "Tap the picture"
            case .visualChooseRoman: return "Tap the Kashmiri word"
            case .listenChooseRoman: return "Tap the word you hear"
            case .romanChooseEnglish: return "Tap the meaning"
            case .romanChooseVisual: return "Tap the matching picture"
            }
        case .memory: return "Match the pairs"
        case .build: return "Build the word"
        case .quick: return "Quick round"
        }
    }

    @ViewBuilder
    private func activityBody(_ activity: PlayActivity) -> some View {
        switch activity {
        case .choice(let exercise, let review):
            choiceActivity(exercise, review: review)
        case .memory(let challenge):
            memoryActivity(challenge)
        case .build(let challenge):
            buildActivity(challenge)
        case .quick(let challenge):
            if challenge.rounds.indices.contains(quickIndex) {
                VStack(spacing: 12) {
                    HStack {
                        Text("Round \(quickIndex + 1) of \(challenge.rounds.count)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(KW.pine)
                        Spacer()
                        Text("\(quickRemaining)s")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(KW.saffronDeep)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white, in: Capsule())
                            .accessibilityLabel("\(quickRemaining) seconds")
                    }
                    choiceActivity(challenge.rounds[quickIndex], review: false)
                }
            }
        }
    }

    private func choiceActivity(_ exercise: Exercise, review: Bool) -> some View {
        VStack(spacing: 16) {
            promptHeader(for: exercise)
            let pictures = exercise.kind == .listenChooseVisual || exercise.kind == .romanChooseVisual
            let columns = pictures
                ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                : [GridItem(.flexible(), spacing: 12)]
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Array(exercise.choices.enumerated()), id: \.element.id) { offset, word in
                    Button {
                        choose(word, exercise: exercise, review: review)
                    } label: {
                        choiceLabel(word, exercise: exercise)
                    }
                    .buttonStyle(ChoicePressStyle())
                    .disabled(roundSettled)
                    .modifier(ShakeEffect(shakes: word.id == selectedId && word.id != exercise.correctWordId ? shake : 0))
                    .accessibilityLabel(choiceAccessibility(word, position: offset + 1, exercise: exercise))
                }
            }
        }
    }

    @ViewBuilder
    private func promptHeader(for exercise: Exercise) -> some View {
        VStack(spacing: 10) {
            if exercise.kind == .visualChooseRoman {
                WordIllustration(word: exercise.prompt, size: 148)
            }
            if exercise.kind == .romanChooseEnglish || exercise.kind == .romanChooseVisual {
                Text(exercise.prompt.kashmiriRoman)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(KW.pineDeep)
                    .multilineTextAlignment(.center)
            }
            speaker(exercise.prompt)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func speaker(_ word: LexiconWord) -> some View {
        Button {
            audio.play(url: session.audioURL(for: word))
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2.fill")
                AudioBars(playing: audio.isPlaying)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .frame(height: 64)
            .background(KW.pine, in: Capsule())
        }
        .accessibilityLabel("Play the Kashmiri word")
        .buttonStyle(ChoicePressStyle())
    }

    private func choiceLabel(_ word: LexiconWord, exercise: Exercise) -> some View {
        let tone = choiceTone(word, exercise: exercise)
        return VStack(spacing: 8) {
            if exercise.kind == .listenChooseVisual || exercise.kind == .romanChooseVisual {
                WordIllustration(word: word, size: 86)
                if roundSettled {
                    Text(word.english)
                        .font(.headline)
                }
            } else if exercise.kind == .listenChooseRoman || exercise.kind == .visualChooseRoman {
                Text(word.kashmiriRoman)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
            } else {
                Text(word.english)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(KW.ink)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(tone.background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(tone.border, lineWidth: word.id == selectedId ? 4 : 2)
                .matchedGeometryEffect(id: word.id == selectedId ? "selected-choice" : word.id.uuidString, in: choiceSpace, isSource: word.id == selectedId)
        )
    }

    private func choiceTone(_ word: LexiconWord, exercise: Exercise) -> (background: Color, border: Color) {
        guard roundSettled else { return (Color.white.opacity(0.95), Color.white) }
        if word.id == exercise.correctWordId { return (KW.moss, KW.pine) }
        if word.id == selectedId { return (KW.blush, KW.saffron) }
        return (Color.white.opacity(0.9), Color.clear)
    }

    private func choiceAccessibility(_ word: LexiconWord, position: Int, exercise: Exercise) -> String {
        if roundSettled {
            let verdict = word.id == exercise.correctWordId ? "correct" : "not this one"
            return "\(word.english), \(verdict)"
        }
        return "Choice \(position)"
    }

    private func memoryActivity(_ challenge: MemoryChallenge) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(challenge.cards) { card in
                let up = faceUp.contains(card.id) || matched.contains(card.wordId)
                Button {
                    flip(card, in: challenge)
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(up ? Color.white : KW.lake)
                        if up {
                            if card.showsPicture {
                                WordIllustration(word: card.word, size: 58)
                            } else {
                                Text(card.word.kashmiriRoman)
                                    .font(.headline.weight(.bold))
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(KW.ink)
                                    .padding(6)
                            }
                        } else {
                            ChinarLeaf()
                                .fill(Color.white.opacity(0.9))
                                .frame(width: 28, height: 24)
                        }
                    }
                    .frame(height: 96)
                    .rotation3DEffect(.degrees(up || reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                }
                .buttonStyle(ChoicePressStyle())
                .disabled(up || memoryLock || roundSettled)
                .accessibilityLabel(up ? card.word.english : "Face-down card")
            }
        }
    }

    private func buildActivity(_ challenge: WordBuildChallenge) -> some View {
        VStack(spacing: 16) {
            WordIllustration(word: challenge.word, size: 110)
            Text(challenge.word.english)
                .font(.title3.weight(.semibold))
                .foregroundStyle(KW.ink.opacity(0.7))
            HStack(spacing: 8) {
                ForEach(0..<challenge.solution.count, id: \.self) { slot in
                    let text = placed.indices.contains(slot) ? placed[slot].text : ""
                    Text(text.isEmpty ? " " : text)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(KW.pineDeep)
                        .frame(minWidth: 48, minHeight: 52)
                        .padding(.horizontal, 6)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(KW.lake.opacity(0.4), lineWidth: 2)
                        )
                }
            }
            .modifier(ShakeEffect(shakes: shake))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(challenge.tiles) { tile in
                    let used = placed.contains(tile)
                    Button {
                        place(tile, challenge: challenge)
                    } label: {
                        Text(tile.text)
                            .font(.title3.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(used ? KW.mist : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(ChoicePressStyle())
                    .disabled(used || roundSettled)
                    .accessibilityLabel("Tile \(tile.text)")
                }
            }
            if !roundSettled {
                Button("Show me") {
                    reveal(challenge)
                }
                .font(.headline)
                .foregroundStyle(KW.pine)
                .frame(minHeight: 44)
            }
        }
    }

    private var continueBar: some View {
        VStack(spacing: 8) {
            Text(feedbackLine)
                .font(.headline)
                .foregroundStyle(mood == .gentle ? KW.saffronDeep : KW.pine)
            Button(continueTitle) {
                advance()
            }
            .buttonStyle(PlayfulButtonStyle(fill: KW.saffron))
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var feedbackLine: String {
        if case .build = activity {
            return buildMisses == 0 ? "You built it!" : "You found the word."
        }
        if case .memory = activity {
            return mismatches == 0 ? "Every pair matched!" : "You matched them all."
        }
        if answers.last?.correct == true {
            return "Wonderful!"
        }
        return "Good try. Here it is."
    }

    private var continueTitle: String {
        if case .quick(let challenge) = activity, quickIndex + 1 < challenge.rounds.count {
            return "Next"
        }
        return index + 1 < activities.count ? "Next" : "Finish"
    }

    private var exitCover: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                SheenMascot(mood: .encouraging, size: 120)
                Text("Leave this lesson?")
                    .font(.title2.weight(.bold))
                Text("You can come back anytime. This round is saved when you finish.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(KW.ink.opacity(0.75))
                Button("Keep playing") { confirmExit = false }
                    .buttonStyle(PlayfulButtonStyle())
                Button("Leave") { dismiss() }
                    .font(.headline)
                    .foregroundStyle(KW.ink.opacity(0.7))
                    .frame(minHeight: 44)
            }
            .padding(22)
            .background(KW.cream, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(24)
        }
        .accessibilityAddTraits(.isModal)
    }

    private func prepareIfNeeded() {
        guard !prepared else { return }
        prepared = true
        let mode = session.profile.mode ?? .picture
        let review = session.content.words.filter { word in
            (session.profile.wordStats[word.id]?.correct ?? 0) > 0 && !lesson.wordIds.contains(word.id)
        }
        let attempts = session.profile.lessonStats[lesson.id]?.attempts ?? 0
        activities = LessonComposer().makeActivities(
            lesson: lesson,
            wordsById: session.content.wordsById,
            distractorPool: session.content.words(in: pathLesson.unit),
            mode: mode,
            reviewWords: review,
            seed: ExerciseGenerator.stableSeed(for: lesson.seedKey) &+ UInt64(attempts),
            quickSeconds: session.content.economy.quickChallengeSeconds
        )
        beginRound(autoplay: true)
    }

    private func beginRound(autoplay: Bool) {
        roundSettled = false
        selectedId = nil
        placed = []
        faceUp = []
        mood = {
            if case .quick = activity { return .excited }
            return .happy
        }()
        guard autoplay, let activity else { return }
        switch activity {
        case .choice(let exercise, _):
            if exercise.kind == .listenChooseVisual || exercise.kind == .listenChooseRoman {
                audio.play(url: session.audioURL(for: exercise.prompt))
            }
        case .quick(let challenge):
            if challenge.rounds.indices.contains(quickIndex) {
                audio.play(url: session.audioURL(for: challenge.rounds[quickIndex].prompt))
            }
        case .memory, .build:
            break
        }
    }

    private func choose(_ word: LexiconWord, exercise: Exercise, review: Bool) {
        guard !roundSettled else { return }
        let correct = AnswerCheck.choice(selectedId: word.id, exercise: exercise)
        withAnimation(reduceMotion ? nil : KW.bouncy) {
            selectedId = word.id
            roundSettled = true
            mood = correct ? .celebrating : .gentle
        }
        if !correct {
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
            if session.content.features.hearts {
                hearts = max(1, hearts - 1)
            }
        }
        answers.append(LessonAnswer(wordId: exercise.prompt.id, correct: correct, isReview: review))
        UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .warning)
    }

    private func place(_ tile: BuildTile, challenge: WordBuildChallenge) {
        guard !roundSettled, !placed.contains(tile), placed.count < challenge.solution.count else { return }
        placed.append(tile)
        guard placed.count == challenge.solution.count else { return }
        if AnswerCheck.build(placed: placed.map(\.text), solution: challenge.solution) {
            finishBuild(challenge, correct: buildMisses == 0)
        } else {
            buildMisses += 1
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
            mood = .gentle
            placed = []
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    private func reveal(_ challenge: WordBuildChallenge) {
        guard !roundSettled else { return }
        var used: [BuildTile] = []
        for piece in challenge.solution {
            if let tile = challenge.tiles.first(where: { $0.text == piece && !used.contains($0) }) {
                used.append(tile)
            }
        }
        placed = used
        buildMisses += 1
        finishBuild(challenge, correct: false)
    }

    private func finishBuild(_ challenge: WordBuildChallenge, correct: Bool) {
        withAnimation(reduceMotion ? nil : KW.gentle) {
            roundSettled = true
            mood = correct ? .celebrating : .encouraging
        }
        answers.append(LessonAnswer(wordId: challenge.word.id, correct: correct))
        UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .warning)
    }

    private func flip(_ card: MemoryCard, in challenge: MemoryChallenge) {
        guard !memoryLock, !roundSettled, !matched.contains(card.wordId), !faceUp.contains(card.id) else { return }
        withAnimation(reduceMotion ? nil : KW.press) {
            faceUp.append(card.id)
        }
        guard faceUp.count == 2 else { return }
        let first = challenge.cards.first { $0.id == faceUp[0] }
        let second = challenge.cards.first { $0.id == faceUp[1] }
        if let first, let second, first.wordId == second.wordId {
            matched.insert(first.wordId)
            faceUp = []
            let pairCount = Set(challenge.cards.map(\.wordId)).count
            if matched.count == pairCount {
                let perfect = mismatches == 0
                memoryPerfect = memoryPerfect || perfect
                answers.append(LessonAnswer(wordId: first.wordId, correct: perfect))
                withAnimation(reduceMotion ? nil : KW.bouncy) {
                    roundSettled = true
                    mood = perfect ? .celebrating : .encouraging
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        } else {
            mismatches += 1
            memoryLock = true
            mood = .gentle
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 350 : 700))
                withAnimation(reduceMotion ? nil : KW.gentle) {
                    faceUp = []
                    memoryLock = false
                }
            }
        }
    }

    private func advance() {
        guard roundSettled, outcome == nil else { return }
        if case .quick(let challenge) = activity, quickIndex + 1 < challenge.rounds.count {
            withAnimation(reduceMotion ? nil : KW.gentle) {
                quickIndex += 1
            }
            return
        }
        if index + 1 < activities.count {
            withAnimation(reduceMotion ? nil : KW.gentle) {
                index += 1
                quickIndex = 0
                buildMisses = 0
                mismatches = 0
                matched = []
            }
        } else if let recorded = session.record(
            lessonId: lesson.id,
            answers: answers,
            economy: session.content.economy,
            memoryPerfect: memoryPerfect
        ) {
            let upcoming = LessonPlanner().units(
                content: session.content,
                profile: session.profile,
                entitlements: session.entitlements
            )
            .flatMap(\.lessons)
            .first { $0.availability.isPlayableNext && $0.id != lesson.id }
            withAnimation(reduceMotion ? nil : KW.bouncy) {
                nextAfter = upcoming
                outcome = recorded
                mood = .celebrating
            }
        }
    }

    private func runQuickTimer() async {
        guard case .quick(let challenge) = activity, !roundSettled, outcome == nil else { return }
        var remaining = challenge.seconds
        quickRemaining = remaining
        while remaining > 0, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled || roundSettled { return }
            remaining -= 1
            quickRemaining = remaining
        }
        if Task.isCancelled || roundSettled { return }
        guard challenge.rounds.indices.contains(quickIndex) else { return }
        let exercise = challenge.rounds[quickIndex]
        answers.append(LessonAnswer(wordId: exercise.prompt.id, correct: false))
        withAnimation(reduceMotion ? nil : KW.gentle) {
            selectedId = nil
            roundSettled = true
            mood = .encouraging
        }
    }
}
