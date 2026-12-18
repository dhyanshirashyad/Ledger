import XCTest
import Foundation
@testable import LedgerCore

final class RegressionTests: XCTestCase {
    let date = Date(timeIntervalSince1970: 1_750_000_000)
    func make(_ move: Movement, _ rows: [Round]) -> Session {
        Session(start: date, end: date.addingTimeInterval(90), blocks: [Block(move: move, rows: rows)])
    }

    func testSingleDumbbellAndIncompleteSides() {
        var m = Movement(name: "Row", basis: .each, sides: true, muscles: ["Lats":1])
        let a = Effort(kg: 10, count: 8, done: true)
        let b = Effort(kg: 8, count: 8, done: true)
        let book = Journal(sessions: [make(m, [Round(first:a, right:b), Round(first:a, right:Effort())])])
        XCTAssertEqual(book.samples(for:m,metric:.volume,right:false).first?.value,160)
        XCTAssertEqual(book.samples(for:m,metric:.volume,right:true).first?.value,64)
        XCTAssertEqual(book.samples(for:m,metric:.gap,right:false).first?.value,-20)
        XCTAssertEqual(Volume.calculate(book.sessions, muscle:"Lats").weighted,1.5)
        m.sides = false
        let both = Journal(sessions:[make(m,[Round(first:a)])])
        XCTAssertEqual(both.samples(for:m,metric:.volume,right:false).first?.value,160)
    }

    func testMachineAndStraps() {
        var move = Movement(name: "Row", basis: .machine, muscles: ["Forearm flexors":0.5])
        move.setup = Equipment(machine:"A", straps:true, gripFactor:0.5)
        let session = make(move,[Round(first:Effort(kg:40,count:7,done:true))])
        move.setup?.machine = "B"
        XCTAssertTrue(Journal(sessions:[session]).samples(for:move, metric:.load,right:false).isEmpty)
        XCTAssertEqual(Volume.calculate([session],muscle:"Forearm flexors").weighted,0.25)
        XCTAssertEqual(move.asVariant.family,move.id)
    }

    func testTemplatePrefillPreservesLeftRightAndPrescription() {
        let m = Movement(name:"Row", basis:.limb, sides:true)
        let old = make(m,[Round(first:Effort(kg:15,count:8,rir:2,done:true),right:Effort(kg:17,count:6))])
        let template = make(m,[Round(first:Effort(count:10),right:Effort(),low:8,high:12)])
        let draft = Journal(sessions:[old]).prefilled(template.repeatable)
        let result = draft.blocks[0].rows[0]
        XCTAssertEqual(result.first, Effort(kg:15,count:10))
        XCTAssertEqual(result.right, Effort())
        XCTAssertEqual(result.high,12)
        XCTAssertFalse(result.logged)
    }

    func testStrapsKeepRawAttribution() {
        let m = Movement(name:"Wrist curl",muscles:["Forearm flexors":1],
                         setup:Equipment(straps:true,gripFactor:0.5))
        let row = Round(first:Effort(kg:3,count:12,done:true))
        let v = Volume.calculate([make(m,[row])],muscle:"Forearm flexors")
        XCTAssertEqual(v.direct,1)
        XCTAssertEqual(v.indirect,0)
        XCTAssertEqual(v.weighted,0.5)
    }

    func testAssistanceAndEffortFilters() {
        let move = Movement(name:"Dip", basis:.assisted)
        let rows = [Round(first:Effort(kg:20,count:8,done:true)),
                    Round(first:Effort(kg:10,count:8,rpe:8,rir:2,done:true))]
        let journal = Journal(sessions:[make(move,rows)])
        XCTAssertEqual(journal.samples(for:move,metric:.load,right:false).first?.value,10)
        XCTAssertTrue(journal.samples(for:move,metric:.load,right:false,maxRPE:7).isEmpty)
        XCTAssertTrue(journal.samples(for:move,metric:.load,right:false,minRIR:3).isEmpty)
        XCTAssertTrue(journal.samples(for:move,metric:.estimate,right:false).isEmpty)
    }

    func testRescheduledDaysAreNotDoubleCredited() throws {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier:"America/Los_Angeles"))
        let start = try XCTUnwrap(cal.date(from:DateComponents(year:2026,month:3,day:7)))
        let day2 = try XCTUnwrap(cal.date(byAdding:.day,value:1,to:start))
        let day3 = try XCTUnwrap(cal.date(byAdding:.day,value:2,to:start))
        let template = Session(routine:UUID())
        let rotation = Rotation(name:"Test",anchor:start,days:[template,template,nil])
        var period = PlanPeriod(snapshot:rotation,from:start,zone:cal.timeZone.identifier)
        period.exceptions = [ExceptionDay(date:start,movedTo:day2)]
        let actual = Session(start:day2,end:day2.addingTimeInterval(300),routine:template.routine)
        let slots = period.slots(through:day3,history:[actual])
        XCTAssertEqual(slots.count,2)
        XCTAssertEqual(slots.compactMap(\.completed).count,1)
        XCTAssertEqual(rotation.index(on:day3,calendar:cal),2)
        period.exceptions[0].movedTo = nil
        XCTAssertNil(period.slots(through:day3,history:[actual]).first?.due)
    }

    func testPeriodsPreserveOldPrescription() throws {
        var settings = Settings()
        var plan = Rotation(name:"A",anchor:date,days:[Session(routine:UUID()),nil])
        settings.activate(plan,at:date)
        plan.name = "B"
        settings.activate(plan,at:date.addingTimeInterval(86400*5))
        let data = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(Settings.self, from:data)
        let periods = try XCTUnwrap(restored.schedule)
        XCTAssertEqual(periods.map(\.snapshot.name),["A","B"])
        XCTAssertEqual(periods.first?.until,periods.last?.from)
    }
}
