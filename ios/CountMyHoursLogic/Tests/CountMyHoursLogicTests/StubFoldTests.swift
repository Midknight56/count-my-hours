import CountMyHoursLogic
import Testing

struct StubFoldTests {
    private func check(_ source: String, _ answer: StubAnswer) -> CheckedStub {
        StubCheck.checkModelStub(answer, sourceText: source, device: true, readSlashDate: { _, _ in nil })
    }

    @Test func keepsSourceSpellingAndReadsDecimalCommas() {
        let source = "From 01.10.2026 to 14.10.2026, regular hours: 72, hourly rate: 18,50, gross pay: 1332,00"
        let checked = check(source, StubAnswer(
            periodStart: .init(value: "01.10.2026", quote: "Pay Period Start 01.10.2026"),
            regularHours: .init(value: 72, quote: "Regular Hours 72"),
            rate: .init(value: 18.5, quote: "Hourly Rate 18,50"),
            gross: .init(value: 1332, quote: "Gross Pay 1332,00")
        ))
        #expect(checked.periodStart == nil)
        #expect(checked.regularMinutes == Quoted(value: 4320, quote: "regular hours: 72"))
        #expect(checked.rateCents == Quoted(value: 1850, quote: "hourly rate: 18,50"))
        #expect(checked.grossCents == Quoted(value: 133200, quote: "gross pay: 1332,00"))
    }

    @Test func findsRatesGrossWagesAndDatesWithLabelColons() {
        let source = """
            Hourly Rate: 21.00
            Hours Worked: 37.5
            Gross Wages: 787.50
            Period Start: 2026-10-05
            Period End: 2026-10-11
            """
        let checked = check(source, StubAnswer(
            periodStart: .init(value: "2026-10-05", quote: "Period Start 2026-10-05"),
            periodEnd: .init(value: "2026-10-11", quote: "Period End 2026-10-11"),
            rate: .init(value: 21, quote: "Hourly Rate 21.00"),
            gross: .init(value: 787.5, quote: "Gross Wages 787.50")
        ))
        #expect(checked.rateCents == Quoted(value: 2100, quote: "Hourly Rate: 21.00"))
        #expect(checked.grossCents == Quoted(value: 78750, quote: "Gross Wages: 787.50"))
        #expect(checked.periodStart == Quoted(value: "2026-10-05", quote: "Period Start: 2026-10-05"))
        #expect(checked.periodEnd == Quoted(value: "2026-10-11", quote: "Period End: 2026-10-11"))
    }

    @Test func keepsTableSpacingAndThousandsButRejectsDroppedMultiplier() {
        let checked = check(StubFoldQuoteTests.source, StubAnswer(
            regularHours: .init(value: 72, quote: "Regular 72.00"),
            overtimeHours: .init(value: 4, quote: "Overtime 4.00"),
            gross: .init(value: 1443, quote: "Gross pay 1,443.00")
        ))
        #expect(checked.regularMinutes == Quoted(value: 4320, quote: "Regular       72.00"))
        #expect(checked.overtimeMinutes == nil)
        #expect(checked.grossCents == Quoted(value: 144300, quote: "Gross pay               1,443.00"))
    }

    @Test func readsFrenchAmountsBeforeTheCurrencySymbol() {
        let checked = check("Heures normales 35 Taux 19,00 $ Brut 665,00 $", StubAnswer(
            rate: .init(value: 19, quote: "Taux 19,00"),
            gross: .init(value: 665, quote: "Brut 665,00")
        ))
        #expect(checked.rateCents == Quoted(value: 1900, quote: "Taux 19,00"))
        #expect(checked.grossCents == Quoted(value: 66500, quote: "Brut 665,00"))
    }

    @Test func stillReadsAThreeDigitGroupAsThousands() {
        let quote = "Gross 1,332"
        let checked = check(quote, StubAnswer(gross: .init(value: 1332, quote: quote)))
        #expect(checked.grossCents == Quoted(value: 133200, quote: quote))
    }

    @Test func matchesAColonToSourceTabsAndChecksTheSourceRateContext() {
        let answer = StubAnswer(rate: .init(value: 21, quote: "Hourly Rate: 21.00"))
        let quote = "hourly\t rate\t\t21.00"
        #expect(check(quote, answer).rateCents == Quoted(value: 2100, quote: quote))
        #expect(check("Overtime " + quote, answer).rateCents == nil)
    }

    @Test(arguments: ["Hourly Rate\n21.00", "Hourly Rate = 21.00", "Rate Hourly 21.00"])
    func rejectsChangesBeyondTheAllowedFolds(_ source: String) {
        let answer = StubAnswer(rate: .init(value: 21, quote: "Hourly Rate 21.00"))
        #expect(check(source, answer).rateCents == nil)
    }

    @Test func caseFoldingKeepsTheSameLetters() {
        let answer = StubAnswer(rate: .init(value: 21, quote: "Maß 21.00"))
        #expect(check("Rate MASS: 21.00", answer).rateCents == nil)
        #expect(check("Rate MASS: 21.00\nRate MAẞ: 21.00", answer).rateCents == Quoted(value: 2100, quote: "MAẞ: 21.00"))
    }

    @Test(arguments: ["1.332,00", "1,332,00", "1332,0000", "1332,0"])
    func rejectsUnsupportedCommaFormats(_ amount: String) {
        let quote = "Gross " + amount
        #expect(check(quote, StubAnswer(gross: .init(value: 1332, quote: quote))).grossCents == nil)
    }

    @Test func treatsEquivalentGrossAmountsAsOneAmount() {
        let source = "Gross 1,332.00\nGross: 1332,00"
        let answer = StubAnswer(gross: .init(value: 1332, quote: "Gross: 1332,00"))
        #expect(check(source, answer).grossCents == Quoted(value: 133200, quote: "Gross: 1332,00"))
        #expect(check(source + "\nGross 1443,00", answer).grossCents == nil)
    }
}
