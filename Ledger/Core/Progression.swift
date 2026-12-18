import Foundation

struct DoubleProgression {
    var target: Int
    var increment: Double
    var sessions: Int

    // Only complete sessions at one comparable load can satisfy the rule.
    func next(in history: [Session], movement: Movement, right: Bool) -> Double? {
        guard sessions >= 1, target > 0, increment.isFinite, increment > 0,
              !movement.timed, movement.basis != .legacy, movement.basis != .assisted else { return nil }
        var load: Double?
        var hits = 0
        for session in history where session.end != nil {
            let rows = session.blocks.filter { $0.move.matches(movement) }.flatMap(\.rows)
                .filter { $0.kind == "Working" || $0.kind == "Top" }
            guard !rows.isEmpty else { continue }
            for row in rows {
                guard let result = right ? row.right : row.first,
                      result.done, result.valid, let reps = result.count, reps >= target,
                      let kg = result.kg, abs((load ?? kg) - kg) < 0.0001 else { return nil }
                load = kg
            }
            hits += 1
            if hits == sessions, let load { return load + increment }
        }
        return nil
    }
}
