import SwiftUI

struct ModeWelcomeView: View {
    @ObservedObject var session: LearningSession
    @State private var selection: LearnerMode?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KWSpace.xl) {
                HeroText("Kashir\nWords", size: 68, lines: 2)
                    .accessibilityLabel("Kashir Words")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, KWSpace.xxl)
                HStack(alignment: .bottom, spacing: KWSpace.s) {
                    Text("How do you want to learn?").font(KWType.title).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize {
                        // Sheen stands on the first choice.
                        SheenMascot(state: selection == nil ? .waving : .jumping, size: 112).padding(.bottom, -KWSpace.xl - 7).padding(.top, -64)
                    }
                }
                VStack(spacing: KWSpace.m) {
                    ForEach(LearnerMode.allCases) { mode in choice(mode) }
                }
                Text("You can change this later.").font(KWType.label)
            }
            .foregroundStyle(KW.ink)
            .padding(.horizontal, KWSpace.xl)
            .padding(.bottom, KWSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Start learning") {
                if let selection { session.setMode(selection) }
            }
            .buttonStyle(PlayfulButtonStyle())
            .disabled(selection == nil)
            .padding(.horizontal, KWSpace.xl)
            .padding(.vertical, KWSpace.s)
            .background(BlockTheme(.village).ground)
        }
        .background { ranges }
    }

    private func choice(_ mode: LearnerMode) -> some View {
        let chosen = selection == mode
        return Button {
            withAnimation(reduceMotion ? nil : KW.press) { selection = mode }
        } label: {
            HStack(spacing: KWSpace.l) {
                VStack(alignment: .leading, spacing: KWSpace.xs) {
                    Text(mode.title).font(KWType.word).lineLimit(1).minimumScaleFactor(0.5)
                    Text(mode.detail).font(KWType.body)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle").font(.title.weight(.bold))
            }
            .foregroundStyle(chosen ? KW.cream : KW.ink)
            .padding(KWSpace.xl)
            .background(chosen ? KW.ink : .white, in: RoundedRectangle(cornerRadius: KW.radiusCard, style: .continuous))
        }
        .buttonStyle(ChoicePressStyle())
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// Three places seen one behind the other: the journey ahead.
    private var ranges: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                BlockTheme(.snowyMountains).ground
                RangeShape(seed: 34, rise: 110).fill(BlockTheme(.flowerMeadows).ground).frame(height: geo.size.height * 0.62)
                RangeShape(seed: 8, rise: 90).fill(BlockTheme(.village).ground).frame(height: geo.size.height * 0.3)
            }
        }
        .ignoresSafeArea()
    }
}

struct ProfileScreen: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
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
                            VStack(alignment: .leading, spacing: 6) {
                                HeroText(session.profile.nickname.isEmpty ? "Friend" : session.profile.nickname, size: 44)
                                Text("This app never sends your name.").font(KWType.label)
                            }
                            Spacer(minLength: 0)
                            SheenMascot(mood: .happy, size: 116, waves: true, accent: SheenPheran(avatarId: session.profile.avatarId).color)
                        }
                        statGrid
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Nickname")
                                    .font(KWType.title)
                                TextField("Nickname", text: $nicknameDraft, prompt: Text("A name Sheen can say").foregroundStyle(KW.ink.opacity(0.65)))
                                    .textInputAutocapitalization(.words)
                                    .padding(12)
                                    .background(KW.cream, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .onSubmit { session.setNickname(nicknameDraft) }
                                Button("Save name") { session.setNickname(nicknameDraft) }
                                    .buttonStyle(PlayfulButtonStyle())
                            }
                        }
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Sheen’s pheran")
                                    .font(KWType.title)
                                HStack(spacing: 10) {
                                    ForEach(SheenPheran.allCases) { pheran in
                                        let chosen = SheenPheran(avatarId: session.profile.avatarId) == pheran
                                        Button {
                                            session.setAvatar(pheran.rawValue)
                                        } label: {
                                            Circle()
                                                .fill(pheran.color)
                                                .frame(width: 44, height: 44)
                                                .padding(5)
                                                .overlay(Circle().strokeBorder(KW.ink, lineWidth: chosen ? 3 : 0))
                                        }
                                        .accessibilityLabel("\(pheran.title) pheran")
                                        .accessibilityAddTraits(chosen ? .isSelected : [])
                                        .buttonStyle(ChoicePressStyle())
                                    }
                                }
                            }
                        }
                        SoftCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("How you learn")
                                    .font(KWType.title)
                                ForEach(LearnerMode.allCases) { mode in
                                    Button {
                                        session.setMode(mode)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(mode.title).font(.body.weight(.semibold))
                                                Text(mode.detail).font(.subheadline).foregroundStyle(KW.ink.opacity(0.75))
                                            }
                                            Spacer()
                                            if session.profile.mode == mode {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(KW.ink)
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
                            Label("For grown-ups", systemImage: "lock.shield")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(PlayfulButtonStyle())
                    }
                    .padding(20)
                }
            }
            .environment(\.blockTheme, BlockTheme(.dalLake))
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .tint(KW.ink)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.tint(KW.ink)
                }
            }
            .onAppear { nicknameDraft = session.profile.nickname }
            .sheet(isPresented: $showParent) {
                ParentNotesView(session: session)
            }
        }
    }

    private var statGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: textSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
            stat("XP", "\(session.profile.xp)")
            stat("Stars", "\(session.profile.totalStars)")
            stat("Lessons", "\(session.profile.lessonsCompleted)/\(lessonsTotal)")
            stat("Words", "\(session.profile.wordsLearned)")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(KWType.display).lineLimit(1).minimumScaleFactor(0.5)
            Text(title).font(KWType.label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(KW.ink)
        .padding(KWSpace.l)
        .accessibilityElement(children: .combine)
        .background(.white, in: RoundedRectangle(cornerRadius: KW.radiusButton, style: .continuous))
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
                Text("Sounds and touch").font(KWType.title)
                Toggle("Little sounds", isOn: $sounds).frame(minHeight: KWSpace.touch)
                Toggle("Vibration", isOn: $haptics).frame(minHeight: KWSpace.touch)
                Text("Words are always spoken.").font(.subheadline).foregroundStyle(KW.ink.opacity(0.7))
            }
            .tint(KW.ink)
        }
    }
}

