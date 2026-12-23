import SwiftUI

struct WordIllustration: View {
    let word: LexiconWord
    var size: CGFloat = 96

    var body: some View {
        ZStack {
            Circle()
                .fill(backdrop)
            Circle()
                .fill(Color.white.opacity(0.28))
                .frame(width: size * 0.42, height: size * 0.28)
                .offset(x: -size * 0.16, y: -size * 0.22)
            // The drawings are made for a 96-point circle and scale with it.
            glyph
                .frame(width: 69, height: 69)
                .scaleEffect(size / 96)
                .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .shadow(color: KW.ink.opacity(0.08), radius: 6, y: 3)
        .accessibilityLabel(word.english)
    }

    private var backdrop: Color {
        switch word.categoryKey {
        case "vegetables": return Color(red: 0.86, green: 0.94, blue: 0.84)
        case "fruits": return Color(red: 1.0, green: 0.90, blue: 0.82)
        case "animals": return Color(red: 0.98, green: 0.90, blue: 0.78)
        case "relations": return Color(red: 0.86, green: 0.93, blue: 0.96)
        case "numbers": return Color(red: 1.0, green: 0.94, blue: 0.78)
        case "colors": return word.visual.map { Color(kwHex: $0.value).opacity(0.28) } ?? KW.mist
        default: return KW.mist
        }
    }

    @ViewBuilder
    private var glyph: some View {
        if word.visual?.kind == .color {
            ColorOrb(hex: word.visual?.value ?? "")
        } else if word.visual?.kind == .numeral {
            NumeralTile(value: word.visual?.value ?? "")
        } else if word.illustrationKey.isEmpty {
            // Words added after the drawings were made show the picture their editor chose.
            if let visual = word.visual {
                WordVisualView(visual: visual, size: 48)
            } else {
                ChinarLeaf().fill(KW.saffron.opacity(0.5)).padding(13)
            }
        } else if word.categoryKey == "relations" {
            PersonGlyph(role: word.illustrationKey)
        } else if word.categoryKey == "animals" {
            AnimalGlyph(kind: word.illustrationKey)
        } else {
            ProduceGlyph(id: word.illustrationKey)
        }
    }
}

private struct ColorOrb: View {
    var hex: String
    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color.white.opacity(0.85), Color(kwHex: hex), Color(kwHex: hex).opacity(0.8)],
                    center: .topLeading,
                    startRadius: 2,
                    endRadius: 70
                )
            )
            .overlay(Circle().stroke(KW.ink.opacity(0.12), lineWidth: 2))
            .padding(6)
    }
}

private struct NumeralTile: View {
    var value: String
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [KW.gold, KW.saffron], startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(value)
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .minimumScaleFactor(0.5)
        }
        .padding(4)
    }
}

private struct ProduceGlyph: View {
    var id: String

    var body: some View {
        switch id {
        case "vegetables.carrot":
            Cone(color: Color(red: 0.95, green: 0.48, blue: 0.12), leaf: KW.pine)
        case "vegetables.cucumber":
            Pod(color: Color(red: 0.35, green: 0.68, blue: 0.32), spots: true)
        case "vegetables.brinjal":
            Pod(color: Color(red: 0.42, green: 0.22, blue: 0.48), spots: false)
        case "vegetables.capsicum":
            Bell(color: Color(red: 0.24, green: 0.62, blue: 0.28))
        case "vegetables.onion":
            Bulb(color: Color(red: 0.86, green: 0.62, blue: 0.78))
        case "vegetables.peas":
            PeaPod()
        case "vegetables.potato":
            Tuber(color: Color(red: 0.76, green: 0.55, blue: 0.32))
        case "vegetables.spinach":
            LeafBunch(color: KW.pine)
        case "vegetables.tomato":
            Berry(color: Color(red: 0.86, green: 0.22, blue: 0.18), leaf: true)
        case "vegetables.turnip":
            Turnip()
        case "fruits.apple":
            Berry(color: KW.chinar, leaf: true)
        case "fruits.banana":
            Banana()
        case "fruits.grapes":
            Cluster(color: Color(red: 0.48, green: 0.22, blue: 0.55))
        case "fruits.mango":
            Mango()
        case "fruits.melon":
            Melon(rind: Color(red: 0.95, green: 0.78, blue: 0.42), flesh: Color(red: 0.98, green: 0.88, blue: 0.55))
        case "fruits.orange":
            Citrus(color: Color(red: 0.95, green: 0.55, blue: 0.12))
        case "fruits.pear":
            Pear()
        case "fruits.plum":
            Berry(color: Color(red: 0.45, green: 0.18, blue: 0.48), leaf: true)
        case "fruits.pomegranade":
            Berry(color: Color(red: 0.72, green: 0.12, blue: 0.22), leaf: true)
        case "fruits.watermelon":
            Melon(rind: Color(red: 0.18, green: 0.55, blue: 0.28), flesh: Color(red: 0.92, green: 0.32, blue: 0.38))
        default:
            Berry(color: KW.saffron, leaf: true)
        }
    }
}

