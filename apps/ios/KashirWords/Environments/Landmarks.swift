import SwiftUI

// Hand-built landmarks of the Kashmir valley. Each draws in its own frame; scenes place and
// scale them. Decorative: hidden from VoiceOver (the scene has one description).

/// Houseboat: carved walnut hull, lattice (pinjrakari) band, cabin and gabled roof.
struct Houseboat: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                // Roof
                Path { p in
                    p.move(to: CGPoint(x: w * 0.12, y: h * 0.34))
                    p.addLine(to: CGPoint(x: w * 0.22, y: h * 0.12))
                    p.addLine(to: CGPoint(x: w * 0.86, y: h * 0.12))
                    p.addLine(to: CGPoint(x: w * 0.94, y: h * 0.34))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [KW.chinar.opacity(0.9), KW.walnutDeep], startPoint: .top, endPoint: .bottom))
                // Cabin with windows
                Rectangle().fill(LinearGradient(colors: [Color(red: 0.86, green: 0.74, blue: 0.56), Color(red: 0.72, green: 0.56, blue: 0.38)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.74, height: h * 0.32).offset(x: w * 0.16, y: h * 0.34)
                HStack(spacing: w * 0.03) {
                    ForEach(0..<6, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2).fill(KW.lakeDeep.opacity(0.85)).frame(width: w * 0.07, height: h * 0.14)
                            .overlay(Rectangle().fill(KW.gold.opacity(0.35)).frame(height: 1))
                    }
                }
                .offset(x: w * 0.2, y: h * 0.42)
                // Lattice band
                LatticeBand().stroke(KW.walnutDeep.opacity(0.7), lineWidth: 1)
                    .frame(width: w * 0.86, height: h * 0.1).offset(x: w * 0.08, y: h * 0.66)
                // Hull
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.62))
                    p.addLine(to: CGPoint(x: w, y: h * 0.62))
                    p.addQuadCurve(to: CGPoint(x: w * 0.9, y: h * 0.92), control: CGPoint(x: w * 0.98, y: h * 0.86))
                    p.addLine(to: CGPoint(x: w * 0.08, y: h * 0.92))
                    p.addQuadCurve(to: CGPoint(x: 0, y: h * 0.62), control: CGPoint(x: w * 0.01, y: h * 0.86))
                }
                .fill(LinearGradient(colors: [KW.walnut, KW.walnutDeep], startPoint: .top, endPoint: .bottom))
                LatticeBand().stroke(KW.gold.opacity(0.55), lineWidth: 0.8)
                    .frame(width: w * 0.8, height: h * 0.12).offset(x: w * 0.1, y: h * 0.7)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Diamond lattice used on woodwork.
struct LatticeBand: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cell = max(rect.height, 4)
        var x = rect.minX
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.midY))
            path.addLine(to: CGPoint(x: x + cell / 2, y: rect.minY))
            path.addLine(to: CGPoint(x: x + cell, y: rect.midY))
            path.addLine(to: CGPoint(x: x + cell / 2, y: rect.maxY))
            path.closeSubpath()
            x += cell
        }
        path.addRect(rect)
        return path
    }
}

