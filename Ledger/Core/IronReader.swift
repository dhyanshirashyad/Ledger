import Foundation

// Decode plain values, never insert into the active Core Data context during preview.
private struct IronFile: Decodable {
    var version: Int
    var workouts: [IronSession]
    var workoutPlans: [IronPlan]?
    var customExercises: [Exercise]
}
private struct IronPlan: Decodable {
    var uuid: UUID
    var title: String?
    var routines: [IronSession]
}
private struct IronSession: Decodable {
    var uuid: UUID?
    var start, end: Date?
    var title, comment: String?
    var routineUuid: UUID?
    var exercises: [IronBlock]?
}
private struct IronBlock: Decodable {
    var uuid, exerciseUuid: UUID?
    var comment, exerciseName: String?
    var sets: [IronRow]?
}
private struct IronRow: Decodable {
    var uuid: UUID?
    var repetitions, minRepetitions, maxRepetitions, minTargetRepetitions, maxTargetRepetitions: Int?
    var weight, rpe: Double?
    var tag, comment: String?
}

struct ImportPreview {
    var result: Journal
    var added = 0
    var sets = 0
    var templates = 0
    var zeroReps = 0
    var unknown = 0
    var overlaps: [String] = []
    var conflicts = 0
    var repeated = false

    init(data: Data, fingerprint: String, current: Journal) throws {
        result = current
        guard !current.settings.imports.contains(fingerprint) else { repeated = true; return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file: IronFile
        if let array = try? decoder.decode([IronSession].self, from: data) {
            file = IronFile(version: 1, workouts: array, customExercises: [])
        } else {
            file = try decoder.decode(IronFile.self, from: data)
        }
        guard (1...3).contains(file.version) else { throw LedgerError("Unsupported Iron backup version.") }
        var catalog = Dictionary(uniqueKeysWithValues: current.settings.library.map { ($0.id, $0) })
        for custom in file.customExercises {
            if let old = catalog[custom.uuid] {
                if old.name != custom.title { conflicts += 1 }
            } else {
                catalog[custom.uuid] = Movement(id: custom.uuid, name: custom.title, basis: .legacy)
            }
            if !result.settings.ironDefinitions.contains(where: { $0.uuid == custom.uuid }) {
                result.settings.ironDefinitions.append(custom)
            }
        }
        var sourceIDs = Set<UUID>()
        func convert(_ source: IronSession, template: Bool) throws -> Session {
            if !template && (source.start == nil || source.end == nil) {
                throw LedgerError("Missing workout date. Nothing imported. Use a complete Iron backup.")
            }
            let key = source.uuid ?? UUID()
            guard sourceIDs.insert(key).inserted else { throw LedgerError("Duplicate workout ID in source.") }
            var item = Session(id: key, title: source.title ?? "Iron session", start: source.start ?? Date(),
                               end: source.end, note: source.comment ?? "", routine: template ? key : source.routineUuid)
            for x in source.exercises ?? [] {
                let id = x.exerciseUuid ?? UUID()
                let name = x.exerciseName ?? catalog[id]?.name ?? "Unresolved exercise"
                if x.exerciseUuid == nil || name == "Unresolved exercise" { unknown += 1 }
                // Historical load conventions and muscle attribution cannot be inferred.
                let movement = Movement(id: id, name: name, basis: .legacy)
                if catalog[id] == nil { catalog[id] = movement }
                var block = Block(id: x.uuid ?? UUID(), move: movement, rows: [], note: x.comment ?? "")
                for s in x.sets ?? [] {
                    guard template || (s.weight != nil && s.repetitions != nil) else {
                        throw LedgerError("Missing set data in \(name).")
                    }
                    if !template && s.repetitions == 0 { zeroReps += 1 }
                    let effort = Effort(kg: s.weight, count: s.repetitions, rpe: s.rpe, done: !template)
                    let kind = ["dropSet":"Drop","failure":"Failure"][s.tag ?? ""] ?? s.tag ?? "Working"
                    block.rows.append(Round(id: s.uuid ?? UUID(), first: effort, kind: kind,
                                            note: s.comment ?? "", low: s.minTargetRepetitions ?? s.minRepetitions,
                                            high: s.maxTargetRepetitions ?? s.maxRepetitions))
                }
                item.blocks.append(block)
            }
            return item
        }
        for plan in file.workoutPlans ?? [] {
            var days: [Session?] = []
            for routine in plan.routines {
                let template = try convert(routine, template: true)
                if !result.settings.templates.contains(where: { $0.id == template.id }) {
                    result.settings.templates.append(template)
                    templates += 1
                } else { conflicts += 1 }
                days.append(template)
            }
            if !days.isEmpty && !result.settings.plans.contains(where: { $0.id == plan.uuid }) {
                result.settings.plans.append(Rotation(id: plan.uuid, name: plan.title ?? "Iron plan", days: days))
            }
        }
        let byID = Dictionary(uniqueKeysWithValues: current.sessions.map { ($0.id, $0) })
        let byDate = Dictionary(grouping: current.sessions, by: \.start)
        var seenDates = Set<Date>()
        for raw in file.workouts {
            let item = try convert(raw, template: false)
            let prior = current.settings.sourceDates[item.start].flatMap { byID[$0] }
            if let match = byID[item.id] ?? prior ?? byDate[item.start]?.first {
                overlaps.append(item.start.formatted() + " · " + match.title)
                continue
            }
            guard seenDates.insert(item.start).inserted else {
                throw LedgerError("Multiple source workouts start at \(item.start.formatted()). Review before importing.")
            }
            result.settings.sourceDates[item.start] = item.id
            result.sessions.append(item)
            added += 1
            sets += item.sets
        }
        result.settings.library = catalog.values.sorted { $0.id.uuidString < $1.id.uuidString }
        result.settings.imports.append(fingerprint)
        try result.validate()
    }
}
