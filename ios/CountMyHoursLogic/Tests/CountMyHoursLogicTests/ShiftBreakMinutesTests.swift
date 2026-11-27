import CountMyHoursLogic
import Testing

struct ShiftBreakMinutesTests {
    private let today = "2026-10-14"
    private let zone = "America/Halifax"

    private func check(_ line: String, start: String = "8am", end: String = "4pm",
                       breakQuote: String? = nil, minutes: Int = 30) throws -> [ProposedShift]? {
        let shift = ShiftAnswer.Item(dayRef: "today", start: "08:00", end: "16:00", breakMinutes: minutes,
                                     quotes: .init(start: start, end: end, breakMinutes: breakQuote))
        return try ShiftCheck.checkShiftLine(line, answer: .init(shifts: [shift]), today: today, zone: zone,
                                             deviceAnswer: true)
    }

    @Test func attachedMinutesInTheBreakQuote() throws {
        let shifts = try #require(try check("⏰ 8am ➡ 4pm 🍔 30m", breakQuote: "30m"))
        #expect(shifts.count == 1)
        #expect(shifts.first?.date == today)
        #expect(shifts.first?.start == "2026-10-14T08:00:00-03:00")
        #expect(shifts.first?.end == "2026-10-14T16:00:00-03:00")
        #expect(shifts.first?.unpaidBreakMinutes == 30)
    }

    @Test func attachedMinutesRequireAMatchingBreakQuote() throws {
        #expect(try check("8am to 4pm, 30m") == nil)
        #expect(try check("8am to 4pm, 30 m", breakQuote: "30 m") == nil)
        #expect(try check("8am to 4pm, 30m", breakQuote: "30m", minutes: 20) == nil)
    }

    @Test func attachedMinutesCannotBeAClockTime() throws {
        #expect(try check("8m to 4pm", start: "8m", minutes: 0) == nil)
        #expect(try check("8am to 4m", end: "4m", minutes: 0) == nil)
    }

    @Test(arguments: [("30 min", 30), ("half hour", 30), ("an hour lunch", 60)])
    func otherBreakWordingStillWorks(_ example: (quote: String, minutes: Int)) throws {
        #expect(try check("8am to 4pm, \(example.quote)", breakQuote: example.quote,
                          minutes: example.minutes)?.first?.unpaidBreakMinutes == example.minutes)
    }
}
