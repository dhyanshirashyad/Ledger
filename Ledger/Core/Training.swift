import Foundation

enum Basis: String, Codable, CaseIterable {
    case bar = "Bar total", each = "Per dumbbell", pair = "Pair total", limb = "Per limb"
    case added = "Body + load", assisted = "Assistance", machine = "Machine", legacy = "Unspecified"
}

struct Movement: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var basis: Basis = .bar
    var sides = false
    var variant = ""
    var muscles: [String: Double] = [:]
    var rest = 90
    var betweenSides = false
    var timed = false
    var setup: Equipment?
    var family: UUID?
    var label: String {
        [name, variant, setup?.summary ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func matches(_ other: Movement) -> Bool {
        id == other.id && variant == other.variant && basis == other.basis &&
        sides == other.sides && timed == other.timed && setup == other.setup
    }

    static let groups = ["Upper chest","Mid chest","Lower chest","Lats","Upper back","Spinal erectors",
                         "Front delts","Side delts","Rear delts","Biceps","Brachialis","Brachioradialis",
                         "Triceps","Forearm flexors","Forearm extensors","Quads","Hamstrings","Glutes",
                         "Hip abductors","Hip adductors","Calves","Abs"]

    static let starters = [
        Movement(name: "Bench press", muscles: ["Mid chest":1,"Triceps":0.5,"Front delts":0.5]),
        Movement(name: "Back squat", muscles: ["Quads":1,"Glutes":0.5]),
        Movement(name: "Romanian deadlift", muscles: ["Hamstrings":1,"Glutes":1,"Spinal erectors":0.5]),
        Movement(name: "Overhead press", muscles: ["Front delts":1,"Triceps":0.5]),
        Movement(name: "Dumbbell row", basis: .limb, sides: true, muscles: ["Lats":1,"Upper back":1,"Biceps":0.5]),
        Movement(name: "Incline press", basis: .each, muscles: ["Upper chest":1,"Triceps":0.5]),
        Movement(name: "Cable curl", basis: .machine, muscles: ["Biceps":1,"Brachialis":0.5]),
        Movement(name: "Pull-up", basis: .added, muscles: ["Lats":1,"Biceps":0.5]),
        Movement(name: "Lateral raise", basis: .each, muscles: ["Side delts":1]),
        Movement(name: "Split squat", basis: .each, sides: true, muscles: ["Quads":1,"Glutes":1]),
        Movement(name: "Plank", basis: .added, muscles: ["Abs":1], timed: true)
    ]
}

struct Effort: Codable, Equatable {
    var kg: Double?
    var count: Int?
    var rpe: Double?
    var rir: Double?
    var done = false
    var valid: Bool {
        guard let kg, kg.isFinite, (0...99999).contains(kg), let count, (1...9999).contains(count) else { return false }
        return (1...10).contains(rpe ?? 1) && (0...10).contains(rir ?? 0)
    }
    var pending: Effort {
        Effort(kg: kg, count: count)
    }
}

struct Round: Codable, Identifiable, Equatable {
    var id = UUID()
    var first = Effort()
    var right: Effort?
    var kind = "Working"
    var note = ""
    var low: Int?
    var high: Int?
    var leftTarget: Int?
    var rightTarget: Int?
    static let kinds = ["Working","Warm-up","Drop","Failure","Top","Back-off"]
    var results: [Effort] { [first, right].compactMap { $0 } }
    var logged: Bool { results.contains(where: \.done) }
    var credit: Double { Double(results.filter(\.done).count) / Double(results.count) }
    var copy: Round {
        Round(first: first.pending, right: right?.pending, kind: kind, low: low, high: high,
              leftTarget: leftTarget, rightTarget: rightTarget)
    }
}

struct Block: Codable, Identifiable, Equatable {
    var id = UUID()
    var move: Movement
    var rows: [Round]
    var note = ""
    var superset = ""
    var copy: Block { Block(move: move, rows: rows.map(\.copy), note: note, superset: superset) }
}

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = "Training"
    var start = Date()
    var end: Date?
    var note = ""
    var blocks: [Block] = []
    var routine: UUID?
    var restUntil: Date?
    var sets: Int { blocks.flatMap(\.rows).filter(\.logged).count }
    var repeatable: Session { Session(title: title, blocks: blocks.map(\.copy), routine: routine) }
}

struct Rotation: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var anchor = Date()
    var days: [Session?] = []
    func index(on date: Date, calendar: Calendar = .current) -> Int? {
        guard !days.isEmpty else { return nil }
        let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor),
                                             to: calendar.startOfDay(for: date)).day ?? 0
        return (offset % days.count + days.count) % days.count
    }
}
struct Reading: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var label: String
    var value: Double
    var unit: String
}
struct Settings: Codable, Equatable {
    var library = Movement.starters
    var ironDefinitions: [Exercise] = []
    var sourceDates: [Date: UUID] = [:]
    var templates: [Session] = []
    var plans: [Rotation] = []
    var readings: [Reading] = []
    var imports: [String] = []
    var pounds = false
    var showEffort = false
    var targets: [String: Int] = [:]
    // Optional additions keep existing v1 archives and SQLite preferences readable.
    var equipment: [Equipment]?
    var phases: [Phase]?
    var schedule: [PlanPeriod]?
    var panels: [Panel]?
}

