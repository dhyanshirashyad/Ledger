import SwiftUI

struct Editor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var session: Session
    @State private var adding = false
    @State private var discard = false
    @State private var finishing = false
    @State private var savedTemplate = false
    @State private var unsaved = false
    private let live: Bool

    init(initial: Session) {
        live = initial.end == nil
        _session = State(initialValue: initial)
    }

    var body: some View {
        List {
            if live {
                Section {
                    HStack {
                        Text(session.start, style: .timer).font(.title2.bold()).monospacedDigit()
                        Spacer()
                        Text("\(session.sets) logged").foregroundStyle(.secondary)
                    }
                    if let end = session.restUntil {
                        TimelineView(.periodic(from: .now, by: 1)) { clock in
                            HStack {
                                Image(systemName: "timer")
                                if end > clock.date { Text(end, style: .timer).monospacedDigit() }
                                else { Text("Rest complete") }
                                Spacer()
                                Button("+15s") { session.restUntil = max(end, Date()).addingTimeInterval(15) }
                                Button("Skip") { session.restUntil = nil }
                            }.buttonStyle(.borderless).foregroundStyle(Color.tide)
                        }
                    }
                    if unsaved { Button("Unsaved changes · Retry") { persist(session) }.foregroundStyle(.red) }
                }
            }
            Section {
                TextField("Workout title", text: $session.title)
                DisclosureGroup("Session details") {
                    TextField("Notes", text: $session.note, axis: .vertical)
                    DatePicker("Started", selection: $session.start, in: ...Date())
                    if !live {
                        DatePicker("Ended", selection: Binding(get: { session.end ?? session.start },
                                                             set: { session.end = $0 }))
                    }
                }
            }
            ForEach($session.blocks) { $block in
                let blockID = block.id
                ExerciseSection(block: $block, before: session.start, onRest: { seconds in
                    if live { session.restUntil = seconds > 0 ? Date().addingTimeInterval(Double(seconds)) : nil }
                }, remove: {
                    session.blocks.removeAll { $0.id == blockID }
                })
            }
            .onMove { session.blocks.move(fromOffsets: $0, toOffset: $1) }
            Section {
                Button("Add exercise", systemImage: "plus.circle.fill") { adding = true }
                if !session.blocks.isEmpty {
                    Button(savedTemplate ? "Template saved" : "Save as template", systemImage: "bookmark") {
                        var template = session.repeatable
                        template.routine = template.id
                        savedTemplate = store.change { $0.settings.templates.append(template) }
                    }.disabled(savedTemplate)
                }
                if live {
                    Button("Discard session", role: .destructive) { discard = true }
                } else if store.book.draft == nil {
                    Button("Repeat saved workout") { store.start(session.repeatable) }
                        .disabled(store.book.sessions.first(where: { $0.id == session.id }) != session)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(live ? "Training" : "Edit workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditButton()
            Button(live ? "Finish" : "Save") {
                if live { finishing = true }
                else if persist(session) { dismiss() }
            }.bold().disabled(live && session.sets == 0)
        }
        .onChange(of: session) { _, value in
            if live && store.book.draft?.id == value.id { persist(value) }
        }
        .confirmationDialog("Keep incomplete sides and skipped sets in history?", isPresented: $finishing, titleVisibility: .visible) {
            Button("Finish workout") {
                var completed = session
                completed.end = Date()
                completed.restUntil = nil
                if persist(completed) { store.tab = 0 }
            }
        }
        .confirmationDialog("Discard all logged sets?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) {
                store.change { $0.sessions.removeAll { $0.id == session.id } }
            }
        }
        .sheet(isPresented: $adding) {
            Library { move in
                let previous = store.book.previous(move, before: session.start)
                let first = previous?.rows.first(where: \.logged)?.copy ??
                    Round(first: Effort(kg: move.timed ? 0 : nil), right: move.sides ? Effort(kg: move.timed ? 0 : nil) : nil)
                session.blocks.append(Block(move: move, rows: [first]))
            }
        }
    }

    @discardableResult private func persist(_ value: Session) -> Bool {
        guard let index = store.book.sessions.firstIndex(where: { $0.id == value.id }) else { return false }
        unsaved = !store.change { $0.sessions[index] = value }
        return !unsaved
    }
}

struct ExerciseSection: View {
    @EnvironmentObject var store: Store
    @Binding var block: Block
    let before: Date
    let onRest: (Int) -> Void
    let remove: () -> Void
    @State private var deleting = false
    @State private var replacing = false
    @State private var pendingDeletion: Set<UUID> = []
    var body: some View {
        let previous = store.book.previous(block.move, before: before)
        Section {
            DisclosureGroup {
                TextField("Exercise notes", text: $block.note, axis: .vertical)
                TextField("Superset group, e.g. A", text: $block.superset)
                Stepper("Rest · \(block.move.rest)s", value: $block.move.rest, in: 0...3600, step: 15)
                if block.move.sides { Toggle("Rest between sides", isOn: $block.move.betweenSides) }
                Button("Substitute exercise") { replacing = true }.disabled(block.rows.contains(where: \.logged))
                Button("Remove exercise", role: .destructive) { deleting = true }
            } label: {
                VStack(alignment: .leading) {
                    Text(block.move.label).font(.headline)
                    Text([block.move.basis.rawValue, block.superset.isEmpty ? "" : "Group \(block.superset)"]
                        .filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .confirmationDialog("Remove exercise and results?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Remove", role: .destructive, action: remove)
            }
            .sheet(isPresented: $replacing) {
                Library { move in
                    block.move = move
                    block.rows = block.rows.map { Round(right: move.sides ? Effort() : nil, kind: $0.kind, low: $0.low, high: $0.high) }
                }
            }
            ForEach($block.rows) { $row in
                let index = block.rows.firstIndex(where: { $0.id == row.id }) ?? 0
                let prior = previous?.rows.dropFirst(index).first
                RoundView(row: $row, move: block.move, index: index, prior: prior, onRest: onRest)
            }.onDelete { offsets in
                let selected = offsets.map { block.rows[$0] }
                if selected.contains(where: \.logged) { pendingDeletion = Set(selected.map(\.id)) }
                else { block.rows.remove(atOffsets: offsets) }
            }
            HStack {
                Button("Set", systemImage: "plus") {
                    block.rows.append(block.rows.last?.copy ?? Round(right: block.move.sides ? Effort() : nil))
                }
                Spacer()
                if let previous, !block.rows.contains(where: \.logged) {
                    Button("Copy last session") { block.rows = previous.rows.map(\.copy) }
                }
            }.buttonStyle(.borderless)
            .confirmationDialog("Remove completed results?", isPresented: Binding(
                get: { !pendingDeletion.isEmpty }, set: { if !$0 { pendingDeletion = [] } }
            ), titleVisibility: .visible) {
                Button("Remove sets", role: .destructive) {
                    let ids = pendingDeletion
                    block.rows.removeAll { ids.contains($0.id) }
                }
            }
        }
    }
}

struct RoundView: View {
    @EnvironmentObject var store: Store
    @Binding var row: Round
    let move: Movement
    let index: Int
    let prior: Round?
    let onRest: (Int) -> Void
    @State private var details = false
    @State private var confirmPair = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { details.toggle() } label: {
                    Text("\(index + 1) · \(row.kind)").font(.subheadline.bold())
                }
                if let low = row.low { Text("\(low)–\(row.high ?? low)").font(.caption) }
                Spacer()
                if move.sides && !row.logged {
                    Button("Both equal") {
                        if row.right != Effort() && row.right != row.first { confirmPair = true }
                        else { confirmBoth() }
                    }.disabled(!row.first.valid)
                    .confirmationDialog("Replace the pending right result with the left?", isPresented: $confirmPair,
                                        titleVisibility: .visible) {
                        Button("Copy left and finish both") { confirmBoth() }
                    }
                }
            }
            if details {
                Picker("Type", selection: $row.kind) {
                    ForEach((Round.kinds + [row.kind]).uniqed(), id: \.self) { Text($0) }
                }
                HStack {
                    NumberBox(title: "Min", number: $row.low)
                    NumberBox(title: "Max", number: $row.high)
                }
                if move.sides {
                    HStack {
                        NumberBox(title: "L target", number: $row.leftTarget)
                        NumberBox(title: "R target", number: $row.rightTarget)
                    }
                }
                TextField("Set notes", text: $row.note)
            }
            result($row.first, side: move.sides ? "L" : "", old: prior?.first)
            if let right = Binding($row.right) {
                result(right, side: "R", old: prior?.right)
            }
        }.buttonStyle(.borderless).padding(.vertical, 5)
            .listRowBackground(row.credit == 1 ? Color.tide.opacity(0.09) : Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func confirmBoth() {
        guard !row.logged, row.first.valid, move.sides else { return }
        row.first.done = true
        row.right = row.first
        onRest(move.rest)
    }

    @ViewBuilder private func result(_ value: Binding<Effort>, side: String, old: Effort?) -> some View {
        let e = value.wrappedValue
        if move.sides, let target = side == "L" ? row.leftTarget : row.rightTarget {
            Text("\(side) target · \(target) \(move.timed ? "sec" : "reps")").font(.caption)
        }
        if let old, old.done, let kg = old.kg, let count = old.count {
            Button("Last \(side)  \(store.display(kg).short) \(store.symbol) × \(count)\(move.timed ? "s" : "")") {
                value.wrappedValue = old.pending
            }.font(.caption).disabled(e.done)
        }
        HStack {
            if !side.isEmpty { Text(side).font(.headline).frame(width: 18) }
            NumberBox(title: store.symbol, number: Binding<Double?>(
                get: { value.wrappedValue.kg.map(store.display) }, set: { value.wrappedValue.kg = $0.map(store.kg) }
            )).disabled(e.done)
            Text("×").foregroundStyle(.secondary)
            NumberBox(title: move.timed ? "sec" : "reps", number: value.count).disabled(e.done)
            Button {
                value.wrappedValue.done.toggle()
                if !e.done && (move.betweenSides || row.credit == 1) { onRest(move.rest) }
            } label: {
                Image(systemName: e.done ? "checkmark.circle.fill" : "circle")
                    .font(.title).frame(width: 44, height: 44)
            }.disabled(!e.valid && !e.done)
                .accessibilityLabel("\(e.done ? "Undo" : "Complete") set \(index + 1) \(side)")
        }
        if store.book.settings.showEffort || details {
            HStack {
                NumberBox(title: "RIR", number: value.rir)
                NumberBox(title: "RPE", number: value.rpe)
            }
        }
    }
}

struct NumberBox: View {
    let title: String
    var number: Binding<Double?>
    var whole: Bool
    init(title: String, number: Binding<Double?>) {
        self.title = title
        self.number = number
        whole = false
    }
    init(title: String, number: Binding<Int?>) {
        self.title = title
        self.number = Binding(get: { number.wrappedValue.map(Double.init) },
                              set: { number.wrappedValue = $0.flatMap { Int(exactly: $0) } })
        whole = true
    }
    var body: some View {
        HStack(spacing: 3) {
            TextField("–", value: number, format: .number.precision(.fractionLength(0...3)).grouping(.never))
                .keyboardType(whole ? .numberPad : .decimalPad)
                .font(.headline.monospacedDigit()).accessibilityLabel(title)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal, 8).frame(minHeight: 44)
            .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }
}