/// Shikara: a slender boat with upturned ends, a canopy and a boatman's heart-shaped paddle.
struct Shikara: View {
    var canopy: Color = KW.tulip
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                Path { p in // canopy
                    p.move(to: CGPoint(x: w * 0.3, y: h * 0.52))
                    p.addLine(to: CGPoint(x: w * 0.3, y: h * 0.2))
                    p.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.2), control: CGPoint(x: w * 0.51, y: h * 0.02))
                    p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.52))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [canopy, canopy.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                Path { p in // fringe
                    for i in 0..<9 { let x = w * (0.3 + 0.42 * CGFloat(i) / 8); p.move(to: CGPoint(x: x, y: h * 0.2)); p.addLine(to: CGPoint(x: x, y: h * 0.28)) }
                }
                .stroke(KW.gold, lineWidth: 1.2)
                Path { p in // hull
                    p.move(to: CGPoint(x: 0, y: h * 0.42))
                    p.addQuadCurve(to: CGPoint(x: w, y: h * 0.42), control: CGPoint(x: w * 0.5, y: h * 0.95))
                    p.addQuadCurve(to: CGPoint(x: 0, y: h * 0.42), control: CGPoint(x: w * 0.5, y: h * 0.62))
                }
                .fill(KW.walnutDeep)
                Path { p in // paddle
                    p.move(to: CGPoint(x: w * 0.86, y: h * 0.18))
                    p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.86))
                }
                .stroke(KW.walnut, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Chinar tree: a thick, forking trunk under a broad crown built from hundreds of leaf dabs,
/// dark at the base and lit from the upper left.
struct ChinarTree: View, Equatable {
    var seed: UInt64 = 1

    private static let tones: [[Color]] = [
        [Color(red: 0.45, green: 0.12, blue: 0.09), Color(red: 0.56, green: 0.16, blue: 0.10)],
        [KW.chinar, Color(red: 0.80, green: 0.29, blue: 0.13)],
        [Color(red: 0.90, green: 0.43, blue: 0.15), Color(red: 0.95, green: 0.60, blue: 0.20), KW.gold]
    ]

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var trunk = Path()
            trunk.move(to: CGPoint(x: w * 0.40, y: h))
            trunk.addQuadCurve(to: CGPoint(x: w * 0.27, y: h * 0.42), control: CGPoint(x: w * 0.46, y: h * 0.62))
            trunk.addLine(to: CGPoint(x: w * 0.33, y: h * 0.40))
            trunk.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.60), control: CGPoint(x: w * 0.44, y: h * 0.52))
            trunk.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.38), control: CGPoint(x: w * 0.56, y: h * 0.50))
            trunk.addLine(to: CGPoint(x: w * 0.74, y: h * 0.41))
            trunk.addQuadCurve(to: CGPoint(x: w * 0.62, y: h), control: CGPoint(x: w * 0.55, y: h * 0.64))
            trunk.closeSubpath()
            context.fill(trunk, with: .linearGradient(Gradient(colors: [KW.walnut, KW.walnutDeep]), startPoint: CGPoint(x: w * 0.35, y: 0), endPoint: CGPoint(x: w * 0.65, y: 0)))

            var random = SceneRandom(seed)
            let clumps: [(CGPoint, CGFloat)] = [
                (CGPoint(x: 0.24, y: 0.40), 0.20), (CGPoint(x: 0.76, y: 0.38), 0.20), (CGPoint(x: 0.50, y: 0.40), 0.20),
                (CGPoint(x: 0.36, y: 0.22), 0.20), (CGPoint(x: 0.64, y: 0.20), 0.20), (CGPoint(x: 0.50, y: 0.15), 0.15)
            ]
            for (layer, tones) in Self.tones.enumerated() {
                let shift = CGFloat(layer) * 0.025, spread = 1 - CGFloat(layer) * 0.17
                for clump in clumps {
                    for _ in 0..<26 {
                        let angle = random.next() * 2 * .pi, reach = sqrt(random.next()) * clump.1 * spread
                        let x = (clump.0.x - shift + cos(angle) * reach) * w
                        let y = (clump.0.y - shift + sin(angle) * reach * 0.8) * h
                        let dab = w * (0.045 + random.next() * 0.045)
                        var leaf = context
                        leaf.translateBy(x: x, y: y)
                        leaf.rotate(by: .radians(Double(random.next()) * 6.28))
                        leaf.fill(ChinarLeaf().path(in: CGRect(x: -dab, y: -dab, width: dab * 2, height: dab * 2)), with: .color(tones[Int(random.next() * CGFloat(tones.count)) % tones.count]))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Lombardy poplar: the tall, slim trees that line Kashmiri roads.
struct Poplar: View {
    var tint: Color = KW.meadowDeep
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                Rectangle().fill(KW.walnutDeep).frame(width: w * 0.14, height: h * 0.16).offset(x: w * 0.43, y: h * 0.84)
                crown(w, h, side: 0).fill(tint)
                crown(w, h, side: 0.34).fill(Color.black.opacity(0.16))
                crown(w, h, side: -0.4).fill(Color.white.opacity(0.14))
            }
        }
        .accessibilityHidden(true)
    }

    /// Flame-shaped crown; a non-zero `side` keeps only the shaded or lit edge.
    private func crown(_ w: CGFloat, _ h: CGFloat, side: CGFloat) -> Path {
        let top = CGPoint(x: w * 0.5, y: 0), bottom = CGPoint(x: w * 0.5, y: h * 0.88)
        var path = Path()
        path.move(to: top)
        path.addCurve(to: bottom, control1: CGPoint(x: side < 0 ? w * 0.28 : w * 0.92, y: h * 0.28), control2: CGPoint(x: side < 0 ? w * 0.18 : w * 1.12, y: h * 0.80))
        path.addCurve(to: top, control1: CGPoint(x: side > 0 ? w * 0.78 : -w * 0.12, y: h * 0.80), control2: CGPoint(x: side > 0 ? w * 0.66 : w * 0.08, y: h * 0.28))
        return path
    }
}

