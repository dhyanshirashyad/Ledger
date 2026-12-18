import SwiftUI

struct Plans: View {
    @EnvironmentObject var store: Store
    @State private var editing: Rotation?
    @State private var creating = false
    var body: some View {
        NavigationStack {
            List {
                Section("Rotations") {
                    Button("New rotation", systemImage: "plus") { editing = Rotation(name: "My rotation") }
                    ForEach(store.book.settings.plans) { plan in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(plan.name).font(.headline)
                                Spacer()
                                if store.book.settings.plans.first?.id == plan.id {
                                    Text("ACTIVE").font(.caption.bold()).foregroundStyle(Color.tide)
                                }
                            }
                            Text(plan.days.map { $0?.title ?? "Rest" }.joined(separator: " → ")).font(.subheadline)
                            HStack {
                                Button("Edit & compare") { editing = plan }
                                Spacer()
                                Button("Make active") {
                                    store.change { book in
                                        book.settings.plans.removeAll { $0.id == plan.id }
                                        book.settings.plans.insert(plan, at: 0)
                                    }
                                }.disabled(store.book.settings.plans.first?.id == plan.id)
                            }.buttonStyle(.borderless)
                        }.padding(.vertical, 6)
                    }
                }
                Section("Templates") {
                    Button("Build template", systemImage: "square.and.pencil") { creating = true }
                    ForEach(store.book.settings.templates) { template in
                        Button {
                            store.start(template.repeatable)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(template.title).font(.headline)
                                Text("\(template.blocks.count) exercises · Start").font(.caption)
                            }
                        }.disabled(store.book.draft != nil)
                    }
                }
            }.navigationTitle("Routines")
                .sheet(item: $editing) { plan in RotationEditor(plan: plan) }
                .sheet(isPresented: $creating) { NewTemplate() }
        }
    }
}

struct NewTemplate: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var template = Session(title: "")
    @State private var adding = false
    var body: some View {
        NavigationStack {
            List {
                TextField("Template name", text: $template.title)
                ForEach($template.blocks) { $block in
                    CountControl(block: $block)
                }.onMove { template.blocks.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { template.blocks.remove(atOffsets: $0) }
                Button("Add exercise") { adding = true }
            }.navigationTitle("New template")
                .toolbar {
                    EditButton()
                    Button("Save") {
                        template.routine = template.id
                        if store.change({ $0.settings.templates.append(template) }) { dismiss() }
                    }.disabled(template.title.isEmpty || template.blocks.isEmpty)
                }
                .sheet(isPresented: $adding) {
                    Library { move in
                        let rows = (0..<3).map { _ in Round(right: move.sides ? Effort() : nil) }
                        template.blocks.append(Block(move: move, rows: rows))
                    }
                }
        }
    }
}

struct CountControl: View {
    @Binding var block: Block
    var body: some View {
        Stepper {
            Text("\(block.move.label) · \(block.rows.count) sets")
        } onIncrement: {
            block.rows.append(block.rows.last?.copy ?? Round(right: block.move.sides ? Effort() : nil))
        } onDecrement: {
            if block.rows.count > 1 { block.rows.removeLast() }
        }
    }
}

struct RotationEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var plan: Rotation
    @State private var compare: UUID?
    @State private var copy = false
    private var other: Rotation? { store.book.settings.plans.first { $0.id == compare } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Rotation", text: $plan.name)
                    DatePicker("Day 1", selection: $plan.anchor, displayedComponents: .date)
                    if store.book.settings.plans.contains(where: { $0.id == plan.id }) {
                        Toggle("Save as a separate version", isOn: $copy)
                    }
                }
                Section("Cycle · repeats every \(plan.days.count) days") {
                    ForEach(plan.days.indices, id: \.self) { i in
                        if let day = Binding($plan.days[i]) {
                            DisclosureGroup("\(i + 1)  \(day.wrappedValue.title)") {
                                ForEach(day.blocks) { block in
                                    CountControl(block: block)
                                }
                            }
                        } else { Text("\(i + 1)  Rest").foregroundStyle(.secondary) }
                    }.onDelete { plan.days.remove(atOffsets: $0) }
                        .onMove { plan.days.move(fromOffsets: $0, toOffset: $1) }
                    Menu("Append day") {
                        Button("Rest") { plan.days.append(nil) }
                        ForEach(store.book.settings.templates) { template in
                            Button(template.title) { plan.days.append(template.repeatable) }
                        }
                    }
                }
                Section {
                    Picker("Compare with", selection: $compare) {
                        Text("None").tag(nil as UUID?)
                        ForEach(store.book.settings.plans) { item in Text(item.name).tag(Optional(item.id)) }
                    }
                    Text("≈ \(plan.weekly(plan.minutes).rounded().short) min / week")
                    Text("Assumes 40s per result unless timed, configured rests and 1 min per exercise for setup.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Weekly · direct / indirect / weighted / days") {
                    ForEach(Movement.groups, id: \.self) { muscle in
                        let primary = Volume.calculate(plan.days.compactMap { $0 }, muscle: muscle, planned: true)
                        let second = Volume.calculate(other?.days.compactMap { $0 } ?? [], muscle: muscle, planned: true)
                        if primary.weighted > 0 || second.weighted > 0 {
                            VStack(alignment: .leading) {
                                Text(muscle).font(.headline)
                                HStack {
                                    Text(summary(plan, primary)).foregroundStyle(Color.tide)
                                    Spacer()
                                    if let other { Text(summary(other, second)).foregroundStyle(.secondary) }
                                }.font(.caption.monospacedDigit())
                            }
                        }
                    }
                }
            }.navigationTitle("Rotation")
                .toolbar {
                    EditButton()
                    Button("Save") {
                        var next = plan
                        if copy { next.id = UUID() }
                        if store.change({ book in
                            if let index = book.settings.plans.firstIndex(where: { $0.id == next.id }) {
                                book.settings.plans[index] = next
                            } else { book.settings.plans.append(next) }
                        }) { dismiss() }
                    }.disabled(plan.days.isEmpty || plan.name.isEmpty)
                }
        }
    }
    private func summary(_ cycle: Rotation, _ v: Volume) -> String {
        [v.direct,v.indirect,v.weighted,Double(v.days)].map {
            cycle.weekly($0).formatted(.number.precision(.fractionLength(0...1)))
        }.joined(separator: " / ")
    }
}
