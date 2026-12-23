import SwiftUI

struct CelebrationView: View {
    var outcome: LessonOutcome
    var lessonTitle: String
    var words: [LexiconWord]
    var showAchievements: Bool
    var nextTitle: String?
    var onNext: () -> Void
    var onPath: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownXP = 0

    var body: some View {
        ZStack {
            ConfettiBurst(active: !reduceMotion)
            ScrollView {
                VStack(spacing: 16) {
                    SheenMascot(mood: .celebrating, size: 180, waves: true)
                        .padding(.top, 8)
                    Text("You did it")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(KW.ink)
                    Text(lessonTitle)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(KW.pine)
                    StarRow(filled: outcome.stars, font: .system(size: 40))
                    HStack(spacing: 16) {
                        summaryPill(title: "XP", value: "+\(shownXP)")
                        summaryPill(title: "Correct", value: "\(outcome.correctCount)/\(outcome.totalCount)")
                    }
                    if !words.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Words in this lesson")
                                .font(.headline)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(words) { word in
                                        VStack(spacing: 4) {
                                            WordIllustration(word: word, size: 64)
                                            Text(word.preferredForm ?? "")
                                                .font(.caption.weight(.bold))
                                                .lineLimit(1)
                                        }
                                        .frame(width: 84)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    if showAchievements && !outcome.newAchievements.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("New badges")
                                .font(.headline)
                            ForEach(outcome.newAchievements, id: \.self) { id in
                                if let badge = AchievementCatalog.find(id) {
                                    HStack(spacing: 12) {
                                        BadgeMedal()
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(badge.title).font(.headline)
                                            Text(badge.detail).font(.subheadline).foregroundStyle(KW.ink.opacity(0.7))
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    Button(nextTitle == nil ? "Back to the path" : "Next: \(nextTitle ?? "")") {
                        if nextTitle == nil { onPath() } else { onNext() }
                    }
                    .buttonStyle(PlayfulButtonStyle())
                    if nextTitle != nil {
                        Button("Back to the path", action: onPath)
                            .font(.headline)
                            .foregroundStyle(KW.pine)
                            .frame(minHeight: 44)
                    }
                }
                .padding(20)
            }
        }
        .onAppear {
            if reduceMotion {
                shownXP = outcome.xpEarned
            } else {
                withAnimation(KW.bouncy) { shownXP = outcome.xpEarned }
            }
        }
    }

    private func summaryPill(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title.weight(.bold))
                .foregroundStyle(KW.pineDeep)
                .contentTransition(.numericText())
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(KW.ink.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct BadgeMedal: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [KW.gold, KW.saffron], startPoint: .top, endPoint: .bottom))
                .frame(width: 54, height: 54)
            ChinarLeaf()
                .fill(Color.white)
                .frame(width: 26, height: 22)
        }
        .shadow(color: KW.gold.opacity(0.4), radius: 6, y: 3)
        .accessibilityHidden(true)
    }
}

struct ModeWelcomeView: View {
    @ObservedObject var session: LearningSession
    @State private var selection: LearnerMode?
    @Namespace private var modeSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            KashmirBackdrop()
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 8) {
                    SheenMascot(mood: .happy, size: 132, waves: true)
                        .modifier(FloatY(active: !reduceMotion, distance: 6))
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Kashir Words")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("Sheen learns Kashmiri with you. This choice stays on this iPhone.")
                            .font(.body)
                            .foregroundStyle(KW.ink.opacity(0.72))
                    }
                }
                ForEach(LearnerMode.allCases) { mode in
                    Button {
                        withAnimation(reduceMotion ? nil : KW.gentle) {
                            selection = mode
                        }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: mode == .picture ? "photo.on.rectangle.angled" : "textformat.abc")
                                .font(.title2)
                                .foregroundStyle(KW.saffronDeep)
                                .frame(width: 56, height: 56)
                                .background(KW.blush, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(mode.title)
                                    .font(.title3.weight(.bold))
                                Text(mode.detail)
                                    .font(.body)
                                    .foregroundStyle(KW.ink.opacity(0.7))
                            }
                            Spacer()
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(Color.white.opacity(0.94))
                        )
                        .overlay {
                            if selection == mode {
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .stroke(KW.pine, lineWidth: 4)
                                    .matchedGeometryEffect(id: "mode-ring", in: modeSpace)
                            }
                        }
                    }
                    .buttonStyle(ChoicePressStyle())
                    .accessibilityAddTraits(selection == mode ? .isSelected : [])
                }
                Spacer()
                Button("Start learning") {
                    if let selection {
                        session.setMode(selection)
                    }
                }
                .buttonStyle(PlayfulButtonStyle())
                .disabled(selection == nil)
            }
            .padding(24)
        }
    }
}

