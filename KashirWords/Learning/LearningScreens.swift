import AVFoundation
import SwiftUI
import UIKit

enum LearningTheme {
    static let background = Color(red: 0.99, green: 0.96, blue: 0.91)
    static let card = Color.white
    static let ink = Color(red: 0.18, green: 0.14, blue: 0.11)
    static let saffron = Color(red: 0.86, green: 0.42, blue: 0.12)
    static let pine = Color(red: 0.11, green: 0.38, blue: 0.30)
    static let moss = Color(red: 0.86, green: 0.93, blue: 0.88)
    static let blush = Color(red: 0.98, green: 0.90, blue: 0.84)
    static let mist = Color(red: 0.93, green: 0.90, blue: 0.84)
}

struct RootView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView("Opening Kashir Words")
                    .tint(LearningTheme.saffron)
            case .failed(let message):
                VStack(spacing: 16) {
                    Text("Kashir Words could not open the lessons.")
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    Text(message)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try again", action: model.load)
                        .buttonStyle(PrimaryButtonStyle())
                }
                .padding(24)
            case .ready(let session):
                ReadyView(session: session)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LearningTheme.background.ignoresSafeArea())
        .foregroundStyle(LearningTheme.ink)
    }
}

struct ReadyView: View {
    @ObservedObject var session: LearningSession

    var body: some View {
        Group {
            if session.profile.mode == nil && session.content.features.learnerModePicker {
                ModePickerView(session: session)
            } else {
                NavigationStack {
                    PathMapView(session: session)
                }
            }
        }
        .onAppear {
            if session.profile.mode == nil && !session.content.features.learnerModePicker {
                session.setMode(.picture)
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { session.lastError != nil },
                set: { if !$0 { session.lastError = nil } }
            )
        ) {
            Button("OK") { session.lastError = nil }
        } message: {
            Text(session.lastError ?? "")
        }
    }
}

struct ModePickerView: View {
    @ObservedObject var session: LearningSession
    @State private var selection: LearnerMode?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Kashir Words")
                    .font(.largeTitle.weight(.bold))
                Text("Learn Kashmiri one playful step at a time. This choice stays on this iPhone.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            ForEach(LearnerMode.allCases) { mode in
                Button {
                    selection = mode
                } label: {
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: mode == .picture ? "photo.on.rectangle.angled" : "textformat.abc")
                            .font(.title2)
                            .foregroundStyle(LearningTheme.saffron)
                            .frame(width: 36)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(mode.title)
                                .font(.title3.weight(.bold))
                            Text(mode.detail)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if selection == mode {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(LearningTheme.pine)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LearningTheme.card, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(selection == mode ? LearningTheme.pine : Color.clear, lineWidth: 3)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == mode ? .isSelected : [])
            }

            Spacer()

            Button("Start learning") {
                if let selection {
                    session.setMode(selection)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(selection == nil)
        }
        .padding(24)
    }
}

struct PathMapView: View {
    @ObservedObject var session: LearningSession
    @State private var selectedLesson: PathLesson?
    @State private var showProfile = false

    private var units: [PathUnit] {
        LessonPlanner().units(
            content: session.content,
            profile: session.profile,
            entitlements: session.entitlements
        )
    }

    private var continueLesson: PathLesson? {
        LessonPlanner().continueLesson(
            content: session.content,
            profile: session.profile,
            entitlements: session.entitlements
        )
    }

