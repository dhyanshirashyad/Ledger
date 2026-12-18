import Foundation

struct Equipment: Identifiable, Codable, Equatable {
    var id = UUID()
    var machine = ""
    var gym = ""
    var attachment = ""
    var grip = ""
    var angle = ""
    var range = ""
    var tempo = ""
    var assistance = ""
    var straps = false
    var belt = false
    var gripFactor = 1.0
    var summary: String {
        [machine,gym,attachment,grip,angle,range,tempo,assistance,straps ? "Straps" : "",belt ? "Belt" : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var valid: Bool { !summary.isEmpty && (0...1).contains(gripFactor) }
}

extension Movement {
    func credit(for muscle: String) -> Double {
        let weight = muscles[muscle] ?? 0
        guard let setup, setup.straps, ["Forearm flexors","Forearm extensors"].contains(muscle) else { return weight }
        return weight * setup.gripFactor
    }
    var asVariant: Movement {
        var copy = self
        copy.family = family ?? id
        copy.id = UUID()
        copy.variant = ""
        return copy
    }
}

struct Phase: Identifiable, Codable, Equatable {
    enum Goal: String, Codable, CaseIterable { case cut = "Cut", bulk = "Bulk", maintain = "Maintenance" }
    var id = UUID()
    var start: Date
    var goal: Goal
    var note = ""
}
enum Panel: String, CaseIterable, Codable {
    case training = "Training days", weight = "Body weight", adherence = "Adherence", muscle = "Muscle coverage"
}

struct ExceptionDay: Codable, Equatable {
    var date: Date
    var movedTo: Date?
}

struct PlanPeriod: Identifiable, Codable, Equatable {
    var id = UUID()
    var snapshot: Rotation
    var from: Date
    var until: Date? // exclusive
    var exceptions: [ExceptionDay] = []
    var zone = TimeZone.current.identifier
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone) ?? .current
        return value
    }
    struct Slot: Identifiable {
        let id: Date
        var due: Date?
        var template: Session
        var completed: Session?
    }

    // Original slot dates remain stable even if a training day is moved.
    func slots(through today: Date, history: [Session]) -> [Slot] {
        let cal = calendar
        let last = cal.startOfDay(for: today)
        var date = cal.startOfDay(for: from)
        var slots: [Slot] = []
        var used = Set<UUID>()
        let byDay = Dictionary(grouping: history.filter { $0.end != nil }) { cal.startOfDay(for: $0.start) }
        while date <= last && date < (until ?? .distantFuture) {
            if date >= cal.startOfDay(for: snapshot.anchor), let index = snapshot.index(on: date, calendar: cal),
               let template = snapshot.days[index] {
                var due: Date? = date
                if let exception = exceptions.first(where: { cal.isDate($0.date, inSameDayAs: date) }) {
                    due = exception.movedTo.map { cal.startOfDay(for: $0) }
                }
                var match: Session?
                if let due, due < (until ?? .distantFuture), let routine = template.routine {
                    match = byDay[due]?.first { $0.routine == routine && !used.contains($0.id) }
                    if let match { used.insert(match.id) }
                }
                slots.append(Slot(id: date, due: due, template: template, completed: match))
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: date), next > date else { break }
            date = next
        }
        return slots
    }
}

extension Settings {
    mutating func activate(_ plan: Rotation, at date: Date = Date()) {
        let today = Calendar.current.startOfDay(for: date)
        var periods = schedule ?? []
        if !periods.isEmpty { periods[periods.count - 1].until = today }
        periods.append(PlanPeriod(snapshot: plan, from: today))
        schedule = periods
        plans.removeAll { $0.id == plan.id }
        plans.insert(plan, at: 0)
    }
    func validateExtras() throws {
        let gear = equipment ?? []
        let periods = schedule ?? []
        let goals = phases ?? []
        guard gear.allSatisfy(\.valid), Set(gear.map(\.id)).count == gear.count,
              Set(periods.map(\.id)).count == periods.count,
              Set(goals.map(\.id)).count == goals.count,
              Set(panels ?? []).count == (panels ?? []).count,
              periods.allSatisfy({ !$0.snapshot.days.isEmpty && $0.from >= Date(timeIntervalSince1970: 0) &&
                                  $0.from <= ($0.until ?? .distantFuture) }) else {
            throw LedgerError("Invalid equipment, dashboard or schedule.")
        }
    }
}