private struct Berry: View {
    var color: Color
    var leaf: Bool
    var body: some View {
        ZStack {
            Circle().fill(color)
            Circle().fill(Color.white.opacity(0.35)).frame(width: 14, height: 10).offset(x: -10, y: -12)
            if leaf {
                ChinarLeaf()
                    .fill(KW.pine)
                    .frame(width: 18, height: 14)
                    .offset(y: -28)
            }
        }
    }
}

private struct Cone: View {
    var color: Color
    var leaf: Color
    var body: some View {
        ZStack {
            Triangle().fill(color).rotationEffect(.degrees(180))
            Capsule().fill(leaf).frame(width: 8, height: 22).offset(x: -6, y: -30).rotationEffect(.degrees(-20))
            Capsule().fill(leaf).frame(width: 8, height: 18).offset(x: 6, y: -28).rotationEffect(.degrees(18))
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct Pod: View {
    var color: Color
    var spots: Bool
    var body: some View {
        ZStack {
            Capsule().fill(color).frame(width: 28, height: 62).rotationEffect(.degrees(-18))
            if spots {
                Circle().fill(Color.white.opacity(0.35)).frame(width: 6, height: 6).offset(x: -4, y: -6)
                Circle().fill(Color.white.opacity(0.35)).frame(width: 5, height: 5).offset(x: 2, y: 10)
            }
            Capsule().fill(KW.pine).frame(width: 8, height: 16).offset(y: -32)
        }
    }
}

private struct Bell: View {
    var color: Color
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color).frame(width: 40, height: 46)
            Capsule().fill(KW.pine).frame(width: 8, height: 14).offset(y: -28)
        }
    }
}

private struct Bulb: View {
    var color: Color
    var body: some View {
        ZStack {
            Circle().fill(color)
            Capsule().fill(Color.white.opacity(0.45)).frame(width: 4, height: 36)
            Capsule().fill(KW.pine).frame(width: 10, height: 16).offset(y: -28)
        }
    }
}

private struct PeaPod: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.42, green: 0.72, blue: 0.32)).frame(width: 26, height: 58)
            VStack(spacing: 4) {
                Circle().fill(Color(red: 0.62, green: 0.86, blue: 0.4)).frame(width: 10, height: 10)
                Circle().fill(Color(red: 0.62, green: 0.86, blue: 0.4)).frame(width: 10, height: 10)
                Circle().fill(Color(red: 0.62, green: 0.86, blue: 0.4)).frame(width: 10, height: 10)
            }
        }
    }
}

private struct Tuber: View {
    var color: Color
    var body: some View {
        Ellipse().fill(color).overlay(alignment: .topLeading) {
            Circle().fill(KW.ink.opacity(0.25)).frame(width: 5, height: 5).offset(x: 16, y: 18)
        }
    }
}

private struct LeafBunch: View {
    var color: Color
    var body: some View {
        ZStack {
            ChinarLeaf().fill(color).frame(width: 36, height: 32).rotationEffect(.degrees(-20)).offset(x: -8)
            ChinarLeaf().fill(color.opacity(0.85)).frame(width: 32, height: 28).rotationEffect(.degrees(16)).offset(x: 10, y: 4)
        }
    }
}

private struct Turnip: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.93, green: 0.9, blue: 0.84)).offset(y: 6)
            Capsule().fill(Color(red: 0.62, green: 0.28, blue: 0.48)).frame(width: 36, height: 22).offset(y: 16)
            LeafBunch(color: KW.pine).scaleEffect(0.55).offset(y: -24)
        }
    }
}

private struct Banana: View {
    var body: some View {
        BananaCurve()
            .stroke(Color(red: 0.98, green: 0.82, blue: 0.22), style: StrokeStyle(lineWidth: 14, lineCap: .round))
            .overlay(BananaCurve().stroke(Color(red: 0.72, green: 0.55, blue: 0.1), style: StrokeStyle(lineWidth: 2, lineCap: .round)).offset(x: 4))
    }
}