    private var hasOpenLesson: Bool {
        units.flatMap(\.lessons).contains { $0.availability == .available }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 14) {
                    Image("chinar")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your path")
                            .font(.title.weight(.bold))
                        Text("\(session.profile.xp) XP")
                            .font(.headline)
                            .foregroundStyle(LearningTheme.saffron)
                    }
                }

                if let continueLesson {
                    Button(hasOpenLesson ? "Continue" : "Practice again") {
                        selectedLesson = continueLesson
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                ForEach(units) { unit in
                    VStack(alignment: .leading, spacing: 12) {
                        Label(unit.title, systemImage: unit.symbolName)
                            .font(.title3.weight(.semibold))
                        HStack(alignment: .top, spacing: 16) {
                            ForEach(unit.lessons) { lesson in
                                lessonNode(lesson)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LearningTheme.card, in: RoundedRectangle(cornerRadius: 22))
                }
            }
            .padding(20)
        }
        .background(LearningTheme.background)
        .navigationTitle("Kashir Words")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showProfile = true
                } label: {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Profile")
            }
        }
        .navigationDestination(item: $selectedLesson) { lesson in
            LessonPlayerView(unit: lesson.unit, lesson: lesson.lesson, session: session)
        }
        .sheet(isPresented: $showProfile) {
            ProfileView(session: session)
        }
    }

    private func lessonNode(_ lesson: PathLesson) -> some View {
        let tappable = lesson.availability == .available || lesson.availability == .completed
        return Button {
            if tappable {
                selectedLesson = lesson
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(fill(for: lesson.availability))
                        .frame(width: 74, height: 74)
                    nodeIcon(for: lesson)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(foreground(for: lesson.availability))
                }
                Text(lesson.lesson.title)
                    .font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .frame(width: 96)
                if lesson.availability == .lockedEntitlement && session.content.features.subscriptions {
                    Text("Kashir Plus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LearningTheme.saffron)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!tappable)
        .accessibilityLabel(accessibilityLabel(for: lesson))
    }

    private func fill(for availability: LessonAvailability) -> Color {
        switch availability {
        case .available: return LearningTheme.saffron
        case .completed: return LearningTheme.pine
        case .upcoming: return LearningTheme.mist
        case .lockedEntitlement: return LearningTheme.mist
        }
    }

    private func foreground(for availability: LessonAvailability) -> Color {
        switch availability {
        case .available, .completed: return .white
        case .upcoming, .lockedEntitlement: return LearningTheme.ink.opacity(0.45)
        }
    }

    @ViewBuilder
    private func nodeIcon(for lesson: PathLesson) -> some View {
        switch lesson.availability {
        case .available:
            Image(systemName: "play.fill")
        case .completed:
            Text("\(lesson.stars)")
        case .upcoming:
            Image(systemName: "circle")
        case .lockedEntitlement:
            Image(systemName: "lock.fill")
        }
    }

    private func accessibilityLabel(for lesson: PathLesson) -> String {
        switch lesson.availability {
        case .available:
            return "\(lesson.lesson.title), ready to play"
        case .completed:
            return "\(lesson.lesson.title), completed with \(lesson.stars) stars"
        case .upcoming:
            return "\(lesson.lesson.title), later on the path"
        case .lockedEntitlement:
            return "\(lesson.lesson.title), locked"
        }
    }
}

struct LessonPlayerView: View {
    let unit: CurriculumUnit
    let lesson: CurriculumLesson
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @StateObject private var audio = WordAudioPlayer()

    @State private var exercises: [Exercise] = []
    @State private var index = 0
    @State private var selectedId: String?
    @State private var answered = false
    @State private var results: [LessonAnswer] = []
    @State private var outcome: LessonOutcome?
    @State private var prepared = false

    private var exercise: Exercise? {
        guard exercises.indices.contains(index) else { return nil }
        return exercises[index]
    }

    var body: some View {
        VStack(spacing: 18) {
            if let outcome {
                celebration(outcome)
            } else if let exercise {
                question(exercise)
            } else {
                ProgressView("Preparing the lesson")
                    .frame(maxHeight: .infinity)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LearningTheme.background.ignoresSafeArea())
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: prepareIfNeeded)
        .onChange(of: index) { _, _ in
            playCurrent()
        }
    }

    private func question(_ exercise: Exercise) -> some View {
        VStack(spacing: 18) {
            progressDots
            prompt(for: exercise)
            choices(for: exercise)
            Button(index + 1 < exercises.count ? "Next" : "Finish") {
                advance()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!answered)
            .opacity(answered ? 1 : 0)
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(exercises.indices, id: \.self) { dot in
                Capsule()
                    .fill(dot <= index ? LearningTheme.saffron : LearningTheme.mist)
                    .frame(height: 8)
            }
        }
        .accessibilityLabel("Question \(index + 1) of \(exercises.count)")
    }

    private func prompt(for exercise: Exercise) -> some View {
        VStack(spacing: 12) {
            Button {
                audio.play(resourcePath: exercise.prompt.audio)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.white)
                    .frame(width: 84, height: 84)
                    .background(LearningTheme.pine, in: Circle())
            }
            .accessibilityLabel("Play the word")

            if exercise.kind == .romanChooseEnglish {
                Text(exercise.prompt.kashmiriRoman)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("Tap the English word")
                    .foregroundStyle(.secondary)
            } else if exercise.kind == .listenChooseRoman {
                Text("Listen, then tap the Kashmiri word")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
            } else {
                Text("Listen, then tap the picture")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func choices(for exercise: Exercise) -> some View {
        let columns = exercise.kind == .listenChooseVisual
            ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            : [GridItem(.flexible())]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(exercise.choices.enumerated()), id: \.element.id) { position, word in
                Button {
                    choose(word, in: exercise)
                } label: {
                    choiceLabel(word, in: exercise)
                }
                .buttonStyle(.plain)
                .disabled(answered)
                .accessibilityLabel(choiceAccessibility(word, position: position + 1, in: exercise))
            }
        }
    }

    @ViewBuilder
    private func choiceLabel(_ word: LexiconWord, in exercise: Exercise) -> some View {
        let state = choiceState(word, in: exercise)
        VStack(spacing: 8) {
            if exercise.kind == .listenChooseVisual {
                WordVisualView(visual: word.visual, size: 64)
                if answered {
                    Text(word.english)
                        .font(.headline)
                }
            } else if exercise.kind == .listenChooseRoman {
                Text(word.kashmiriRoman)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
            } else {
                Text(word.english)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(LearningTheme.ink)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: exercise.kind == .listenChooseVisual ? 120 : 72)
        .background(state.background, in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(state.border, lineWidth: 2)
        )
    }

    private func choiceState(_ word: LexiconWord, in exercise: Exercise) -> (background: Color, border: Color) {
        guard answered else {
            return (LearningTheme.card, Color.clear)
        }
        if word.id == exercise.correctWordId {
            return (LearningTheme.moss, LearningTheme.pine)
        }
        if word.id == selectedId {
            return (LearningTheme.blush, LearningTheme.saffron)
        }
        return (LearningTheme.card, Color.clear)
    }

    private func choiceAccessibility(_ word: LexiconWord, position: Int, in exercise: Exercise) -> String {
        if answered {
            let verdict = word.id == exercise.correctWordId ? "correct" : "not this one"
            return "\(word.english), \(verdict)"
        }
        return "Choice \(position)"
    }

    private func celebration(_ outcome: LessonOutcome) -> some View {
        VStack(spacing: 18) {
            Spacer()
            Image("chinar")
                .resizable()
                .scaledToFit()
                .frame(width: 140, height: 140)
                .accessibilityHidden(true)
            Text("You did it")
                .font(.largeTitle.weight(.bold))
            HStack(spacing: 8) {
                ForEach(1...3, id: \.self) { star in
                    Image(systemName: star <= outcome.stars ? "star.fill" : "star")
                        .font(.title)
                        .foregroundStyle(star <= outcome.stars ? LearningTheme.saffron : LearningTheme.mist)
                }
            }
            .accessibilityLabel("\(outcome.stars) stars")
            Text("\(outcome.correctCount) of \(outcome.totalCount) correct")
                .font(.title3)
            Text("+\(outcome.xpEarned) XP")
                .font(.title2.weight(.bold))
                .foregroundStyle(LearningTheme.pine)
            Spacer()
            Button("Continue") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    private func prepareIfNeeded() {
        guard !prepared else { return }
        prepared = true
        let activeMode = session.profile.mode ?? .picture
        exercises = ExerciseGenerator().makeSession(
            lesson: lesson,
            wordsById: session.content.wordsById,
            distractorPool: session.content.words(in: unit),
            mode: activeMode,
            seed: ExerciseGenerator.stableSeed(for: lesson.id)
        )
        playCurrent()
    }

    private func playCurrent() {
        guard let exercise else { return }
        audio.play(resourcePath: exercise.prompt.audio)
    }

    private func choose(_ word: LexiconWord, in exercise: Exercise) {
        guard !answered else { return }
        answered = true
        selectedId = word.id
        let correct = word.id == exercise.correctWordId
        results.append(LessonAnswer(wordId: exercise.prompt.id, correct: correct))
        UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .warning)
    }

    private func advance() {
        guard answered, outcome == nil else { return }
        if index + 1 < exercises.count {
            index += 1
            answered = false
            selectedId = nil
        } else if let recorded = session.record(lessonId: lesson.id, answers: results, economy: session.content.economy) {
            outcome = recorded
        }
    }
}

struct ProfileView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(session.profile.xp) XP")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(LearningTheme.saffron)
                        Text("Progress stays on this iPhone.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("How you learn")
                            .font(.headline)
                        ForEach(LearnerMode.allCases) { mode in
                            Button {
                                session.setMode(mode)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mode.title)
                                            .font(.body.weight(.semibold))
                                        Text(mode.detail)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if session.profile.mode == mode {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(LearningTheme.pine)
                                    }
                                }
                                .padding(14)
                                .background(LearningTheme.card, in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if session.content.features.dailyGoal, let goal = session.content.economy.dailyGoalOptions.first {
                        Text("Daily goal choices start at \(goal) XP.")
                            .font(.subheadline)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("About")
                            .font(.headline)
                        Text("Kashir Words helps children practice Kashmiri offline. Lessons, sounds, and rewards stay on the device.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Say hello")
                            .font(.headline)
                        contactButton("Email", systemImage: "envelope") {
                            open("mailto:iamyaseenmajeed@gmail.com?subject=From%20Kashir%20App")
                        }
                        contactButton("LinkedIn", systemImage: "link") {
                            open("https://www.linkedin.com/in/yaseenmajeed/")
                        }
                        contactButton("Twitter", systemImage: "bubble.left") {
                            open("https://twitter.com/iamyaseenmajeed")
                        }
                    }
                }
                .padding(20)
            }
            .background(LearningTheme.background)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func contactButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(LearningTheme.card, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        openURL(url)
    }
}

struct WordVisualView: View {
    let visual: WordVisual
    var size: CGFloat = 72

    var body: some View {
        switch visual.kind {
        case .emoji:
            Text(visual.value)
                .font(.system(size: size))
        case .numeral:
            Text(visual.value)
                .font(.system(size: size * 0.62, weight: .bold, design: .rounded))
        case .color:
            Circle()
                .fill(Color(hex: visual.value))
                .frame(width: size, height: size)
                .overlay(Circle().stroke(LearningTheme.ink.opacity(0.12), lineWidth: 1))
        case .symbol:
            Image(systemName: visual.value)
                .font(.system(size: size * 0.55))
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(LearningTheme.saffron)
            )
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.85 : 1))
    }
}

final class WordAudioPlayer: ObservableObject {
    private var player: AVAudioPlayer?

    func play(resourcePath: String, bundle: Bundle = .main) {
        guard let fileURL = Self.url(for: resourcePath, in: bundle) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: fileURL)
            player?.prepareToPlay()
            player?.play()
        } catch {
            player = nil
        }
    }

    static func url(for resourcePath: String, in bundle: Bundle) -> URL? {
        if let direct = bundle.url(forResource: resourcePath, withExtension: nil) {
            return direct
        }
        let nsPath = resourcePath as NSString
        let fileName = (nsPath.lastPathComponent as NSString)
        let subdirectory = nsPath.deletingLastPathComponent
        let name = fileName.deletingPathExtension
        let ext = fileName.pathExtension
        if let nested = bundle.url(
            forResource: name,
            withExtension: ext.isEmpty ? nil : ext,
            subdirectory: subdirectory.isEmpty ? nil : subdirectory
        ) {
            return nested
        }
        if let path = bundle.path(forResource: resourcePath, ofType: nil) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}

private extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}
