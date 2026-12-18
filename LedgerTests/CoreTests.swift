import Foundation
import XCTest
@testable import LedgerCore

final class CoreTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1700000000)
    let curl = Movement(name: "Curl", basis: .limb, sides: true, muscles: ["Biceps":1])
    let lift = Movement(name: "Press", muscles: ["Mid chest":1, "Upper chest":1, "Triceps":0.5])
    func set(_ kg: Double = 90, _ reps: Int = 7) -> Effort {
        Effort(kg: kg, count: reps, done: true)
    }
    func session(_ move: Movement, _ rows: [Round], _ day: Int = 0) -> Session {
        let date = start.addingTimeInterval(Double(day) * 86400)
        return Session(start: date, end: date.addingTimeInterval(60), blocks: [Block(move: move, rows: rows)])
    }
    func testIncompleteSidesAndBackupRoundTrip() throws {
        let rows = [Round(first: set(10,8), right: set(10,8)), Round(first: set(10,8), right: set(10,8)),
                    Round(first: set(10,8), right: Effort())]
        let item = session(curl, rows)
        let book = Journal(sessions: [item])
        try book.validate()
        XCTAssertEqual(Volume.calculate([item], muscle: "Biceps").direct, 2.5)
        let left = book.samples(for: curl, metric: .volume, right: false)
        let right = book.samples(for: curl, metric: .volume, right: true)
        XCTAssertEqual(left.first?.value, 240)
        XCTAssertEqual(right.first?.value, 160)
        let data = try JSONEncoder().encode(book)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: data), book)
        XCTAssertFalse(item.repeatable.blocks[0].rows[0].logged)
    }
    func testDraftRecoveryAndValidation() throws {
        var draft = session(curl, [Round(first: set(), right: Effort())])
        draft.end = nil
        draft.restUntil = start
        let data = try JSONEncoder().encode(Journal(sessions: [draft]))
        let loaded = try JSONDecoder().decode(Journal.self, from: data)
        XCTAssertEqual(loaded.draft, draft)
        XCTAssertThrowsError(try Journal(sessions: [draft,Session()]).validate())
        draft.blocks[0].rows[0].right = nil
        XCTAssertThrowsError(try Journal(sessions: [draft]).validate())
    }
    func testAttributionAndCalendar() {
        let work = session(lift, (0..<6).map { _ in Round(first: set()) } + [Round(first: set(), kind: "Warm-up")])
        XCTAssertEqual(Volume.calculate([work], muscle: "Chest").weighted, 6)
        XCTAssertEqual(Volume.calculate([work], muscle: "Triceps").weighted, 3)
        XCTAssertEqual(Volume.calculate([work,work], muscle: "Triceps").days, 1)
        let plan = Rotation(name: "5", anchor: start, days: [work,nil,work,nil,nil])
        XCTAssertEqual(plan.weekly(10), 14)
        XCTAssertEqual(plan.weekly(2), 2.8)
        XCTAssertEqual(plan.index(on: start), 0)
        XCTAssertEqual(plan.index(on: start.addingTimeInterval(-86400)), 4)
    }
    func testRecordsRecomputeAfterEdit() {
        var book = Journal(sessions: [session(lift,[Round(first: set())]),session(lift,[Round(first: set(92))],1)])
        XCTAssertEqual(book.samples(for: lift, metric: .estimate, right: false).first?.value, 108)
        XCTAssertEqual(book.samples(for: lift, metric: .load, right: false).map(\.record), [false,true])
        book.sessions[0].blocks[0].rows[0].first.kg = 92
        XCTAssertFalse(book.samples(for: lift, metric: .load, right: false)[1].record)
        book.sessions[0].blocks[0].move.variant = "Another machine"
        XCTAssertEqual(book.samples(for: lift, metric: .load, right: false).count, 1)
    }
    func testBodyMassAndMissingData() {
        let pull = Movement(name: "Pull", basis: .added)
        var book = Journal(sessions: [session(pull, [Round(first: set(20,1))])])
        XCTAssertTrue(book.samples(for: pull, metric: .relative, right: false).isEmpty)
        book.settings.readings.append(Reading(date: start, label: "Body weight", value: 80, unit: "kg"))
        XCTAssertEqual(book.samples(for: pull, metric: .relative, right: false).first?.value, 1.25)
        XCTAssertEqual(book.samples(for: pull, metric: .estimate, right: false).first?.value, 100)
    }
    func testDoubleProgressionRequiresEverySideResult() {
        let rule = DoubleProgression(target: 7, increment: 2.5, sessions: 2)
        let pair = Round(first: set(), right: set())
        let history = [session(curl,[pair],1),session(curl,[Round(first: set(),right: Effort())])]
        XCTAssertEqual(rule.next(in: history, movement: curl, right: false), 92.5)
        XCTAssertNil(rule.next(in: history, movement: curl, right: true))
    }
    func fixture(_ path: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("IronTests").appendingPathComponent(path))
    }
    func testIronVersionsAndOverlap() throws {
        for (version, count, sets) in [(1,209,3260),(2,246,3897),(3,246,3897)] {
            let bytes = try fixture("iron_backups/v\(version).ironbackup")
            let first = try ImportPreview(data: bytes, fingerprint: "a", current: Journal())
            XCTAssertEqual(first.added, count)
            XCTAssertEqual(first.sets, sets)
            XCTAssertTrue(try ImportPreview(data: bytes, fingerprint: "a", current: first.result).repeated)
            let overlap = try ImportPreview(data: bytes, fingerprint: "b", current: first.result)
            XCTAssertEqual(overlap.added, 0)
            if version == 2 {
                let v3 = try fixture("iron_backups/v3.ironbackup")
                let merged = try ImportPreview(data: v3, fingerprint: "c", current: first.result)
                XCTAssertEqual(merged.result.history.count, 246)
                XCTAssertEqual(merged.templates, 2)
            }
        }
    }
    func testIronJSONAndInvalidDates() throws {
        let good = try ImportPreview(data: fixture("workout_data.json"), fingerprint:"ok", current: Journal())
        XCTAssertEqual(good.sets, 3182)
        let bad = try fixture("workout_data_start_end_missing.json")
        XCTAssertThrowsError(try ImportPreview(data: bad, fingerprint:"bad", current: good.result))
    }
    func testFullArchiveReimportAndCorruption() throws {
        XCTAssertEqual(try Archive.hash(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let source = try fixture("iron_backups/v3.ironbackup")
        let fingerprint = try Archive.hash(source)
        var book = try ImportPreview(data: source, fingerprint: fingerprint, current: Journal()).result
        var draft = session(curl, [Round(first:set(),right:Effort(),leftTarget:8,rightTarget:9)])
        draft.end = nil
        book.sessions.append(draft)
        let encoded = try Archive.pack(book)
        let archive = try JSONDecoder().decode(Archive.self, from: encoded)
        let restored = try archive.unpack()
        XCTAssertEqual(restored, book)
        XCTAssertTrue(try ImportPreview(data:source, fingerprint:fingerprint, current:restored).repeated)
        let damaged = Archive(schema:1,payload:archive.payload.dropLast(),checksum:archive.checksum)
        XCTAssertThrowsError(try damaged.unpack())
        XCTAssertThrowsError(try Archive(schema:2,payload:archive.payload,checksum:archive.checksum).unpack())
    }
}
