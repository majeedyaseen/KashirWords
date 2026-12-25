import SwiftUI

/// Home is the world itself: a full-bleed adventure map with the learner's stats above it and
/// the next lesson on a signpost below.
struct JourneyHomeView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var route: PathLesson?
    @State private var selection: UUID?
    @State private var showProfile = false
    @State private var showGoal = false
    /// What the map draws. It trails the profile while a lesson is open, so the trail lighting
    /// up and the mist lifting happen when the learner is back and can see them.
    @State private var shownUnits: [PathUnit] = []
    /// XP and stars in the top bar trail in the same way, then count up.
    @State private var shownTotals: Totals?
    @Environment(\.scenePhase) private var scenePhase
    @State private var mascot: MascotState = .waving
    @State private var mascotReaction = 0

    private struct Totals: Equatable { var xp: Int; var stars: Int }
    private var totals: Totals { Totals(xp: session.profile.xp, stars: session.profile.totalStars) }

    private var units: [PathUnit] {
        LessonPlanner().units(content: session.content, profile: session.profile, entitlements: session.entitlements)
    }

    private var nextLesson: PathLesson? {
        LessonPlanner().continueLesson(content: session.content, profile: session.profile, entitlements: session.entitlements)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                AdventureMapView(
                    units: shownUnits.isEmpty ? units : shownUnits,
                    selection: $selection,
                    showsPlusBadge: session.content.features.subscriptions,
                    onPlay: play,
                    companion: { companion }
                )
                .environment(\.sceneParallax, true)
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
            .background(KW.sky.ignoresSafeArea())
            .onAppear {
                if shownTotals == nil { shownTotals = totals }
                if shownUnits.isEmpty {
                    shownUnits = units
                    scrollToCurrent(proxy)
                }
            }
            .task(id: route == nil) {
                guard route == nil else { return }
                await countUp()
                await catchUp(proxy)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { statusBar }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let nextLesson { signpost(nextLesson) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $route) { lesson in
            PlayLessonView(pathLesson: lesson, session: session, route: $route).id(lesson.id)
        }
        .fullScreenCover(isPresented: $showProfile) { ProfileScreen(session: session) }
        .sheet(isPresented: $showGoal) { DailyGoalSheet(session: session) }
        .onChange(of: units) { _, latest in
            if route == nil { shownUnits = latest }
        }
        .task(id: mascotReaction) {
            // Greeting or tap reaction plays out, then Sheen settles.
            try? await Task.sleep(for: .seconds(3.6))
            if !Task.isCancelled { mascot = .idle }
        }
    }

    // MARK: Journey updates

    private func scrollToCurrent(_ proxy: ScrollViewProxy) {
        guard let unit = nextLesson.flatMap({ next in units.first { $0.lessons.contains { $0.id == next.id } } }) else { return }
        proxy.scrollTo(unit.id, anchor: .center)
    }

    private func countUp() async {
        guard let shownTotals, shownTotals != totals else { return }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 350))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { self.shownTotals = totals }
    }

    /// After a lesson closes: let the screen slide back, then play the changes on the map.
    private func catchUp(_ proxy: ScrollViewProxy) async {
        let latest = units
        guard !shownUnits.isEmpty, shownUnits != latest else { return }
        let finished = { (units: [PathUnit]) in units.flatMap(\.lessons).filter { $0.availability == .completed }.count }
        let advanced = finished(latest) > finished(shownUnits)
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 550))
        guard !Task.isCancelled else { return }
        // 1. The finished lesson changes, the trail lights up and Sheen celebrates.
        shownUnits = advanced ? units.keepingClosed(from: shownUnits) : units
        guard advanced else { return }
        react(.celebrating)
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 2200))
        guard !Task.isCancelled else { return }
        // 2. Travel on to the next lesson; 3. if its location was closed, the mist lifts there.
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.2)) { scrollToCurrent(proxy) }
        guard shownUnits != units else { return }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 1300))
        guard !Task.isCancelled else { return }
        shownUnits = units
        react(.waving)
    }

    private func play(_ lesson: PathLesson) {
        selection = nil
        route = lesson
    }

    private func react(_ state: MascotState) {
        mascot = state
        mascotReaction += 1
    }

    // MARK: Pieces

    private var companion: some View {
        Button {
            let playful: [MascotState] = [.jumping, .dancing, .lookingAround, .surprised, .waving]
            react(playful[mascotReaction % playful.count])
        } label: {
            SheenMascot(state: mascot, size: 118, accent: avatarAccent)
        }
        .buttonStyle(ChoicePressStyle())
        .accessibilityHint("Double tap to play")
    }

    private var displayName: String {
        let trimmed = session.profile.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Friend" : trimmed
    }

    private var avatarAccent: Color {
        switch session.profile.avatarId {
        case "lake": return KW.lake
        case "pine": return KW.pine
        case "chinar": return KW.chinar
        default: return KW.saffron
        }
    }

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hello, \(displayName)").font(KWType.title).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(session.profile.lessonsCompleted) of \(units.flatMap(\.lessons).count) lessons")
                        .font(KWType.label).foregroundStyle(KW.ink.opacity(0.75))
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button { showProfile = true } label: {
                    ZStack {
                        ScallopShape().fill(avatarAccent)
                        Text(displayName.prefix(1).uppercased()).font(KWType.heading).foregroundStyle(.white)
                    }
                    .frame(width: 48, height: 48)
                }
                .accessibilityLabel("Profile")
                .buttonStyle(ChoicePressStyle())
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { stats }
                VStack(alignment: .leading, spacing: 4) { stats }
            }
        }
        .foregroundStyle(KW.ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background {
            // Paper with a carved lower edge, continuing under the status bar.
            KW.cream
                .overlay(alignment: .bottom) { LatticeBand().stroke(KW.goldDeep.opacity(0.6), lineWidth: 1).frame(height: 7) }
                .shadow(color: KW.ink.opacity(0.18), radius: 8, y: 3)
                .ignoresSafeArea(edges: .top)
        }
    }

    @ViewBuilder
    private var stats: some View {
        let shown = shownTotals ?? totals
        // Read so that a new day refreshes the goal and streak when the app comes back.
        let days = scenePhase == .background ? 0 : RewardEngine.streak(of: session.profile)
        stat(SparkleShape(), KW.saffron, "\(shown.xp) XP", label: "\(totals.xp) experience points")
        stat(StarShape(), KW.gold, "\(shown.stars)", label: "\(totals.stars) stars")
        if session.content.features.streaks, days > 0 {
            stat(ChinarLeaf(), KW.chinar, days == 1 ? "1 day" : "\(days) days", label: days == 1 ? "1 day of learning" : "\(days) days of learning")
        }
        if session.content.features.dailyGoal {
            Button { showGoal = true } label: { goalBadge }
                .buttonStyle(ChoicePressStyle())
                .accessibilityLabel("Daily goal")
                .accessibilityValue(goalValue)
                .accessibilityHint("Change your goal")
        }
    }

    private func stat<S: Shape>(_ glyph: S, _ color: Color, _ text: String, label: String) -> some View {
        HStack(spacing: 5) {
            glyph.fill(color).overlay(glyph.stroke(KW.ink.opacity(0.25), lineWidth: 0.7)).frame(width: 18, height: 18)
            Text(text).font(KWType.counter).lineLimit(1).fixedSize().contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var goal: Int? { session.profile.dailyGoal.flatMap { $0 > 0 ? $0 : nil } }

    private var dailyXP: Int { RewardEngine.dailyXP(of: session.profile) }

    private var goalValue: String {
        goal.map { "\(dailyXP) of \($0) XP today" } ?? "Not set"
    }

    private var goalBadge: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(KW.pine.opacity(0.2), lineWidth: 4)
                Circle().trim(from: 0, to: goal.map { min(CGFloat(dailyXP) / CGFloat($0), 1) } ?? 0)
                    .stroke(KW.pine, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 18, height: 18)
            Text(goal.map { "\(dailyXP)/\($0)" } ?? "Set goal").font(KWType.counter).foregroundStyle(KW.pineDeep).lineLimit(1).fixedSize()
        }
        .frame(minHeight: KWSpace.touch)
        .contentShape(Rectangle())
    }

    private func signpost(_ lesson: PathLesson) -> some View {
        let practising = lesson.availability == .completed
        return Button { play(lesson) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(practising ? "Practise again" : lesson.availability == .inProgress ? "Carry on" : "Next up")
                        .font(KWType.caption).foregroundStyle(Color(red: 1, green: 0.84, blue: 0.52))
                    Text(lesson.lesson.title).font(KWType.heading).foregroundStyle(KW.cream)
                        .multilineTextAlignment(.leading).lineLimit(2)
                }
                Spacer(minLength: 0)
                PlayGlyph().fill(Color.white).frame(width: 18, height: 20).offset(x: 2)
                    .frame(width: 50, height: 50)
                    .background(ScallopShape().fill(KW.saffron))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(WoodenSign(hanging: false))
        }
        .buttonStyle(ChoicePressStyle())
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .accessibilityLabel("\(practising ? "Practise" : lesson.availability == .inProgress ? "Continue" : "Play") \(lesson.lesson.title)")
        .accessibilityIdentifier("signpost")
    }
}