private struct BananaCurve: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 8, y: rect.maxY - 6))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 6, y: rect.minY + 10), control: CGPoint(x: rect.midX + 28, y: rect.midY))
        return path
    }
}

private struct Cluster: View {
    var color: Color
    var body: some View {
        ZStack {
            Capsule().fill(KW.pine).frame(width: 4, height: 16).offset(y: -28)
            VStack(spacing: -2) {
                HStack(spacing: -2) {
                    grape
                    grape
                }
                HStack(spacing: -2) {
                    grape
                    grape
                    grape
                }
            }
        }
    }

    private var grape: some View {
        Circle().fill(color).frame(width: 14, height: 14)
    }
}

private struct Mango: View {
    var body: some View {
        ZStack {
            Ellipse().fill(Color(red: 0.95, green: 0.62, blue: 0.12)).rotationEffect(.degrees(-24))
            Capsule().fill(KW.pine).frame(width: 6, height: 16).offset(x: 8, y: -26)
        }
    }
}

private struct Melon: View {
    var rind: Color
    var flesh: Color
    var body: some View {
        ZStack {
            Circle().fill(rind)
            Circle().trim(from: 0.08, to: 0.42).stroke(flesh, style: StrokeStyle(lineWidth: 10, lineCap: .butt))
            Circle().fill(flesh).frame(width: 10, height: 10).offset(x: 8, y: -6)
        }
    }
}

private struct Citrus: View {
    var color: Color
    var body: some View {
        ZStack {
            Circle().fill(color)
            Circle().stroke(Color.white.opacity(0.45), lineWidth: 2).padding(8)
            Capsule().fill(KW.pine).frame(width: 8, height: 12).offset(y: -30)
        }
    }
}

private struct Pear: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.67, green: 0.78, blue: 0.28)).frame(width: 34, height: 34).offset(y: 8)
            Circle().fill(Color(red: 0.74, green: 0.84, blue: 0.32)).frame(width: 22, height: 22).offset(y: -12)
            Capsule().fill(Color(red: 0.45, green: 0.3, blue: 0.16)).frame(width: 4, height: 12).offset(y: -28)
        }
    }
}

private struct AnimalGlyph: View {
    var kind: String

    var body: some View {
        switch kind {
        case "animals.cat": CatFace()
        case "animals.dog": DogFace()
        case "animals.cow": CowFace()
        case "animals.horse": HorseFace()
        case "animals.rabbit": RabbitFace()
        case "animals.tiger": TigerFace()
        case "animals.wolf": WolfFace()
        case "animals.monkey": MonkeyFace()
        case "animals.rat": RatFace()
        default: BearFace()
        }
    }
}

private struct BearFace: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.55, green: 0.36, blue: 0.2)).frame(width: 18, height: 18).offset(x: -22, y: -24)
            Circle().fill(Color(red: 0.55, green: 0.36, blue: 0.2)).frame(width: 18, height: 18).offset(x: 22, y: -24)
            Circle().fill(Color(red: 0.62, green: 0.42, blue: 0.24))
            Circle().fill(Color(red: 0.93, green: 0.78, blue: 0.62)).frame(width: 28, height: 22).offset(y: 10)
            HStack(spacing: 16) { eye; eye }.offset(y: -6)
            Circle().fill(KW.ink).frame(width: 8, height: 6).offset(y: 8)
        }
    }
    private var eye: some View { Circle().fill(KW.ink).frame(width: 6, height: 6) }
}

private struct CatFace: View {
    var body: some View {
        ZStack {
            Ear().fill(Color(red: 0.96, green: 0.72, blue: 0.38)).frame(width: 22, height: 26).offset(x: -18, y: -28)
            Ear().fill(Color(red: 0.96, green: 0.72, blue: 0.38)).frame(width: 22, height: 26).scaleEffect(x: -1).offset(x: 18, y: -28)
            Circle().fill(Color(red: 0.98, green: 0.78, blue: 0.46))
            HStack(spacing: 18) { Circle().fill(KW.ink).frame(width: 7, height: 7); Circle().fill(KW.ink).frame(width: 7, height: 7) }.offset(y: -4)
            Triangle().fill(Color(red: 0.93, green: 0.45, blue: 0.48)).frame(width: 8, height: 6).offset(y: 8)
            Whiskers().stroke(KW.ink.opacity(0.7), lineWidth: 1).frame(width: 54, height: 16).offset(y: 12)
        }
    }
}

