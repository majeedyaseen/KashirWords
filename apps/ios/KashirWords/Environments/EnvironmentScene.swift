import SwiftUI

/// One illustrated location, filling its frame: sky → far ridge → mid ground → landmarks →
/// foreground, with ambient motion on top. `reveal` (0…1) fades from a misty, desaturated
/// locked look to full colour, for location unlocks.
struct EnvironmentScene: View {
    var kind: EnvironmentKind
    var animated: Bool = true
    var reveal: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = false

    var body: some View {
        let paused = reduceMotion || !animated || !onScreen || reveal < 0.5
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { context in
            let time = paused ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            GeometryReader { geo in
                scene(size: geo.size, time: time)
            }
        }
        .saturation(0.2 + 0.8 * reveal)
        .overlay(Rectangle().fill(LinearGradient(colors: [Color.white.opacity(0.75), KW.mist.opacity(0.6)], startPoint: .top, endPoint: .bottom)).opacity(0.85 * (1 - reveal)))
        .clipped()
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title). \(kind.sceneDescription)")
    }

    @ViewBuilder
    private func scene(size: CGSize, time: Double) -> some View {
        let w = size.width, h = size.height
        let t = CGFloat(time)
        switch kind {
        case .dalLake:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.62, green: 0.79, blue: 0.93), Color(red: 0.99, green: 0.87, blue: 0.76)])
                sun(at: CGPoint(x: w * 0.78, y: h * 0.2), color: Color(red: 1, green: 0.85, blue: 0.62))
                AlpineRange(seed: 3, peaks: 4, baseline: 0.53, height: 0.32, light: Color(red: 0.66, green: 0.73, blue: 0.83), shade: Color(red: 0.50, green: 0.58, blue: 0.72)).equatable().parallaxLayer(0.25)
                HillShape(seed: 5, baseline: 0.56, height: 0.08, waves: 4).fill(KW.deodar.opacity(0.85)).parallaxLayer(0.15)
                BelowLine(y: 0.55).fill(LinearGradient(colors: [Color(red: 0.55, green: 0.76, blue: 0.86), KW.lake, KW.lakeDeep], startPoint: .top, endPoint: .bottom))
                // Reflection of the far ridge.
                AlpineRange(seed: 3, peaks: 4, baseline: 0.53, height: 0.32, light: Color(red: 0.66, green: 0.73, blue: 0.83), shade: Color(red: 0.50, green: 0.58, blue: 0.72)).equatable().opacity(0.22)
                    .scaleEffect(x: 1, y: -0.55, anchor: UnitPoint(x: 0.5, y: 0.55)).clipShape(BelowLine(y: 0.55))
                Houseboat().frame(width: w * 0.46, height: h * 0.2).offset(x: w * 0.04, y: h * 0.42)
                Houseboat().frame(width: w * 0.3, height: h * 0.13).offset(x: w * 0.6, y: h * 0.47).opacity(0.9)
                Shikara(canopy: KW.tulip).frame(width: w * 0.24, height: h * 0.11)
                    .offset(x: ((t * 9 + w * 0.85).truncatingRemainder(dividingBy: w * 1.4)) - w * 0.25, y: h * 0.7 + sin(t * 1.4) * 2)
                lotus(w: w, h: h)
                AmbientLayer(effects: [.ripples(top: 0.56)], time: time)
            }
        case .chinarGarden:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.98, green: 0.84, blue: 0.62), Color(red: 1, green: 0.95, blue: 0.86)])
                sun(at: CGPoint(x: w * 0.25, y: h * 0.18), color: Color(red: 1, green: 0.8, blue: 0.5))
                AlpineRange(seed: 7, peaks: 3, baseline: 0.42, height: 0.24, light: Color(red: 0.87, green: 0.75, blue: 0.70), shade: Color(red: 0.76, green: 0.64, blue: 0.64), snow: 0.3).equatable().parallaxLayer(0.25)
                // Terraced Mughal garden: lawns stepping down, each with a flower border.
                ForEach(0..<4, id: \.self) { tier in
                    let top = 0.42 + CGFloat(tier) * 0.15
                    BelowLine(y: top).fill(LinearGradient(colors: [Color(red: 0.62, green: 0.72, blue: 0.36), KW.meadow], startPoint: .top, endPoint: .bottom))
                    if tier > 0 { flowerBorder(tier: tier).frame(width: w, height: 14).offset(y: h * top - 7) }
                }
                channel(w: w, h: h, t: t)
                ChinarTree(seed: 5).equatable().frame(width: w * 0.30, height: h * 0.22).offset(x: w * 0.14, y: h * 0.23)
                ChinarTree(seed: 11).equatable().frame(width: w * 0.26, height: h * 0.2).offset(x: w * 0.60, y: h * 0.25)
                ChinarTree(seed: 2).equatable().frame(width: w * 0.56, height: h * 0.36).offset(x: -w * 0.24, y: h * 0.20)
                ChinarTree(seed: 9).equatable().frame(width: w * 0.54, height: h * 0.36).offset(x: w * 0.68, y: h * 0.22)
                AmbientLayer(effects: [.leaves(count: 14)], time: time)
            }
        case .snowyMountains:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.55, green: 0.70, blue: 0.88), Color(red: 0.86, green: 0.92, blue: 0.98)])
                AlpineRange(seed: 13, peaks: 3, baseline: 0.55, height: 0.44, light: Color(red: 0.62, green: 0.70, blue: 0.83), shade: Color(red: 0.49, green: 0.57, blue: 0.73), snow: 0.6).equatable().parallaxLayer(0.3)
                AlpineRange(seed: 18, peaks: 4, baseline: 0.66, height: 0.24, light: Color(red: 0.50, green: 0.59, blue: 0.75), shade: Color(red: 0.39, green: 0.47, blue: 0.64), snow: 0.5).equatable().parallaxLayer(0.18)
                HillShape(seed: 19, baseline: 0.62, height: 0.07, waves: 3).fill(LinearGradient(colors: [.white, Color(red: 0.86, green: 0.92, blue: 0.98)], startPoint: .center, endPoint: .bottom))
                ForEach(0..<8, id: \.self) { index in
                    let scale = 0.6 + 0.4 * CGFloat(index % 3) / 2
                    Deodar(snowy: true).frame(width: w * 0.15 * scale, height: h * 0.2 * scale)
                        .offset(x: w * (0.01 + 0.125 * CGFloat(index)), y: h * (0.62 - 0.2 * scale + 0.02 * CGFloat(index % 2)))
                }
                Deodar(snowy: true).frame(width: w * 0.24, height: h * 0.26).offset(x: -w * 0.07, y: h * 0.72)
                Deodar(snowy: true).frame(width: w * 0.22, height: h * 0.24).offset(x: w * 0.86, y: h * 0.52)
                AmbientLayer(effects: [.snow(density: 70)], time: time)
            }
        case .village:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.66, green: 0.82, blue: 0.94), Color(red: 0.95, green: 0.93, blue: 0.86)])
                AlpineRange(seed: 29, peaks: 4, baseline: 0.42, height: 0.24, light: Color(red: 0.72, green: 0.78, blue: 0.85), shade: Color(red: 0.58, green: 0.65, blue: 0.75)).equatable().parallaxLayer(0.25)
                HillShape(seed: 31, baseline: 0.5, height: 0.1, waves: 3).fill(KW.meadowDeep).parallaxLayer(0.12)
                ForEach(0..<4, id: \.self) { band in // rice terraces
                    HillShape(seed: UInt64(33 + band), baseline: 0.54 + CGFloat(band) * 0.12, height: 0.03, waves: 2)
                        .fill(band.isMultiple(of: 2) ? KW.meadow : Color(red: 0.6, green: 0.76, blue: 0.4))
                }
                tufts(seed: 81, from: 0.58, colors: [Color(red: 0.36, green: 0.56, blue: 0.27), Color(red: 0.75, green: 0.86, blue: 0.5)], blooms: [KW.mustard, .white])
                ForEach(0..<5, id: \.self) { index in
                    Poplar(tint: index.isMultiple(of: 2) ? Color(red: 0.36, green: 0.56, blue: 0.27) : Color(red: 0.66, green: 0.68, blue: 0.26))
                        .frame(width: w * 0.09, height: h * 0.26).offset(x: w * (0.0 + 0.225 * CGFloat(index)), y: h * 0.25)
                }
                VillageHouse().frame(width: w * 0.40, height: h * 0.24).offset(x: w * 0.06, y: h * 0.27)
                VillageHouse(roof: Color(red: 0.55, green: 0.3, blue: 0.24)).frame(width: w * 0.32, height: h * 0.19).offset(x: w * 0.62, y: h * 0.31)
                AmbientLayer(effects: [.smoke(at: CGPoint(x: 0.354, y: 0.27)), .smoke(at: CGPoint(x: 0.855, y: 0.31))], time: time)
                Cloud(opacity: 0.85).frame(width: w * 0.3, height: h * 0.08)
                    .offset(x: (t * 6).truncatingRemainder(dividingBy: w * 1.3) - w * 0.3, y: h * 0.1)
            }
        case .flowerMeadows:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.58, green: 0.80, blue: 0.95), Color(red: 0.92, green: 0.96, blue: 0.94)])
                AlpineRange(seed: 43, peaks: 5, baseline: 0.42, height: 0.25, light: Color(red: 0.67, green: 0.76, blue: 0.86), shade: Color(red: 0.51, green: 0.61, blue: 0.74)).equatable().parallaxLayer(0.25)
                HillShape(seed: 47, baseline: 0.46, height: 0.06, waves: 3).fill(KW.meadowDeep).parallaxLayer(0.12)
                BelowLine(y: 0.44).fill(KW.meadow)
                TulipField().equatable().frame(width: w, height: h * 0.54).offset(y: h * 0.46)
                Cloud().frame(width: w * 0.26, height: h * 0.07)
                    .offset(x: (t * 5 + w * 0.5).truncatingRemainder(dividingBy: w * 1.3) - w * 0.26, y: h * 0.08)
                AmbientLayer(effects: [.petals(count: 22)], time: time)
            }
        case .himalayanAdventure:
            ZStack(alignment: .topLeading) {
                sky([Color(red: 0.36, green: 0.33, blue: 0.58), Color(red: 0.94, green: 0.58, blue: 0.42), Color(red: 1, green: 0.84, blue: 0.6)])
                sun(at: CGPoint(x: w * 0.5, y: h * 0.46), color: Color(red: 1, green: 0.7, blue: 0.4))
                AlpineRange(seed: 53, peaks: 3, baseline: 0.56, height: 0.46, light: Color(red: 0.62, green: 0.42, blue: 0.50), shade: Color(red: 0.38, green: 0.30, blue: 0.48), snow: 0.5).equatable().parallaxLayer(0.3)
                AlpineRange(seed: 59, peaks: 5, baseline: 0.66, height: 0.2, light: Color(red: 0.36, green: 0.27, blue: 0.42), shade: Color(red: 0.25, green: 0.20, blue: 0.33), snow: 0).equatable().parallaxLayer(0.15)
                HillShape(seed: 61, baseline: 0.72, height: 0.06).fill(LinearGradient(colors: [Color(red: 0.22, green: 0.20, blue: 0.32), Color(red: 0.13, green: 0.12, blue: 0.2)], startPoint: .center, endPoint: .bottom))
                ForEach(0..<9, id: \.self) { index in
                    let scale = 0.55 + 0.45 * CGFloat((index * 5) % 7) / 6
                    Deodar().frame(width: w * 0.16 * scale, height: h * 0.17 * scale)
                        .offset(x: w * (-0.03 + 0.12 * CGFloat(index)), y: h * (0.73 - 0.17 * scale))
                        .colorMultiply(Color(red: 0.55, green: 0.45, blue: 0.75))
                }
                tufts(seed: 83, from: 0.76, colors: [Color(red: 0.36, green: 0.32, blue: 0.48), Color(red: 0.27, green: 0.25, blue: 0.38)], blooms: [Color(red: 0.93, green: 0.86, blue: 0.95), Color(red: 0.96, green: 0.68, blue: 0.5)])
                eagle(t: t, w: w, h: h)
                AmbientLayer(effects: [.mist(bands: 3)], time: time)
            }
        }
    }

    // MARK: Pieces

    private func sky(_ colors: [Color]) -> some View {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private func sun(at point: CGPoint, color: Color) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 6, endRadius: 90))
            .frame(width: 180, height: 180)
            .position(point)
            .parallaxLayer(0.35)
    }

    /// Grass tufts and wild flowers, larger towards the viewer.
    private func tufts(seed: UInt64, from top: CGFloat, colors: [Color], blooms: [Color]) -> some View {
        Canvas { context, size in
            var random = SceneRandom(seed)
            for index in 0..<46 {
                let depth = CGFloat(index) / 46
                let x = random.next() * size.width, y = size.height * (top + (1 - top) * depth), blade = 5 + 9 * depth
                var tuft = Path()
                for lean in [CGFloat(-0.6), 0, 0.6] {
                    tuft.move(to: CGPoint(x: x, y: y))
                    tuft.addQuadCurve(to: CGPoint(x: x + lean * blade, y: y - blade), control: CGPoint(x: x, y: y - blade * 0.6))
                }
                context.stroke(tuft, with: .color(colors[index % colors.count]), style: StrokeStyle(lineWidth: 1.2 + depth, lineCap: .round))
                if index.isMultiple(of: 3) {
                    let r = 1.5 + 2 * depth
                    context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - blade - r, width: r * 2, height: r * 2)), with: .color(blooms[(index / 3) % blooms.count]))
                }
            }
        }
    }

    private func flowerBorder(tier: Int) -> some View {
        Canvas { context, size in
            var random = SceneRandom(UInt64(70 + tier))
            context.fill(Path(CGRect(x: 0, y: size.height * 0.45, width: size.width, height: size.height * 0.55)), with: .color(KW.stone.opacity(0.75)))
            let colors = [KW.tulip, KW.mustard, Color.white, KW.saffron]
            var x: CGFloat = 0
            while x < size.width {
                let r = 3 + random.next() * 2.5
                context.fill(Path(ellipseIn: CGRect(x: x - 5, y: size.height * 0.12, width: 11, height: 8)), with: .color(KW.meadowDeep))
                context.fill(Path(ellipseIn: CGRect(x: x - r / 2, y: random.next() * 4, width: r, height: r)), with: .color(colors[Int(random.next() * 4) % 4]))
                x += 5
            }
        }
    }

    /// Stone-edged water channel with a cascade at each terrace and three fountains.
    private func channel(w: CGFloat, h: CGFloat, t: CGFloat) -> some View {
        Canvas { context, _ in
            func half(_ y: CGFloat) -> CGFloat { w * (0.035 + 0.13 * (y - 0.42) / 0.58) }
            func strip(_ extra: CGFloat) -> Path {
                var path = Path()
                path.addLines([CGPoint(x: w / 2 - half(0.42) - extra * 0.4, y: h * 0.42), CGPoint(x: w / 2 + half(0.42) + extra * 0.4, y: h * 0.42),
                               CGPoint(x: w / 2 + half(1) + extra, y: h), CGPoint(x: w / 2 - half(1) - extra, y: h)])
                path.closeSubpath()
                return path
            }
            context.fill(strip(13), with: .color(Color(red: 0.86, green: 0.80, blue: 0.70)))
            context.fill(strip(0), with: .linearGradient(Gradient(colors: [Color(red: 0.68, green: 0.86, blue: 0.90), KW.lake]), startPoint: CGPoint(x: 0, y: h * 0.42), endPoint: CGPoint(x: 0, y: h)))
            // Slow bands of light drifting towards the viewer.
            for index in 0..<12 {
                let p = (CGFloat(index) / 12 + t * 0.03).truncatingRemainder(dividingBy: 1)
                let y = 0.42 + 0.58 * p, width = half(y) * 1.2
                context.fill(Path(roundedRect: CGRect(x: w / 2 - width * (index.isMultiple(of: 2) ? 0.9 : 0.2), y: y * h, width: width, height: 1 + 2 * p), cornerRadius: 1), with: .color(.white.opacity(0.35)))
            }
            for tier in 1..<4 {
                let y = 0.42 + CGFloat(tier) * 0.15
                context.fill(Path(CGRect(x: w / 2 - half(y), y: y * h - 4, width: half(y) * 2, height: 13)), with: .color(.white.opacity(0.75)))
                // Fountain: droplets on parabolas.
                let base = CGPoint(x: w / 2, y: (y + 0.09) * h), reach = half(y) * 0.7
                for drop in 0..<26 {
                    let side: CGFloat = drop.isMultiple(of: 2) ? 1 : -1
                    let life = (CGFloat(drop) / 26 + t * 0.7).truncatingRemainder(dividingBy: 1)
                    let spread = CGFloat(drop % 5) / 5 + 0.15
                    let x = base.x + side * reach * spread * life, rise = 4 * life * (1 - life) * h * 0.055
                    context.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: base.y - rise - 1.6, width: 3.2, height: 3.2)), with: .color(.white.opacity(0.9)))
                }
                context.stroke(Path(ellipseIn: CGRect(x: base.x - reach, y: base.y - 4, width: reach * 2, height: 8)), with: .color(.white.opacity(0.6)), lineWidth: 1.2)
            }
        }
    }

    private func lotus(w: CGFloat, h: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<5, id: \.self) { index in
                let x = w * (0.06 + 0.2 * CGFloat(index)), y = h * (0.86 + 0.04 * CGFloat(index % 2))
                Ellipse().fill(KW.meadowDeep).frame(width: 30, height: 10).offset(x: x, y: y)
                if index.isMultiple(of: 2) {
                    Ellipse().fill(Color(red: 0.98, green: 0.7, blue: 0.78)).frame(width: 10, height: 8).offset(x: x + 10, y: y - 5)
                }
            }
        }
    }

    private func eagle(t: CGFloat, w: CGFloat, h: CGFloat) -> some View {
        let x = (t * 14).truncatingRemainder(dividingBy: w * 1.4) - w * 0.2
        let flap = sin(t * 2.4) * 0.25
        return Path { p in
            p.move(to: CGPoint(x: -14, y: -4 * (1 + flap)))
            p.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: -6, y: -6))
            p.addQuadCurve(to: CGPoint(x: 14, y: -4 * (1 + flap)), control: CGPoint(x: 6, y: -6))
        }
        .stroke(Color(red: 0.16, green: 0.12, blue: 0.2), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        .offset(x: x, y: h * 0.22 + sin(t * 0.5) * 10)
    }
}

// MARK: - Parallax

private struct ParallaxEnabledKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Set by scrolling containers (the adventure map) to make scene layers drift at different
    /// speeds as the learner scrolls.
    var sceneParallax: Bool {
        get { self[ParallaxEnabledKey.self] }
        set { self[ParallaxEnabledKey.self] = newValue }
    }
}

private struct ParallaxLayer: ViewModifier {
    var factor: CGFloat
    @Environment(\.sceneParallax) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if enabled && !reduceMotion {
            content.visualEffect { view, proxy in
                let y = proxy.frame(in: .scrollView).minY
                return view.offset(y: -y * factor * 0.25)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Far layers use larger factors (move less with the scroll), giving depth.
    func parallaxLayer(_ factor: CGFloat) -> some View {
        modifier(ParallaxLayer(factor: factor))
    }
}
