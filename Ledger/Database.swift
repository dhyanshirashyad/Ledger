import CoreData
import SwiftUI
import CryptoKit

struct Archive: Codable {
    let schema: Int
    let payload: Data
    let checksum: String
    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func pack(_ journal: Journal) throws -> Data {
        try journal.validate()
        let data = try JSONEncoder().encode(journal)
        return try JSONEncoder().encode(Archive(schema: 1, payload: data, checksum: hash(data)))
    }
    func unpack() throws -> Journal {
        guard schema == 1, Self.hash(payload) == checksum else { throw LedgerError("Unknown or damaged backup.") }
        let book = try JSONDecoder().decode(Journal.self, from: payload)
        try book.validate()
        return book
    }
}

// One SQLite transaction covers the exercise catalog, plans, drafts and completed sets.
final class Database {
    private static let model = Bundle.main.url(forResource: "Ledger", withExtension: "momd")
        .flatMap { NSManagedObjectModel(contentsOf: $0) }
    private let container: NSPersistentContainer
    private var context: NSManagedObjectContext { container.viewContext }
    private let directory: URL
    private var stored: [UUID: Workout] = [:]
    private var preferences: NSManagedObject?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let model = Self.model else { throw LedgerError("The Ledger data model could not be loaded.") }
        container = NSPersistentContainer(name: "Ledger", managedObjectModel: model)
        let location = NSPersistentStoreDescription(url: directory.appendingPathComponent("Ledger.sqlite"))
        location.shouldAddStoreAsynchronously = false
        location.shouldMigrateStoreAutomatically = false
        location.setOption(FileProtectionType.complete as NSObject, forKey: NSPersistentStoreFileProtectionKey)
        container.persistentStoreDescriptions = [location]
        var failure: Error?
        container.loadPersistentStores { _, error in failure = error }
        if let failure { throw failure }
    }

    func read() throws -> Journal {
        let prefs = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "LedgerPreferences"))
        let workouts = try context.fetch(NSFetchRequest<Workout>(entityName: "Workout"))
        var journal = Journal()
        stored.removeAll()
        preferences = prefs.first
        if let preferences {
            guard prefs.count == 1, let data = preferences.value(forKey: "payload") as? Data else {
                throw LedgerError("Invalid catalog.")
            }
            journal.settings = try decoder.decode(Settings.self, from: data)
        } else if !workouts.isEmpty { throw LedgerError("Missing catalog.") }
        for w in workouts {
            guard let id = w.uuid, let date = w.start, w.isCurrentWorkout == (w.end == nil) else {
                throw LedgerError("Incomplete workout record.")
            }
            stored[id] = w
            var session = Session(id: id, title: w.title ?? "", start: date, end: w.end, note: w.comment ?? "",
                                  routine: w.routineID, restUntil: w.restUntil)
            for object in w.workoutExercises?.array ?? [] {
                guard let x = object as? WorkoutExercise, let key = x.uuid, let data = x.snapshot else {
                    throw LedgerError("Missing exercise snapshot.")
                }
                let move = try decoder.decode(Movement.self, from: data)
                var block = Block(id: key, move: move, rows: [], note: x.comment ?? "", superset: x.superset ?? "")
                for child in x.workoutSets?.array ?? [] {
                    guard let s = child as? WorkoutSet, let sid = s.uuid else { throw LedgerError("Missing set.") }
                    let e = Effort(kg: s.weight?.doubleValue, count: s.repetitions?.intValue,
                                   rpe: s.rpe == 0 ? nil : s.rpe, rir: s.reserve?.doubleValue, done: s.isCompleted)
                    let right = try s.rightResult.map { try decoder.decode(Effort.self, from: $0) }
                    block.rows.append(Round(id: sid, first: e, right: right, kind: s.tag ?? "Working",
                                            note: s.comment ?? "", low: s.minTargetRepetitions?.intValue,
                                            high: s.maxTargetRepetitions?.intValue,
                                            leftTarget: s.leftTarget?.intValue, rightTarget: s.rightTarget?.intValue))
                }
                session.blocks.append(block)
            }
            journal.sessions.append(session)
        }
        try journal.validate()
        return journal
    }

    func save(_ next: Journal, from old: Journal) throws {
        try next.validate()
        let before = Dictionary(uniqueKeysWithValues: old.sessions.map { ($0.id, $0) })
        let ids = Set(next.sessions.map(\.id))
        var updated = stored
        do {
            let prefs = preferences ?? NSEntityDescription.insertNewObject(forEntityName: "LedgerPreferences", into: context)
            if preferences == nil || old.settings != next.settings {
                prefs.setValue(try encoder.encode(next.settings), forKey: "payload")
            }
            for (id, item) in stored where !ids.contains(id) {
                context.delete(item)
                updated.removeValue(forKey: id)
            }
            for item in next.sessions where before[item.id] != item {
                let w = stored[item.id] ?? Workout.create(context: context)
                updated[item.id] = w
                w.uuid = item.id
                w.title = item.title
                w.comment = item.note
                w.start = item.start
                w.end = item.end
                w.isCurrentWorkout = item.end == nil
                w.routineID = item.routine
                w.restUntil = item.restUntil
                for case let previous as WorkoutExercise in w.workoutExercises?.array ?? [] { context.delete(previous) }
                let exercises = try item.blocks.map { block -> WorkoutExercise in
                    let x = WorkoutExercise.create(context: context)
                    x.uuid = block.id
                    x.exerciseUuid = block.move.id
                    x.snapshot = try encoder.encode(block.move)
                    x.comment = block.note
                    x.superset = block.superset
                    let sets = try block.rows.map { row -> WorkoutSet in
                        let s = WorkoutSet.create(context: context)
                        s.uuid = row.id
                        s.weight = row.first.kg.map { NSNumber(value: $0) }
                        s.repetitions = row.first.count.map { NSNumber(value: $0) }
                        s.rpe = row.first.rpe ?? 0
                        s.reserve = row.first.rir.map { NSNumber(value: $0) }
                        s.isCompleted = row.first.done
                        s.rightResult = try row.right.map { try encoder.encode($0) }
                        s.leftTarget = row.leftTarget.map { NSNumber(value: $0) }
                        s.rightTarget = row.rightTarget.map { NSNumber(value: $0) }
                        s.minTargetRepetitions = row.low.map { NSNumber(value: $0) }
                        s.maxTargetRepetitions = row.high.map { NSNumber(value: $0) }
                        s.comment = row.note
                        s.tag = row.kind
                        return s
                    }
                    x.workoutSets = NSOrderedSet(array: sets)
                    return x
                }
                w.workoutExercises = NSOrderedSet(array: exercises)
            }
            try context.save()
            preferences = prefs
            stored = updated
        } catch {
            context.rollback()
            throw error
        }
    }

    var recoveryURL: URL { directory.appendingPathComponent("BeforeTransfer.json") }
    func verifyTransfer(_ next: Journal) throws {
        context.reset()
        var actual = try read()
        var expected = next
        expected.sessions.sort { $0.id.uuidString < $1.id.uuidString }
        actual.sessions.sort { $0.id.uuidString < $1.id.uuidString }
        guard actual == expected else { throw LedgerError("Saved journal did not match the preview.") }
    }

    func checkpoint(_ old: Journal) throws {
        let data = try Archive.pack(old)
        try data.write(to: recoveryURL, options: [.atomic, .completeFileProtection])
        let archive = try decoder.decode(Archive.self, from: Data(contentsOf: recoveryURL))
        guard try archive.unpack() == old else { throw LedgerError("Checkpoint verification failed.") }
    }
}