/// Deodar (Himalayan cedar), optionally snow-dusted.
struct Deodar: View {
    var snowy = false
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                Rectangle().fill(KW.walnutDeep).frame(width: w * 0.12, height: h * 0.16).offset(y: h * 0.84)
                ForEach(0..<4, id: \.self) { tier in
                    let t = CGFloat(tier)
                    Path { p in
                        let top = h * (0.02 + t * 0.2), bottom = h * (0.36 + t * 0.2), half = w * (0.22 + t * 0.1)
                        p.move(to: CGPoint(x: w / 2, y: top))
                        p.addLine(to: CGPoint(x: w / 2 + half, y: bottom))
                        p.addQuadCurve(to: CGPoint(x: w / 2 - half, y: bottom), control: CGPoint(x: w / 2, y: bottom - h * 0.04))
                        p.closeSubpath()
                    }
                    .fill(snowy
                          ? AnyShapeStyle(LinearGradient(colors: [.white, KW.deodar], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(LinearGradient(colors: [KW.deodar.opacity(0.85), KW.deodar], startPoint: .leading, endPoint: .trailing)))
                }
            }
            .frame(width: w, height: h)
        }
        .accessibilityHidden(true)
    }
}

/// Traditional Kashmiri house: brick ground floor, timber upper floor with a carved projecting
/// balcony (dub), tall windows and a steep, overhanging roof with an attic gable.
struct VillageHouse: View {
    var roof: Color = Color(red: 0.36, green: 0.45, blue: 0.42)

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func box(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat) -> CGRect { CGRect(x: x * w, y: y * h, width: bw * w, height: bh * h) }
            func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.0 * w, y: $0.1 * h) })
                path.closeSubpath()
                return path
            }
            // Chimney
            context.fill(Path(box(0.70, 0.0, 0.07, 0.2)), with: .color(Color(red: 0.55, green: 0.3, blue: 0.22)))
            // Brick floor with courses, on a stone plinth
            let brick = box(0.13, 0.70, 0.74, 0.27)
            context.fill(Path(brick), with: .color(Color(red: 0.65, green: 0.36, blue: 0.27)))
            for row in 1..<6 {
                let y = brick.minY + brick.height * CGFloat(row) / 6
                context.stroke(Path { $0.move(to: CGPoint(x: brick.minX, y: y)); $0.addLine(to: CGPoint(x: brick.maxX, y: y)) }, with: .color(.black.opacity(0.12)), lineWidth: 0.8)
            }
            context.fill(Path(box(0.11, 0.955, 0.78, 0.045)), with: .color(KW.stoneDeep))
            // Timber floor
            let timber = box(0.10, 0.44, 0.80, 0.27)
            context.fill(Path(timber), with: .color(Color(red: 0.80, green: 0.62, blue: 0.40)))
            for beam in 0...4 {
                context.fill(Path(CGRect(x: timber.minX + (timber.width - w * 0.018) * CGFloat(beam) / 4, y: timber.minY, width: w * 0.018, height: timber.height)), with: .color(KW.walnut))
            }
            context.fill(Path(box(0.08, 0.695, 0.84, 0.022)), with: .color(KW.walnutDeep))
            // Windows, warmly lit
            func window(_ rect: CGRect) {
                let arch = Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: rect.width / 2, topTrailing: rect.width / 2))
                context.fill(arch, with: .color(Color(red: 1, green: 0.82, blue: 0.48)))
                context.stroke(arch, with: .color(KW.walnutDeep), lineWidth: max(1, w * 0.014))
                context.stroke(Path { $0.move(to: CGPoint(x: rect.midX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }, with: .color(KW.walnutDeep), lineWidth: 0.8)
            }
            window(box(0.15, 0.51, 0.085, 0.14)); window(box(0.765, 0.51, 0.085, 0.14))
            window(box(0.20, 0.77, 0.085, 0.13)); window(box(0.715, 0.77, 0.085, 0.13))
            // Door
            let door = box(0.44, 0.76, 0.12, 0.2)
            context.fill(Path(roundedRect: door, cornerRadius: 1), with: .color(KW.pineDeep))
            context.stroke(Path(door), with: .color(KW.walnutDeep), lineWidth: 1)
            // Dub: projecting balcony with lattice screen
            context.fill(poly([(0.31, 0.70), (0.69, 0.70), (0.64, 0.745), (0.36, 0.745)]), with: .color(KW.walnutDeep))
            let dub = box(0.31, 0.49, 0.38, 0.21)
            context.fill(Path(dub), with: .color(KW.walnut))
            window(box(0.36, 0.52, 0.075, 0.10)); window(box(0.4625, 0.52, 0.075, 0.10)); window(box(0.565, 0.52, 0.075, 0.10))
            context.stroke(LatticeBand().path(in: box(0.31, 0.635, 0.38, 0.06)), with: .color(KW.gold.opacity(0.8)), lineWidth: 0.8)
            // Main roof, shaded to one side, with seams
            context.fill(poly([(0.20, 0.16), (0.80, 0.16), (1.0, 0.47), (0.0, 0.47)]), with: .linearGradient(Gradient(colors: [roof, roof.opacity(1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.47)))
            context.fill(poly([(0.62, 0.16), (0.80, 0.16), (1.0, 0.47), (0.70, 0.47)]), with: .color(.black.opacity(0.14)))
            for seam in 1..<8 {
                let t = CGFloat(seam) / 8
                context.stroke(Path { $0.move(to: CGPoint(x: (0.20 + 0.6 * t) * w, y: 0.16 * h)); $0.addLine(to: CGPoint(x: t * w, y: 0.47 * h)) }, with: .color(.white.opacity(0.13)), lineWidth: 1)
            }
            context.fill(poly([(0.0, 0.47), (1.0, 0.47), (0.985, 0.495), (0.015, 0.495)]), with: .color(KW.walnutDeep))
            // Attic gable
            context.fill(poly([(0.40, 0.40), (0.50, 0.17), (0.60, 0.40)]), with: .color(Color(red: 0.80, green: 0.62, blue: 0.40)))
            window(box(0.468, 0.28, 0.064, 0.09))
            context.stroke(Path { $0.move(to: CGPoint(x: 0.37 * w, y: 0.42 * h)); $0.addLine(to: CGPoint(x: 0.5 * w, y: 0.12 * h)); $0.addLine(to: CGPoint(x: 0.63 * w, y: 0.42 * h)) }, with: .color(KW.walnutDeep), style: StrokeStyle(lineWidth: w * 0.03, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Dense beds of tulips receding to the horizon (Kashmir's tulip gardens).
struct TulipField: View, Equatable {
    var body: some View {
        Canvas { context, size in
            let colors = [KW.tulip, KW.mustard, Color(red: 0.95, green: 0.45, blue: 0.62), Color(red: 0.58, green: 0.32, blue: 0.68), KW.saffron, Color(red: 0.99, green: 0.93, blue: 0.86)]
            var y: CGFloat = 0, row = 0
            while y < size.height {
                let depth = y / size.height
                let bloom = 3 + 11 * depth, bed = 9 + 44 * depth
                let color = colors[row % colors.count]
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: bed)), with: .color(KW.meadowDeep))
                // Three staggered lines of blooms fill each bed.
                for line in 0..<3 {
                    let lineY = y + bed * (0.2 + 0.24 * CGFloat(line))
                    var x = line == 1 ? -bloom * 0.7 : 0
                    while x < size.width + bloom {
                        var cup = Path()
                        cup.move(to: CGPoint(x: x - bloom * 0.45, y: lineY - bloom * 0.6))
                        cup.addLine(to: CGPoint(x: x - bloom * 0.2, y: lineY - bloom * 0.25))
                        cup.addLine(to: CGPoint(x: x, y: lineY - bloom * 0.75))
                        cup.addLine(to: CGPoint(x: x + bloom * 0.2, y: lineY - bloom * 0.25))
                        cup.addLine(to: CGPoint(x: x + bloom * 0.45, y: lineY - bloom * 0.6))
                        cup.addQuadCurve(to: CGPoint(x: x - bloom * 0.45, y: lineY - bloom * 0.6), control: CGPoint(x: x, y: lineY + bloom * 1.25))
                        context.fill(cup, with: .color(color))
                        context.fill(cup, with: .color(line == 0 ? .black.opacity(0.18) : line == 1 ? .black.opacity(0.08) : .clear))
                        x += bloom * 1.35
                    }
                }
                y += bed + 3 + 9 * depth
                row += 1
            }
        }
        .accessibilityHidden(true)
    }
}

/// Soft cumulus cloud.
struct Cloud: View {
    var opacity: Double = 0.9
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Ellipse().frame(width: w * 0.55, height: h * 0.8).offset(x: -w * 0.15, y: h * 0.08)
                Ellipse().frame(width: w * 0.5, height: h).offset(x: w * 0.12, y: -h * 0.02)
                Capsule().frame(width: w, height: h * 0.5).offset(y: h * 0.25)
            }
            .foregroundStyle(Color.white.opacity(opacity))
            .frame(width: w, height: h)
        }
        .accessibilityHidden(true)
    }
}
