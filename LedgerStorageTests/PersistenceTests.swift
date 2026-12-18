import XCTest
@testable import Ledger

final class PersistenceTests: XCTestCase {
    @MainActor
    func testResumeFinishAndRestore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let movement = Movement(name: "Cable curl", basis: .machine, sides: true)
        let set = Round(first: Effort(kg: 12.5, count: 8, rpe: 8.5, rir: 1, done: true),
                        right: Effort(kg: 10, count: 7), note: "Partial")
        let draft = Session(blocks: [Block(move: movement, rows: [set])], restUntil: Date())
        let original = Journal(sessions: [draft])
        do {
            let db = try Database(directory: root)
            try db.save(original, from: db.read())
            try db.checkpoint(original)
        }
        let reopened = try Database(directory: root)
        let loaded = try reopened.read()
        XCTAssertEqual(loaded, original)
        var finished = loaded
        finished.sessions[0].end = Date()
        finished.sessions[0].restUntil = nil
        try reopened.save(finished, from: loaded)
        try reopened.verifyTransfer(finished)
        XCTAssertEqual(try reopened.read(), finished)
        var invalid = finished
        invalid.sessions.append(draft)
        XCTAssertThrowsError(try reopened.save(invalid, from: finished))
        XCTAssertEqual(try reopened.read(), finished)
        let file = try Data(contentsOf: reopened.recoveryURL)
        let recovered = try JSONDecoder().decode(Archive.self, from: file).unpack()
        try reopened.save(recovered, from: finished)
        XCTAssertEqual(try reopened.read(), original)
    }

    @MainActor
    func testImportedHistorySurvivesReplacementAndReopen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let data = Data("""
        [{"title":"Day 1","start":"2025-03-08T20:00:00Z","end":"2025-03-08T20:45:00Z",
          "exercises":[{"exerciseName":"Press","sets":[{"repetitions":8,"weight":72.5,"rpe":8.5},
          {"repetitions":0,"weight":75,"tag":"failure"}]}]},
         {"title":"Day 2","start":"2025-03-09T20:00:00Z","end":"2025-03-09T20:31:00Z",
          "exercises":[{"exerciseName":"Row","sets":[{"repetitions":10,"weight":15,"comment":"Slow"}]}]}]
        """.utf8)
        let empty = Journal()
        let preview = try ImportPreview(data:data, fingerprint:Archive.hash(data), current:empty)
        do {
            let db = try Database(directory: root)
            try db.save(preview.result, from: db.read())
            try db.verifyTransfer(preview.result)
            let saved = try Archive.pack(preview.result)
            try db.save(empty, from: preview.result)
            try db.verifyTransfer(empty)
            let recovered = try JSONDecoder().decode(Archive.self, from:saved).unpack()
            try db.save(recovered, from: empty)
        }
        let reopened = try Database(directory:root)
        let book = try reopened.read()
        XCTAssertEqual(book.history,preview.result.history)
        XCTAssertEqual(try ImportPreview(data:data, fingerprint:"reformatted", current:book).added,0)
    }

    func testDamagedArchiveRejected() throws {
        let bytes = try Archive.pack(Journal())
        let decoded = try JSONDecoder().decode(Archive.self, from: bytes)
        let broken = Archive(schema: 1, payload: Data(), checksum: decoded.checksum)
        XCTAssertThrowsError(try broken.unpack())
    }

    func testUnits() {
        let kg = WeightUnit.convert(weight: 100, from: .imperial, to: .metric)
        XCTAssertEqual(kg, 45.359237, accuracy: 0.0001)
        XCTAssertEqual(WeightUnit.convert(weight: kg, from: .metric, to: .imperial), 100, accuracy: 0.0001)
    }
}
