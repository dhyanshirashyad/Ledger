import SwiftUI

struct Library: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var search = ""
    @State private var editing: Movement?
    var choose: ((Movement) -> Void)?

    var body: some View {
        NavigationStack {
            List {
                Button("New exercise", systemImage: "plus.circle") { editing = Movement(name: search) }
                ForEach(store.book.settings.library.filter {
                    search.isEmpty || $0.label.localizedCaseInsensitiveContains(search)
                }.sorted { $0.label < $1.label }) { move in
                    HStack {
                        Button {
                            if let choose { choose(move); dismiss() } else { editing = move }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(move.label).font(.headline).foregroundStyle(.primary)
                                Text(move.basis.rawValue + (move.sides ? " · L/R" : "")).font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        Button("Configure", systemImage: "slider.horizontal.3") { editing = move }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }.buttonStyle(.borderless)
                    .contextMenu {
                        Button("New variant", systemImage: "square.on.square") { editing = move.asVariant }
                    }
                }
            }
            .navigationTitle("Exercises").searchable(text: $search)
            .toolbar { Button("Close") { dismiss() } }
            .sheet(item: $editing) { move in
                MovementForm(move: move) { saved in
                    editing = nil
                    if let choose { choose(saved); dismiss() }
                }
            }
        }
    }
}

struct MovementForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var move: Movement
    @State private var equipment: Equipment?
    let saved: (Movement) -> Void
    var body: some View {
        NavigationStack {
            Form {
                Section("Exercise") {
                    TextField("Name", text: $move.name)
                    TextField("Variant name", text: $move.variant)
                    Picker("Weight", selection: $move.basis) {
                        ForEach(Basis.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    Toggle("Independent left and right", isOn: $move.sides)
                    Toggle("Record seconds instead of reps", isOn: $move.timed)
                    Stepper("Rest · \(move.rest)s", value: $move.rest, in: 0...3600, step: 15)
                    if move.sides { Toggle("Rest after each side", isOn: $move.betweenSides) }
                }
                Section("Equipment and accessories") {
                    Menu(move.setup?.summary ?? "Select profile") {
                        Button("No profile") { move.setup = nil }
                        ForEach(store.book.settings.equipment ?? []) { profile in
                            Button(profile.summary) { move.setup = profile }
                        }
                    }
                    Button("New profile", systemImage: "plus") { equipment = Equipment() }
                    if let setup = move.setup {
                        Button("Edit profile") { equipment = setup }
                    }
                    if store.book.settings.library.contains(where: { $0.id == move.id }) {
                        Button("Save changes as new variant") {
                            let label = move.variant
                            move = move.asVariant
                            move.variant = label
                        }
                    }
                }
                Section {
                    ForEach(Movement.groups, id: \.self) { muscle in
                        Picker(muscle, selection: Binding(get: { move.muscles[muscle] ?? 0 },
                            set: { move.muscles[muscle] = $0 == 0 ? nil : $0 })) {
                            Text("Off").tag(0.0)
                            ForEach([0.25,0.5,0.75], id: \.self) { Text("Indirect · \($0.short)").tag($0) }
                            Text("Direct").tag(1.0)
                        }
                    }
                } header: { Text("Set credit") } footer: {
                    Text("These are counting estimates. Changes apply when adding this movement. Existing sessions retain their own settings.")
                }
            }
            .navigationTitle("Movement")
            .sheet(item: $equipment) { profile in
                EquipmentForm(profile: profile) { updated in
                    move.setup = updated
                    equipment = nil
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if store.change({ book in
                            if let profile = move.setup {
                                var gear = book.settings.equipment ?? []
                                gear.removeAll { $0.id == profile.id }
                                gear.append(profile)
                                book.settings.equipment = gear
                            }
                            book.settings.library.removeAll { $0.id == move.id }
                            book.settings.library.append(move)
                        }) { saved(move) }
                    }.disabled(move.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
