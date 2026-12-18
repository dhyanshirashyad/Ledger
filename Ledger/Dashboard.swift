import SwiftUI
import Charts

struct Dashboard: View {
    @EnvironmentObject var store: Store
    @State private var customize = false
    var body: some View {
        let panels = store.book.settings.panels ?? [.adherence,.weight]
        Section {
            ForEach(panels, id: \.self) { panel in
                tile(panel)
            }
        } header: {
            HStack {
                Text("Overview")
                Spacer()
                Button("Customize") { customize = true }
            }
        }.sheet(isPresented: $customize) {
            DashboardSettings(panels: panels)
        }
    }

    @ViewBuilder private func tile(_ panel: Panel) -> some View {
        let calendar = Calendar.current
        let week = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: Date())) ?? Date()
        let sessions = store.book.history.filter { $0.start >= week && $0.start <= Date() }
        switch panel {
        case .adherence:
            if let current = store.book.settings.schedule?.last {
                let slots = current.slots(through: Date(), history: store.book.history).filter { ($0.due ?? $0.id) <= Date() }
                let n = slots.compactMap(\.completed).count
                NavigationLink {
                    AdherenceView()
                } label: {
                    ProgressView("\(current.snapshot.name) · \(n)/\(slots.count) workouts",
                                 value: Double(n), total: Double(max(slots.count,1))).tint(.tide)
                }
            } else { Button("Set up a rotation") { store.tab = 2 } }
        case .training:
            let dates = Set(sessions.map { calendar.startOfDay(for: $0.start) })
            LabeledContent("Training days · last 7", value: "\(dates.count)")
        case .weight:
            let readings = store.book.settings.readings.filter { $0.label == "Body weight" && $0.unit == "kg" }
                .sorted { $0.date < $1.date }.suffix(30)
            if let last = readings.last {
                Button {
                    store.tab = 4
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Body weight").font(.caption).foregroundStyle(.secondary)
                            Text("\(store.display(last.value).short) \(store.symbol)").font(.headline)
                        }
                        Spacer()
                        Chart(readings) { item in
                            LineMark(x: .value("Date", item.date), y: .value(store.symbol, store.display(item.value)))
                            PointMark(x: .value("Date", item.date), y: .value(store.symbol, store.display(item.value)))
                                .symbolSize(9)
                        }.chartYAxis(.hidden).chartXAxis(.hidden).chartYScale(domain: .automatic(includesZero: false))
                            .frame(width: 118,height: 46)
                    }
                }
            } else { Button("Log body weight") { store.tab = 4 } }
        case .muscle:
            let trained = Movement.groups.filter { Volume.calculate(sessions, muscle: $0).weighted > 0 }
            NavigationLink("Muscle coverage · \(trained.count)/\(Movement.groups.count)") {
                List { MuscleList(items: sessions) }.navigationTitle("Last 7 days")
            }
        }
    }
}

struct DashboardSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var panels: [Panel]
    var body: some View {
        NavigationStack {
            List {
                Section("Visible · drag to reorder") {
                    ForEach(panels, id: \.self) { Text($0.rawValue) }
                        .onMove { panels.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { panels.remove(atOffsets: $0) }
                }
                Section("Available") {
                    ForEach(Panel.allCases.filter { !panels.contains($0) }, id: \.self) { panel in
                        Button(panel.rawValue, systemImage: "plus.circle") { panels.append(panel) }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Overview")
            .toolbar { Button("Save") { if store.change({ $0.settings.panels = panels }) { dismiss() } } }
        }
    }
}