private struct Ear: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct Whiskers: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX - 6, y: rect.midY))
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + 6, y: rect.midY))
        return path
    }
}

private struct DogFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.72, green: 0.48, blue: 0.28)).frame(width: 16, height: 32).rotationEffect(.degrees(18)).offset(x: -24, y: -4)
            Capsule().fill(Color(red: 0.72, green: 0.48, blue: 0.28)).frame(width: 16, height: 32).rotationEffect(.degrees(-18)).offset(x: 24, y: -4)
            Circle().fill(Color(red: 0.8, green: 0.58, blue: 0.34))
            Ellipse().fill(Color(red: 0.93, green: 0.78, blue: 0.58)).frame(width: 30, height: 24).offset(y: 10)
            HStack(spacing: 14) { Circle().fill(KW.ink).frame(width: 6, height: 6); Circle().fill(KW.ink).frame(width: 6, height: 6) }.offset(y: -6)
            Ellipse().fill(KW.ink).frame(width: 10, height: 7).offset(y: 8)
        }
    }
}

private struct CowFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(KW.ink.opacity(0.8)).frame(width: 8, height: 22).rotationEffect(.degrees(-40)).offset(x: -20, y: -26)
            Capsule().fill(KW.ink.opacity(0.8)).frame(width: 8, height: 22).rotationEffect(.degrees(40)).offset(x: 20, y: -26)
            Circle().fill(Color.white)
            Circle().fill(KW.ink.opacity(0.75)).frame(width: 14, height: 12).offset(x: -10, y: 4)
            Circle().fill(KW.ink.opacity(0.75)).frame(width: 10, height: 10).offset(x: 12, y: 8)
            HStack(spacing: 16) { Circle().fill(KW.ink).frame(width: 6, height: 6); Circle().fill(KW.ink).frame(width: 6, height: 6) }.offset(y: -8)
            Capsule().fill(Color(red: 0.95, green: 0.62, blue: 0.66)).frame(width: 16, height: 10).offset(y: 12)
        }
    }
}

private struct HorseFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.48, green: 0.3, blue: 0.16)).frame(width: 22, height: 36).offset(y: 16)
            Capsule().fill(Color(red: 0.42, green: 0.26, blue: 0.14)).frame(width: 36, height: 18).offset(y: -8)
            Circle().fill(Color(red: 0.55, green: 0.34, blue: 0.18)).frame(width: 34, height: 34).offset(y: -18)
            Circle().fill(KW.ink).frame(width: 5, height: 5).offset(x: 8, y: -20)
            Capsule().fill(KW.ink.opacity(0.7)).frame(width: 6, height: 18).offset(x: -10, y: -30)
        }
    }
}

private struct RabbitFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.96, green: 0.93, blue: 0.9)).frame(width: 14, height: 36).offset(x: -12, y: -28)
            Capsule().fill(Color(red: 0.96, green: 0.93, blue: 0.9)).frame(width: 14, height: 36).offset(x: 12, y: -28)
            Capsule().fill(Color(red: 0.98, green: 0.7, blue: 0.72)).frame(width: 8, height: 22).offset(x: -12, y: -26)
            Capsule().fill(Color(red: 0.98, green: 0.7, blue: 0.72)).frame(width: 8, height: 22).offset(x: 12, y: -26)
            Circle().fill(Color(red: 0.97, green: 0.94, blue: 0.92))
            HStack(spacing: 16) { Circle().fill(KW.ink).frame(width: 6, height: 6); Circle().fill(KW.ink).frame(width: 6, height: 6) }.offset(y: -2)
            Triangle().fill(Color(red: 0.93, green: 0.5, blue: 0.52)).frame(width: 8, height: 6).offset(y: 10)
        }
    }
}

private struct TigerFace: View {
    var body: some View {
        ZStack {
            Ear().fill(Color(red: 0.93, green: 0.55, blue: 0.16)).frame(width: 20, height: 22).offset(x: -20, y: -26)
            Ear().fill(Color(red: 0.93, green: 0.55, blue: 0.16)).frame(width: 20, height: 22).scaleEffect(x: -1).offset(x: 20, y: -26)
            Circle().fill(Color(red: 0.95, green: 0.58, blue: 0.18))
            Stripe().stroke(KW.ink.opacity(0.75), lineWidth: 2).frame(width: 40, height: 24).offset(y: -8)
            HStack(spacing: 16) { Circle().fill(KW.ink).frame(width: 6, height: 6); Circle().fill(KW.ink).frame(width: 6, height: 6) }
            Triangle().fill(KW.ink).frame(width: 8, height: 6).offset(y: 12)
        }
    }
}

