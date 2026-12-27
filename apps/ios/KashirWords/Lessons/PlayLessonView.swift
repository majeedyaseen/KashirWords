import OSLog
import SwiftUI

/// Prepares a lesson (its recordings, then its plan) and shows the player.
struct PlayLessonView: View {
    var pathLesson: PathLesson
    @ObservedObject var session: LearningSession
    @Binding var route: PathLesson?
    @Environment(\.dismiss) private var dismiss
    @State private var model: LessonPlayModel?

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KashirWords", category: "exercises")

    var body: some View {
        ZStack {
            KashmirBackdrop()
            if let model, !model.plan.activities.isEmpty {
                LessonPlayer(model: model, pathLesson: pathLesson, session: session, route: $route)
            } else {
                VStack(spacing: KWSpace.l) {
                    SheenMascot(state: model == nil ? .lookingAround : .encouraging, size: 150)
                    Text(model == nil ? "Preparing the lesson" : "This lesson isn’t ready yet. Please try another one.")
                        .font(KWType.heading)
                        .foregroundStyle(KW.ink)
                        .multilineTextAlignment(.center)
                    if model == nil { ProgressView() }
                    Button("Back to the path") { dismiss() }
                        .font(KWType.bodyStrong)
                        .foregroundStyle(KW.pineDeep)
                        .frame(minHeight: KWSpace.touch)
                }
                .padding(KWSpace.xl)
            }
        }
        .environment(\.blockTheme, theme)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task { await prepare() }
    }

    private var theme: BlockTheme {
        let unit = pathLesson.unit
        let index = session.content.courses.flatMap(\.units).firstIndex { $0.id == unit.id } ?? 0
        return BlockTheme(.forUnit(sceneKey: unit.sceneKey, legacyKey: unit.legacyKey, index: index))
    }

    private func prepare() async {
        guard model == nil else { return }
        let lesson = pathLesson.lesson
        session.startLesson(lesson.id)
        // A downloaded package may still need this lesson's recordings. Wait for them briefly;
        // after that, play with the exercises that don't need the missing ones.
        let download = Task { await session.prepareAssets(for: lesson.id) }
        let needed = lesson.wordIds.compactMap { session.content.wordsById[$0] }.filter { $0.audioAssetId != nil }
        if needed.contains(where: { session.audioURL(for: $0) == nil }) {
            await Self.wait(for: download, atMost: .seconds(8))
        }
        guard !Task.isCancelled else { return }

        let profile = session.profile
        let done = profile.completedLessonIds
        let plan = ExerciseEngine().makePlan(ExerciseContext(
            lesson: lesson,
            mode: profile.mode ?? .picture,
            wordsById: session.content.wordsById,
            unitWords: session.content.words(in: pathLesson.unit),
            completedLessons: session.content.allLessons.filter { $0.id != lesson.id && done.contains($0.id) },
            wordStats: profile.wordStats,
            seed: ExerciseEngine.stableSeed(for: lesson.seedKey) &+ UInt64(profile.lessonStats[lesson.id]?.attempts ?? 0),
            quickSeconds: session.content.economy.quickChallengeSeconds,
            canPlay: { session.audioURL(for: $0) != nil }
        ))
        for issue in plan.skipped { Self.log.notice("\(issue.code, privacy: .public): \(issue.message, privacy: .public)") }
        model = LessonPlayModel(plan: plan)
    }

    /// Returns when `download` ends or time is up. The download itself keeps going.
    private static func wait(for download: Task<Void, Never>, atMost limit: Duration) async {
        let (stream, done) = AsyncStream.makeStream(of: Void.self)
        let finish = Task { await download.value; done.finish() }
        let timeout = Task { try? await Task.sleep(for: limit); done.finish() }
        for await _ in stream {}
        finish.cancel()
        timeout.cancel()
    }
}