private struct DailyGoalSheet: View {
    @ObservedObject var session: LearningSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Today’s gentle goal").font(KWType.title).accessibilityAddTraits(.isHeader)
                Text("Pick a small goal. Missing it is perfectly fine.").font(KWType.body).foregroundStyle(KW.ink.opacity(0.75))
                ForEach(session.content.economy.dailyGoalOptions, id: \.self) { option in
                    let chosen = session.profile.dailyGoal == option
                    Button {
                        session.setDailyGoal(option)
                        dismiss()
                    } label: {
                        HStack {
                            Text("\(option) XP a day").font(KWType.bodyStrong)
                            Spacer()
                            if chosen {
                                CheckGlyph().stroke(KW.pine, style: StrokeStyle(lineWidth: 3, lineCap: .round)).frame(width: 18, height: 16)
                            }
                        }
                        .foregroundStyle(KW.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 54)
                        .background(chosen ? KW.moss : KW.mist, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(ChoicePressStyle())
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
                if session.profile.dailyGoal != nil {
                    Button("No goal for now") {
                        session.setDailyGoal(nil)
                        dismiss()
                    }
                    .font(KWType.bodyStrong)
                    .foregroundStyle(KW.pineDeep)
                    .frame(maxWidth: .infinity, minHeight: KWSpace.touch)
                }
            }
            .padding(24)
        }
        .background(KW.cream)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