struct Journal: Codable, Equatable {
    var version = 1
    var settings = Settings()
    var sessions: [Session] = []
    var draft: Session? { sessions.first { $0.end == nil } }
    var history: [Session] { sessions.filter { $0.end != nil }.sorted { $0.start > $1.start } }

    func newWeightReadings(_ candidates: [Reading]) -> [Reading] {
        var ids = Set(settings.readings.map(\.id))
        var values = Dictionary(grouping: settings.readings.filter {
            $0.label == "Body weight" && $0.unit == "kg"
        }, by: \.date)
        return candidates.filter { item in
            guard item.label == "Body weight", item.unit == "kg", item.value.isFinite, item.value > 0,
                  ids.insert(item.id).inserted,
                  !(values[item.date] ?? []).contains(where: { abs($0.value - item.value) < 0.0001 })
            else { return false }
            values[item.date, default: []].append(item)
            return true
        }
    }

    func previous(_ move: Movement, before date: Date) -> Block? {
        for session in history where session.start < date {
            if let block = session.blocks.first(where: { $0.move.matches(move) && $0.rows.contains(where: \.logged) }) {
                return block
            }
        }
        return nil
    }

    func prefilled(_ session: Session) -> Session {
        var copy = session
        for (index, block) in session.blocks.enumerated() {
            let prior = previous(block.move, before: session.start)
            func fill(_ current: Effort, _ old: Effort?) -> Effort {
                guard !current.done else { return current }
                var next = current
                if let old, old.done, old.valid {
                    next.kg = current.kg ?? old.kg
                    next.count = current.count ?? old.count
                }
                if next.kg == nil && (block.move.timed || block.move.basis == .added) { next.kg = 0 }
                return next
            }
            for (i,row) in block.rows.enumerated() {
                let old = prior?.rows.dropFirst(i).first
                let matching = old?.kind == row.kind ? old : nil
                copy.blocks[index].rows[i].first = fill(row.first,matching?.first)
                if let right = row.right {
                    copy.blocks[index].rows[i].right = fill(right,matching?.right)
                }
            }
        }
        return copy
    }

    func validate() throws {
        func unique<T: Identifiable>(_ items: [T]) -> Bool {
            Set(items.map(\.id)).count == items.count
        }
        let plans = settings.plans + (settings.schedule ?? []).map(\.snapshot)
        let all = sessions + settings.templates + plans.flatMap { $0.days.compactMap { $0 } }
        let blocks = all.flatMap(\.blocks)
        try settings.validateExtras()
        guard version == 1, unique(sessions), unique(settings.library), unique(settings.templates),
              settings.targets.values.allSatisfy({ (0...100).contains($0) }),
              unique(settings.readings), unique(settings.plans), sessions.filter({ $0.end == nil }).count <= 1,
              unique(sessions.flatMap(\.blocks)), unique(sessions.flatMap(\.blocks).flatMap(\.rows)),
              settings.readings.allSatisfy({ $0.value.isFinite && $0.value > 0 }),
              (settings.library + blocks.map(\.move)).allSatisfy({ m in
                  (0...86400).contains(m.rest) && (m.setup?.valid ?? true) && m.muscles.values.allSatisfy { (0...1).contains($0) }
              }) else { throw LedgerError("Invalid version, duplicates or invalid settings.") }
        for item in all {
            guard item.start <= (item.end ?? item.start), unique(item.blocks) else { throw LedgerError("Check workout dates and exercises.") }
            for block in item.blocks {
                guard unique(block.rows) else { throw LedgerError("Duplicate set identifier.") }
                for row in block.rows {
                    guard block.move.sides == (row.right != nil),
                          (row.low ?? 0) <= (row.high ?? 9999),
                          [row.low,row.high,row.leftTarget,row.rightTarget].compactMap({$0}).allSatisfy({ (0...9999).contains($0) }),
                          row.results.allSatisfy({ e in
                              (!e.done || e.valid || (block.move.basis == .legacy && e.count == 0 && e.kg != nil)) &&
                              (0...9999).contains(e.count ?? 0) &&
                              (0...99999).contains(e.kg ?? 0) && (0...10).contains(e.rir ?? 0) && (1...10).contains(e.rpe ?? 1)
                          }) else { throw LedgerError("Invalid result in \(block.move.name). Check load, repetitions and effort.") }
                }
            }
        }
    }
}

struct LedgerError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
