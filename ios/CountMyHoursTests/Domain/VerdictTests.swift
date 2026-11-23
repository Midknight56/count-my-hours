import CountMyHoursLogic
import Testing
@testable import CountMyHours

@MainActor
struct VerdictTests {
  @Test(arguments: [
    (2130, GapState.match, "Match."),
    (1920, GapState.short, "Paid 32 h. You logged 35.5 h. $52.50 short."),
    (2340, GapState.over, "Paid 39 h. You logged 35.5 h. $52.50 over."),
    (nil, GapState.cannotTell, "Cannot tell."),
  ])
  func verdictLine(regular: Int?, state: GapState, line: String) throws {
    let stub = StubTotals(regularMinutes: regular, overtimeMinutes: 0, grossCents: nil)
    let verdict = try HoursVerdict.calculate(logged: 2130, expectedGross: 53250, stub: stub,
                                                           rateCents: 1500, currency: "USD", shared: AppInfo.sharedURL)
    #expect(verdict.state == state)
    #expect(verdict.line == line)
  }
}
