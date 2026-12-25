import SwiftUI

/// The full-screen finish: a summary, then a page for new badges and one for a newly opened place.
/// Buttons work from the first moment; tapping the page skips to the end of its sequence.
struct CelebrationView: View {
    var finish: LessonFinish
    var cues: any CuePlaying
    /// How to hear a word, or nil when its recording is not on this device.
    var hear: (LexiconWord) -> (() -> Void)?
    var onNext: () -> Void
    var onPath: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var page = 0

    private var script: CelebrationScript { CelebrationScript(finish) }
    private var isLastPage: Bool { page + 1 >= script.pages.count }

    var body: some View {
        ZStack {
            ConfettiBurst(active: !reduceMotion && page == 0)
            Group {
                switch script.pages[page] {
                case .summary: SummaryPage(finish: finish, steps: script.steps, cues: cues, hear: hear)
                case .badges: BadgeRevealPage(badges: finish.badges, cues: cues)
                case .place: if let place = finish.openedPlace { PlaceRevealPage(place: place, cues: cues) }
                }
            }
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .foregroundStyle(KW.ink)
        .onChange(of: page) { AccessibilityNotification.ScreenChanged().post() }
    }

    private var buttons: some View {
        VStack(spacing: KWSpace.xs) {
            if !isLastPage {
                Button("Continue") { withAnimation(reduceMotion ? nil : KW.gentle) { page += 1 } }
                    .buttonStyle(PlayfulButtonStyle(fill: KW.saffronDeep))
                    .accessibilityIdentifier("celebration-continue")
            } else {
                if let next = finish.next {
                    Button("Next: \(next.lesson.title)", action: onNext)
                        .buttonStyle(PlayfulButtonStyle(fill: KW.saffronDeep))
                    Button("Back to the path", action: onPath)
                        .font(KWType.bodyStrong)
                        .foregroundStyle(KW.pineDeep)
                        .frame(maxWidth: .infinity, minHeight: KWSpace.touch)
                } else {
                    Button("Back to the path", action: onPath)
                        .buttonStyle(PlayfulButtonStyle(fill: KW.saffronDeep))
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 20)
        .padding(.vertical, KWSpace.s)
        .padding(.top, KWSpace.m)
        .background {
            LinearGradient(stops: [.init(color: KW.cream.opacity(0), location: 0), .init(color: KW.cream, location: 0.22)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: - Summary

private struct SummaryPage: View {
    var finish: LessonFinish
    var steps: [CelebrationScript.Step]
    var cues: any CuePlaying
    var hear: (LexiconWord) -> (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shown: Set<CelebrationScript.Beat> = []
    @State private var skipped = false

    private var outcome: LessonOutcome { finish.outcome }

    var body: some View {
        ScrollView {
            VStack(spacing: KWSpace.l) {
                SheenMascot(state: shown.contains(.details) ? .dancing : .celebrating, size: typeSize.isAccessibilitySize ? 96 : 150)
                    // Headroom for the leap, clear of the camera cutout.
                    .padding(.top, KWSpace.l)
                VStack(spacing: KWSpace.xs) {
                    Text("You did it").font(KWType.display).accessibilityAddTraits(.isHeader)
                    Text(finish.pathFinished ? "You finished the whole path!" : outcome.isPerfect ? "\(finish.lessonTitle), every answer right" : finish.lessonTitle)
                        .font(KWType.heading).foregroundStyle(KW.pineDeep).multilineTextAlignment(.center)
                }
                .modifier(Entrance(shown: shown.contains(.title)))
                RewardStars(earned: outcome.stars, landed: (1...3).filter { shown.contains(.star($0)) }.count)
                    .anchorPreference(key: FlightAnchors.self, value: .center) { [.start: $0] }
                xpPanel
                if let goal = outcome.dailyGoal { goalPanel(goal) }
                if outcome.streak > 1 { streakLine }
                if !finish.words.isEmpty { wordShelf.modifier(Entrance(shown: shown.contains(.details))) }
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .overlayPreferenceValue(FlightAnchors.self) { anchors in
                GeometryReader { geo in
                    if let start = anchors[.start], let end = anchors[.end], outcome.xpEarned > 0, !reduceMotion {
                        SparkleFlight(from: geo[start], to: geo[end], launched: shown.contains(.xp))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .scrollIndicators(.hidden)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { skipped = true })
        .task(id: skipped) { await run() }
    }

    private func run() async {
        guard !reduceMotion, !skipped else {
            if shown.isEmpty { cues.play(.lessonDone) }
            shown = Set(steps.map(\.beat))
            return
        }
        for step in steps where !shown.contains(step.beat) {
            try? await Task.sleep(for: .seconds(step.delay))
            guard !Task.isCancelled else { return }
            shown.insert(step.beat)
            if let cue = step.cue { cues.play(cue) }
        }
    }

    // MARK: Pieces

    private var xpPanel: some View {
        VStack(spacing: KWSpace.s) {
            if outcome.xpEarned > 0 {
                HStack(spacing: KWSpace.s) {
                    SparkleShape().fill(KW.saffron).frame(width: 30, height: 30)
                        .anchorPreference(key: FlightAnchors.self, value: .center) { [.end: $0] }
                    CountUp(value: shown.contains(.xp) ? Double(outcome.xpEarned) : 0)
                        .font(KWType.display)
                        // The sparkles arrive first, then the counter runs.
                        .animation(reduceMotion || skipped ? nil : .easeOut(duration: 0.8).delay(0.55), value: shown.contains(.xp))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(outcome.xpEarned) experience points earned")
                ForEach(outcome.xpLines) { line in
                    HStack {
                        Text(title(of: line.reason))
                        Spacer(minLength: KWSpace.s)
                        Text("+\(line.amount)").font(KWType.counter)
                    }
                    .font(KWType.body)
                    .modifier(Entrance(shown: shown.contains(.xp)))
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Practice keeps words fresh").font(KWType.heading).multilineTextAlignment(.center)
                if outcome.totalCount > 0 { Text(rightAnswers).font(KWType.body) }
            }
        }
        .padding(.horizontal, KWSpace.xl)
        .padding(.vertical, KWSpace.l)
        .frame(maxWidth: .infinity)
        .background { PaperPanel() }
    }

    private var rightAnswers: String { "\(outcome.correctCount) of \(outcome.totalCount) right" }

    private func title(of reason: LessonOutcome.XPLine.Reason) -> String {
        switch reason {
        case .answers: return rightAnswers
        case .perfect: return "No mistakes"
        case .review: return "Remembered older words"
        }
    }

    private func goalPanel(_ goal: LessonOutcome.DailyGoal) -> some View {
        let filled = shown.contains(.goal)
        let share = { (xp: Int) in min(CGFloat(xp) / CGFloat(max(goal.goal, 1)), 1) }
        return HStack(spacing: KWSpace.l) {
            ZStack {
                Circle().stroke(KW.pine.opacity(0.18), lineWidth: 7)
                Circle().trim(from: 0, to: share(filled ? goal.after : goal.before))
                    .stroke(KW.pine, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion || skipped ? nil : .easeInOut(duration: 0.9), value: filled)
                if goal.after >= goal.goal {
                    CheckGlyph().stroke(KW.pine, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).frame(width: 22, height: 20)
                        .scaleEffect(filled ? 1 : 0.01)
                        .animation(reduceMotion || skipped ? nil : KW.bouncy.delay(0.8), value: filled)
                }
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.justMet && filled ? "Today’s goal reached!" : "Today’s goal").font(KWType.bodyStrong)
                Text("\(min(filled ? goal.after : goal.before, goal.goal)) of \(goal.goal) XP").font(KWType.body)
            }
            Spacer(minLength: 0)
        }
        .padding(KWSpace.l)
        .background { CardSurface() }
        .accessibilityElement(children: .combine)
    }

    private var streakLine: some View {
        HStack(spacing: KWSpace.s) {
            ChinarLeaf().fill(KW.chinar).frame(width: 24, height: 22)
            Text("\(outcome.streak) days of learning").font(KWType.bodyStrong)
        }
        .modifier(Entrance(shown: shown.contains(.details)))
        .accessibilityElement(children: .combine)
    }

    private var wordShelf: some View {
        VStack(alignment: .leading, spacing: KWSpace.s) {
            Text("Words in this lesson").font(KWType.heading).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 150 : 92), spacing: KWSpace.m)], spacing: KWSpace.m) {
                ForEach(finish.words) { word in
                    let play = hear(word)
                    Button { play?() } label: {
                        VStack(spacing: KWSpace.xs) {
                            if word.visual != nil { WordIllustration(word: word, size: 52) }
                            Text(word.preferredForm ?? "").font(KWType.label).lineLimit(1).minimumScaleFactor(0.6)
                            Text(word.english).font(KWType.caption).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .padding(KWSpace.s)
                        .frame(maxWidth: .infinity, minHeight: 96)
                        .background { CardSurface(radius: 14) }
                    }
                    .buttonStyle(ChoicePressStyle())
                    .disabled(play == nil)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("\(word.preferredForm ?? ""), \(word.english)")
                    .accessibilityHint(play == nil ? "" : "Plays the word")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Three star-shaped seats; the earned stars drop into them one by one.
struct RewardStars: View {
    var earned: Int
    var landed: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct LandingRing { var scale = 0.5; var opacity = 0.0 }

    var body: some View {
        HStack(alignment: .bottom, spacing: KWSpace.s) {
            ForEach(1...3, id: \.self) { number in
                let size: CGFloat = number == 2 ? 88 : 68
                let here = number <= min(earned, landed)
                ZStack {
                    StarShape().fill(KW.mist).overlay(StarShape().stroke(KW.goldDeep.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round, dash: [5, 3])))
                    // The ring of light where the star lands.
                    if !reduceMotion {
                        Circle().stroke(KW.gold, lineWidth: 5)
                            .keyframeAnimator(initialValue: LandingRing(), trigger: here) { ring, pose in
                                ring.scaleEffect(pose.scale).opacity(pose.opacity)
                            } keyframes: { _ in
                                KeyframeTrack(\.scale) { LinearKeyframe(0.5, duration: 0.2); CubicKeyframe(1.45, duration: 0.45) }
                                KeyframeTrack(\.opacity) { LinearKeyframe(0, duration: 0.19); LinearKeyframe(0.9, duration: 0.02); LinearKeyframe(0, duration: 0.44) }
                            }
                    }
                    ZStack {
                        StarShape().fill(KW.goldDeep).offset(y: 4)
                        StarShape().fill(LinearGradient(colors: [Color(red: 1, green: 0.90, blue: 0.52), KW.gold], startPoint: .top, endPoint: .bottom))
                            .overlay(StarShape().stroke(KW.goldDeep, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)))
                    }
                    .scaleEffect(here ? 1 : reduceMotion ? 1 : 2.4)
                    .rotationEffect(.degrees(here || reduceMotion ? 0 : -70))
                    .offset(y: here || reduceMotion ? 0 : -90)
                    .opacity(here ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.58), value: here)
                }
                .frame(width: size, height: size)
                .rotationEffect(.degrees(Double(number - 2) * 9))
                .offset(y: number == 2 ? -10 : 0)
            }
        }
        .padding(.top, KWSpace.m)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(earned) of 3 stars")
    }
}

/// Text that runs through the numbers while its value animates.
private struct CountUp: View, Animatable {
    var value: Double

    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text("+\(Int(value.rounded())) XP").monospacedDigit() }
}

/// Fades and lifts into place.
struct Entrance: ViewModifier {
    var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .animation(reduceMotion ? nil : KW.gentle, value: shown)
    }
}

// MARK: XP flight

private struct FlightAnchors: PreferenceKey {
    enum End { case start, end }
    static let defaultValue: [End: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [End: Anchor<CGPoint>], nextValue: () -> [End: Anchor<CGPoint>]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

/// Sparkles that burst out of the stars and travel along arcs into the XP counter.
private struct SparkleFlight: View {
    var from: CGPoint
    var to: CGPoint
    var launched: Bool

    var body: some View {
        ForEach(0..<9, id: \.self) { index in
            let side = CGFloat(index - 4)
            SparkleShape()
                .fill(index.isMultiple(of: 3) ? KW.saffron : KW.gold)
                .frame(width: 20 - abs(side) * 1.5, height: 20 - abs(side) * 1.5)
                .modifier(ArcFlight(progress: launched ? 1 : 0, from: CGPoint(x: from.x + side * 24, y: from.y), to: to, bend: side * 34))
                .animation(.timingCurve(0.45, 0, 0.75, 0.6, duration: 0.65).delay(Double(index) * 0.05), value: launched)
        }
    }
}

struct ArcFlight: ViewModifier, Animatable {
    var progress: Double
    var from: CGPoint
    var to: CGPoint
    var bend: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Quadratic curve that swings out by `bend` and arrives exactly at `to`.
    nonisolated static func point(_ t: Double, from: CGPoint, to: CGPoint, bend: CGFloat) -> CGPoint {
        let control = CGPoint(x: (from.x + to.x) / 2 + bend * 2, y: min(from.y, to.y) - 24)
        let u = 1 - t
        return CGPoint(x: u * u * from.x + 2 * u * t * control.x + t * t * to.x, y: u * u * from.y + 2 * u * t * control.y + t * t * to.y)
    }

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(progress * 260))
            .scaleEffect(progress < 0.15 ? progress / 0.15 : 1 - 0.35 * progress)
            .opacity(progress <= 0.001 || progress >= 0.999 ? 0 : 1)
            .position(Self.point(progress, from: from, to: to, bend: bend))
    }
}

// MARK: - Badge and place pages

private struct BadgeRevealPage: View {
    var badges: [Achievement]
    var cues: any CuePlaying
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = 0

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: KWSpace.xl) {
                    Text(badges.count == 1 ? "A new badge" : "\(badges.count) new badges").font(KWType.display).accessibilityAddTraits(.isHeader).zIndex(1)
                    ForEach(Array(badges.enumerated()), id: \.element.id) { index, badge in
                        let here = index < revealed
                        VStack(spacing: KWSpace.m) {
                            BadgeMedal(id: badge.id, size: badges.count == 1 ? 170 : 104)
                                .background { if here { LightRays().frame(width: badges.count == 1 ? 330 : 190, height: badges.count == 1 ? 330 : 190) } }
                                .rotation3DEffect(.degrees(here || reduceMotion ? 0 : -540), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                                .scaleEffect(here || reduceMotion ? 1 : 0.15)
                            VStack(spacing: KWSpace.xs) {
                                Text(badge.title).font(KWType.title)
                                Text(badge.detail).font(KWType.body)
                            }
                            .multilineTextAlignment(.center)
                        }
                        .opacity(here ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.85, dampingFraction: 0.68), value: here)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(KWSpace.xl)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .task {
            if reduceMotion { revealed = badges.count; cues.play(.badge); return }
            for index in badges.indices {
                try? await Task.sleep(for: .seconds(index == 0 ? 0.45 : 0.7))
                guard !Task.isCancelled else { return }
                revealed = index + 1
                cues.play(.badge)
            }
        }
    }
}

/// Slow rays behind something new.
private struct LightRays: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            Canvas { canvas, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = size.width / 2
                let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) * 0.1047
                for ray in 0..<12 {
                    let angle = Double(ray) * .pi / 6 + turn
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + cos(angle - 0.11) * radius, y: center.y + sin(angle - 0.11) * radius))
                    path.addLine(to: CGPoint(x: center.x + cos(angle + 0.11) * radius, y: center.y + sin(angle + 0.11) * radius))
                    canvas.fill(path, with: .radialGradient(Gradient(colors: [KW.gold.opacity(0.75), KW.gold.opacity(0)]), center: center, startRadius: radius * 0.3, endRadius: radius))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A postcard of the place that just opened: the mist lifts off it.
private struct PlaceRevealPage: View {
    var place: LessonFinish.OpenedPlace
    var cues: any CuePlaying
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal = 0.0

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: KWSpace.xl) {
                    Text("A new place is open").font(KWType.display).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    EnvironmentScene(kind: place.kind, reveal: reveal)
                        .frame(height: min(max(geo.size.height * 0.52, 240), 440))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(KWSpace.m)
                        .background { PaperPanel() }
                        .overlay(alignment: .bottom) {
                            Text(place.kind.title)
                                .font(KWType.title).foregroundStyle(KW.cream)
                                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                                .padding(.horizontal, KWSpace.xl).padding(.vertical, KWSpace.m)
                                .background { WoodenSign(hanging: false) }
                                .offset(y: 22)
                        }
                        .rotationEffect(.degrees(reduceMotion ? 0 : -3 + 2 * reveal))
                        .scaleEffect(reduceMotion ? 1 : 0.92 + 0.08 * reveal)
                    Text("Next you will learn: \(place.unitTitle)").font(KWType.heading).multilineTextAlignment(.center).padding(.top, KWSpace.l)
                }
                .padding(KWSpace.xl)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .task {
            if reduceMotion { reveal = 1; cues.play(.placeOpened); return }
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            cues.play(.placeOpened)
            withAnimation(.easeInOut(duration: 1.6)) { reveal = 1 }
        }
    }
}
