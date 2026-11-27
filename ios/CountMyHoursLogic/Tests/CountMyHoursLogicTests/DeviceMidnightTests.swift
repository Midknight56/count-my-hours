import CountMyHoursLogic
import Foundation
import Testing

struct DeviceMidnightTests {
    // The phone's own answer for "from noon to midnight on friday" (phone bank cmh-shift-07).
    @Test func deviceShiftEndingAt2400EndsAtTheNextMidnight() throws {
        let raw = """
        {"shifts": [{"day_ref": "friday", "start": "12:00", "end": "24:00", "break_min": 0,
                     "quotes": {"start": "noon", "end": "midnight"}}]}
        """
        let answer = try JSONDecoder().decode(ShiftAnswer.self, from: Data(raw.utf8))
        let rows = try ShiftCheck.checkShiftLine("from noon to midnight on friday", answer: answer,
                                                 today: "2026-10-14", zone: "America/Halifax", deviceAnswer: true)
        #expect(rows?.map { "\($0.date) \($0.start) \($0.end) \($0.unpaidBreakMinutes)" }
                == ["2026-10-09 2026-10-09T12:00:00-03:00 2026-10-10T00:00:00-03:00 0"])
    }
}
