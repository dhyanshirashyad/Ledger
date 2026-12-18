import SwiftUI

struct Phases: View {
    @EnvironmentObject var store: Store
    @State private var goal = Phase.Goal.maintain
    @State private var start = Date()
    @State private var note = ""

    var body: some View {
        let phases = (store.book.settings.phases ?? []).sorted { $0.start > $1.start }
        List {
            Section("New phase") {
                Picker("Goal", selection: $goal) {
                    ForEach(Phase.Goal.allCases, id: \.self) { Text($0.rawValue) }
                }
                DatePicker("Start", selection: $start, in: ...Date(), displayedComponents: .date)
                TextField("Note or milestone", text: $note)
                Button("Add phase") {
                    let phase = Phase(start: Calendar.current.startOfDay(for: start), goal: goal, note: note)
                    if store.change({ $0.settings.phases = phases + [phase] }) { note = "" }
                }.disabled(phases.contains { Calendar.current.isDate($0.start, inSameDayAs: start) })
            }
            Section {
                ForEach(phases.indices, id: \.self) { index in
                    let phase = phases[index]
                    let until = index == 0 ? Date() : phases[index-1].start
                    let readings = store.book.settings.readings.filter {
                        $0.label == "Body weight" && $0.unit == "kg" && $0.date >= phase.start && $0.date < until
                    }.sorted { $0.date < $1.date }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(phase.goal.rawValue).font(.headline)
                        Text(phase.start, style: .date)
                        if !phase.note.isEmpty { Text(phase.note) }
                        if let first = readings.first, let last = readings.last, first.id != last.id {
                            Text("\(store.display(first.value).short) → \(store.display(last.value).short) \(store.symbol)")
                                .monospacedDigit().foregroundStyle(Color.tide)
                        }
                        Text("\(store.book.history.filter { $0.start >= phase.start && $0.start < until }.count) workouts")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.onDelete { offsets in
                    var kept = phases
                    kept.remove(atOffsets: offsets)
                    store.change { $0.settings.phases = kept }
                }
            } header: { Text("History") } footer: {
                Text("Each phase ends when the next starts. Choose a phase in Insights to review comparable strength results.")
            }
        }.navigationTitle("Training phases")
    }
}
