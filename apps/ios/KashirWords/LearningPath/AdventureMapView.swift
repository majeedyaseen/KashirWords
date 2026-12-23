import SwiftUI

/// The vertically scrolling journey: one illustrated location per unit, joined by a trail.
struct AdventureMapView<Companion: View>: View {
    var units: [PathUnit]
    @Binding var selection: UUID?
    var showsPlusBadge = false
    var onPlay: (PathLesson) -> Void
    /// Drawn beside the lesson that is next (the mascot, on the home screen).
    @ViewBuilder var companion: () -> Companion

    /// The companion waits by the next lesson, or by the last finished one when nothing is open.
    private var companionLessonID: UUID? {
        let lessons = units.flatMap(\.lessons)
        return (lessons.first { $0.availability.isPlayableNext } ?? lessons.last { $0.availability == .completed })?.id
    }

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                LocationBand(
                    unit: unit,
                    index: index,
                    previousTitle: index > 0 ? units[index - 1].title : nil,
                    companionLessonID: companionLessonID,
                    selection: $selection,
                    showsPlusBadge: showsPlusBadge,
                    onPlay: onPlay,
                    companion: companion
                )
                .id(unit.id)
                .zIndex(unit.lessons.contains { $0.id == selection } ? 1 : 0)
            }
        }
    }
}

private struct LocationBand<Companion: View>: View {
    var unit: PathUnit
    var index: Int
    var previousTitle: String?
    var companionLessonID: UUID?
    @Binding var selection: UUID?
    var showsPlusBadge: Bool
    var onPlay: (PathLesson) -> Void
    @ViewBuilder var companion: () -> Companion

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var medallions
    @AccessibilityFocusState private var cardFocused: Bool

    private var kind: EnvironmentKind { unit.environment(index: index) }
    private var height: CGFloat { TrailLayout.height(lessonCount: unit.lessons.count) }

    var body: some View {
        GeometryReader { geo in
            let layout = TrailLayout(width: geo.size.width, lessonCount: unit.lessons.count, index: index)
            ZStack(alignment: .topLeading) {
                EnvironmentScene(kind: kind, reveal: unit.isUnlocked ? 1 : 0)
                    .accessibilityHidden(true)
                    .onTapGesture { close() }
                trail(layout)
                sign
                    .frame(width: geo.size.width)
                    .offset(y: 118)
                if let next = unit.lessons.firstIndex(where: { $0.id == companionLessonID }) {
                    let point = layout.lessons[next]
                    companion()
                        .position(x: point.x < geo.size.width / 2 ? geo.size.width * 0.74 : geo.size.width * 0.25, y: point.y + 26)
                }
                ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { position, lesson in
                    LessonMarker(lesson: lesson, expanded: selection == lesson.id, namespace: medallions) { toggle(lesson) }
                        .position(layout.lessons[position])
                }
                if let position = unit.lessons.firstIndex(where: { $0.id == selection }) {
                    let lesson = unit.lessons[position]
                    LessonCard(
                        lesson: lesson,
                        lockedReason: lockedReason(position),
                        namespace: medallions,
                        onPlay: { onPlay(lesson) },
                        onClose: close
                    )
                    .accessibilityFocused($cardFocused)
                    .frame(width: min(geo.size.width - 40, 380))
                    .position(x: geo.size.width / 2, y: min(max(layout.lessons[position].y, 250), height - 200))
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: UnitPoint(x: layout.lessons[position].x / geo.size.width, y: 0.3)).combined(with: .opacity))
                    .zIndex(5)
                    .task { cardFocused = true }
                }
            }
        }
        .frame(height: height)
        .overlay(alignment: .top) {
            if index > 0 { CloudBank().offset(y: -34) }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.8), value: unit.isUnlocked)
    }

    // MARK: Trail

    private func trail(_ layout: TrailLayout) -> some View {
        let lit = layout.litFraction(for: unit.lessons.map(\.mapState))
        let colors = Self.trailColors(kind)
        return ZStack {
            TrailRibbon(layout: layout, inset: -4).fill(colors.edge.opacity(0.45))
            TrailRibbon(layout: layout).fill(colors.surface)
            if kind == .dalLake {
                TrailShape(layout: layout).stroke(colors.edge.opacity(0.5), style: StrokeStyle(lineWidth: 40, dash: [1.5, 10]))
                    .mask(TrailRibbon(layout: layout))
            }
            // Lamplight along the part already travelled; it runs forward when a lesson is finished.
            TrailRibbon(layout: layout, progress: lit, inset: 6).fill(Color(red: 1, green: 0.80, blue: 0.36).opacity(0.75))
        }
        .opacity(unit.isUnlocked ? 1 : 0.45)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.2).delay(0.5), value: lit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Boardwalk on the lake, trodden snow in the mountains, earth elsewhere.
    private static func trailColors(_ kind: EnvironmentKind) -> (surface: Color, edge: Color) {
        switch kind {
        case .dalLake: return (Color(red: 0.72, green: 0.52, blue: 0.34), KW.walnutDeep)
        case .snowyMountains: return (Color(red: 0.90, green: 0.94, blue: 0.99), Color(red: 0.48, green: 0.58, blue: 0.74))
        case .himalayanAdventure: return (Color(red: 0.62, green: 0.50, blue: 0.52), Color(red: 0.14, green: 0.12, blue: 0.2))
        case .chinarGarden, .village, .flowerMeadows: return (Color(red: 0.93, green: 0.82, blue: 0.62), KW.walnut)
        }
    }

    // MARK: Sign

    private var sign: some View {
        VStack(spacing: 2) {
            Text(unit.title).font(KWType.title).foregroundStyle(KW.cream)
            Text(kind.title).font(KWType.caption).foregroundStyle(Color(red: 1, green: 0.88, blue: 0.62))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 26)
        .padding(.vertical, 10)
        .background(WoodenSign())
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(unit.title), \(kind.title)")
        .accessibilityValue(unit.isUnlocked ? kind.sceneDescription : "Still under the mist. Finish the earlier lessons to open it.")
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Actions

    private func lockedReason(_ position: Int) -> String {
        if unit.lessons[position].availability == .lockedEntitlement {
            return showsPlusBadge ? "Part of Kashir Plus." : "This lesson isn’t open yet."
        }
        if position > 0 { return "Finish “\(unit.lessons[position - 1].lesson.title)” to open this one." }
        if let previousTitle { return "Finish \(previousTitle) and the mist will lift." }
        return "This lesson opens a little later."
    }

    private func toggle(_ lesson: PathLesson) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : KW.gentle) {
            selection = selection == lesson.id ? nil : lesson.id
        }
    }

    private func close() {
        guard selection != nil else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : KW.gentle) { selection = nil }
    }
}

