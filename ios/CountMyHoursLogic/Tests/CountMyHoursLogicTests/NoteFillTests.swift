import CountMyHoursLogic
import Testing

struct NoteFillTests {
    static let fixturePath = "logic/note_fill_cases.json"

    struct NoteFillCase: Decodable, NamedCase {
        let name: String
        let template: Note
        let values: [String: String]
        let filled: Note
    }

    static func cases() throws -> [NoteFillCase] {
        try Fixtures.load(fixturePath, as: Cases<NoteFillCase>.self).cases
    }

    @Test("fills the shared payroll notes", arguments: try NoteFillTests.cases())
    func fillsTheSharedPayrollNotes(_ fixture: NoteFillCase) {
        #expect(Slots.checkNote(fixture.template))
        #expect(Slots.fillNote(fixture.template, values: fixture.values) == fixture.filled)
    }
}
