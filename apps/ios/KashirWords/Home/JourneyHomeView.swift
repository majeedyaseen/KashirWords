import SwiftUI

struct JourneyHomeView: View {
    @ObservedObject var session: LearningSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedLesson: PathLesson?
    @State private var showProfile = false
    @State private var burstID: UUID?

    private var units: [PathUnit] {
        LessonPlanner().units(
            content: session.content,
            profile: session.profile,
            entitlements: session.entitlements
        )
    }

    private var lessons: [PathLesson] {
        units.flatMap(\.lessons)
    }

    private var nextLesson: PathLesson? {
        LessonPlanner().continueLesson(
            content: session.content,
            profile: session.profile,
            entitlements: session.entitlements
        )
    }

    private var openLesson: PathLesson? {
        lessons.first { $0.availability == .available }
    }

    var body: some View {
        ZStack {
            KashmirBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if session.content.features.dailyGoal {
                        dailyGoalCard
                    }
                    if let nextLesson {
                        continueCard(nextLesson)
                    }
                    path
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedLesson) { lesson in
            PlayLessonView(pathLesson: lesson, session: session, route: $selectedLesson)
                .id(lesson.id)
        }
        .fullScreenCover(isPresented: $showProfile) {
            ProfileScreen(session: session)
        }
        .onChange(of: openLesson?.id) { previous, current in
            guard let previous, let current, previous != current else { return }
            burstID = current
        }
    }

    private var displayName: String {
        let trimmed = session.profile.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Friend" : trimmed
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            SheenMascot(mood: .happy, size: 108, waves: true, accent: avatarAccent)
                .modifier(FloatY(active: !reduceMotion, distance: 5))
            VStack(alignment: .leading, spacing: 8) {
                Text("Hello, \(displayName)")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(KW.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("\(session.profile.lessonsCompleted) of \(max(lessons.count, 1)) lessons")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(KW.ink.opacity(0.72))
                HStack(spacing: 8) {
                    StatChip(systemImage: "sparkles", text: "\(session.profile.xp) XP", tint: KW.gold.opacity(0.85))
                    StatChip(systemImage: "star.fill", text: "\(session.profile.totalStars)", tint: Color.white.opacity(0.9))
                    if session.content.features.streaks, session.profile.streakCount > 0 {
                        StatChip(
                            systemImage: "sun.max.fill",
                            text: "\(session.profile.streakCount) days",
                            tint: KW.moss
                        )
                    }
                }
            }
            Spacer(minLength: 0)
            Button {
                showProfile = true
            } label: {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title)
                    .foregroundStyle(KW.pine)
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.9), in: Circle())
            }
            .accessibilityLabel("Profile")
            .buttonStyle(ChoicePressStyle())
        }
        .padding(.top, 12)
    }

    private var avatarAccent: Color {
        switch session.profile.avatarId {
        case "lake": return KW.lake
        case "pine": return KW.pine
        case "chinar": return KW.chinar
        default: return KW.saffron
        }
    }

    private var dailyGoalCard: some View {
        SoftCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Today’s gentle goal")
                    .font(.headline)
                if let goal = session.profile.dailyGoal, goal > 0 {
                    let progress = min(Double(session.profile.dailyXP) / Double(goal), 1)
                    Text("\(session.profile.dailyXP) of \(goal) XP")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(KW.pine)
                    Capsule()
                        .fill(KW.mist)
                        .frame(height: 12)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(KW.pine)
                                .frame(width: max(12, progress * 220))
                        }
                        .accessibilityLabel("Daily goal \(session.profile.dailyXP) of \(goal) XP")
                } else {
                    Text("Pick a small goal. Missing it is perfectly fine.")
                        .font(.subheadline)
                        .foregroundStyle(KW.ink.opacity(0.7))
                    HStack(spacing: 8) {
                        ForEach(session.content.economy.dailyGoalOptions, id: \.self) { option in
                            Button("\(option)") {
                                session.setDailyGoal(option)
                            }
                            .font(.headline)
                            .foregroundStyle(KW.pineDeep)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(KW.moss, in: Capsule())
                        }
                    }
                }
            }
        }
    }

    private func continueCard(_ lesson: PathLesson) -> some View {
        Button {
            if lesson.availability == .available || lesson.availability == .completed {
                selectedLesson = lesson
            }
        } label: {
            HStack(spacing: 14) {
                WordIllustration(
                    word: lesson.lesson.wordIds.first.flatMap { session.content.wordsById[$0] } ?? session.content.words[0],
                    size: 64
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(openLesson == nil ? "Practice again" : "Next up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(KW.saffronDeep)
                    Text(lesson.lesson.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(KW.ink)
                    Text(lesson.unit.title)
                        .font(.subheadline)
                        .foregroundStyle(KW.ink.opacity(0.65))
                }
                Spacer()
                Image(systemName: "play.fill")
                    .font(.title3)
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(KW.saffron, in: Circle())
            }
        }
        .buttonStyle(ChoicePressStyle())
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: KW.radiusCard, style: .continuous)
                .fill(Color.white.opacity(0.94))
                .shadow(color: KW.saffron.opacity(0.16), radius: 12, y: 6)
        )
        .accessibilityLabel("\(openLesson == nil ? "Practice" : "Play") \(lesson.lesson.title)")
    }

    private var path: some View {
        GeometryReader { geo in
            let laid = layout(width: geo.size.width)
            ZStack(alignment: .topLeading) {
                WindingPath(points: laid.map(\.point))
                    .stroke(
                        KW.lake.opacity(0.45),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round, lineJoin: .round)
                    )
                WindingPath(points: laid.map(\.point))
                    .stroke(
                        Color.white.opacity(0.7),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 14])
                    )
                ForEach(laid) { stop in
                    if stop.showsRegion {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(stop.lesson.unit.title)
                                .font(.headline)
                                .foregroundStyle(KW.pineDeep)
                            RegionScenery(unitID: stop.lesson.unit.sceneKey)
                                .frame(height: 70)
                        }
                        .frame(width: min(geo.size.width * 0.46, 180), alignment: .leading)
                        .position(regionPoint(for: stop, width: geo.size.width))
                        .modifier(FloatY(active: !reduceMotion && stop.lesson.unit.sceneKey == "vegetables", distance: 4))
                    }
                    LessonNode(
                        lesson: stop.lesson,
                        subscriptions: session.content.features.subscriptions,
                        pulsing: stop.lesson.availability == .available && !reduceMotion,
                        bursting: burstID == stop.lesson.id && !reduceMotion
                    ) {
                        selectedLesson = stop.lesson
                    }
                    .position(stop.point)
                }
            }
            .frame(width: geo.size.width, height: pathHeight(for: laid))
        }
        .frame(height: pathHeight(for: layout(width: 360)))
    }

    private func layout(width: CGFloat) -> [JourneyStop] {
        var result: [JourneyStop] = []
        var y: CGFloat = 78
        var lastUnit: UUID?
        for lesson in lessons {
            let isNew = lesson.unit.id != lastUnit
            if isNew {
                y += result.isEmpty ? 24 : 118
            }
            let x = result.count.isMultiple(of: 2) ? width * 0.28 : width * 0.74
            result.append(JourneyStop(lesson: lesson, point: CGPoint(x: x, y: y), showsRegion: isNew))
            y += 156
            lastUnit = lesson.unit.id
        }
        return result
    }

    private func pathHeight(for stops: [JourneyStop]) -> CGFloat {
        (stops.last?.point.y ?? 200) + 110
    }

    private func regionPoint(for stop: JourneyStop, width: CGFloat) -> CGPoint {
        let towardCenter = stop.point.x < width / 2 ? stop.point.x + width * 0.38 : stop.point.x - width * 0.38
        return CGPoint(x: towardCenter, y: max(36, stop.point.y - 78))
    }
}

