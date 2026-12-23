import CoreGraphics
import Foundation

/// The nine required mascot states (master plan §4.2).
enum MascotState: String, CaseIterable, Sendable {
    case idle, lookingAround, waving, thinking, surprised, encouraging, jumping, dancing, celebrating

    var accessibilityDescription: String {
        switch self {
        case .idle: return "Sheen, smiling"
        case .lookingAround: return "Sheen, looking around"
        case .waving: return "Sheen, waving hello"
        case .thinking: return "Sheen, thinking"
        case .surprised: return "Sheen, surprised"
        case .encouraging: return "Sheen, cheering you on"
        case .jumping: return "Sheen, jumping"
        case .dancing: return "Sheen, dancing"
        case .celebrating: return "Sheen, celebrating"
        }
    }
}

/// Every animatable degree of freedom of the rig. Angles in degrees; lengths in rig points
/// (the rig is drawn in a 200 × 240 box).
struct MascotPose: Equatable, Sendable {
    var lift: CGFloat = 0          // whole body up (negative) / down
    var squash: CGFloat = 1        // < 1 squashed, > 1 stretched (volume kept on x)
    var lean: Double = 0           // body rotation around the feet
    var headTilt: Double = 0       // head rotation around the neck
    var look: CGFloat = 0          // -1 left … 1 right: face features and ears shift
    var lookUp: CGFloat = 0        // -1 down … 1 up: pupils
    var leftArm: Double = 14       // 0 = hanging; positive swings outward/up, negative across the body
    var rightArm: Double = 14
    var tail: Double = 0           // tail swing
    var eyes: CGFloat = 1          // 0 closed, 1 open, 1.3 wide
    var smile: CGFloat = 0.6       // -0.4 worried … 1 big smile
    var mouthOpen: CGFloat = 0     // 0 closed … 1 open
    var brows: CGFloat = 0         // raise
    var leftFoot: CGFloat = 0      // lift
    var rightFoot: CGFloat = 0
    var sparkle: CGFloat = 0       // 0…1 celebration burst progress
    var thought: CGFloat = 0       // 0…1 thought bubble

    static let rest = MascotPose()

    func with(_ change: (inout MascotPose) -> Void) -> MascotPose {
        var copy = self
        change(&copy)
        return copy
    }

    static func mix(_ a: MascotPose, _ b: MascotPose, _ t: CGFloat) -> MascotPose {
        func l(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        func d(_ x: Double, _ y: Double) -> Double { x + (y - x) * Double(t) }
        return MascotPose(
            lift: l(a.lift, b.lift), squash: l(a.squash, b.squash), lean: d(a.lean, b.lean),
            headTilt: d(a.headTilt, b.headTilt), look: l(a.look, b.look), lookUp: l(a.lookUp, b.lookUp),
            leftArm: d(a.leftArm, b.leftArm), rightArm: d(a.rightArm, b.rightArm), tail: d(a.tail, b.tail),
            eyes: l(a.eyes, b.eyes), smile: l(a.smile, b.smile), mouthOpen: l(a.mouthOpen, b.mouthOpen),
            brows: l(a.brows, b.brows), leftFoot: l(a.leftFoot, b.leftFoot), rightFoot: l(a.rightFoot, b.rightFoot),
            sparkle: l(a.sparkle, b.sparkle), thought: l(a.thought, b.thought)
        )
    }
}

/// Easing for the segment that ends at a keyframe.
enum MotionCurve: Sendable {
    case linear, easeIn, easeOut, easeInOut
    /// Overshoots then settles: follow-through.
    case backOut(CGFloat)

    func apply(_ t: CGFloat) -> CGFloat {
        let t = min(max(t, 0), 1)
        switch self {
        case .linear: return t
        case .easeIn: return t * t * t
        case .easeOut: return 1 - pow(1 - t, 3)
        case .easeInOut: return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
        case .backOut(let s):
            let u = t - 1
            return 1 + (s + 1) * u * u * u + s * u * u
        }
    }
}

struct MascotKeyframe: Sendable {
    var time: Double
    var pose: MascotPose
    var curve: MotionCurve = .easeInOut
}

/// A state's choreography: an optional one-shot intro (anticipation → action → settle), then a
/// loop. Loops start and end on the same pose so they repeat seamlessly.
struct MascotTimeline: Sendable {
    var intro: [MascotKeyframe]
    var loop: [MascotKeyframe]

