import CountMyHoursLogic
import Foundation
import Testing

struct RuleSourcesTests {
    @Test("gives each overtime source its HTTP status and read date")
    func overtimeSources() throws {
        let preset = try #require(Fixtures.domain().federalRules.first)
        for source in [preset.source] + preset.additionalSources {
            #expect(source.httpStatus == 200)
            #expect(source.readDate == "2026-11-22")
        }
    }

    @Test("sources every rounding choice from 29 CFR 785.48(b)")
    func roundingSource() throws {
        let data = try Fixtures.domain()
        let table = data.rounding
        let schemaURL = Fixtures.shared.appending(path: "schemas/domain_enums.json")
        let enums = try JSONDecoder().decode(Enums.self, from: Data(contentsOf: schemaURL))
        #expect(table.source.section == "29 CFR 785.48(b)")
        #expect(table.source.httpStatus == 200)
        #expect(table.source.readDate == "2026-11-22")
        #expect(table.source.url.absoluteString == "https://www.ecfr.gov/current/title-29/subtitle-B/chapter-V/subchapter-B/part-785/subpart-C/subject-group-ECFR5d06fd2b1d4d5ae/section-785.48")
        #expect(table.options.map(\.minutes.rawValue) == enums.definitions["rounding_min"]?.values)
        #expect(table.direction == "nearest")

        let totals = try Overtime.payTotals([fixtureShift("2026-03-02", "09:00", "17:00")], weekStart: 1,
                                            rule: .none, rateCents: 1500)
        for option in table.options {
            if option.minutes == .none {
                #expect(option.words == nil)
            } else {
                let words = try #require(option.words)
                #expect(table.source.quote.contains(words))
                let line = try Gap.roundingLine(totals, rounding: option.minutes, currency: "USD", data: data)
                #expect(line.contains(words))
            }
        }
    }

    @Test("rounds to the nearest 5 minutes")
    func fiveMinutes() throws {
        try checkRound("09:07", "16:53", minutes: 5, expectedStart: "09:05", expectedEnd: "16:55")
    }

    @Test("rounds to the nearest tenth of an hour (6 minutes)")
    func tenthOfAnHour() throws {
        try checkRound("09:02", "17:04", minutes: 6, expectedStart: "09:00", expectedEnd: "17:06")
    }

    @Test("rounds to the nearest quarter hour, with 7 minutes down and 8 minutes up")
    func quarterHour() throws {
        try checkRound("09:07", "17:08", minutes: 15, expectedStart: "09:00", expectedEnd: "17:15")
    }

    @Test("leaves times as they are at 0")
    func noRounding() throws {
        try checkRound("09:07", "16:53", minutes: 0, expectedStart: "09:07", expectedEnd: "16:53")
    }

    private func checkRound(_ start: String, _ end: String, minutes: Int,
                            expectedStart: String, expectedEnd: String) throws {
        let step = try #require(RoundingMinutes(rawValue: minutes))
        let shift = fixtureShift("2026-03-02", start, end)
        #expect(try Time.roundShift(shift, step: step) == fixtureShift("2026-03-02", expectedStart, expectedEnd))
    }

    private struct Enums: Decodable {
        let definitions: [String: Definition]

        enum CodingKeys: String, CodingKey { case definitions = "$defs" }

        struct Definition: Decodable {
            let values: [Int]?

            enum CodingKeys: String, CodingKey { case values = "enum" }

            init(from decoder: Decoder) throws {
                let fields = try decoder.container(keyedBy: CodingKeys.self)
                values = try? fields.decode([Int].self, forKey: .values)
            }
        }
    }
}
