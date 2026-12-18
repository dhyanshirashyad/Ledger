import SwiftUI
import Charts

struct Insights: View {
    @EnvironmentObject var store: Store
    @State private var muscles = false
    @State private var days = 28
    @State private var start = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var end = Date()
    @State private var index = 0
    @State private var metric = Metric.load
    @State private var right = false
    @State private var reps: Int?
    @State private var cursor: Date?
    @State private var phase: UUID?
    @State private var setKind: String?
    @State private var maxRPE: Double?
    @State private var minRIR: Double?

    private var interval: DateInterval {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        if let phase, let periods = store.book.settings.phases,
           let selected = periods.first(where: { $0.id == phase }) {
            let until = periods.map(\.start).filter { $0 > selected.start }.min() ?? Date()
            return DateInterval(start: selected.start, end: max(until,selected.start))
        }
        let last = days == -1 ? cal.startOfDay(for: end) : today
        let finish = cal.date(byAdding: .day, value: 1, to: last) ?? last
        let first: Date
        switch days {
        case -1: first = cal.startOfDay(for: start)
        case 0: first = .distantPast
        case 1: first = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        default: first = cal.date(byAdding: .day, value: -days, to: finish) ?? today
        }
        return DateInterval(start: min(first,finish), end: finish)
    }
    private var variants: [Movement] {
        var result: [Movement] = []
        for block in store.book.history.flatMap(\.blocks) {
            if !result.contains(where: { $0.matches(block.move) }) { result.append(block.move) }
        }
        return result
    }
    var body: some View {
        let range = interval
        let sessions = store.book.history.filter { $0.start >= range.start && $0.start < range.end }
        let options = variants
        NavigationStack {
            List {
                Section {
                    Picker("Focus", selection: $muscles) {
                        Text("Strength").tag(false)
                        Text("Muscles").tag(true)
                    }.pickerStyle(.segmented)
                    if let periods = store.book.settings.phases, !periods.isEmpty {
                        Picker("Phase", selection: $phase) {
                            Text("Use period").tag(nil as UUID?)
                            ForEach(periods.sorted { $0.start > $1.start }) { goal in
                                Text(goal.goal.rawValue + " · " + goal.start.formatted(date: .abbreviated, time: .omitted))
                                    .tag(Optional(goal.id))
                            }
                        }
                    }
                    Picker("Period", selection: $days) {
                        ForEach([7,14,28,90], id: \.self) { Text("Last \($0) days") }
                        Text("This week").tag(1)
                        Text("All time").tag(0)
                        Text("Custom").tag(-1)
                    }
                    .disabled(phase != nil)
                    if days == -1 && phase == nil {
                        DatePicker("From", selection: $start, in: ...end, displayedComponents: .date)
                        DatePicker("To", selection: $end, in: start..., displayedComponents: .date)
                    }
                    Text("\(sessions.count) sessions · \(sessions.reduce(0) { $0 + $1.sets }) logged sets")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if muscles { MuscleList(items: sessions) }
                else if !options.isEmpty {
                    strength(options, range)
                } else {
                    ContentUnavailableView("No results yet", systemImage: "chart.xyaxis.line",
                        description: Text("Finish a workout or import history from Today."))
                }
            }.navigationTitle("Insights")
                .onChange(of: store.book.settings.phases) { _, _ in phase = nil }
        }
    }

    @ViewBuilder private func strength(_ options: [Movement], _ range: DateInterval) -> some View {
        let move = options[min(index, options.count - 1)]
        let points = store.book.samples(for: move, metric: metric, right: move.sides && right, reps: reps,
                                        kind: setKind, maxRPE: maxRPE, minRIR: minRIR)
            .filter { $0.date >= range.start && $0.date < range.end }
        Section {
            Picker("Exercise", selection: $index) {
                ForEach(options.indices, id: \.self) { i in
                    Text(options[i].label + " · " + options[i].basis.rawValue + (options[i].sides ? " L/R" : "")).tag(i)
                }
            }
            Picker("Metric", selection: $metric) {
                ForEach(Metric.allCases.filter { move.sides || $0 != .gap }, id: \.self) { Text($0.rawValue) }
            }
            if move.sides && metric != .gap {
                Picker("Side", selection: $right) { Text("Left").tag(false); Text("Right").tag(true) }
                    .pickerStyle(.segmented)
            }
            DisclosureGroup("Set filters") {
                Picker("Type", selection: $setKind) {
                    Text("All except warm-up").tag(nil as String?)
                    ForEach(Round.kinds.filter { $0 != "Warm-up" }, id: \.self) { Text($0).tag(Optional($0)) }
                }
                NumberBox(title: move.timed ? "seconds filter" : "exact reps filter", number: $reps)
                NumberBox(title: "Max RPE", number: $maxRPE)
                NumberBox(title: "Min RIR", number: $minRIR)
                Button("Clear filters") { setKind = nil; reps = nil; maxRPE = nil; minRIR = nil }
            }
        }.onChange(of: index) { _, _ in metric = .load; reps = nil; cursor = nil; right = false }
        Section {
            if let latest = points.last {
                let selected = nearest(points) ?? latest
                HStack {
                    Text(value(selected.value)).font(.title.bold()).monospacedDigit()
                    Spacer()
                    Text(selected.date, style: .date).font(.caption)
                }
                Chart(points) { point in
                    LineMark(x: .value("Date", point.date), y: .value(metric.rawValue, number(point.value)))
                        .foregroundStyle(Color.tide)
                    PointMark(x: .value("Date", point.date), y: .value(metric.rawValue, number(point.value)))
                        .symbolSize(point.id == selected.id ? 80 : 22).foregroundStyle(Color.tide)
                }.chartXSelection(value: $cursor).frame(height: 185)
                if let first = points.first, first.id != latest.id {
                    HStack {
                        Text("First → latest")
                        Spacer()
                        Text(value(first.value) + " → " + value(latest.value)).monospacedDigit()
                    }.font(.subheadline)
                }
                if points.count < 3 { Text("Too few sessions for a trend.").font(.caption) }
            } else { Text("No comparable results. Try another metric or period.") }
            Text(explanation(move)).font(.caption).foregroundStyle(.secondary)
        }
        Section("Session results") {
            ForEach(points.reversed()) { point in
                if let session = store.book.sessions.first(where: { $0.id == point.id }) {
                    NavigationLink { Editor(initial: session) } label: {
                        VStack(alignment: .leading) {
                            HStack {
                                Text(point.date, style: .date)
                                Spacer()
                                Text(value(point.value)).bold()
                            }
                            if point.record { Text("New rep-specific load PR in session").font(.caption).foregroundStyle(Color.tide) }
                            if metric == .load || metric == .estimate {
                                Text(context(point.result, move)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        if !move.timed && ![Basis.assisted, .legacy].contains(move.basis) {
            ProgressionPanel(move: move, right: move.sides && right)
        }
    }
    private func context(_ e: Effort, _ move: Movement) -> String {
        var parts = ["\(e.count ?? 0) \(move.timed ? "seconds" : "reps")"]
        if let rpe = e.rpe { parts.append("RPE \(rpe.short)") }
        if let rir = e.rir { parts.append("RIR \(rir.short)") }
        return parts.joined(separator: " · ")
    }
    private func nearest(_ points: [Sample]) -> Sample? {
        guard let cursor else { return nil }
        return points.min { abs($0.date.timeIntervalSince(cursor)) < abs($1.date.timeIntervalSince(cursor)) }
    }
    private func number(_ n: Double) -> Double {
        [.load,.estimate,.volume].contains(metric) ? store.display(n) : n
    }
    private func value(_ n: Double) -> String {
        let suffix: String
        switch metric {
        case .gap: suffix = "%"
        case .relative: suffix = "×"
        case .reps: suffix = ""
        case .volume: suffix = " \(store.symbol)·reps"
        default: suffix = " " + store.symbol
        }
        return number(n).short + suffix
    }
    private func explanation(_ move: Movement) -> String {
        if metric == .load && move.basis == .assisted { return "Lowest assistance recorded per session. Compare at matched reps." }
        switch metric {
        case .estimate: return "Brzycki · load × 36 / (37 − reps), 1–10 reps. Uses system mass for added weight. Effort and fatigue affect accuracy."
        case .relative: return "Load ÷ most recent body mass within seven days. Added weight includes body mass."
        case .gap: return "Mean of matched sets with equal reps. (Right − left) ÷ larger load. Positive means heavier on the right."
        case .volume: return "Sum of load × reps. Both dumbbells count for per-dumbbell loads. Added load excludes body mass."
        default: return move.basis == .legacy ? "Iron history · load basis unspecified. Verify comparability before interpreting changes." : "Best logged value per session. Warm-ups excluded. Load records compare equal rep counts, without adjusting for effort."
        }
    }
}

struct MuscleList: View {
    @EnvironmentObject var store: Store
    let items: [Session]
    @State private var parents = false
    @State private var currentMapping = false
    private func remap(_ items: [Session]) -> [Session] {
        guard currentMapping else { return items }
        let catalog = Dictionary(uniqueKeysWithValues: store.book.settings.library.map { ($0.id, $0.muscles) })
        return items.map { session in
            var copy = session
            for i in copy.blocks.indices {
                if let weights = catalog[copy.blocks[i].move.id] { copy.blocks[i].move.muscles = weights }
            }
            return copy
        }
    }
    var body: some View {
        let names = parents ? Volume.parents.keys.sorted() : Movement.groups
        let data = remap(items)
        let unmapped = data.flatMap(\.blocks).filter { $0.move.muscles.isEmpty }.count
        Section {
            Toggle("Parent groups", isOn: $parents)
            Toggle("Recalculate with current library", isOn: $currentMapping)
            if currentMapping {
                Text("Includes Iron exercises you mapped in Settings. Saved workouts stay unchanged.")
                    .font(.caption)
            }
            Text("Weighted sets are estimates. Partial pairs count half. Each parent takes the highest child credit. \(unmapped) unmapped exercise entries excluded.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section("Weighted exposure") {
            ForEach(names, id: \.self) { muscle in
                let stats = Volume.calculate(data, muscle: muscle)
                NavigationLink {
                    List {
                        let target = store.book.settings.targets[muscle] ?? 0
                        Stepper("Weekly target · \(target == 0 ? "Off" : String(target))", value: Binding(
                            get: { store.book.settings.targets[muscle] ?? 0 },
                            set: { n in store.change { $0.settings.targets[muscle] = n } }
                        ), in: 0...100)
                        if target > 0 {
                            let today = Calendar.current.startOfDay(for: Date())
                            let start = Calendar.current.date(byAdding: .day, value: -6, to: today) ?? today
                            let current = store.book.history.filter { $0.start >= start && $0.start <= Date() }
                            let week = Volume.calculate(remap(current), muscle: muscle).weighted
                            ProgressView("7 days · \(week.short) / \(target)", value: min(week,Double(target)), total: Double(target))
                        }
                        Text("\(stats.direct.short) direct · \(stats.indirect.short) indirect · \(stats.days) days")
                        ForEach(stats.trace) { line in
                            VStack(alignment: .leading) {
                                Text("\(line.exercise) · set \(line.ordinal)").bold()
                                Text(line.direct ? "Direct" : "Indirect").font(.caption)
                                Text("\(line.session) · \(line.date.formatted(date: .abbreviated, time: .omitted))")
                                Text("\(line.exposure.short) × \(line.fraction.short) = \(line.weighted.short)").foregroundStyle(Color.tide)
                            }
                        }
                    }.navigationTitle(muscle)
                } label: {
                    HStack {
                        Text(muscle)
                        Spacer()
                        Text("\(stats.days)d").foregroundStyle(.secondary)
                        Text(stats.weighted.short).bold().monospacedDigit().frame(minWidth: 44)
                    }.listRowBackground(Color.tide.opacity(min(0.3, stats.weighted / 60)))
                }
            }
        }
    }
}