    var introDuration: Double { intro.last?.time ?? 0 }
    var loopDuration: Double { loop.last?.time ?? 0 }

    /// The pose a still image should use (Reduce Motion): the end of the intro, or the loop's
    /// most expressive keyframe.
    let stillPose: MascotPose

    func pose(at elapsed: Double) -> MascotPose {
        if elapsed < introDuration, !intro.isEmpty {
            return Self.sample(intro, at: elapsed)
        }
        guard loopDuration > 0 else { return loop.first?.pose ?? intro.last?.pose ?? .rest }
        let t = (elapsed - introDuration).truncatingRemainder(dividingBy: loopDuration)
        return Self.sample(loop, at: t)
    }

    static func sample(_ frames: [MascotKeyframe], at time: Double) -> MascotPose {
        guard let first = frames.first else { return .rest }
        if time <= first.time { return first.pose }
        for index in frames.indices.dropFirst() {
            let previous = frames[index - 1], next = frames[index]
            if time <= next.time {
                let span = max(next.time - previous.time, 0.0001)
                let progress = next.curve.apply(CGFloat((time - previous.time) / span))
                return MascotPose.mix(previous.pose, next.pose, progress)
            }
        }
        return frames[frames.count - 1].pose
    }
}

extension MascotState {
    // Rig poses are hand-tuned. Times are seconds.
    var timeline: MascotTimeline {
        let rest = MascotPose.rest
        switch self {
        case .idle:
            // Slow breath; the tail drifts a beat behind (follow-through).
            let inhale = rest.with { $0.squash = 1.025; $0.tail = 6; $0.headTilt = 1.5 }
            let exhale = rest.with { $0.squash = 0.985; $0.tail = -4; $0.headTilt = -1 }
            return MascotTimeline(intro: [], loop: [
                .init(time: 0, pose: exhale), .init(time: 1.6, pose: inhale), .init(time: 3.2, pose: exhale)
            ], stillPose: rest)

        case .lookingAround:
            let left = rest.with { $0.look = -0.9; $0.headTilt = -7; $0.tail = 10; $0.lean = -2 }
            let right = rest.with { $0.look = 0.9; $0.headTilt = 6; $0.tail = -10; $0.lean = 2 }
            let up = rest.with { $0.look = 0.2; $0.lookUp = 0.8; $0.brows = 0.4; $0.headTilt = 3 }
            return MascotTimeline(intro: [], loop: [
                .init(time: 0, pose: rest),
                .init(time: 0.5, pose: left, curve: .backOut(1.2)), .init(time: 1.6, pose: left),
                .init(time: 2.1, pose: right, curve: .backOut(1.2)), .init(time: 3.2, pose: right),
                .init(time: 3.7, pose: up, curve: .easeOut), .init(time: 4.4, pose: up),
                .init(time: 5.0, pose: rest)
            ], stillPose: right)

        case .waving:
            // Anticipation dip, arm swings up with overshoot, wave, settle back.
            let dip = rest.with { $0.squash = 0.95; $0.rightArm = 4; $0.lean = -2 }
            let up = rest.with { $0.rightArm = 122; $0.lean = 4; $0.headTilt = 6; $0.smile = 0.9; $0.tail = 12 }
            let waveA = up.with { $0.rightArm = 104 }
            let waveB = up.with { $0.rightArm = 138 }
            return MascotTimeline(intro: [
                .init(time: 0, pose: rest), .init(time: 0.18, pose: dip, curve: .easeIn),
                .init(time: 0.5, pose: up, curve: .backOut(1.6))
            ], loop: [
                .init(time: 0, pose: up), .init(time: 0.28, pose: waveA), .init(time: 0.56, pose: waveB),
                .init(time: 0.84, pose: waveA), .init(time: 1.12, pose: waveB), .init(time: 1.4, pose: up),
                .init(time: 2.4, pose: up.with { $0.headTilt = 2 })
                , .init(time: 2.8, pose: up)
            ], stillPose: waveB)

        case .thinking:
            let ponder = rest.with {
                $0.rightArm = -92; $0.headTilt = -9; $0.lookUp = 0.9; $0.look = 0.4
                $0.smile = 0.15; $0.brows = 0.5; $0.thought = 1; $0.tail = -8
            }
            let tap = ponder.with { $0.headTilt = -6; $0.tail = 6; $0.thought = 0.85 }
            return MascotTimeline(intro: [
                .init(time: 0, pose: rest), .init(time: 0.55, pose: ponder, curve: .backOut(0.8))
            ], loop: [
                .init(time: 0, pose: ponder), .init(time: 0.9, pose: tap), .init(time: 1.8, pose: ponder)
            ], stillPose: ponder)

        case .surprised:
            // Anticipation (tiny squash), recoil up with wide eyes and ears, land, settle.
            let brace = rest.with { $0.squash = 0.9; $0.eyes = 0.7 }
            let pop = rest.with {
                $0.lift = -14; $0.squash = 1.12; $0.eyes = 1.35; $0.brows = 1; $0.smile = 0; $0.mouthOpen = 0.9
                $0.leftArm = 60; $0.rightArm = 60; $0.lean = -5; $0.tail = 22
            }
            let land = pop.with { $0.lift = 0; $0.squash = 0.94; $0.leftArm = 34; $0.rightArm = 34; $0.tail = -6 }
            let hold = land.with { $0.squash = 1; $0.mouthOpen = 0.6; $0.eyes = 1.25; $0.lean = -2; $0.tail = 4 }
            return MascotTimeline(intro: [
                .init(time: 0, pose: rest), .init(time: 0.1, pose: brace, curve: .easeIn),
                .init(time: 0.28, pose: pop, curve: .easeOut), .init(time: 0.46, pose: land, curve: .easeIn),
                .init(time: 0.8, pose: hold, curve: .backOut(1.4))
            ], loop: [
                .init(time: 0, pose: hold), .init(time: 1.2, pose: hold.with { $0.squash = 1.02; $0.tail = -2 }),
                .init(time: 2.4, pose: hold)
            ], stillPose: hold)

        case .encouraging:
            // Nod plus a fist pump: dip, punch up with overshoot, hold, return.
            let ready = rest.with { $0.smile = 0.85; $0.headTilt = 4 }
            let wind = ready.with { $0.leftArm = 40; $0.squash = 0.96; $0.headTilt = 8 }
            let pump = ready.with { $0.leftArm = 120; $0.lift = -6; $0.squash = 1.04; $0.headTilt = -4; $0.mouthOpen = 0.4; $0.tail = 14 }
            return MascotTimeline(intro: [], loop: [
                .init(time: 0, pose: ready), .init(time: 0.3, pose: wind, curve: .easeIn),
                .init(time: 0.55, pose: pump, curve: .backOut(1.8)), .init(time: 1.1, pose: pump.with { $0.leftArm = 112 }),
                .init(time: 1.5, pose: ready, curve: .easeInOut), .init(time: 2.6, pose: ready)
            ], stillPose: pump)

        case .jumping:
            // Classic squash and stretch: crouch, launch (stretch), apex, fall, land (squash), settle.
            let crouch = rest.with { $0.squash = 0.84; $0.lift = 4; $0.leftArm = -10; $0.rightArm = -10; $0.eyes = 0.8 }
            let launch = rest.with { $0.squash = 1.16; $0.lift = -26; $0.leftArm = 70; $0.rightArm = 70; $0.tail = -18; $0.mouthOpen = 0.5; $0.smile = 1 }
            let apex = launch.with { $0.squash = 1.0; $0.lift = -44; $0.leftArm = 110; $0.rightArm = 110; $0.leftFoot = 6; $0.rightFoot = 6; $0.tail = 8 }
            let land = rest.with { $0.squash = 0.86; $0.leftArm = 30; $0.rightArm = 30; $0.tail = 20; $0.smile = 1 }
            return MascotTimeline(intro: [], loop: [
                .init(time: 0, pose: rest), .init(time: 0.25, pose: crouch, curve: .easeOut),
                .init(time: 0.4, pose: launch, curve: .easeIn), .init(time: 0.62, pose: apex, curve: .easeOut),
                .init(time: 0.84, pose: launch.with { $0.lift = -12; $0.squash = 1.08 }, curve: .easeIn),
                .init(time: 0.92, pose: land, curve: .linear), .init(time: 1.3, pose: rest, curve: .backOut(1.5)),
                .init(time: 1.9, pose: rest)
            ], stillPose: apex)

        case .dancing:
            let left = rest.with {
                $0.lean = -9; $0.headTilt = -10; $0.leftArm = 120; $0.rightArm = 30; $0.rightFoot = 8; $0.squash = 0.97
                $0.tail = 24; $0.smile = 1; $0.mouthOpen = 0.35; $0.look = -0.4
            }
            let right = rest.with {
                $0.lean = 9; $0.headTilt = 10; $0.leftArm = 30; $0.rightArm = 120; $0.leftFoot = 8; $0.squash = 0.97
                $0.tail = -24; $0.smile = 1; $0.mouthOpen = 0.35; $0.look = 0.4
            }
            let mid = rest.with { $0.lift = -8; $0.squash = 1.05; $0.leftArm = 80; $0.rightArm = 80; $0.smile = 1 }
            return MascotTimeline(intro: [], loop: [
                .init(time: 0, pose: mid), .init(time: 0.3, pose: left, curve: .backOut(1.3)),
                .init(time: 0.6, pose: mid, curve: .easeIn), .init(time: 0.9, pose: right, curve: .backOut(1.3)),
                .init(time: 1.2, pose: mid, curve: .easeIn)
            ], stillPose: left)

        case .celebrating:
            // Big anticipation, leap with both arms up and a sparkle burst, land, then bounce.
            let crouch = rest.with { $0.squash = 0.8; $0.lift = 6; $0.leftArm = -14; $0.rightArm = -14; $0.eyes = 0.6; $0.smile = 1 }
            let leap = rest.with {
                $0.squash = 1.18; $0.lift = -52; $0.leftArm = 138; $0.rightArm = 138; $0.eyes = 0; $0.smile = 1
                $0.mouthOpen = 0.8; $0.tail = -26; $0.leftFoot = 8; $0.rightFoot = 8; $0.sparkle = 0.5
            }
            let land = rest.with { $0.squash = 0.84; $0.leftArm = 118; $0.rightArm = 118; $0.smile = 1; $0.mouthOpen = 0.6; $0.tail = 24; $0.sparkle = 1 }
            let cheer = rest.with { $0.lift = -10; $0.squash = 1.06; $0.leftArm = 134; $0.rightArm = 134; $0.smile = 1; $0.mouthOpen = 0.7; $0.eyes = 0 }
            let low = cheer.with { $0.lift = 0; $0.squash = 0.96; $0.leftArm = 112; $0.rightArm = 112; $0.tail = 12 }
            return MascotTimeline(intro: [
                .init(time: 0, pose: rest), .init(time: 0.3, pose: crouch, curve: .easeOut),
                .init(time: 0.62, pose: leap, curve: .easeOut), .init(time: 0.9, pose: land, curve: .easeIn),
                .init(time: 1.2, pose: low, curve: .backOut(1.4))
            ], loop: [
                .init(time: 0, pose: low), .init(time: 0.25, pose: cheer, curve: .easeOut),
                .init(time: 0.5, pose: low, curve: .easeIn)
            ], stillPose: cheer.with { $0.sparkle = 1 })
        }
    }
}

/// Secondary motion layered on every state: blinking. Returns an eye-openness multiplier.
enum MascotBlink {
    static func openness(at time: Double) -> CGFloat {
        let period = 3.7
        let phase = time.truncatingRemainder(dividingBy: period)
        let blink: (Double) -> CGFloat = { start in
            let t = phase - start
            guard t >= 0, t < 0.16 else { return 1 }
            return CGFloat(abs(t - 0.08) / 0.08)
        }
        // A double blink every other cycle keeps it from feeling mechanical.
        let cycle = Int(time / period)
        return min(blink(3.2), cycle.isMultiple(of: 2) ? blink(3.45) : 1)
    }
}