/// The card a marker unfolds into. The medallion itself travels into the card's header.
private struct LessonCard: View {
    var lesson: PathLesson
    var lockedReason: String
    var namespace: Namespace.ID
    var onPlay: () -> Void
    var onClose: () -> Void

    private var state: LessonMapState { lesson.mapState }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                LessonMedallion(state: state, size: 62)
                    .matchedGeometryEffect(id: lesson.id, in: namespace)
                    .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lesson.lesson.title).font(KWType.heading).foregroundStyle(KW.ink)
                    Text("\(state.statusText) · \(lesson.lesson.wordIds.count) words")
                        .font(KWType.label).foregroundStyle(KW.ink.opacity(0.75))
                    if state == .completed || state == .perfect { EarnedStars(filled: lesson.stars, size: 18) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LessonMarker.accessibilityLabel(for: lesson))
            .accessibilityValue("\(lesson.lesson.wordIds.count) words")
            if state == .locked {
                Text(lockedReason).font(KWType.body).foregroundStyle(KW.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Close", action: onClose).font(KWType.bodyStrong).foregroundStyle(KW.pineDeep)
                    .frame(minWidth: 88, minHeight: KWSpace.touch)
            } else {
                Button(playTitle, action: onPlay)
                    .buttonStyle(PlayfulButtonStyle(fill: KW.saffronDeep))
                    .accessibilityIdentifier("play-lesson")
            }
        }
        .padding(18)
        .background(PaperPanel())
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
    }

    private var playTitle: String {
        switch state {
        case .inProgress: return "Continue"
        case .completed, .perfect: return "Practise again"
        case .locked, .available: return "Play"
        }
    }
}

// MARK: - Surfaces

/// Handmade-paper panel with a thin gold-thread border.
struct PaperPanel: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        shape.fill(LinearGradient(colors: [Color(red: 1, green: 0.99, blue: 0.96), Color(red: 0.99, green: 0.94, blue: 0.85)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(KW.goldDeep.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, dash: [5, 3])).padding(5))
            .shadow(color: KW.ink.opacity(0.28), radius: 16, y: 8)
    }
}

/// Carved walnut board hanging from two ropes.
struct WoodenSign: View {
    var hanging = true

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [KW.walnut, KW.walnutDeep], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(KW.gold.opacity(0.5), lineWidth: 1).padding(4))
            .overlay(alignment: .top) {
                if hanging {
                    HStack { rope; Spacer(); rope }.padding(.horizontal, 22).offset(y: -24)
                }
            }
            .shadow(color: KW.ink.opacity(0.3), radius: 6, y: 5)
    }

    private var rope: some View {
        Capsule().fill(Color(red: 0.78, green: 0.62, blue: 0.40)).frame(width: 3, height: 26)
    }
}

/// Low cloud that hides the seam between two locations.
private struct CloudBank: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                ForEach(0..<6, id: \.self) { index in
                    Ellipse()
                        .fill(LinearGradient(colors: [.white, Color.white.opacity(0.82)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * (index.isMultiple(of: 2) ? 0.42 : 0.34), height: index.isMultiple(of: 2) ? 62 : 48)
                        .position(x: w * CGFloat(index) / 5, y: index.isMultiple(of: 2) ? 32 : 40)
                }
            }
            .blur(radius: 5)
        }
        .frame(height: 70)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