/// Plays a prepared lesson: frame, prompt, exercise, feedback, and the finish.
struct LessonPlayer: View {
    @ObservedObject var model: LessonPlayModel
    var pathLesson: PathLesson
    @ObservedObject var session: LearningSession
    @Binding var route: PathLesson?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.blockTheme) private var theme
    @StateObject private var audio = WordAudioPlayer()
    @State private var finish: LessonFinish?
    @State private var confirmExit = false
    @State private var hearts = 5
    @State private var replays = 0
    @State private var remaining = 0

    private var lesson: CurriculumLesson { pathLesson.lesson }
    /// Identifies what is on screen: one activity, or one round of a quick challenge.
    private var stepId: String { "\(model.index)#\(model.quickIndex)" }

    var body: some View {
        ZStack {
            VStack(spacing: KWSpace.m) {
                if let finish {
                    celebration(finish)
                } else {
                    topBar.zIndex(1)
                    stage
                    if model.settled {
                        feedbackBar.zIndex(1).transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(KW.gentle, value: model.settled)
            .accessibilityHidden(confirmExit)
            if confirmExit { exitCover }
        }
        .foregroundStyle(KW.ink)
        .onAppear(perform: beginStep)
        .onChange(of: stepId) { beginStep() }
        .onChange(of: model.feedbackCount) { react() }
        .task(id: "\(stepId)#\(model.settled)#\(confirmExit)#\(scenePhase == .active)") { await runTimer() }
        .onChange(of: scenePhase) { if scenePhase == .background { audio.stop() } }
        .onDisappear { audio.stop() }
    }

    // MARK: Frame

    /// Guide at the top, exercise centred in the space left. Scrolls only when it does not fit.
    private var stage: some View {
        GeometryReader { geo in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: KWSpace.xl) {
                        guide
                        if case .quick(let quick)? = model.activity { quickHeader(quick) }
                        Spacer(minLength: 0)
                        exercise
                            .id(stepId)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            ))
                        Spacer(minLength: 0)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, KWSpace.s)
                    .frame(minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollClipDisabled()
                .task(id: model.settled) {
                    // Once the feedback panel has taken its room, bring the right answer into view.
                    guard model.settled, let word = model.question?.word else { return }
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : KW.gentle) { scroll.scrollTo(word.id, anchor: .bottom) }
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: KWSpace.m) {
            Button { confirmExit = true } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KW.ink)
                    .frame(width: KWSpace.touch, height: KWSpace.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Leave lesson")
            progressRibbon
            if session.content.features.hearts {
                Label("\(hearts)", systemImage: "heart.fill")
                    .font(KWType.counter)
                    .foregroundStyle(KW.chinar)
                    .accessibilityLabel("\(hearts) hearts")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, KWSpace.s)
    }

    private var progressRibbon: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(KW.ink.opacity(0.15))
                Capsule()
                    .fill(KW.ink)
                    .frame(width: max(18, geo.size.width * model.progress))
            }
        }
        .frame(height: 10)
        .frame(height: KWSpace.touch)
        .contentShape(.accessibility, Rectangle())
        .animation(reduceMotion ? nil : KW.gentle, value: model.index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lesson progress")
        .accessibilityValue("Exercise \(model.index + 1) of \(model.plan.activities.count)")
    }

    private var guide: some View {
        Text(promptLine)
            .font(KWType.heading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var promptLine: String {
        switch model.activity {
        case .discover: return "Meet a new word. Say it with me!"
        case .memory: return "Find the pairs"
        case .build: return "Build the word"
        case .match(let board):
            if board.tokenFace == .audio { return "Listen, then match each sound" }
            return board.targetFace == .picture ? "Drag each word to its picture" : "Drag each word to its meaning"
        case .choice(let question): return (question.isReview ? "Remember this one? " : "") + instruction(question)
        case .quick(let quick): return quick.rounds.indices.contains(model.quickIndex) ? instruction(quick.rounds[model.quickIndex]) : ""
        case nil: return ""
        }
    }

    private func instruction(_ question: ChoiceQuestion) -> String {
        switch (question.prompt, question.answer) {
        case (.audio, .picture): return "Tap the picture you hear"
        case (.audio, _): return "Tap the word you hear"
        case (_, .picture): return "Tap the matching picture"
        case (_, .written): return "Tap the Kashmiri word"
        default: return "Tap the meaning"
        }
    }

    // MARK: Exercise

    @ViewBuilder private var exercise: some View {
        switch model.activity {
        case .discover(let item):
            DiscoveryView(word: item.word, audio: audio.state, hasAudio: session.audioURL(for: item.word) != nil) { play(item.word) }
        case .match(let board):
            MatchingExerciseView(model: model, board: board) { play($0) }
        case .memory(let challenge):
            MemoryExerciseView(model: model, challenge: challenge)
        case .build(let challenge):
            BuildExerciseView(model: model, challenge: challenge)
        case .choice, .quick:
            if let question = model.question {
                ChoiceExerciseView(model: model, question: question, audio: audio.state,
                                   replaysLeft: question.maxReplays.map { max($0 - replays, 0) }) { word in
                    // A recording that did not play costs no replay.
                    if !model.settled, audio.state != .unavailable { replays += 1 }
                    play(word)
                }
            }
        case nil:
            EmptyView()
        }
    }

    private func quickHeader(_ quick: QuickChallenge) -> some View {
        HStack(spacing: KWSpace.m) {
            Text("\(model.quickIndex + 1) of \(quick.rounds.count)").font(KWType.label)
            if let seconds = quick.seconds, !voiceOver {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(KW.ink.opacity(0.15))
                        Capsule().fill(KW.ink)
                            .frame(width: geo.size.width * CGFloat(remaining) / CGFloat(max(seconds, 1)))
                            .animation(reduceMotion ? nil : .linear(duration: 1), value: remaining)
                    }
                }
                .frame(height: 10)
                Text("\(remaining)s").font(KWType.counter)
            } else {
                Spacer()
            }
        }
    }

    // MARK: Feedback

    private var feedbackBar: some View {
        VStack(spacing: KWSpace.m) {
            if let line = feedbackLine {
                HStack(spacing: KWSpace.m) {
                    if let word = answeredWord, !typeSize.isAccessibilitySize {
                        if word.visual != nil { WordIllustration(word: word, size: 60).background(word.visual?.kind == .emoji ? Color.clear : theme.ground, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityHidden(true) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line).font(KWType.label).foregroundStyle(theme.ground)
                            Text(word.preferredForm ?? "").font(KWType.display).lineLimit(1).minimumScaleFactor(0.5)
                            Text(word.english).font(KWType.body)
                        }
                        Spacer(minLength: 0)
                        if session.audioURL(for: word) != nil {
                            Button { play(word) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(KW.ink)
                                    .frame(width: 52, height: 52)
                                    .background(KW.cream, in: Circle())
                            }
                            .accessibilityLabel("Hear \(word.preferredForm ?? "the word") again")
                        }
                    } else {
                        Text(line).font(KWType.heading).foregroundStyle(theme.ground)
                    }
                }
            }
            Button(continueTitle, action: advance)
                .buttonStyle(PlayfulButtonStyle(fill: theme.ground, text: KW.ink))
                .accessibilityIdentifier("continue")
        }
        .foregroundStyle(KW.cream)
        .padding(.horizontal, 20)
        .padding(.top, KWSpace.xl)
        .padding(.bottom, KWSpace.s)
        .background { UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous).fill(KW.ink).ignoresSafeArea(edges: .bottom) }
    }

    private var answeredWord: LexiconWord? {
        if case .build(let challenge)? = model.activity { return challenge.word }
        return model.question?.word
    }

    private var feedbackLine: String? {
        switch (model.feedback, model.activity) {
        case (nil, _): return nil
        case (.correct, .memory), (.correct, .match): return "Every pair matched!"
        case (.finished, .build): return "You found the word"
        case (.finished, _): return "You matched them all"
        case (.correct, _): return "Wonderful!"
        case (.tryAgain, _), (.notQuite, _): return model.ranOutOfTime ? "Time’s up. Here it is" : "Good try. Here it is"
        }
    }

    private var continueTitle: String {
        if case .discover? = model.activity { return "I said it!" }
        return model.isLast ? "Finish" : "Next"
    }

    private func celebration(_ finish: LessonFinish) -> some View {
        CelebrationView(
            finish: finish,
            cues: session.cues,
            hear: { word in session.audioURL(for: word) == nil ? nil : { play(word) } },
            onNext: { if let next = finish.next { route = next } else { dismiss() } },
            onPath: { dismiss() }
        )
        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
    }

    private var exitCover: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            // The largest text sizes need more room than a small phone has.
            ViewThatFits(in: .vertical) {
                exitCard
                ScrollView { exitCard }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { confirmExit = false }
    }

    private var exitCard: some View {
        VStack(spacing: KWSpace.l) {
            if !typeSize.isAccessibilitySize { SheenMascot(state: .encouraging, size: 120) }
            Text("Leave this lesson?").font(KWType.title)
            Text("Your answers are saved when you finish the lesson.").font(KWType.body)
            Button("Keep playing") { confirmExit = false }
                .buttonStyle(PlayfulButtonStyle())
            Button("Leave") { dismiss() }
                .font(KWType.bodyStrong)
                .foregroundStyle(KW.ink)
                .frame(minWidth: 120, minHeight: KWSpace.touch)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(KWSpace.xl)
        .background { PaperPanel() }
        .padding(KWSpace.xl)
    }

    // MARK: Actions

    private func play(_ word: LexiconWord, after delay: Duration = .zero) {
        audio.play(url: session.audioURL(for: word), after: delay)
    }

    private func beginStep() {
        replays = 0
        guard let word = model.wordSpokenOnArrival else { return }
        if model.question?.prompt == .audio {
            play(word)
        } else if !voiceOver, session.audioURL(for: word) != nil {
            // VoiceOver is reading the page, so the recording would talk over it. The pause lets the page slide in.
            play(word, after: .milliseconds(350))
        }
    }

    private func react() {
        guard let feedback = model.feedback else { return }
        switch feedback {
        case .correct, .finished: session.cues.play(model.settled ? .correct : .matched)
        case .tryAgain, .notQuite: session.cues.play(.tryAgain)
        }
        // The word follows its cue instead of talking over it.
        let pause = Duration.milliseconds(320)
        if feedback == .notQuite || feedback == .tryAgain, session.content.features.hearts { hearts = max(1, hearts - 1) }
        // Hearing the word closes every question that did not already start with it.
        if model.settled, let word = answeredWord, model.question?.prompt != .audio { play(word, after: pause) }
        if case .memory(let challenge)? = model.activity, feedback == .correct || feedback == .finished,
           let word = challenge.cards.first(where: { $0.wordId == model.lastMatched })?.word { play(word, after: pause) }

        var words = [model.settled ? feedbackLine : feedback == .correct ? "Matched" : "Not that one. Try again"].compactMap { $0 }
        if model.settled, let word = answeredWord { words.append("\(word.preferredForm ?? ""), \(word.english)") }
        AccessibilityNotification.Announcement(words.joined(separator: ". ")).post()
    }

    private func advance() {
        guard finish == nil else { return }
        var finished = false
        withAnimation(reduceMotion ? nil : KW.gentle) { finished = model.advance() }
        guard finished else {
            AccessibilityNotification.ScreenChanged().post()
            return
        }
        let before = planUnits()
        // The attempt ID makes a second tap, or a retry after a failed save, safe to record.
        guard let outcome = session.record(attemptId: model.attemptId, lessonId: lesson.id, answers: model.answers, memoryPerfect: model.memoryPerfect) else { return }
        audio.stop()
        let result = LessonFinish(lesson: pathLesson, outcome: outcome, before: before, after: planUnits(), content: session.content)
        withAnimation(reduceMotion ? nil : KW.gentle) { finish = result }
    }

    private func planUnits() -> [PathUnit] {
        LessonPlanner().units(content: session.content, profile: session.profile, entitlements: session.entitlements)
    }

    /// Counts a quick round down. Pauses while the app is away or the exit question is open, and
    /// is off for VoiceOver, where listening to the choices takes longer than the limit.
    private func runTimer() async {
        guard case .quick(let quick)? = model.activity, let seconds = quick.seconds, !voiceOver,
              !model.settled, !confirmExit, scenePhase == .active, finish == nil else { return }
        if remaining <= 0 || timedStep != stepId { remaining = seconds; timedStep = stepId }
        while remaining > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            remaining -= 1
        }
        model.timeRanOut()
    }

    @State private var timedStep = ""
}
