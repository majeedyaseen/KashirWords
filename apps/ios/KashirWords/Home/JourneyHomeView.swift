import SwiftUI

/// Home: who is learning, the range of units, and the next lesson as one block to press.
struct JourneyHomeView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var route: PathLesson?
    @State private var showProfile = false
    @State private var showGoal = false
    /// Sheen celebrates a finished lesson for a moment.
    @State private var cheerUnit: UUID?
    private var cheering: Bool { cheerUnit != nil }
    /// What the map draws. It trails the profile while a lesson is open, so the trail lighting
    /// up and the mist lifting happen when the learner is back and can see them.
    @State private var shownUnits: [PathUnit] = []
    /// XP and stars in the top bar trail in the same way, then count up.
    @State private var shownTotals: Totals?
    @Environment(\.scenePhase) private var scenePhase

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
                VStack(spacing: 0) {
                    header
                    RidgeJourney(units: shownUnits.isEmpty ? units : shownUnits, wordsById: session.content.wordsById,
                                 showsPlusBadge: session.content.features.subscriptions,
                                 companionUnit: currentUnitId, companion: SheenMascot(state: cheering ? .celebrating : .idle, size: 100, accent: accent),
                                 onPlay: play)
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .bottom)
            .statusBarScrim()
            .background(KW.cream.ignoresSafeArea())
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
    }

    // MARK: Journey updates

    private var accent: Color { SheenPheran(avatarId: session.profile.avatarId).color }

    /// Where Sheen stands: the unit of the next lesson as currently drawn. While the finished lesson
    /// is celebrated Sheen stays on its unit, then walks on with the page.
    private var currentUnitId: UUID? {
        if let cheerUnit { return cheerUnit }
        return nextLesson.flatMap { next in units.first { $0.lessons.contains { $0.id == next.id } }?.id }
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy) {
        guard let unit = nextLesson.flatMap({ next in units.first { $0.lessons.contains { $0.id == next.id } } }) else { return }
        proxy.scrollTo(unit.id, anchor: .top)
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
        let done = Set(shownUnits.flatMap(\.lessons).filter { $0.availability == .completed }.map(\.id))
        if advanced { cheerUnit = latest.first { $0.lessons.contains { $0.availability == .completed && !done.contains($0.id) } }?.id }
        defer { cheerUnit = nil }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 550))
        guard !Task.isCancelled else { return }
        // 1. The finished lesson changes, the trail lights up and Sheen celebrates.
        shownUnits = advanced ? units.keepingClosed(from: shownUnits) : units
        guard advanced else { return }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 2200))
        guard !Task.isCancelled else { return }
        // 2. Travel on to the next lesson; 3. if its location was closed, the mist lifts there.
        cheerUnit = nil
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.2)) { scrollToCurrent(proxy) }
        guard shownUnits != units else { return }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 1300))
        guard !Task.isCancelled else { return }
        shownUnits = units
    }

    private func play(_ lesson: PathLesson) {
        route = lesson
    }

    // MARK: Pieces

    private var displayName: String {
        let trimmed = session.profile.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Friend" : trimmed
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: KWSpace.l) {
            HStack(spacing: KWSpace.m) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { stats }
                    VStack(alignment: .leading, spacing: 4) { stats }
                }
                Spacer(minLength: 0)
                Button { showProfile = true } label: {
                    SheenFace(size: 46, accent: accent)
                        .frame(width: 60, height: 60)
                        .background(accent, in: Circle())
                }
                .accessibilityLabel("Profile")
                .buttonStyle(ChoicePressStyle())
            }
            VStack(alignment: .leading, spacing: 2) {
                HeroText("Hello, \(displayName)", size: 46)
                Text("\(session.profile.lessonsCompleted) of \(units.flatMap(\.lessons).count) lessons").font(KWType.bodyStrong)
            }
            .accessibilityElement(children: .combine)
        }
        .foregroundStyle(KW.ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 20)
        .padding(.top, KWSpace.s)
        .padding(.bottom, KWSpace.s)
    }

    @ViewBuilder
    private var stats: some View {
        let shown = shownTotals ?? totals
        // Read so that a new day refreshes the goal and streak when the app comes back.
        let days = scenePhase == .background ? 0 : RewardEngine.streak(of: session.profile)
        stat(SparkleShape(), KW.ink, "\(shown.xp) XP", label: "\(totals.xp) experience points")
        stat(StarShape(), KW.ink, "\(shown.stars)", label: "\(totals.stars) stars")
        if session.content.features.streaks, days > 0 {
            stat(ChinarLeaf(), KW.ink, days == 1 ? "1 day" : "\(days) days", label: days == 1 ? "1 day of learning" : "\(days) days of learning")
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
            glyph.fill(color).frame(width: 18, height: 18)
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
                Circle().stroke(KW.ink.opacity(0.2), lineWidth: 4)
                Circle().trim(from: 0, to: goal.map { min(CGFloat(dailyXP) / CGFloat($0), 1) } ?? 0)
                    .stroke(KW.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 18, height: 18)
            Text(goal.map { "\(dailyXP)/\($0)" } ?? "Set goal").font(KWType.counter).foregroundStyle(KW.ink).lineLimit(1).fixedSize()
        }
        .frame(minHeight: KWSpace.touch)
        .contentShape(Rectangle())
    }

    private func ground(of lesson: PathLesson) -> Color {
        let index = units.firstIndex { $0.lessons.contains { $0.id == lesson.id } } ?? 0
        return units.indices.contains(index) ? BlockTheme(units[index].environment(index: index)).ground : KW.cream
    }

    private func signpost(_ lesson: PathLesson) -> some View {
        let practising = lesson.availability == .completed
        return Button { play(lesson) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(practising ? "Practise again" : lesson.availability == .inProgress ? "Carry on" : "Next up")
                        .font(KWType.label).foregroundStyle(KW.cream)
                    Text(lesson.lesson.title).font(KWType.display).foregroundStyle(KW.cream).minimumScaleFactor(0.5)
                        .multilineTextAlignment(.leading).lineLimit(2)
                }
                Spacer(minLength: 0)
                PlayGlyph().fill(KW.ink).frame(width: 20, height: 23).offset(x: 2)
                    .frame(width: 58, height: 58)
                    .background(ground(of: lesson), in: Circle())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(KW.ink, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(ChoicePressStyle())
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, KWSpace.m)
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
                                CheckGlyph().stroke(KW.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round)).frame(width: 18, height: 16)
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
                    .foregroundStyle(KW.ink)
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