final class Store: ObservableObject {
    @Published private(set) var book = Journal()
    @Published var error: String?
    @Published var blocked: String?
    @Published var tab = 0
    @Published private(set) var alerts = UserDefaults.standard.bool(forKey: "LocalRestAlerts")
    func setAlerts(_ enabled: Bool) {
        alerts = enabled
        UserDefaults.standard.set(enabled, forKey: "LocalRestAlerts")
        RestAlerts.schedule(enabled ? book.draft?.restUntil : nil)
    }
    private var database: Database?
    var recovery: URL? { database?.recoveryURL }
    var unit: WeightUnit { book.settings.pounds ? .imperial : .metric }
    var symbol: String { book.settings.pounds ? "lb" : "kg" }
    func display(_ kg: Double) -> Double { WeightUnit.convert(weight: kg, from: .metric, to: unit) }
    func kg(_ value: Double) -> Double { WeightUnit.convert(weight: value, from: unit, to: .metric) }
    init() { open() }
    func open() {
        do {
            let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true)
            let db = try Database(directory: directory)
            book = try db.read()
            database = db
            blocked = nil
        } catch { blocked = error.localizedDescription }
    }
    @discardableResult
    func change(checkpoint: Bool = false, _ action: (inout Journal) -> Void) -> Bool {
        guard let database else { return false }
        do {
            var next = book
            action(&next)
            if checkpoint { try database.checkpoint(book) }
            try database.save(next, from: book)
            if checkpoint {
                do {
                    try database.verifyTransfer(next)
                } catch {
                    do {
                        let persisted = try database.read()
                        try database.save(book, from: persisted)
                        try database.verifyTransfer(book)
                    } catch {
                        blocked = "Could not verify data or roll back automatically. The pre-transfer checkpoint is retained. \(error.localizedDescription)"
                        return false
                    }
                    throw LedgerError("Verification failed. Your previous journal was restored.")
                }
            }
            if alerts && book.draft?.restUntil != next.draft?.restUntil {
                RestAlerts.schedule(next.draft?.restUntil)
            }
            book = next
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
    func start(_ session: Session = Session()) {
        if book.draft == nil && !change({ $0.sessions.append(session) }) { return }
        tab = 1
    }
}
