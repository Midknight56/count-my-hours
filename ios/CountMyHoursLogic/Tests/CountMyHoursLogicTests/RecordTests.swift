@testable import CountMyHoursLogic
import Foundation
import Testing

struct RecordTests {
    @Test("sets the entry time once and exports it with the appended edit and delete history")
    func revisionsAndCSV() throws {
        let fixture: RecordFixture = try Fixtures.load(Fixtures.recordPath)
        let first = try Record.addShift(fixture.shift, enteredAt: fixture.enteredAt)
        let patchData = try JSONSerialization.data(withJSONObject: ["note": fixture.edit.note, "entered_at": fixture.edit.at])
        let patch = try JSONDecoder().decode(ShiftPatch.self, from: patchData)
        let edited = try Record.editShift(first, patch: patch, at: fixture.edit.at, revisionIDs: ["edit"])
        let struck = try Record.strikeShift(edited, at: fixture.strikeAt, id: "delete")

        #expect(first.revisions.isEmpty)
        #expect(edited.shift.enteredAt == fixture.enteredAt)
        #expect(struck.shift.enteredAt == fixture.enteredAt)
        #expect(struck.shift.input.struck)
        #expect(edited.revisions == Array(fixture.revisions.prefix(1)))
        #expect(struck.revisions == fixture.revisions)
        let expected = Data((fixture.csv.joined(separator: "\r\n") + "\r\n").utf8)
        #expect(try Record.buildCSV([struck], data: Fixtures.domain()) == expected)
    }

    @Test func theFourDigitCalendarLimitsAreThoseDays() {
        #expect(Time.firstEpochDay == DayRef.epochDay("1000-01-01"))
        #expect(Time.lastEpochDay == DayRef.epochDay("9999-12-31"))
    }
}
