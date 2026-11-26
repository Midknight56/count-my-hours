import CountMyHoursLogic
import Testing

struct ScheduleDateTests {
    static let fixturePath = "logic/schedule_dates.json"

    struct ScheduleDateCase: Decodable, NamedCase {
        let name: String
        let today: String
        let day: String
        let date: String
    }

    private struct Fixture: Decodable {
        let cases: [ScheduleDateCase]
        let table: Table
    }

    private struct Table: Decodable {
        let today: String
        let answer: ScheduleAnswer
        let dates: [String]
    }

    static func cases() throws -> [ScheduleDateCase] {
        try Fixtures.load(fixturePath, as: Fixture.self).cases
    }

    @Test("a schedule column becomes a date", arguments: try ScheduleDateTests.cases())
    func scheduleColumn(_ fixture: ScheduleDateCase) {
        #expect(DayRef.scheduleDate(fixture.day, today: fixture.today) ?? "" == fixture.date)
    }

    @Test("dates both days of the real schedule")
    func realSchedule() throws {
        let table = try Fixtures.load(Self.fixturePath, as: Fixture.self).table
        let dates = ScheduleCheck.checkSchedule(table.answer).map {
            DayRef.scheduleDate($0.day, today: table.today) ?? ""
        }
        #expect(dates == table.dates)
    }
}
