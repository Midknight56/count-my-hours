import CountMyHoursLogic
import Testing

struct SlotsTests {
    @Test("refuses a digit in the proposed payroll note")
    func refusesDigit() throws {
        #expect(!Slots.checkNote(try Fixtures.pay().note.digits))
    }

    @Test("fills slots on the device and blocks export when one is empty")
    func fillsSlots() throws {
        let fixture = try Fixtures.pay().note
        #expect(Slots.checkNote(fixture.template))
        var incomplete = fixture.values
        incomplete["GAP_MONEY"] = ""
        #expect(Slots.fillNote(fixture.template, values: incomplete) == nil)
        #expect(Slots.fillNote(fixture.template, values: fixture.values) == fixture.filled)
    }
}
