import Foundation

struct Contribution: Identifiable {
    let id: UUID
    let session: String
    let date: Date
    let exercise: String
    let ordinal: Int
    let fraction: Double
    let direct: Bool
    let exposure: Double
    var weighted: Double { fraction * exposure }
}

struct Volume {
    var trace: [Contribution] = []
    var days = 0
    var direct: Double { trace.filter { $0.direct }.reduce(0) { $0 + $1.exposure } }
    var indirect: Double { trace.filter { !$0.direct }.reduce(0) { $0 + $1.exposure } }
    var weighted: Double { trace.reduce(0) { $0 + $1.weighted } }
    static let parents = ["Chest": ["Upper chest","Mid chest","Lower chest"],
                          "Delts": ["Front delts","Side delts","Rear delts"],
                          "Back": ["Upper back","Lats","Spinal erectors"]]

    static func calculate(_ items: [Session], muscle: String, planned: Bool = false,
                          calendar: Calendar = .current) -> Volume {
        var result = Volume()
        var dates = Set<Date>()
        for session in items {
            let initial = result.trace.count
            for block in session.blocks {
                let targets = parents[muscle] ?? [muscle]
                let credit = targets.map { block.move.credit(for: $0) }.max() ?? 0
                let raw = targets.compactMap { block.move.muscles[$0] }.max() ?? 0
                if raw <= 0 { continue }
                for (i, row) in block.rows.enumerated() where row.kind != "Warm-up" {
                    let completed = row.results.filter { $0.done && $0.valid }.count
                    let share = planned ? 1.0 : Double(completed) / Double(row.results.count)
                    if share == 0 { continue }
                    result.trace.append(Contribution(id: row.id, session: session.title, date: session.start,
                                                     exercise: block.move.label, ordinal: i+1,
                                                     fraction: credit, direct: raw == 1, exposure: share))
                }
            }
            if result.trace.count > initial {
                if planned { result.days += 1 }
                else { dates.insert(calendar.startOfDay(for: session.start)) }
            }
        }
        if !planned { result.days = dates.count }
        return result
    }
}

extension Rotation {
    func weekly(_ cycleTotal: Double) -> Double {
        days.isEmpty ? 0 : cycleTotal * 7 / Double(days.count)
    }
    var minutes: Double {
        let seconds = days.compactMap { $0 }.flatMap(\.blocks).reduce(0.0) { sum, block in
            let work = block.rows.reduce(0.0) { total, row in
                total + row.results.reduce(0.0) { subtotal, effort in
                    subtotal + (block.move.timed ? Double(effort.count ?? 40) : 40)
                }
            }
            let intervals = max(0, block.rows.count * (block.move.sides && block.move.betweenSides ? 2 : 1) - 1)
            return sum + work + Double(intervals) * Double(block.move.rest) + 60
        }
        return seconds / 60
    }
}

enum Metric: String, CaseIterable {
    case load = "Load", reps = "Reps / seconds", estimate = "Estimated 1RM"
    case volume = "Volume load", relative = "Relative load", gap = "R − L %"
}

struct Sample: Identifiable {
    let id: UUID
    let date: Date
    let value: Double
    let title: String
    let result: Effort
    let record: Bool
}

extension Journal {
    func bodyMass(on date: Date, calendar: Calendar = .current) -> Double? {
        settings.readings.filter { item in
            guard item.label == "Body weight", item.unit == "kg", item.date <= date else { return false }
            let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: item.date),
                                              to: calendar.startOfDay(for: date)).day ?? 100
            return age <= 7
        }.max { $0.date < $1.date }?.value
    }

    func samples(for movement: Movement, metric: Metric, right: Bool, reps: Int? = nil,
                 kind: String? = nil, maxRPE: Double? = nil, minRIR: Double? = nil) -> [Sample] {
        var best: [Int: Double] = [:]
        var baseline: [Int: Double] = [:]
        var previousDate: Date?
        var points: [Sample] = []
        for item in history.reversed() {
            if previousDate != item.start {
                previousDate = item.start
                baseline = best
            }
            let mass = bodyMass(on: item.start)
            var candidates: [(Double, Effort, Bool)] = []
            let blocks = item.blocks.filter { movement.matches($0.move) }
            for row in blocks.flatMap(\.rows) where row.kind != "Warm-up" {
                let chosen = right && metric != .gap ? row.right : row.first
                guard let effort = chosen, effort.done, effort.valid, let count = effort.count,
                      let kg = effort.kg, reps == nil || reps == count else { continue }
                // Narrowing the chart must never erase a heavier historical result.
                best[count] = max(best[count] ?? kg, kg)
                guard kind == nil || row.kind == kind else { continue }
                func included(_ e: Effort) -> Bool {
                    if let maxRPE, (e.rpe ?? .infinity) > maxRPE { return false }
                    if let minRIR, (e.rir ?? -1) < minRIR { return false }
                    return true
                }
                guard included(effort) else { continue }
                var load = kg
                if movement.basis == .assisted || movement.basis == .added {
                    load = mass.map { $0 + (movement.basis == .assisted ? -kg : kg) } ?? 0
                }
                let value: Double
                switch metric {
                case .load: value = kg
                case .reps: value = Double(count)
                case .estimate:
                    guard !movement.timed, count <= 10, load > 0,
                          ![Basis.legacy, .assisted].contains(movement.basis) else { continue }
                    value = load * 36 / Double(37 - count)
                case .volume:
                    guard !movement.timed, movement.basis != .legacy, movement.basis != .assisted else { continue }
                    value = kg * Double(count) * (movement.basis == .each && !movement.sides ? 2 : 1)
                case .relative:
                    guard let mass, load > 0, movement.basis != .legacy, movement.basis != .assisted else { continue }
                    value = load / mass
                case .gap:
                    guard !movement.timed, let r = row.right, included(r), r.done, r.valid, row.first.done, row.first.valid,
                          let lkg = row.first.kg, let rkg = r.kg, r.count == row.first.count,
                          max(lkg,rkg) > 0, ![Basis.assisted, .added, .legacy].contains(movement.basis) else { continue }
                    value = 100 * (rkg - lkg) / max(rkg,lkg)
                }
                let previous = baseline[count]
                let eligible = !movement.timed && movement.basis != .legacy && movement.basis != .assisted
                let record = eligible && previous.map { kg - $0 > 0.000001 } == true
                candidates.append((value, effort, record))
            }
            let assisted = metric == .load && movement.basis == .assisted
            guard var top = candidates.max(by: { assisted ? $0.0 > $1.0 : $0.0 < $1.0 }) else { continue }
            if metric == .volume { top.0 = candidates.reduce(0) { $0 + $1.0 } }
            if metric == .gap { top.0 = candidates.reduce(0) { $0 + $1.0 } / Double(candidates.count) }
            points.append(Sample(id: item.id, date: item.start, value: top.0, title: item.title, result: top.1,
                                 record: metric == .load && candidates.contains(where: { $0.2 })))
        }
        return points
    }
}
