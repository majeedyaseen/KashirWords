import SwiftUI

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
    @AppStorage(CueSettings.soundsKey) private var sounds = true
    @AppStorage(CueSettings.hapticsKey) private var haptics = true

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
                        cueBlock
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

    /// Every badge, with how far along the ones still to come are.
    private var achievementBlock: some View {
        SoftCard {
            VStack(alignment: .leading, spacing: KWSpace.l) {
                Text("Badges").font(KWType.title).accessibilityAddTraits(.isHeader)
                BadgeShelf(
                    badges: AchievementCatalog.all(economy: session.content.economy, totalLessons: lessonsTotal),
                    profile: session.profile
                )
            }
        }
    }

    private var cueBlock: some View {
        SoftCard {
            VStack(alignment: .leading, spacing: KWSpace.s) {
                Text("Sounds and touch").font(.headline)
                Toggle("Little sounds", isOn: $sounds).frame(minHeight: KWSpace.touch)
                Toggle("Vibration", isOn: $haptics).frame(minHeight: KWSpace.touch)
                Text("Words are always spoken.").font(.subheadline).foregroundStyle(KW.ink.opacity(0.7))
            }
            .tint(KW.pine)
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
