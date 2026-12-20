import SwiftUI
import Charts

struct ProgressLog: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    @State private var label = "Body weight"

    private var values: [Reading] {
        store.book.settings.readings.filter { $0.label == label }.sorted { $0.date < $1.date }
    }
    private func display(_ reading: Reading) -> Double {
        reading.unit == "kg" ? store.display(reading.value) : reading.value
    }

    var body: some View {
        let series = values
        let options = Set(store.book.settings.readings.map(\.label) + ["Body weight",label]).sorted()
        NavigationStack {
            List {
                Section {
                    Picker("Measurement", selection: $label) {
                        ForEach(options, id: \.self) { Text($0) }
                    }
                    if let last = series.last {
                        let unit = last.unit == "kg" ? store.symbol : last.unit
                        Text("\(display(last).short) \(unit)").font(.largeTitle.bold().monospacedDigit())
                        Text(last.date, style: .date).foregroundStyle(.secondary)
                        let start = Calendar.current.date(byAdding: .day, value: -6,
                                                           to: Calendar.current.startOfDay(for: last.date)) ?? last.date
                        let recent = series.filter { $0.date >= start }
                        let mean = recent.map(display).reduce(0,+) / Double(recent.count)
                        Text("7-day mean · \(mean.short) \(unit) · \(recent.count) readings")
                            .font(.caption).foregroundStyle(.secondary)
                        Chart(series) { reading in
                            LineMark(x: .value("Date", reading.date), y: .value(unit, display(reading)))
                            PointMark(x: .value("Date", reading.date), y: .value(unit, display(reading)))
                        }.foregroundStyle(Color.tide).frame(height: 180)
                    }
                    Button("Log measurement", systemImage: "plus") { adding = true }
                }
                Section {
                    NavigationLink("Training phases") { Phases() }
                    NavigationLink("Compare progress photos") { PhotoComparison() }
                    #if LEDGER_HEALTH
                    if HealthOptions.enabled { NavigationLink("Apple Health") { HealthOptions() } }
                    #endif
                }
                Section {
                    ForEach(series.reversed()) { reading in
                        LabeledContent(reading.date.formatted(), value: display(reading).short)
                    }.onDelete { offsets in
                        let rows = Array(series.reversed())
                        let ids = Set(offsets.map { rows[$0].id })
                        store.change { $0.settings.readings.removeAll { ids.contains($0.id) } }
                    }
                }
            }.navigationTitle("Progress")
                .sheet(isPresented: $adding) { MeasurementForm(label: $label) }
        }
    }
}

struct MeasurementForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Binding var label: String
    @State private var mass = true
    @State private var name = ""
    @State private var date = Date()
    @State private var amount: Double?
    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $mass) {
                    Text("Body weight").tag(true)
                    Text("Circumference").tag(false)
                }
                if !mass { TextField("Location, e.g. Waist", text: $name) }
                NumberBox(title: mass ? store.symbol : "cm", number: $amount)
                DatePicker("Date", selection: $date, in: ...Date())
            }.navigationTitle("Measurement")
                .onAppear { mass = label == "Body weight"; name = mass ? "" : label }
                .toolbar {
                    Button("Save") {
                        guard let amount else { return }
                        let item = Reading(date: date, label: mass ? "Body weight" : name,
                                           value: mass ? store.kg(amount) : amount, unit: mass ? "kg" : "cm")
                        if store.change({ $0.settings.readings.append(item) }) {
                            label = item.label
                            dismiss()
                        }
                    }.disabled((amount ?? 0) <= 0 || (!mass && (name.isEmpty || name == "Body weight")))
                }
        }
    }
}

struct ReportPreview: View {
    let export: (Data) -> Void
    @EnvironmentObject var store: Store
    @State private var days = 28
    var body: some View {
        let data = report()
        List {
            Picker("Period", selection: $days) {
                ForEach([7,14,28,90], id: \.self) { Text("Last \($0) days") }
            }
            Text("Only training totals and estimated muscle credits. No notes, exercise names, photos, personal measurements or identifiers. No AI service is contacted.")
            Button("Save report to Files") { export(data) }.disabled(data.isEmpty)
            Text(String(decoding: data, as: UTF8.self)).font(.caption.monospaced()).textSelection(.enabled)
        }.navigationTitle("Report preview")
    }
    private func report() -> Data {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: 1-days, to: calendar.startOfDay(for: Date())) ?? Date()
        let items = store.book.history.filter { $0.start >= start && $0.start <= Date() }
        var credits: [String: [String: Double]] = [:]
        for group in Movement.groups {
            let stats = Volume.calculate(items, muscle: group)
            credits[group] = ["direct":stats.direct,"indirect":stats.indirect,"weighted":stats.weighted,"days":Double(stats.days)]
        }
        let object: [String: Any] = [
            "schema":1, "rollingDays":days, "sessions":items.count,
            "loggedLogicalSets":items.reduce(0) { $0 + $1.sets },
            "unmappedEntries":items.flatMap(\.blocks).filter { $0.move.muscles.isEmpty }.count,
            "muscles":credits,
            "method":"Estimated credits from saved mappings. Partial pairs count half. Warm-ups and zero reps excluded from muscle totals."
        ]
        return (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}
