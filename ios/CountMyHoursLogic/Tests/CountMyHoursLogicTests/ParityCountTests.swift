import Foundation
import Testing

struct ParityCountTests {
    @Test("replays every case in each hours fixture file")
    func matchesFixtureCounts() throws {
        let root = Fixtures.shared.appending(path: "fixtures", directoryHint: .isDirectory)
        try checkFixtureCounts(at: root)
    }

    @Test("finds an unreplayed file and skips shell-owned fixture folders")
    func discoversExtraFile() throws {
        let fm = FileManager.default
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let copy = package.appending(path: ".build/fixtures-\(UUID().uuidString)")
        let root = Fixtures.shared.appending(path: "fixtures")
        try fm.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: root, to: copy)
        defer { try? fm.removeItem(at: copy) }
        let extra = "logic/new-hours-fixture.json"
        try Data("{}".utf8).write(to: copy.appending(path: extra))
        let local = copy.appending(path: "local")
        try fm.createDirectory(at: local, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: local.appending(path: "local.json"))
        #expect(try fixturePaths(at: copy).subtracting(fixturePaths(at: root)) == [extra])
    }

    @Test("replays every shared display golden by name")
    func matchesDisplayGoldens() throws {
        let shared = Fixtures.shared.appending(path: "logic/display.test.ts")
        let swift = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "DisplayTests.swift")
        let sharedNames = try String(contentsOf: shared, encoding: .utf8)
            .matches(of: /\bit\('([^']+)',/).map { String($0.1) }
        let swiftNames = try String(contentsOf: swift, encoding: .utf8)
            .matches(of: /@Test\(#"(.*)"#\)/).map { String($0.1) }
        #expect(!sharedNames.isEmpty)
        #expect(swiftNames.sorted() == sharedNames.sorted())
    }

    private func fixturePaths(at root: URL) throws -> Set<String> {
        var traversalError: Error?
        let files = try #require(FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey],
            errorHandler: { _, error in traversalError = error; return false }
        ))
        let rootComponents = root.standardizedFileURL.pathComponents
        var paths: Set<String> = []
        for case let url as URL in files {
            let path = url.standardizedFileURL.pathComponents.dropFirst(rootComponents.count).joined(separator: "/")
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                if path == "sync-payloads" || path == "local" { files.skipDescendants() }
            } else {
                paths.insert(path)
            }
        }
        if let traversalError { throw traversalError }
        return paths
    }

    private func checkFixtureCounts(at root: URL) throws {
        let fixturePaths = try fixturePaths(at: root)
        // Count the typed inputs used by the test arguments and the singleton assertions.
        let pay = try Fixtures.pay()
        let payReplays = [
            "time": pay.time.count, "periods": pay.periods.count, "overtime": pay.overtime.count,
            "gap": pay.gap.count, "days": pay.days.count,
            "week_split": 1, "clock_week_split": 1, "rounding": 1, "note": 1,
        ]
        var replays = Dictionary(uniqueKeysWithValues: (Fixtures.schedules + Fixtures.rules + Fixtures.notes).map {
            ($0, ["fixture": 1])
        })
        replays[Fixtures.linePath] = ["cases": try Fixtures.lines().count]
        replays[LineDateTests.fixturePath] = ["cases": try LineDateTests.cases().count]
        replays[NoteFillTests.fixturePath] = ["cases": try NoteFillTests.cases().count]
        replays[ScheduleDateTests.fixturePath] = ["cases": try ScheduleDateTests.cases().count]
        replays[StubLineTests.fixturePath] = ["cases": try StubLineTests.cases().count]
        replays[StubLineTests.rangeFixturePath] = ["cases": try StubLineTests.ranges().count]
        replays[StubLineTests.rateFixturePath] = ["cases": try StubLineTests.rates().count]
        replays[Fixtures.stubPath] = ["cases": try Fixtures.stubs().count]
        replays[Fixtures.shiftRulesPath] = ["cases": try Fixtures.shiftRules().count]
        replays[Fixtures.recordPath] = ["fixture": 1]
        replays[Fixtures.payPath] = payReplays

        let replayPaths = Set(replays.keys)
        // Shell fixtures: the app target replays them (BytesFixtureTests, WorkspaceFieldsTests, PersonalScanTests), not this package.
        let shellFixtures: Set = ["logic/bytes_text.json", "logic/personal_scan.json", "workspace-fields.ts", "workspace_fields.sample.json"]
        // HoursDeviceRepairTests replays these captures through the app's model routes.
        let appReadFixtures: Set = ["ai/device-read-sweep.json", "ai/phone-recount.json",
                                   "phone-bank/paynote.json", "phone-bank/schedule.json", "phone-bank/shift.json",
                                   "phone-bank/stub.json", "phone-bank/stubphoto.json"]
        let unreplayed = fixturePaths.subtracting(replayPaths).subtracting(shellFixtures).subtracting(appReadFixtures).sorted()
        let missing = replayPaths.subtracting(fixturePaths).sorted()
        #expect(unreplayed.isEmpty, "No replay for: \(unreplayed)")
        #expect(missing.isEmpty, "Replays without fixtures: \(missing)")
        for path in fixturePaths.intersection(replayPaths).sorted() {
            let bytes = try Data(contentsOf: root.appending(path: path))
            let raw = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            let available: [String: Int]
            if path == Fixtures.payPath {
                available = raw.mapValues { ($0 as? [Any])?.count ?? 1 }
            } else if let cases = raw["cases"] as? [Any] {
                available = ["cases": cases.count]
            } else {
                available = ["fixture": 1]
            }
            #expect(available == replays[path], "Fixture counts for \(path)")
        }
    }
}
