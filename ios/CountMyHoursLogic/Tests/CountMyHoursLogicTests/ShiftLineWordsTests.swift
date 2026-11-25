import CountMyHoursLogic
import Testing

struct ShiftLineWordsTests {
    @Test func readsTuesdayShift() throws {
        let line = "Tuesday I worked from eight in the morning until quarter to five in the afternoon, forty five minute lunch"
        let rows = try check(line, "Tuesday", "08:00", "16:45", 45,
                             "eight in the morning", "quarter to five in the afternoon", "forty five minute lunch")
        #expect(only(rows) == "08:00-16:45/45")
    }

    @Test func readsHalfPast() throws {
        let rows = try check("Today half past eight to five", "today", "08:30", "17:00", 0, "half past eight", "five")
        #expect(only(rows) == "08:30-17:00/0")
    }

    @Test func readsQuarterPast() throws {
        let rows = try check("Today quarter past seven to three in the afternoon", "today", "07:15", "15:00", 0,
                             "quarter past seven", "three in the afternoon")
        #expect(only(rows) == "07:15-15:00/0")
    }

    @Test func readsOClockAndSpokenMinutes() throws {
        let rows = try check("Today ten o'clock to six thirty in the evening", "today", "10:00", "18:30", 0,
                             "ten o'clock", "six thirty in the evening")
        #expect(only(rows) == "10:00-18:30/0")
    }

    @Test func readsSpokenHours() throws {
        let rows = try check("Today nine to five", "today", "09:00", "17:00", 0, "nine", "five")
        #expect(only(rows) == "09:00-17:00/0")
    }

    @Test func readsSpokenBreakMinutes() throws {
        let rows = try check("Today 9 to 5, twenty minute break", "today", "09:00", "17:00", 20, "9", "5", "twenty minute break")
        #expect(only(rows) == "09:00-17:00/20")
    }

    @Test func readsHyphenatedBreakMinutes() throws {
        let rows = try check("Today 9 to 5, forty-five minutes off", "today", "09:00", "17:00", 45, "9", "5", "forty-five minutes off")
        #expect(only(rows) == "09:00-17:00/45")
    }

    @Test func refusesWrongHour() throws {
        #expect(try check("Today eight in the morning to five", "today", "09:00", "17:00", 0, "eight in the morning", "five") == nil)
    }

    @Test func refusesWrongQuarterTo() throws {
        #expect(try check("Today nine to quarter to five", "today", "09:00", "17:45", 0, "nine", "quarter to five") == nil)
    }

    @Test func refusesWrongSpokenBreak() throws {
        #expect(try check("Today nine to five, twenty minute break", "today", "09:00", "17:00", 30,
                          "nine", "five", "twenty minute break") == nil)
    }

    @Test func refusesMissingTimes() throws {
        #expect(try check("Today worked a long day", "today", "08:00", "17:00", 0, "eight", "five") == nil)
    }

    @Test func refusesEveningAsMorning() throws {
        #expect(try check("Today eight in the evening to ten", "today", "08:00", "10:00", 0, "eight in the evening", "ten") == nil)
    }

    @Test func respectsEveningAfterQuote() throws {
        #expect(try check("Today eight in the evening to ten", "today", "08:00", "10:00", 0, "eight", "ten") == nil)
    }

    private func check(_ line: String, _ dayRef: String, _ start: String, _ end: String, _ minutes: Int,
                       _ startQuote: String, _ endQuote: String, _ breakQuote: String? = nil) throws -> [ProposedShift]? {
        let quotes = ShiftAnswer.Quotes(start: startQuote, end: endQuote, breakMinutes: breakQuote)
        let answer = ShiftAnswer(shifts: [.init(dayRef: dayRef, start: start, end: end, breakMinutes: minutes, quotes: quotes)])
        return try ShiftCheck.checkShiftLine(line, answer: answer, today: "2026-11-24", zone: "-05:00")
    }

    private func only(_ rows: [ProposedShift]?) -> String? {
        guard let rows, rows.count == 1, let row = rows.first else { return nil }
        let start = row.start.dropFirst(11).prefix(5)
        let end = row.end.dropFirst(11).prefix(5)
        return "\(start)-\(end)/\(row.unpaidBreakMinutes)"
    }
}
