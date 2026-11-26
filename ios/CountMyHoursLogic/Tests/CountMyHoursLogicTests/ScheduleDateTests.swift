import CountMyHoursLogic
import Foundation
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

    @Test func copiedScheduleTimesCheckTheModelConversion() throws {
        let json = """
        {"days":[
          {"day":"Mon","start_written":"9:00","end_written":"5:00","start":"09:00","end":"17:00"},
          {"day":"Tue","start_written":"7:00","end_written":"3:30","start":"07:00","end":"15:30"},
          {"day":"Wed","start_written":"10:00 PM","end_written":"6:00 AM","start":"10:00","end":"18:00"},
          {"day":"Thu","start_written":"10:00","end_written":"6:00","start":"10:00","end":"06:00"},
          {"day":"Fri","start_written":"9:00","end_written":"9:10","start":"09:00","end":"09:10"},
          {"day":"Sat","start_written":"7:00","end_written":"3:30","start":"07:00","end":"15:00"},
          {"day":"Sun","start_written":"0700","end_written":"08:00","start":"19:00","end":"20:00"},
          {"day":"<day>","start":"","end":""}
        ]}
        """
        let answer = try JSONDecoder().decode(ScheduleAnswer.self, from: Data(json.utf8))
        let rows = ScheduleCheck.checkSchedule(answer)
        #expect(rows.map(\.day) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        #expect(rows.map { [$0.start, $0.end] } == [
            ["09:00", "17:00"], ["07:00", "15:30"], ["22:00", "06:00"],
            ["", ""], ["", ""], ["", ""], ["07:00", "08:00"],
        ])
    }
}