/// Learning notes, and the ways out of the app. Links always need a grown-up's answer first; the notes
/// only when the `parentalGate` feature is on.
struct ParentNotesView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var unlocked = false
    @State private var asking = false
    @State private var entry = ""
    @State private var missed = false
    @State private var puzzle: (left: Int, right: Int, answer: Int) = (4, 3, 7)

    var body: some View {
        NavigationStack {
            ScrollView {
                if asking || (session.content.features.parentalGate && !unlocked) {
                    gate.padding(KWSpace.xl)
                } else {
                    notes.padding(KWSpace.xl)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KW.cream.ignoresSafeArea())
            .navigationTitle("For grown-ups")
            .navigationBarTitleDisplayMode(.inline)
            .tint(KW.ink)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.tint(KW.ink)
                }
            }
            .onAppear {
                puzzle = ParentGate.puzzle(seed: UInt64(session.profile.xp + 17))
            }
        }
    }

    private var gate: some View {
        VStack(spacing: 16) {
            Text("This part is for grown-ups.")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("What is \(puzzle.left) × \(puzzle.right)?")
                .font(.title2.weight(.bold))
            if missed {
                Text("That is not the answer yet.")
                    .font(.subheadline)
                    .foregroundStyle(KW.ink)
            }
            TextField("Answer", text: $entry)
                .keyboardType(.numberPad)
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button("Open") {
                if Int(entry) == puzzle.answer {
                    unlocked = true
                    asking = false
                } else {
                    missed = true
                }
            }
            .buttonStyle(PlayfulButtonStyle())
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No account is required. The app never sends the name. When sync is on, lesson results are sent with a random number instead.")
                .font(.subheadline)
                .foregroundStyle(KW.ink.opacity(0.7))
            Text("\(session.profile.lessonsCompleted) lessons finished, \(session.profile.wordsLearned) words practiced correctly, \(session.profile.totalStars) stars.")
                .font(.body)
            ForEach(session.content.courses.flatMap(\.units)) { unit in
                VStack(alignment: .leading, spacing: 4) {
                    Text(unit.title).font(KWType.title)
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
            Text("Say hello").font(KWType.title).accessibilityAddTraits(.isHeader).padding(.top, KWSpace.s)
            if unlocked {
                contact("Email", "envelope", "mailto:iamyaseenmajeed@gmail.com?subject=From%20Kashir%20App")
                contact("LinkedIn", "link", "https://www.linkedin.com/in/yaseenmajeed/")
                contact("Twitter", "bubble.left", "https://twitter.com/iamyaseenmajeed")
            } else {
                Button("Contact us") { asking = true }.buttonStyle(PlayfulButtonStyle())
            }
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
                .background(.white, in: RoundedRectangle(cornerRadius: KW.radiusChip, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
