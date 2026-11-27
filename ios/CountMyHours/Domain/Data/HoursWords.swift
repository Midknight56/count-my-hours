import Foundation
import HybridKit

nonisolated enum HoursWords {
  static let weekdays = ["s02.sunday", "s02.monday", "s02.tuesday", "s02.wednesday", "s02.thursday", "s02.friday", "s02.saturday"]
  static let topics = ["overtime", "breaks", "minimum_wage", "pay_stub", "call_in", "other"]

  static func hasAccusation(_ text: String) -> Bool {
    text.localizedCaseInsensitiveContains(["wage", "theft"].joined(separator: " "))
  }

  static func text(_ key: String) -> String {
    HoursPlatformWord.table.table[key] ?? S.t(key)
  }

  @MainActor static func featureTitle(_ id: String) -> String {
    if id == AIService.probe { return S.t("ledger.probe") }
    return HoursFeature(rawValue: id)?.title ?? S.t("ledger.task")
  }

  static func jobFailure(_ failure: FailureKind) -> String {
    switch failure {
    case .rateLimited: text("ledger.rate_limited")
    case .serverBusy: text("ledger.server_busy")
    case .offline: S.t("wait.signal")
    case .unauthenticated: S.t("ledger.blocked")
    case .appCheck, .forbidden, .badRequest, .guardrail: S.t("err.cloud_refused")
    case .tooLarge, .contextTooLong: text("ledger.request_too_long")
    case .deviceMissing: S.t("gate.phone_none")
    case .deviceCheckFailed: S.t("gate.check_failed")
    case .deviceBusy, .deviceQuota: text("ledger.device_busy")
    case .background: text("ledger.background")
    case .badOutput: text("ledger.bad_output")
    case .timeout: text("ledger.timeout")
    case .cloudOff: S.t("err.cloud_help_off")
    case .declined: S.t("ledger.cancelled")
    case .modeForbidden, .other: text("ledger.could_not_finish")
    }
  }

  static let screenKeys: Set<String> = {
    let domain = WordTable(url: AppInfo.sharedURL.appending(path: "tables/strings.domain.en.json"))
    return Set(domain.table.keys)
      .union(["app.name", "tab.more", "common.back", "common.cancel", "common.next", "common.done", "common.reading",
              "err.save", "export.failed", "setup.save_failed", "common.yes", "common.no",
              "up.free_line", "up.personal", "err.cloud_help_off"])
  }()
}

nonisolated enum HoursPlatformWord: String, CaseIterable {
  case stubsTab = "tab.stubs"
  case typedScheduleTitle = "s06.title_typed"
  case scheduleDayLeftOut = "s06.left_out"
  case scheduleRowNumber = "s06.row_number"
  case stubEnterField = "s08.enter_field"
  case typedScheduleButton = "s03.schedule_typed"
  case slotName = "s10.slot_name"
  case slotEmployer = "s10.slot_employer"
  case slotPeriod = "s10.slot_period"
  case slotHoursLogged = "s10.slot_hours_logged"
  case slotHoursPaid = "s10.slot_hours_paid"
  case slotGapHours = "s10.slot_gap_hours"
  case slotGapMoney = "s10.slot_gap_money"

  static func slotKey(_ slot: String) -> String { "s10.slot_" + slot.lowercased() }

  static let table = Bundle.main.url(forResource: "strings.ios.en", withExtension: "json")
    .map(WordTable.init(url:)) ?? WordTable(table: [:])
}

extension S {
  nonisolated static func t(_ key: HoursPlatformWord, _ vars: [String: String] = [:]) -> String {
    HoursPlatformWord.table.text(key.rawValue, vars)
  }
}
