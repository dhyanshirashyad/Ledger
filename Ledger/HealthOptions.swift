import SwiftUI
import HealthKit

// Compiled in every configuration. Only builds signed for HealthKit expose the commands.
struct HealthOptions: View {
    @EnvironmentObject var store: Store
    @State private var health = HKHealthStore()
    @State private var status = ""
    @State private var busy = false
    @State private var selected: Session?
    @State private var pending: [Reading] = []
    static var enabled: Bool {
        #if LEDGER_HEALTH
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    var body: some View {
        List {
            if Self.enabled {
                Section {
                    Button("Preview last 90 days of body weight") { preview() }
                    if !pending.isEmpty {
                        Text("\(pending.count) new measurements")
                        Button("Import into journal") {
                            if store.change({ $0.settings.readings.append(contentsOf: pending) }) {
                                status = "Added \(pending.count) readings."
                                pending = []
                            }
                        }
                    }
                } footer: {
                    Text("Imported readings become part of Ledger backups. You can remove them from Progress. No automatic sync.")
                }
                if !status.isEmpty { Text(status) }
                Section {
                    ForEach(store.book.history) { session in
                        Button { selected = session } label: { SessionLine(item: session) }
                    }
                } header: { Text("Save a workout to Health") } footer: {
                    Text("Only the workout type and time interval are sent. Check for existing Iron or Watch workouts before saving. No automatic edits or deletion in Health.")
                }
            } else {
                Text("This build or device does not support Apple Health. All tracking remains available locally.")
            }
        }
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
        .navigationTitle("Apple Health")
        .alert("Save workout to Apple Health?", isPresented: Binding(get: { selected != nil }, set: { _ in selected = nil }),
               presenting: selected) { session in
            Button("Save") { send(session) }
            Button("Cancel", role: .cancel) {}
        } message: { session in Text(session.title + " · " + session.start.formatted()) }
    }

    private func preview() {
        guard let type = HKObjectType.quantityType(forIdentifier: .bodyMass) else { return }
        pending = []
        busy = true
        Task { @MainActor in
            do {
                try await health.requestAuthorization(toShare: [], read: [type])
                let from = Calendar.current.date(byAdding: .day, value: -90, to: Date())
                let predicate = HKQuery.predicateForSamples(withStart: from, end: Date(), options: .strictStartDate)
                let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                          sortDescriptors: nil) { _, samples, error in
                    let readings = (samples as? [HKQuantitySample] ?? []).map {
                        Reading(id: $0.uuid, date: $0.startDate, label: "Body weight",
                                value: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)), unit: "kg")
                    }
                    DispatchQueue.main.async {
                        busy = false
                        pending = readings.filter { reading in
                            !store.book.settings.readings.contains { existing in
                                existing.id == reading.id || (existing.date == reading.date &&
                                    existing.unit == reading.unit && existing.label == reading.label &&
                                    abs(existing.value - reading.value) < 0.0001)
                            }
                        }
                        status = error?.localizedDescription ?? (pending.isEmpty ? "No new accessible readings." : "")
                    }
                }
                health.execute(query)
            } catch { busy = false; status = error.localizedDescription }
        }
    }

    private func send(_ session: Session) {
        guard let end = session.end, end > session.start else { status = "Check workout times."; return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                try await health.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])
                let config = HKWorkoutConfiguration()
                config.activityType = .traditionalStrengthTraining
                let builder = HKWorkoutBuilder(healthStore: health, configuration: config, device: nil)
                try await builder.beginCollection(at: session.start)
                try await builder.addMetadata([HKMetadataKeySyncIdentifier: "Ledger." + session.id.uuidString,
                                               HKMetadataKeySyncVersion: 1])
                try await builder.endCollection(at: end)
                _ = try await builder.finishWorkout()
                status = "Sent workout to Health. Repeated exports use the same Health sync identifier."
            } catch { status = error.localizedDescription }
        }
    }
}
