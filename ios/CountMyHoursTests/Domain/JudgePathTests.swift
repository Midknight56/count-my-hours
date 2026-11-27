import Foundation
import HybridKit
import PDFKit
import Testing
@testable import CountMyHours

@MainActor
struct JudgePathTests {
  @Test func featureIDsStayOutOfLedgerLabels() throws {
    let ledger = try source("Screens/S22Ledger.swift")
    #expect(!ledger.contains(": id\n"), "A feature count falls back to its raw ID")
    #expect(!ledger.contains("Text(j.kind)"), "A queued rule job shows its raw kind")
    #expect(HoursWords.featureTitle("f1_shift") == "Shift from a typed line")
    #expect(HoursWords.featureTitle("f4_rules") == "Rule cards")
    #expect(HoursWords.featureTitle("unrecognized") == "Task")
  }

  @Test func featureIDsStayOutOfSendHistory() throws {
    let preview = try source("Screens/S21WhatGoesUp.swift")
    #expect(!preview.contains("Text(payload.feature)"), "Send history shows the raw feature ID")
  }

  @Test func jobFailuresStayOutOfLabelsAsRawValues() throws {
    let ledger = try source("Screens/S22Ledger.swift")
    #expect(!ledger.contains("e.rawValue"), "The last-error line displays rate_limited and server_busy verbatim")
    for failure in FailureKind.allCases {
      let words = HoursWords.jobFailure(failure)
      #expect(!words.isEmpty && !words.hasPrefix("ledger.") && !words.contains("_") && words != failure.rawValue)
    }
  }

  @Test func aRulePageLetsTheJudgeEnterItsSource() throws {
    let rules = try source("Domain/Screens/HoursRulesScreen.swift")
    #expect(rules.contains("HoursField(key: \"s12.source\""), "The practice source has no field")
  }

  @Test func weekDescribesTheStartOfTheNextPayPeriod() throws {
    let week = try source("Domain/Screens/HoursWeekScreen.swift")
    #expect(!week.contains("HoursValue(key: \"s03.next_payday\""),
            "The day after the pay period ends is labelled as the payday")
    #expect(HoursWords.text("s03.next_period_start") == "Next pay period starts")
  }

  @Test func savingAnOlderShiftReturnsItsDateToTheWeekScreen() throws {
    let shiftScreen = try source("Domain/Screens/HoursShiftScreens.swift")
    let save = try #require(shiftScreen.components(separatedBy: "private func save() {").dropFirst().first)
    let success = try #require(save.components(separatedBy: "\n  }").first)
    #expect(!success.hasSuffix("\n    back()"), "Saving goes back without selecting the saved date")
  }

  @Test func aNewIOSWorkspaceKeepsSyncOff() {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    #expect(!rig.app.consent.syncOn)
    #expect(rig.app.pendingSync == 0)
  }

  @Test func exportsDoNotContainHybridKitJobFailures() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    var job = CloudJob(id: UUID().uuidString, kind: "f4_rules", feature: "f4_rules",
                       payload: "A rule page", deviceId: rig.app.prefs.deviceId, now: .now)
    job.status = .failed
    job.lastError = .rateLimited
    rig.app.jobs = [job]
    let archive = try #require(rig.app.makeArchive())
    let csv = try #require(rig.app.exportHours(.csv))
    let pdf = try #require(rig.app.exportHours(.pdf))
    let copy = try #require(rig.app.exportHours(.copy))
    for contents in [try String(contentsOf: archive, encoding: .utf8),
                     try String(contentsOf: csv, encoding: .utf8),
                     try #require(PDFDocument(url: pdf)?.string),
                     try #require(PDFDocument(url: copy)?.string)] {
      #expect(!contents.contains(FailureKind.rateLimited.rawValue))
      #expect(!contents.contains(job.id))
    }
  }

  private func source(_ relativePath: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appending(path: "CountMyHours/" + relativePath), encoding: .utf8)
  }
}
