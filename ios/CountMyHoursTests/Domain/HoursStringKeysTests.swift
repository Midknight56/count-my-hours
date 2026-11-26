import Foundation
import Testing
@testable import CountMyHours

@MainActor
struct HoursStringKeysTests {
  @Test func screenKeysResolveAndTheTablesDoNotAccuse() throws {
    let keys = HoursWords.screenKeys
    try #require(!keys.isEmpty)
    #expect(keys.allSatisfy { S.table.table[$0] != nil })
    #expect(HoursPlatformWord.allCases.allSatisfy { HoursPlatformWord.table.table[$0.rawValue] != nil })

    let testFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    let sourceFolder = testFolder.deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "CountMyHours/Domain/Screens")
    let files = try FileManager.default.contentsOfDirectory(at: sourceFolder, includingPropertiesForKeys: nil)
    let keyPattern = #/(?:"((?:s[0-9]{2}|common|up|err|export|setup)\.[a-z][a-z0-9_]*(?:-[a-z]+)?)")/#
    let separatelyResolvedKeys: Set<String> = ["s03.week_total", "s03.schedule_typed", "s06.title_typed", "s08.read",
                                               "s09.line", "s09.overtime-value", "s10.rendered_body", "s11.export_ready"]
    for file in files where file.pathExtension == "swift" {
      let code = try String(contentsOf: file, encoding: .utf8)
      for match in code.matches(of: keyPattern) {
        let key = String(match.1)
        #expect(separatelyResolvedKeys.contains(key) || S.table.table[key] != nil, "\(key)")
      }
    }
    #expect(Set([2, 3, 4, 5, 7, 8, 9, 10, 11, 12]).allSatisfy { id in
      keys.contains(id < 10 ? "s0\(id).title" : "s\(id).title")
    })
    let prohibited = ["wage", "theft"].joined(separator: " ")
    let strings = Array(S.table.table.values) + Array(HoursPlatformWord.table.table.values)
    #expect(!strings.contains { $0.localizedCaseInsensitiveContains(prohibited) })
  }
}
