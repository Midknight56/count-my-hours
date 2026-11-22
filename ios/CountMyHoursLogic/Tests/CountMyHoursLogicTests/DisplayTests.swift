import CountMyHoursLogic
import Testing

struct DisplayTests {
    @Test(#"shows a day as month and day"#)
    func day() throws {
        #expect(try Display.formatDay("2026-11-09") == "Nov 9")
    }

    @Test(#"shows a pay period as "Nov 2 to Nov 15""#)
    func payPeriod() throws {
        #expect(try display().formatDateRange("2026-11-02", "2026-11-15") == "Nov 2 to Nov 15")
    }

    @Test(#"adds the years only when a range crosses a year"#)
    func crossYear() throws {
        #expect(try display().formatDateRange("2026-12-28", "2027-01-10") == "Dec 28, 2026 to Jan 10, 2027")
    }

    @Test(#"shows one day once"#)
    func singleDay() throws {
        #expect(try display().formatDateRange("2026-11-09", "2026-11-09") == "Nov 9")
    }

    @Test(#"shows a shift as "9:00 AM to 5:30 PM" in the time written on the shift"#)
    func shiftTime() throws {
        #expect(try display().formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00") == "9:00 AM to 5:30 PM")
    }

    @Test(#"keeps noon, midnight and a shift past midnight readable"#)
    func midnightAndNoon() throws {
        #expect(try Display.formatTime("2026-11-09T12:00:00-05:00") == "12:00 PM")
        #expect(try Display.formatTime("2026-11-10T00:15:00-05:00") == "12:15 AM")
        #expect(try display().formatTimeRange("2026-11-09T22:00:00-05:00", "2026-11-10T06:00:00-05:00") == "10:00 PM to 6:00 AM")
    }

    @Test(#"uses the offset on the stamp across a clock change night"#)
    func clockChange() throws {
        #expect(try Display.formatTime("2026-11-01T01:30:00-04:00") == "1:30 AM")
        #expect(try Display.formatTime("2026-11-01T01:30:00-05:00") == "1:30 AM")
    }

    @Test(#"shows a week as "Week of Nov 9""#)
    func week() throws {
        #expect(try display().formatWeekOf("2026-11-09") == "Week of Nov 9")
    }

    @Test(#"never prints a dash or a raw ISO date"#)
    func noDashOrISO() throws {
        let formatter = try display()
        let shown = [
            try formatter.formatDateRange("2026-11-02", "2026-11-15"),
            try formatter.formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00"),
            try formatter.formatWeekOf("2026-11-09"),
        ]
        for line in shown {
            #expect(!line.contains(/[0-9]{4}-[0-9]{2}-[0-9]{2}|[‐-―-]/))
            #expect(!line.contains(/[\u{202F}\u{00A0}]/))
        }
    }

    @Test(#"has the workspace name hint for the shell"#)
    func workspaceNameHint() throws {
        #expect(try Fixtures.domain().strings["workspace_name_hint"] == "My job")
    }

    private func display() throws -> Display {
        try Display(strings: Fixtures.domain().strings)
    }
}
