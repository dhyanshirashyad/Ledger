import XCTest
import SwiftUI
import UIKit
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

    @MainActor
    func testReorderAndDeletePreservePairedResults() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let a = Movement(name:"Curl", basis:.limb, sides:true, setup:Equipment(machine:"A"))
        let b = Movement(name:"Press")
        let left = Effort(kg:14,count:8,rpe:8,rir:2,done:true)
        let right = Effort(kg:12,count:6,rir:1,done:true)
        let paired = Round(first:left, right:right, low:6, high:9, leftTarget:9, rightTarget:7)
        let partial = Round(first:Effort(),right:right)
        var session = Session(blocks:[Block(move:a,rows:[paired,partial],note:"Tempo",superset:"A"),
                                      Block(move:b,rows:[Round(first:left)])])
        do {
            let store = Store(directory: root)
            XCTAssertNil(store.blocked)
            XCTAssertTrue(store.change { $0.sessions = [session] })
            session.blocks.reverse()
            session.blocks[1].rows.reverse()
            session.end = Date()
            XCTAssertTrue(store.change { $0.sessions[0] = session })
            store.open()
            XCTAssertEqual(store.book.history,[session])
            session.blocks.removeFirst()
            XCTAssertTrue(store.change { $0.sessions[0] = session })
        }
        let reopened = try Database(directory:root)
        XCTAssertEqual(try reopened.read().history,[session])
    }

    @MainActor
    func testInvalidReplacementLeavesReadableJournalAndPriorCheckpoint() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Store(directory:root)
        store.start()
        let prior = store.book
        _ = try XCTUnwrap(prior.draft)
        XCTAssertTrue(store.change(checkpoint:true) { $0.sessions[0].title = "After checkpoint" })
        let original = store.book
        XCTAssertNotNil(original.draft)
        XCTAssertFalse(store.change(checkpoint:true) { $0.sessions.append(Session()) })
        XCTAssertNotNil(store.error)
        XCTAssertEqual(store.book,original)
        store.open()
        XCTAssertNil(store.blocked)
        XCTAssertEqual(store.book,original)
        let path = try XCTUnwrap(store.recovery)
        let recovered = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:path)).unpack()
        XCTAssertEqual(recovered,prior)
    }

    @MainActor
    func testRootScreensLoadWithHistoryAndPartialDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Store(directory:root)
        let movement = Movement(name:"Row",basis:.limb,sides:true)
        let row = Round(first:Effort(kg:12,count:8,done:true),right:Effort())
        let history = Session(start:Date().addingTimeInterval(-600),end:Date(),
                              blocks:[Block(move:movement,rows:[row])])
        XCTAssertTrue(store.change { $0.sessions = [history] })
        store.start(history.repeatable)
        XCTAssertNil(store.blocked)
        guard store.book.sessions.count == 2 else { return XCTFail("Expected a saved session and draft") }
        XCTAssertTrue(store.change { $0.sessions[1].blocks[0].rows[0].first.done = true })
        let screens = [AnyView(Home()),AnyView(Train()),AnyView(Plans()),AnyView(Insights()),AnyView(ProgressLog())]
        for screen in screens {
            let host = UIHostingController(rootView:screen.environmentObject(store))
            host.loadViewIfNeeded()
            host.view.frame = CGRect(x:0,y:0,width:375,height:812)
            host.view.layoutIfNeeded()
            XCTAssertTrue(host.isViewLoaded)
        }
    }
}
