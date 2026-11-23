import Foundation
import Testing
@testable import CountMyHours

/// Every case of the shared byte text fixture, the same table web and Android read.
@MainActor
struct BytesFixtureTests {
  struct Case: Decodable { let name: String; let input: Int; let expect: String }
  struct File: Decodable { let cases: [Case] }

  @Test func everySharedCaseReadsTheSame() throws {
    let url = AppInfo.sharedURL.appending(path: "fixtures/logic/bytes_text.json")
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    #expect(!file.cases.isEmpty)
    for item in file.cases {
      #expect(Bytes.text(item.input) == item.expect, "case \(item.name)")
    }
  }
}
