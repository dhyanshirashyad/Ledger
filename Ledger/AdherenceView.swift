import SwiftUI

struct AdherenceView: View {
    @EnvironmentObject var store: Store
    @State private var selection: UUID?
    @State private var comparison: UUID?
    @State private var editing: PlanPeriod.Slot?
    @State private var due = Date()

    private func title(_ p: PlanPeriod) -> String {
        p.snapshot.name + " · " + p.from.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        let periods = Array((store.book.settings.schedule ?? []).reversed())
        let selected = periods.first { $0.id == selection } ?? periods.first
        List {
            if let selected {
                let days = selected.slots(through: Date(), history: store.book.history)
                Picker("Period", selection: $selection) {
                    Text("Current").tag(nil as UUID?)
                    ForEach(periods.dropFirst()) { Text(title($0)).tag(Optional($0.id)) }
                }
                summary(selected, days)
                Picker("Compare", selection: $comparison) {
                    Text("None").tag(nil as UUID?)
                    ForEach(periods.filter { $0.id != selected.id }) { Text(title($0)).tag(Optional($0.id)) }
                }
                if let other = periods.first(where: { $0.id == comparison && $0.id != selected.id }) {
                    summary(other, other.slots(through: Date(), history: store.book.history))
                }
                Section {
                    ForEach(days.reversed()) { slot in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(slot.template.title).font(.headline)
                            Text(slot.id, style: .date).font(.caption).foregroundStyle(.secondary)
                            if let actual = slot.completed {
                                NavigationLink("Completed · \(actual.sets) sets") { Editor(initial: actual) }
                            } else {
                                Text(slot.due.map { "Due " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "Skipped")
                                if selected.until == nil {
                                    Button("Move or skip") {
                                        due = max(slot.id, slot.due ?? Date())
                                        editing = slot
                                    }.buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                } header: { Text("Scheduled sessions") } footer: {
                    Text("One completed session with the same template on the due day counts once. Skipped days stay in the denominator. Moving a workout leaves the rotation anchor unchanged.")
                }
            }
        }
        .navigationTitle("Adherence")
        .sheet(item: $editing) { slot in
            NavigationStack {
                Form {
                    DatePicker("Move to", selection: $due, in: slot.id..., displayedComponents: .date)
                    Button("Reschedule") { update(slot, to: due) }
                    Button("Skip workout") { update(slot, to: nil) }
                    Button("Restore original date") { update(slot, to: slot.id) }
                }.navigationTitle(slot.template.title)
            }.presentationDetents([.medium])
        }
    }

    @ViewBuilder private func summary(_ period: PlanPeriod, _ slots: [PlanPeriod.Slot]) -> some View {
        let dueDays = slots.filter { ($0.due ?? $0.id) <= Date() }
        let done = dueDays.compactMap(\.completed)
        Section(title(period)) {
            ProgressView("\(done.count) / \(dueDays.count) workouts due", value: Double(done.count),
                         total: Double(max(dueDays.count,1)))
            let actual = done.flatMap(\.blocks).flatMap(\.rows).reduce(0.0) { $0 + $1.credit }
            let planned = dueDays.flatMap { $0.template.blocks }.flatMap(\.rows).count
            Text("\(actual.short) / \(planned) sets · partial pairs count half")
            Text("\(period.snapshot.days.count)-day cycle · ≈ \(period.snapshot.weekly(period.snapshot.minutes).rounded().short) min/week")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func update(_ slot: PlanPeriod.Slot, to date: Date?) {
        guard var periods = store.book.settings.schedule, !periods.isEmpty else { return }
        let i = periods.count-1
        periods[i].exceptions.removeAll { $0.date == slot.id }
        if date != slot.id { periods[i].exceptions.append(ExceptionDay(date: slot.id, movedTo: date)) }
        if store.change({ $0.settings.schedule = periods }) { editing = nil }
    }
}