private struct Stripe: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 6, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + 12, y: rect.maxY))
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + 4, y: rect.maxY))
        path.move(to: CGPoint(x: rect.maxX - 8, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - 14, y: rect.maxY))
        return path
    }
}

private struct WolfFace: View {
    var body: some View {
        ZStack {
            Ear().fill(Color(red: 0.45, green: 0.48, blue: 0.52)).frame(width: 20, height: 26).offset(x: -16, y: -26)
            Ear().fill(Color(red: 0.45, green: 0.48, blue: 0.52)).frame(width: 20, height: 26).scaleEffect(x: -1).offset(x: 16, y: -26)
            Circle().fill(Color(red: 0.55, green: 0.58, blue: 0.62))
            Ellipse().fill(Color(red: 0.82, green: 0.84, blue: 0.86)).frame(width: 26, height: 18).offset(y: 12)
            HStack(spacing: 14) { Circle().fill(KW.gold).frame(width: 7, height: 7); Circle().fill(KW.gold).frame(width: 7, height: 7) }.offset(y: -4)
            Circle().fill(KW.ink).frame(width: 7, height: 6).offset(y: 10)
        }
    }
}

private struct MonkeyFace: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.62, green: 0.4, blue: 0.22)).frame(width: 16, height: 16).offset(x: -26)
            Circle().fill(Color(red: 0.62, green: 0.4, blue: 0.22)).frame(width: 16, height: 16).offset(x: 26)
            Circle().fill(Color(red: 0.72, green: 0.48, blue: 0.28))
            Ellipse().fill(Color(red: 0.93, green: 0.76, blue: 0.58)).frame(width: 32, height: 26).offset(y: 6)
            HStack(spacing: 14) { Circle().fill(KW.ink).frame(width: 6, height: 6); Circle().fill(KW.ink).frame(width: 6, height: 6) }.offset(y: -4)
        }
    }
}

private struct RatFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.62, green: 0.62, blue: 0.64)).frame(width: 48, height: 28)
            Circle().fill(Color(red: 0.72, green: 0.72, blue: 0.74)).frame(width: 28, height: 28).offset(x: 16)
            Circle().fill(Color(red: 0.95, green: 0.62, blue: 0.66)).frame(width: 8, height: 8).offset(x: 30)
            Circle().fill(KW.ink).frame(width: 5, height: 5).offset(x: 18, y: -4)
            Capsule().fill(Color(red: 0.55, green: 0.55, blue: 0.58)).frame(width: 28, height: 4).offset(x: -24, y: 16).rotationEffect(.degrees(20))
        }
    }
}

private struct PersonGlyph: View {
    var role: String

    var body: some View {
        let elder = role.contains("grand")
        let child = role.contains("brother") || role.contains("sister")
        let pheran = role.contains("mother") || role.contains("sister") || role.contains("grandmother")
            ? Color(red: 0.72, green: 0.28, blue: 0.38)
            : KW.pine
        ZStack {
            Capsule()
                .fill(pheran)
                .frame(width: child ? 34 : 42, height: child ? 36 : (elder ? 48 : 44))
                .offset(y: 16)
            Circle()
                .fill(Color(red: 0.93, green: 0.76, blue: 0.62))
                .frame(width: child ? 28 : 32, height: child ? 28 : 32)
                .offset(y: elder ? -16 : -18)
            Hair(elder: elder, long: role.contains("mother") || role.contains("sister") || role.contains("grandmother"))
                .offset(y: elder ? -24 : -26)
            HStack(spacing: 8) {
                Circle().fill(KW.ink).frame(width: 3, height: 3)
                Circle().fill(KW.ink).frame(width: 3, height: 3)
            }
            .offset(y: elder ? -16 : -18)
        }
    }
}

private struct Hair: View {
    var elder: Bool
    var long: Bool
    var body: some View {
        Capsule()
            .fill(elder ? Color.white : Color(red: 0.22, green: 0.14, blue: 0.1))
            .frame(width: long ? 34 : 28, height: long ? 18 : 12)
    }
}
