import Foundation

/// The state of one lesson being played: what is on screen, what the learner did, and the
/// answers to record. Views send intents; all answer checking happens here.
@MainActor
final class LessonPlayModel: ObservableObject {
    enum Feedback: Equatable { case correct, tryAgain, notQuite, finished }

    let plan: LessonPlan
    /// Identifies this play-through, so it is rewarded once.
    let attemptId = UUID()
    @Published private(set) var index = 0
    @Published private(set) var answers: [LessonAnswer] = []
    /// The activity (or quick round) is answered and the learner can move on.
    @Published private(set) var settled = false
    /// Last thing that happened, with a counter so the same feedback can repeat.
    @Published private(set) var feedback: Feedback?
    @Published private(set) var feedbackCount = 0
    @Published private(set) var memoryPerfect = false

    // Choice and quick rounds
    @Published private(set) var selectedId: UUID?
    @Published private(set) var quickIndex = 0
    @Published private(set) var ranOutOfTime = false
    // Matching boards and memory
    @Published private(set) var matched: Set<UUID> = []
    @Published private(set) var missed: Set<UUID> = []
    @Published private(set) var faceUp: [String] = []
    /// The word of the latest matched pair.
    @Published private(set) var lastMatched: UUID?
    private var seenCards: Set<String> = []
    private var mismatches = 0
    // Word building
    @Published private(set) var placed: [BuildTile] = []
    private var buildMisses = 0

    init(plan: LessonPlan) {
        self.plan = plan
        settled = isUnscored
    }

    var activity: PlayActivity? { plan.activities.indices.contains(index) ? plan.activities[index] : nil }
    var isLast: Bool {
        if case .quick(let quick)? = activity, quickIndex + 1 < quick.rounds.count { return false }
        return index + 1 >= plan.activities.count
    }
    var progress: Double { plan.activities.isEmpty ? 0 : Double(index) / Double(plan.activities.count) }
    /// Two different memory cards are showing and must be turned back.
    var hasOpenMismatch: Bool { faceUp.count == 2 }

    /// The multiple-choice question on screen, from a choice activity or a quick round.
    var question: ChoiceQuestion? {
        switch activity {
        case .choice(let question): return question
        case .quick(let quick): return quick.rounds.indices.contains(quickIndex) ? quick.rounds[quickIndex] : nil
        default: return nil
        }
    }

    /// The word to say when a question opens: one it already shows or asks about by ear. A question
    /// that asks for the Kashmiri word stays quiet, because saying it would give the answer away.
    var wordSpokenOnArrival: LexiconWord? {
        switch question?.prompt {
        case .audio, .written: return question?.word
        case .picture, .translation, nil: return nil
        }
    }

    private var isUnscored: Bool { if case .discover? = activity { return true } else { return false } }

    // MARK: Choice

    func choose(_ wordId: UUID) {
        guard !settled, let question, question.choices.contains(where: { $0.id == wordId }) else { return }
        selectedId = wordId
        let correct = question.isCorrect(wordId)
        record(question.word.id, correct: correct, review: question.isReview)
        settle(correct ? .correct : .notQuite)
    }

    func timeRanOut() {
        guard !settled, case .quick? = activity, let question else { return }
        ranOutOfTime = true
        record(question.word.id, correct: false, review: question.isReview)
        settle(.notQuite)
    }

    // MARK: Matching

    /// Brings a token to a target. A wrong target costs that word its point but not the board.
    @discardableResult
    func match(token: UUID, target: UUID) -> Bool {
        guard !settled, case .match(let board)? = activity, !matched.contains(token), !matched.contains(target),
              board.tokens.contains(where: { $0.id == token }), board.targets.contains(where: { $0.id == target }) else { return false }
        guard token == target else {
            missed.insert(token)
            say(.tryAgain)
            return false
        }
        matched.insert(token)
        lastMatched = token
        if matched.count == board.tokens.count {
            board.tokens.forEach { record($0.id, correct: !missed.contains($0.id)) }
            settle(missed.isEmpty ? .correct : .finished)
        } else {
            say(.correct)
        }
        return true
    }

    // MARK: Memory

    func flip(_ cardId: String) {
        guard !settled, faceUp.count < 2, !faceUp.contains(cardId), case .memory(let challenge)? = activity,
              let card = challenge.cards.first(where: { $0.id == cardId }), !matched.contains(card.wordId) else { return }
        faceUp.append(cardId)
        defer { seenCards.insert(cardId) }
        guard faceUp.count == 2, let first = challenge.cards.first(where: { $0.id == faceUp[0] }) else { return }
        guard first.wordId == card.wordId else {
            mismatches += 1
            // Turning cards over blindly is how the game works. It is only a miss when the
            // learner had already seen where the first card's partner was.
            if let partner = challenge.cards.first(where: { $0.wordId == first.wordId && $0.id != first.id }), seenCards.contains(partner.id) {
                missed.insert(first.wordId)
            }
            say(.tryAgain)
            return
        }
        matched.insert(card.wordId)
        lastMatched = card.wordId
        faceUp = []
        if matched.count == challenge.pairCount {
            var recorded = Set<UUID>()
            for word in challenge.cards.map(\.wordId) where recorded.insert(word).inserted {
                record(word, correct: !missed.contains(word))
            }
            memoryPerfect = memoryPerfect || mismatches == 0
            settle(missed.isEmpty ? .correct : .finished)
        } else {
            say(.correct)
        }
    }

    func turnBackMismatch() {
        if hasOpenMismatch { faceUp = [] }
    }

    // MARK: Word building

    func place(_ tile: BuildTile) {
        guard !settled, case .build(let challenge)? = activity, challenge.tiles.contains(tile), !placed.contains(tile) else { return }
        placed.append(tile)
        guard placed.count == challenge.solution.count else { return }
        if placed.map(\.text) == challenge.solution {
            record(challenge.word.id, correct: buildMisses == 0)
            settle(buildMisses == 0 ? .correct : .finished)
        } else {
            buildMisses += 1
            placed = []
            say(.tryAgain)
        }
    }

    func removeLastTile() {
        guard !settled, !placed.isEmpty else { return }
        placed.removeLast()
    }

    func revealWord() {
        guard !settled, case .build(let challenge)? = activity else { return }
        placed = challenge.solution.reduce(into: []) { used, piece in
            if let tile = challenge.tiles.first(where: { $0.text == piece && !used.contains($0) }) { used.append(tile) }
        }
        record(challenge.word.id, correct: false)
        settle(.notQuite)
    }

    // MARK: Moving on

    /// Moves to the next round or activity. Returns `true` when the lesson is over.
    func advance() -> Bool {
        guard settled else { return false }
        if isLast { return true }
        if case .quick(let quick)? = activity, quickIndex + 1 < quick.rounds.count {
            quickIndex += 1
        } else {
            index += 1
            quickIndex = 0
        }
        selectedId = nil
        ranOutOfTime = false
        matched = []
        missed = []
        faceUp = []
        seenCards = []
        mismatches = 0
        placed = []
        buildMisses = 0
        feedback = nil
        settled = isUnscored
        return false
    }

    private func record(_ wordId: UUID, correct: Bool, review: Bool = false) {
        answers.append(LessonAnswer(wordId: wordId, correct: correct, isReview: review, exercise: activity?.type))
    }

    private func settle(_ feedback: Feedback) {
        settled = true
        say(feedback)
    }

    private func say(_ feedback: Feedback) {
        self.feedback = feedback
        feedbackCount += 1
    }
}
