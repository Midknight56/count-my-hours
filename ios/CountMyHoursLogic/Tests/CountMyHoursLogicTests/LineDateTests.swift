import CountMyHoursLogic
import Testing

struct LineDateTests {
    static let fixturePath = "logic/line_date_cases.json"

    struct LineDateCase: Decodable, NamedCase {
        let name: String
        let line: String
        let today: String
        let answer: ShiftAnswer
        let dates: [String]?
    }

    static func cases() throws -> [LineDateCase] {
        try Fixtures.load(fixturePath, as: Cases<LineDateCase>.self).cases
    }

    @Test("the date a typed shift line names", arguments: try LineDateTests.cases())
    func theDateATypedShiftLineNames(_ fixture: LineDateCase) throws {
        let read = try ShiftCheck.checkShiftLine(fixture.line, answer: fixture.answer, today: fixture.today, zone: "America/Halifax")
        #expect(read?.map(\.date) == fixture.dates)
    }
}
