import CountMyHoursLogic
import Foundation

nonisolated enum HoursVerdict {
  struct Saved: Codable, Equatable {
    let loggedHours: Double
    let paidHours: Double?
    let gapHours: Double?
    let expectedGross: Double
    let gapMoney: Double?
    let state: GapState

    // The stub schema requires nullable verdict properties even when they are empty.
    enum CodingKeys: String, CodingKey {
      case loggedHours = "logged_hours", paidHours = "paid_hours", gapHours = "gap_hours"
      case expectedGross = "expected_gross", gapMoney = "gap_money", state
    }

    init(_ gap: GapVerdict) {
      loggedHours = Double(gap.loggedMinutes) / 60
      paidHours = gap.paidMinutes.map { Double($0) / 60 }
      gapHours = gap.gapMinutes.map { Double($0) / 60 }
      expectedGross = Double(gap.expectedGrossCents) / 100
      gapMoney = gap.gapMoneyCents.map { Double($0) / 100 }
      state = gap.state
    }

    func encode(to encoder: Encoder) throws {
      var fields = encoder.container(keyedBy: CodingKeys.self)
      try fields.encode(loggedHours, forKey: .loggedHours)
      try fields.encode(paidHours, forKey: .paidHours)
      try fields.encode(gapHours, forKey: .gapHours)
      try fields.encode(expectedGross, forKey: .expectedGross)
      try fields.encode(gapMoney, forKey: .gapMoney)
      try fields.encode(state, forKey: .state)
    }
  }

  static func calculate(logged: Int, expectedGross: Int, stub: StubTotals, rateCents: Int,
                        currency: String, shared: URL) throws -> GapVerdict {
    try Gap.checkGap(logged, expectedGross: expectedGross, stub: stub, rateCents: rateCents,
                     currency: currency, data: SharedData(shared: shared))
  }
}

nonisolated struct HoursReview {
  let period: Period
  let gap: GapVerdict
  let totals: PayTotals
  let roundingLine: String?
}
