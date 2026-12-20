import SwiftUI

extension Color {
    static let pine = Color(red: 0.035, green: 0.18, blue: 0.17)
    static let foam = Color(red: 0.66, green: 0.97, blue: 0.80)
    static let tide = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.45, green: 0.91, blue: 0.76, alpha: 1)
        : UIColor(red: 0.01, green: 0.40, blue: 0.34, alpha: 1)
    })
}

extension Double {
    var short: String { formatted(.number.precision(.fractionLength(0...3)).grouping(.never)) }
}

@main
@MainActor
struct LedgerApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Group {
                if let message = store.blocked {
                    ContentUnavailableView {
                        Label("Journal unavailable", systemImage: "lock.doc")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Try again") { store.open() }
                    }
                } else {
                    TabView(selection: $store.tab) {
                        Home().tabItem { Label("Today", systemImage: "square.grid.2x2") }.tag(0)
                        Train().tabItem { Label("Train", systemImage: "dumbbell") }.tag(1)
                        Plans().tabItem { Label("Routines", systemImage: "repeat") }.tag(2)
                        Insights().tabItem { Label("Insights", systemImage: "chart.xyaxis.line") }.tag(3)
                        ProgressLog().tabItem { Label("Progress", systemImage: "ruler") }.tag(4)
                    }
                }
            }
            .environmentObject(store)
            .tint(.tide)
            .alert("Couldn’t save", isPresented: Binding(get: { store.error != nil }, set: { _ in store.error = nil })) {
                Button("OK") {}
            } message: { Text(store.error ?? "") }
        }
    }
}

struct Home: View {
    @EnvironmentObject var store: Store
    @State private var settings = false
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Hero()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Dashboard()
                Section("Latest sessions") {
                    if store.book.history.isEmpty {
                        Button("Bring in Iron history", systemImage: "square.and.arrow.down") { settings = true }
                    }
                    ForEach(store.book.history.filter { session in
                        query.isEmpty || session.title.localizedCaseInsensitiveContains(query) ||
                        session.blocks.contains { $0.move.label.localizedCaseInsensitiveContains(query) }
                    }) { item in
                        NavigationLink {
                            Editor(initial: item)
                        } label: {
                            SessionLine(item: item)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Workout or exercise")
            .navigationTitle("Ledger")
            .toolbar {
                Button("Settings and data", systemImage: "slider.horizontal.3") { settings = true }
            }
            .sheet(isPresented: $settings) { DataSettings() }
        }
    }
}

struct SessionLine: View {
    let item: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.title).font(.headline)
                Spacer()
                Text(item.start, format: .dateTime.month().day().year()).font(.caption).foregroundStyle(.secondary)
            }
            Text("\(item.sets) sets  ·  " + item.blocks.map(\.move.name).joined(separator: ", "))
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
        }.padding(.vertical, 5)
    }
}

struct Hero: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let recent = store.book.history.filter { $0.start >= start && $0.start <= Date() }
        let draft = store.book.draft
        let period = store.book.settings.schedule?.last
        let due = period?.calendar.startOfDay(for: Date())
        let scheduled = period?.slots(through: Date(), history: store.book.history)
            .first(where: { $0.due == due && $0.completed == nil })?.template
        VStack(alignment: .leading, spacing: 18) {
            Text("LAST 7 DAYS").font(.caption.bold()).tracking(2).foregroundStyle(Color.foam)
            HStack(alignment: .firstTextBaseline) {
                Text("\(recent.count)").font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("sessions")
                Text(" / ").foregroundStyle(Color.foam)
                Text("\(recent.reduce(0) { $0 + $1.sets })").font(.title.bold())
                Text("sets")
            }.monospacedDigit()
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let date = calendar.date(byAdding: .day, value: i, to: start) ?? today
                    let trained = recent.contains { calendar.isDate($0.start, inSameDayAs: date) }
                    VStack {
                        Text(date, format: .dateTime.weekday(.abbreviated)).font(.caption2)
                        Capsule().fill(trained ? Color.foam : Color.white.opacity(0.19)).frame(height: 5)
                        if trained { Image(systemName: "checkmark").font(.caption2) }
                        else { Text("–").font(.caption2) }
                    }.accessibilityElement(children: .combine)
                        .accessibilityValue(trained ? "Trained" : "No session")
                }
            }
            if let draft { Text("In progress · \(draft.title)") }
            else if period != nil { Text(scheduled?.title ?? "No remaining workout today") }
            Button {
                store.start(scheduled?.repeatable ?? Session())
            } label: {
                HStack {
                    Text(draft == nil ? "Start workout" : "Resume workout")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .font(.headline).foregroundStyle(Color.pine).padding()
                .background(Color.foam, in: RoundedRectangle(cornerRadius: 15))
            }.buttonStyle(.plain)
        }
        .padding(22).foregroundStyle(.white)
        .background(alignment: .topTrailing) {
            ZStack {
                Color.pine
                ForEach(0..<5, id: \.self) { index in
                    Circle().stroke(Color.foam.opacity(0.12), lineWidth: 2)
                        .frame(width: CGFloat(90 + index * 25)).offset(x: 145, y: -125)
                }
            }
        }.clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

struct Train: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            if let draft = store.book.draft {
                Editor(initial: draft).id(draft.id)
            } else {
                List {
                    Section {
                        Button("Empty workout", systemImage: "plus.circle.fill") { store.start() }
                    }
                    if !store.book.settings.templates.isEmpty {
                        Section("Templates") {
                            ForEach(store.book.settings.templates) { template in
                                Button(template.title) { store.start(template.repeatable) }
                            }
                        }
                    }
                    Section("Repeat a session") {
                        ForEach(store.book.history.prefix(12)) { item in
                            Button { store.start(item.repeatable) } label: { SessionLine(item: item) }
                        }
                    }
                }.navigationTitle("Train")
            }
        }
    }
}