private struct JourneyStop: Identifiable {
    var id: UUID { lesson.id }
    var lesson: PathLesson
    var point: CGPoint
    var showsRegion: Bool
}

private struct WindingPath: Shape {
    var points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for index in points.indices.dropFirst() {
            let previous = points[index - 1]
            let next = points[index]
            let midY = (previous.y + next.y) / 2
            path.addCurve(
                to: next,
                control1: CGPoint(x: previous.x, y: midY),
                control2: CGPoint(x: next.x, y: midY)
            )
        }
        return path
    }
}

private struct LessonNode: View {
    var lesson: PathLesson
    var subscriptions: Bool
    var pulsing: Bool
    var bursting: Bool
    var action: () -> Void

    private var tappable: Bool {
        lesson.availability == .available || lesson.availability == .completed
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(fill)
                    .frame(width: 84, height: 84)
                    .overlay(Circle().stroke(rim, lineWidth: lesson.stars >= 3 ? 5 : 0))
                    .modifier(PulseRing(active: pulsing, color: KW.saffron))
                    .shadow(color: fill.opacity(0.35), radius: pulsing ? 10 : 4, y: 4)
                icon
                    .font(.title2.weight(.bold))
                    .foregroundStyle(foreground)
                if bursting {
                    Circle()
                        .stroke(KW.gold, lineWidth: 4)
                        .frame(width: 96, height: 96)
                }
            }
            .frame(width: 96, height: 96)
            .overlay(alignment: .top) {
                VStack(spacing: 2) {
                    if lesson.availability == .completed {
                        StarRow(filled: lesson.stars, font: .caption2)
                    }
                    Text(lesson.lesson.title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(KW.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if lesson.availability == .lockedEntitlement && subscriptions {
                        Text("Kashir Plus")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(KW.saffronDeep)
                    }
                }
                .frame(width: 112)
                .offset(y: 100)
            }
        }
        .buttonStyle(ChoicePressStyle())
        .disabled(!tappable)
        .accessibilityLabel(label)
    }

    private var fill: Color {
        switch lesson.availability {
        case .available: return KW.saffron
        case .completed: return lesson.stars >= 3 ? KW.goldDeep : KW.pine
        case .upcoming, .lockedEntitlement: return KW.mist
        }
    }

    private var rim: Color {
        lesson.stars >= 3 ? KW.gold : Color.clear
    }

    private var foreground: Color {
        switch lesson.availability {
        case .available, .completed: return .white
        case .upcoming, .lockedEntitlement: return KW.ink.opacity(0.45)
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch lesson.availability {
        case .available:
            Image(systemName: "play.fill")
        case .completed:
            Image(systemName: lesson.stars >= 3 ? "crown.fill" : "checkmark")
        case .upcoming:
            Image(systemName: "circle.fill")
        case .lockedEntitlement:
            Image(systemName: "lock.fill")
        }
    }

    private var label: String {
        switch lesson.availability {
        case .available:
            return "\(lesson.lesson.title), ready to play"
        case .completed:
            return "\(lesson.lesson.title), completed with \(lesson.stars) stars"
        case .upcoming:
            return "\(lesson.lesson.title), a little later on the path"
        case .lockedEntitlement:
            return "\(lesson.lesson.title), locked"
        }
    }
}
