import Foundation
import XCTest
@testable import LedgerCore

final class ReadinessTests: XCTestCase {
    private let press = Movement(name: "Press", basis: .bar, muscles: ["Upper chest":1, "Mid chest":0.5])
    private let start = Date(timeIntervalSince1970: 1700000000)

    private func workout(_ mass: Double, day: Int = 0, reps: Int = 6,
                         kind: String = "Working", rpe: Double? = nil) -> Session {
        let date = start.addingTimeInterval(Double(day) * 86400)
        let result = Effort(kg: mass, count: reps, rpe: rpe, done: true)
        return Session(start: date, end: date.addingTimeInterval(120),
                       blocks: [Block(move: press, rows: [Round(first: result, kind: kind)])])
    }

    func testFiltersCannotCreateLifetimeRecords() {
        let book = Journal(sessions: [
            workout(60,day:0,rpe:7), workout(100,day:1,kind:"Top",rpe:10),
            workout(80,day:2,rpe:8), workout(101,day:3,rpe:8)
        ])
        for samples in [book.samples(for:press,metric:.load,right:false,kind:"Working"),
                        book.samples(for:press,metric:.load,right:false,maxRPE:8)] {
            XCTAssertEqual(samples.map(\.record), [false,false,true])
        }
    }

    func testMissingOrderAndRoundingDoNotCreatePRs() {
        let sameTime = Journal(sessions:[workout(40), workout(50)])
        XCTAssertFalse(sameTime.samples(for:press,metric:.load,right:false).contains { $0.record })
        let rounding = Journal(sessions:[workout(40), workout(40.00000001,day:1)])
        XCTAssertEqual(rounding.samples(for:press,metric:.load,right:false).last?.record,false)
    }

    func testWarmUpAndUnsupportedRepRange() {
        let book = Journal(sessions:[workout(60,reps:1), workout(100,day:1,kind:"Warm-up"),
                                     workout(80,day:2,reps:11), workout(50,day:3,reps:37)])
        XCTAssertEqual(book.samples(for:press,metric:.estimate,right:false).map(\.value),[60])
        XCTAssertEqual(Volume.calculate(book.history,muscle:"Chest").weighted,3)
    }

    func testWeightPreviewRejectsDuplicatesAndBadValues() {
        let entry = Reading(date:start,label:"Body weight",value:83,unit:"kg")
        var book = Journal()
        book.settings.readings = [entry]
        let next = Reading(date:start.addingTimeInterval(60),label:"Body weight",value:83,unit:"kg")
        var sameTime = next
        sameTime.id = UUID()
        var invalid = next
        invalid.id = UUID()
        invalid.value = .nan
        XCTAssertEqual(book.newWeightReadings([entry,next,next,sameTime,invalid]),[next])
        XCTAssertNil(book.bodyMass(on:start.addingTimeInterval(-1)))
        XCTAssertNil(book.bodyMass(on:start.addingTimeInterval(9*86400)))
    }

    func testRotationWeeklyNormalizationUsesRestAndPartialPairs() {
        var move = press
        move.sides = true
        let row = Round(first:Effort(kg:8,count:7,done:true),right:Effort())
        let block = Block(move:move,rows:(1...5).map { _ in row.copy })
        let template = Session(blocks:[block])
        let plan = Rotation(name:"5 day",days:[template,nil,template,nil,nil])
        let planned = Volume.calculate(plan.days.compactMap { $0 },muscle:"Chest",planned:true)
        XCTAssertEqual(plan.weekly(planned.direct),14)
        XCTAssertEqual(plan.weekly(Double(planned.days)),2.8)
        let result = Session(blocks:[Block(move:move,rows:[row])])
        XCTAssertEqual(Volume.calculate([result],muscle:"Chest").weighted,0.5)
    }

    func testPhoneTrialSurvivesDraftAndFinishedBackup() throws {
        let row = try XCTUnwrap(Movement.starters.first { $0.name == "Dumbbell row" })
        let logged = Effort(kg:10, count:8, done:true)
        let pair = Round(first:logged, right:logged)
        let partial = Round(first:logged, right:logged.pending, note:"Left only")
        let block = Block(move:row, rows:[pair, Round(first:logged, right:logged), partial])
        let draft = Session(start:start, blocks:[block])
        func restore(_ journal: Journal) throws -> Journal {
            try JSONDecoder().decode(Archive.self, from:Archive.pack(journal)).unpack()
        }
        var book = try restore(Journal(sessions:[draft]))
        XCTAssertEqual(book.draft, draft)
        XCTAssertTrue(book.history.isEmpty)
        book.sessions[0].end = start.addingTimeInterval(300)
        let saved = try restore(book)
        XCTAssertEqual(saved.history.first?.blocks.first?.rows.last,partial)
        XCTAssertEqual(saved.samples(for:row,metric:.volume,right:false).map(\.value),[240])
        XCTAssertEqual(saved.samples(for:row,metric:.volume,right:true).map(\.value),[160])
        XCTAssertEqual(Volume.calculate(saved.history,muscle:"Lats").weighted,2.5)
        XCTAssertEqual(Volume.calculate(saved.history,muscle:"Biceps").weighted,1.25)
    }

    func testLegacyImportAfterLocalDateEditAndArchiveRoundTrip() throws {
        let bytes = Data("""
        [{"title":"Legacy","start":"2021-01-01T10:00:00Z","end":"2021-01-01T10:45:00Z",
          "exercises":[{"exerciseName":"Press","sets":[{"weight":5,"repetitions":5},
          {"weight":5,"repetitions":5}]}]}]
        """.utf8)
        var local = try ImportPreview(data:bytes,fingerprint:"first",current:Journal()).result
        local.sessions[0].start.addTimeInterval(30)
        local.sessions[0].note = "Local edit"
        let archive = try JSONDecoder().decode(Archive.self,from:Archive.pack(local))
        let reimport = try ImportPreview(data:bytes,fingerprint:"second",current:archive.unpack())
        XCTAssertEqual(reimport.overlaps.count,1)
        XCTAssertEqual(reimport.result.sessions,local.sessions)
        XCTAssertEqual(reimport.result.sessions.first?.sets,2)
    }

    func testUnsupportedAndDuplicateSourceFailWithoutMutatingJournal() throws {
        let book = Journal(sessions:[workout(70)])
        let original = try Archive.pack(book)
        let item = #"{"uuid":"48e41ac8-c9c2-4516-8afb-ae6837f36338","start":"2024-03-01T00:00:00Z","end":"2024-03-01T01:00:00Z"}"#
        for raw in ["[\(item),\(item)]", #"{"version":4,"customExercises":[],"workouts":[]}"#, "[{}]", "{"] {
            XCTAssertThrowsError(try ImportPreview(data:Data(raw.utf8), fingerprint:"new",current:book))
        }
        XCTAssertEqual(book,try JSONDecoder().decode(Archive.self,from:original).unpack())
    }

    func testBrokenPrescriptionAndNestedIDsCannotBeBackedUp() {
        var item = workout(80)
        item.blocks[0].rows[0].low = 12
        item.blocks[0].rows[0].high = 6
        XCTAssertThrowsError(try Archive.pack(Journal(sessions:[item])))
        item.blocks[0].rows[0].low = 5
        let repeated = item.blocks[0].rows[0]
        item.blocks[0].rows.append(repeated)
        XCTAssertThrowsError(try Archive.pack(Journal(sessions:[item])))
    }
}