struct ProfileScreen: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var nicknameDraft = ""
    @State private var showParent = false

    private var lessonsTotal: Int {
        session.content.courses.flatMap(\.units).flatMap(\.lessons).count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KashmirBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 14) {
                            SheenMascot(mood: .happy, size: 120, accent: accent(session.profile.avatarId))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(session.profile.nickname.isEmpty ? "Friend" : session.profile.nickname)
                                    .font(.system(.title, design: .rounded, weight: .bold))
                                Text("Progress stays on this iPhone.")
                                    .font(.subheadline)
                                    .foregroundStyle(KW.ink.opacity(0.7))
                            }
                        }
                        statGrid
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Nickname")
                                    .font(.headline)
                                TextField("A name Sheen can say", text: $nicknameDraft)
                                    .textInputAutocapitalization(.words)
                                    .padding(12)
                                    .background(KW.cream, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .onSubmit { session.setNickname(nicknameDraft) }
                                Button("Save name") { session.setNickname(nicknameDraft) }
                                    .buttonStyle(PlayfulButtonStyle(fill: KW.pine))
                            }
                        }
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Sheen’s pheran")
                                    .font(.headline)
                                HStack(spacing: 10) {
                                    ForEach(["sheen", "lake", "pine", "chinar"], id: \.self) { id in
                                        Button {
                                            session.setAvatar(id)
                                        } label: {
                                            Circle()
                                                .fill(accent(id))
                                                .frame(width: 44, height: 44)
                                                .overlay(Circle().stroke(Color.white, lineWidth: session.profile.avatarId == id ? 4 : 0))
                                                .shadow(color: accent(id).opacity(0.35), radius: 4, y: 2)
                                        }
                                        .accessibilityLabel("Pheran \(id)")
                                        .buttonStyle(ChoicePressStyle())
                                    }
                                }
                            }
                        }
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("How you learn")
                                    .font(.headline)
                                ForEach(LearnerMode.allCases) { mode in
                                    Button {
                                        session.setMode(mode)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(mode.title).font(.body.weight(.semibold))
                                                Text(mode.detail).font(.subheadline).foregroundStyle(KW.ink.opacity(0.65))
                                            }
                                            Spacer()
                                            if session.profile.mode == mode {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(KW.pine)
                                            }
                                        }
                                        .padding(12)
                                        .background(KW.cream, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if session.content.features.badges {
                            achievementBlock
                        }
                        Button {
                            showParent = true
                        } label: {
                            Label("Learning notes for grown-ups", systemImage: "lock.shield")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(PlayfulButtonStyle(fill: KW.lakeDeep))
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Say hello")
                                .font(.headline)
                            contact("Email", "envelope", "mailto:iamyaseenmajeed@gmail.com?subject=From%20Kashir%20App")
                            contact("LinkedIn", "link", "https://www.linkedin.com/in/yaseenmajeed/")
                            contact("Twitter", "bubble.left", "https://twitter.com/iamyaseenmajeed")
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { nicknameDraft = session.profile.nickname }
            .sheet(isPresented: $showParent) {
                ParentNotesView(session: session)
            }
        }
    }

    private var statGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            stat("XP", "\(session.profile.xp)")
            stat("Stars", "\(session.profile.totalStars)")
            stat("Lessons", "\(session.profile.lessonsCompleted)/\(lessonsTotal)")
            stat("Words", "\(session.profile.wordsLearned)")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.title2.weight(.bold)).foregroundStyle(KW.pineDeep)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(KW.ink.opacity(0.65))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var achievementBlock: some View {
        SoftCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Badges")
                    .font(.headline)
                if session.profile.achievementIds.isEmpty {
                    Text("Badges appear as you learn. There is no rush.")
                        .font(.subheadline)
                        .foregroundStyle(KW.ink.opacity(0.7))
                } else {
                    ForEach(session.profile.achievementIds, id: \.self) { id in
                        if let badge = AchievementCatalog.find(id) {
                            HStack(spacing: 10) {
                                BadgeMedal()
                                VStack(alignment: .leading) {
                                    Text(badge.title).font(.headline)
                                    Text(badge.detail).font(.caption).foregroundStyle(KW.ink.opacity(0.7))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func accent(_ id: String) -> Color {
        switch id {
        case "lake": return KW.lake
        case "pine": return KW.pine
        case "chinar": return KW.chinar
        default: return KW.saffron
        }
    }

    private func contact(_ title: String, _ symbol: String, _ urlString: String) -> some View {
        Button {
            guard let url = URL(string: urlString) else { return }
            openURL(url)
        } label: {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ParentNotesView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @State private var unlocked = false
    @State private var entry = ""
    @State private var missed = false
    @State private var puzzle: (left: Int, right: Int, answer: Int) = (4, 3, 7)

    var body: some View {
        NavigationStack {
            Group {
                if session.content.features.parentalGate && !unlocked {
                    gate
                } else {
                    notes
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KW.cream.ignoresSafeArea())
            .navigationTitle("Learning notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                puzzle = ParentGate.puzzle(seed: UInt64(session.profile.xp + 17))
            }
        }
    }

    private var gate: some View {
        VStack(spacing: 16) {
            Text("A grown-up can open these notes.")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("What is \(puzzle.left) + \(puzzle.right)?")
                .font(.title2.weight(.bold))
            TextField("Answer", text: $entry)
                .keyboardType(.numberPad)
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button("Open notes") {
                if Int(entry) == puzzle.answer {
                    unlocked = true
                } else {
                    missed = true
                }
            }
            .buttonStyle(PlayfulButtonStyle(fill: KW.pine))
            if missed {
                Text("That sum doesn’t match yet.")
                    .font(.subheadline)
                    .foregroundStyle(KW.saffronDeep)
            }
            Spacer()
        }
    }

    private var notes: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("These notes stay on this iPhone. No account is required.")
                    .font(.subheadline)
                    .foregroundStyle(KW.ink.opacity(0.7))
                Text("\(session.profile.lessonsCompleted) lessons finished, \(session.profile.wordsLearned) words practiced correctly, \(session.profile.totalStars) stars.")
                    .font(.body)
                ForEach(session.content.courses.flatMap(\.units)) { unit in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(unit.title).font(.headline)
                        ForEach(unit.lessons) { lesson in
                            let stat = session.profile.lessonStats[lesson.id]
                            Text("\(lesson.title): \(stat?.stars ?? 0) stars")
                                .font(.subheadline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }
}
