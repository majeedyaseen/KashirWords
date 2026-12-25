import Foundation

enum ParentGate {
    static func puzzle(seed: UInt64) -> (left: Int, right: Int, answer: Int) {
        var rng = SeededGenerator(seed: seed == 0 ? 1 : seed)
        let left = Int(rng.next() % 8) + 4
        let right = Int(rng.next() % 8) + 3
        return (left, right, left * right)
    }
}
