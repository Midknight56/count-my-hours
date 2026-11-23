import CountMyHoursLogic
import Testing

struct PayFixtureTests {
    @Test("$name", arguments: try Fixtures.pay().time)
    func shiftLength(_ fixture: PayFixtures.TimeCase) {
        #expect(Time.shiftMinutes(fixture.shift) == fixture.minutes)
    }

    @Test("$name", arguments: try Fixtures.pay().periods)
    func payPeriods(_ fixture: PayFixtures.PeriodCase) throws {
        #expect(try Periods.periodFor(fixture.date, kind: fixture.kind, anchor: fixture.anchor) == fixture.period)
    }

    @Test("$name", arguments: try Fixtures.pay().overtime)
    func overtimeAndGross(_ fixture: PayFixtures.OvertimeCase) throws {
        fixture.totals.check(try Overtime.payTotals(fixture.shifts.map(\.shift), weekStart: 1, rule: fixture.rule, rateCents: fixture.rate))
    }

    @Test("splits one shift at the start of the work week")
    func weekSplit() throws {
        let fixture = try Fixtures.pay().weekSplit
        let totals = try Overtime.payTotals([fixture.shift], weekStart: 1, rule: .none, rateCents: 1500)
        #expect(totals.weeks == fixture.weeks)
    }

    @Test("uses the offset at the real local midnight on a clock change night")
    func clockWeekSplit() throws {
        let fixture = try Fixtures.pay().clockWeekSplit
        let totals = try Overtime.payTotals([fixture.shift], weekStart: 0, rule: .none, rateCents: 1500, timeZone: "America/New_York")
        #expect(totals.weeks == fixture.weeks)
    }

    @Test("$name", arguments: try Fixtures.pay().gap)
    func gap(_ fixture: PayFixtures.GapCase) throws {
        let stub = StubTotals(regularMinutes: fixture.paid, overtimeMinutes: fixture.overtime, grossCents: fixture.gross)
        let verdict = try Gap.checkGap(fixture.logged, expectedGross: fixture.expected, stub: stub,
                                       rateCents: 1500, currency: "USD", data: Fixtures.domain())
        #expect(verdict.state == fixture.verdict.state)
        #expect(verdict.gapMinutes == fixture.verdict.gapMinutes)
        #expect(verdict.gapMoneyCents == fixture.verdict.gapMoney)
        if let line = fixture.verdict.line { #expect(verdict.line == line) }
    }

    @Test("rounds starts and ends before repeating the same math")
    func roundedShift() throws {
        let fixture = try Fixtures.pay().rounding
        let shifts = fixture.shifts.map(\.shift)
        fixture.exact.check(try Overtime.payTotals(shifts, weekStart: 1, rule: .none, rateCents: 1500))
        let totals = try #require(try Gap.roundedPay(shifts, weekStart: 1, rule: .none, rateCents: 1500, rounding: fixture.rounding))
        fixture.rounded.check(totals)
        #expect(try Gap.roundingLine(totals, rounding: fixture.rounding, currency: "USD", data: Fixtures.domain())
                == "With 15 min rounding: 8 h, $120.00. (quarter of an hour)")
    }

    @Test("counts a short shift that rounds to the same time as zero rounded minutes")
    func roundsToZero() throws {
        let shifts = [fixtureShift("2026-03-02", "09:02", "09:04")]
        let step = try #require(RoundingMinutes(rawValue: 15))
        let totals = try #require(try Gap.roundedPay(shifts, weekStart: 1, rule: .none, rateCents: 1500, rounding: step))
        #expect(totals.loggedMinutes == 0)
        #expect(totals.expectedGrossCents == 0)
    }

    @Test("uses time before the pay period to find the weekly overtime point")
    func weeklyOvertimeBeforePeriod() throws {
        let shifts = [fixtureShift("2026-03-02", "08:00", "16:00"), fixtureShift("2026-03-03", "08:00", "16:30")]
        let totals = try Overtime.payTotals(shifts, weekStart: 1, rule: .weekly(thresholdHours: 8, multiplier: 1.5),
                                           rateCents: 1500, period: Period(start: "2026-03-03", end: "2026-03-16"))
        #expect(totals.loggedMinutes == 510)
        #expect(totals.regularMinutes == 0)
        #expect(totals.overtimeMinutes == 510)
        #expect(totals.expectedGrossCents == 19125)
    }

    @Test("$name", arguments: try Fixtures.pay().days)
    func dayReference(_ fixture: PayFixtures.DayCase) {
        #expect(DayRef.resolveDayRef(fixture.ref, today: fixture.today) == fixture.date)
    }

    @Test("rounds negative half steps toward positive infinity")
    func negativeHalfStep() throws {
        let shift = TimedShift(start: "1969-12-31T23:51:00Z", end: "1969-12-31T23:57:00Z", unpaidBreakMinutes: 0)
        let step = try #require(RoundingMinutes(rawValue: 6))
        let rounded = try #require(try Time.roundShift(shift, step: step))
        #expect(rounded.start == "1969-12-31T23:54:00+00:00")
        #expect(rounded.end == "1970-01-01T00:00:00+00:00")
    }

    @Test("apportions an overnight break using the work zone on both clock change nights")
    func proportionalBreak() throws {
        let fixtures = try Fixtures.pay().time
        for (index, expected) in [(0, [113, 337]), (1, [111, 279]), (2, [113, 397])] {
            let days = try #require(try Time.splitShiftDays(fixtures[index].shift, timeZone: "America/New_York"))
            #expect(days.map(\.minutes) == expected)
        }
    }

    @Test("rounds exact cents once after applying the decimal multiplier")
    func exactCents() throws {
        #expect(try Overtime.expectedGross(regular: 0, overtime: 10, rateCents: 3, multiplier: 1) == 1)
        #expect(try Overtime.expectedGross(regular: 0, overtime: -10, rateCents: 3, multiplier: 1) == -1)
        #expect(try Overtime.expectedGross(regular: 10, overtime: -10, rateCents: 3, multiplier: 1e-100) == 0)
        #expect(try Overtime.expectedGross(regular: 0, overtime: 60, rateCents: 1, multiplier: 1e-7) == 0)
    }
}
