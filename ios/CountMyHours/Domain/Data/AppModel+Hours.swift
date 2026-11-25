import CountMyHoursLogic
import Foundation
import HybridKit

extension AppModel {
  var hoursData: SharedData? { try? SharedData(shared: shared) }
  var hoursSettings: HoursSettings? { store.get("workspace", Self.workspaceId, as: HoursSettings.self) }
  var hoursNames: HoursNames { getHoursPrivate("hours_names", "self", as: HoursNames.self) ?? HoursNames() }
  var hoursShifts: [Shift] {
    guard activeHoursScope != nil else { return [] }
    return hoursRows(Self.shiftsKind, as: Shift.self).sorted { $0.input.start < $1.input.start }
  }
  var hoursStubs: [HoursStub] {
    guard activeHoursScope != nil else { return [] }
    return hoursRows(Self.stubsKind, as: HoursStub.self).sorted { $0.at > $1.at }
  }
  var hoursCards: [HoursRuleCard] {
    guard activeHoursScope != nil else { return [] }
    return hoursRows(Self.cardsKind, as: HoursRuleCard.self).sorted { $0.id < $1.id }
  }

  func hoursCardSide(_ card: HoursRuleCard) -> SourceChip.Side? {
    // Queued cards use the job ID followed by their index. The applied job keeps the local source with the atomic save.
    guard let separator = card.id.lastIndex(of: "-"),
          let job = store.get("applied_job", String(card.id[..<separator]), as: AppliedJob.self) else { return nil }
    return Self.side(job.ruleSource, reported: true)
  }

  func startHours(_ settings: HoursSettings, names: HoursNames) -> Bool {
    guard workspace == nil, !storeUnreadable, !accountSwitching, !deletingData,
          settings.rateCents != nil, settings.period(on: today()) != nil,
          (try? settings.totals([], in: Period(start: today(), end: today()))) != nil else { return false }
    let stamp = Dates.stamp()
    let scope = HoursScope(workspaceStamp: stamp, uid: hoursOwner, id: Dates.newId())
    let privateKind = "hours_names_" + scope.id
    guard commitPrivate([(privateKind, "self", names)]) else { return false }
    let workspace = Workspace(id: Self.workspaceId, name: AppInfo.name, createdAt: stamp, updatedAt: stamp)
    let record = HoursWorkspace(workspace: workspace, settings: settings)
    do {
      try store.put([("workspace", workspace.id, record), ("hours_scope", "self", HoursScopeRecord(scope))])
      reload()
      journalSync(put: [("workspace", workspace.id)], remove: [])
      setSync(true)
      log("hours_setup", ["period_kind": .word(settings.periodKind.rawValue), "rule_kind": .word(settings.overtime.kindWord)])
      log("hours_rule_change", ["kind": .word(settings.overtime.kindWord)])
      return true
    } catch {
      try? privateStore.remove(privateKind, "self")
      return false
    }
  }

  func saveHoursNames(_ names: HoursNames) -> Bool {
    guard !storeUnreadable, !accountSwitching, !deletingData else { return false }
    return putHoursPrivate("hours_names", "self", names)
  }

  var privateStubWords: [String] {
    let texts = scopedHoursPrivate("hours_stub_text", as: HoursStubText.self).map(\.stubText)
    let quotes = scopedHoursPrivate("hours_stub_quotes", as: [String: String].self).flatMap(\.values)
    return texts + quotes
  }

  func containsHoursPrivateText(_ text: String) -> Bool {
    RuleCheck.containsDeviceOnly(text, fields: hoursNames.privateText)
      || privateStubWords.contains { RuleCheck.containsDeviceOnly(text, fields: DeviceOnlyText(stubText: $0)) }
  }

  func recordForShift(_ id: String) -> ShiftRecord? {
    guard activeHoursScope != nil, let shift = store.get(Self.shiftsKind, id, as: Shift.self) else { return nil }
    let revisions = hoursRows(Self.revisionsKind(shift: id), as: Revision.self).filter { $0.target == id }
    // Codable is the shared representation for the package's shift and its revision list.
    struct Snapshot: Encodable { let shift: Shift; let revisions: [Revision] }
    let sorted = revisions.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    guard let data = try? JSONEncoder().encode(Snapshot(shift: shift, revisions: sorted)) else { return nil }
    return try? JSONDecoder().decode(ShiftRecord.self, from: data)
  }

  var hoursRecord: [ShiftRecord] {
    hoursShifts.compactMap { recordForShift($0.input.id) }
  }

  func addShift(_ input: ShiftInput, at: String = Dates.stamp()) -> Bool {
    addShifts([input], at: at)
  }

  func addShifts(_ shifts: [ShiftInput], at: String = Dates.stamp()) -> Bool {
    guard workspace != nil, !storeUnreadable, !accountSwitching, !deletingData, !shifts.isEmpty,
          prepareHoursScope() != nil, Set(shifts.map(\.id)).count == shifts.count,
          shifts.allSatisfy({ store.records["\(Self.shiftsKind)/\($0.id)"] == nil }) else { return false }
    do {
      let records = try shifts.map { input in
        var input = input
        input.start = HoursFormat.wireStamp(input.start)
        input.end = HoursFormat.wireStamp(input.end)
        return try Record.addShift(input, enteredAt: at)
      }
      guard persistShifts(records) else { return false }
      log("shift_save", ["source": .word(shifts[0].source.rawValue)])
      return true
    } catch {
      return false
    }
  }

  /// `action` is the event's word: edit, or worked_as_planned for the one tap that confirms a planned shift.
  func editShift(_ id: String, patch: ShiftPatch, at: String = Dates.stamp(), action: String = "edit") -> Bool {
    let saved = changeShift(id, patch: patch, at: at)
    log("shift_change", ["action": .word(action), "result": .word(saved ? "success" : "failed")])
    return saved
  }

  private func changeShift(_ id: String, patch: ShiftPatch, at: String) -> Bool {
    guard let prior = recordForShift(id), !prior.shift.input.struck else { return false }
    let normalized = ShiftPatch(date: patch.date, start: patch.start.map(HoursFormat.wireStamp),
                                end: patch.end.map(HoursFormat.wireStamp), unpaidBreakMinutes: patch.unpaidBreakMinutes,
                                planned: patch.planned, note: patch.note)
    guard let next = try? Record.editShift(prior, patch: normalized, at: at,
                                           revisionIDs: (0..<6).map { _ in Dates.newId() }) else { return false }
    return persistShifts([next])
  }

  func strikeShift(_ id: String, at: String = Dates.stamp()) -> Bool {
    var saved = false
    if let prior = recordForShift(id), !prior.shift.input.struck,
       let next = try? Record.strikeShift(prior, at: at, id: Dates.newId()) {
      saved = persistShifts([next])
    }
    log("shift_change", ["action": .word("delete"), "result": .word(saved ? "success" : "failed")])
    return saved
  }

  private func persistShifts(_ records: [ShiftRecord]) -> Bool {
    guard !storeUnreadable, !accountSwitching, !deletingData else { return false }
    var puts: [(kind: String, id: String, value: any Encodable)] = []
    for record in records {
      puts.append((Self.shiftsKind, record.shift.input.id, record.shift))
      let revisions = Self.revisionsKind(shift: record.shift.input.id)
      for revision in record.revisions where store.records["\(revisions)/\(revision.id)"] == nil {
        puts.append((revisions, revision.id, revision))
      }
    }
    let changedIDs = Set(records.map(\.shift.input.id))
    let shifts = hoursShifts.filter { !changedIDs.contains($0.input.id) } + records.map(\.shift)
    for var stub in hoursStubs {
      guard let review = hoursReview(stub, shifts: shifts) else { continue }
      let next = HoursVerdict.Saved(review.gap)
      if next != stub.verdict {
        stub.verdict = next
        puts.append((Self.stubsKind, stub.id, stub))
      }
    }
    return commitHours(puts)
  }

  func stubQuotes(_ id: String) -> [String: String] {
    getHoursPrivate("hours_stub_quotes", id, as: [String: String].self) ?? [:]
  }

  func saveStub(_ draft: HoursStubDraft) -> HoursStub? {
    guard !storeUnreadable, !accountSwitching, !deletingData, let checked = draft.checked(),
          let settings = hoursSettings, let period = settings.period(on: today()),
          let totals = try? settings.totals(hoursShifts, in: period),
          let empty = try? HoursVerdict.calculate(logged: totals.loggedMinutes, expectedGross: totals.expectedGrossCents,
                                                  stub: StubTotals(regularMinutes: nil, overtimeMinutes: nil, grossCents: nil),
                                                  rateCents: settings.rateCents ?? 0, currency: settings.currency, shared: shared)
    else { return nil }
    let start = checked.periodStart?.value
    let end = checked.periodEnd?.value
    let existing = hoursStubs.first { $0.id == draft.editingID }
      ?? hoursStubs.first { start != nil && end != nil && $0.periodStart == start && $0.periodEnd == end }
    var stub = HoursStub(id: existing?.id ?? Dates.newId(), periodStart: start, periodEnd: end,
                         regularHours: checked.regularMinutes.map { Double($0.value) / 60 },
                         overtimeHours: checked.overtimeMinutes.map { Double($0.value) / 60 },
                         rate: checked.rateCents.map { Double($0.value) / 100 },
                         gross: checked.grossCents.map { Double($0.value) / 100 },
                         quotes: [:], side: draft.side, at: Dates.stamp(), verdict: .init(empty))
    if let review = hoursReview(stub) { stub.verdict = .init(review.gap) }
    let quotes = Dictionary(uniqueKeysWithValues: draft.quotes.map { ($0.key.rawValue, $0.value) })
    let previous = stubQuotes(stub.id)
    guard putHoursPrivate("hours_stub_quotes", stub.id, quotes) else { return nil }
    guard commitHours([(Self.stubsKind, stub.id, stub)]) else {
      _ = putHoursPrivate("hours_stub_quotes", stub.id, previous)
      return nil
    }
    log("stub_check", ["state": .word(stub.verdict.state.rawValue)])
    return stub
  }

  func hoursReview(_ stub: HoursStub, shifts: [Shift]? = nil) -> HoursReview? {
    guard let settings = hoursSettings, let rate = settings.rateCents,
          let period = stub.period ?? settings.period(on: today()),
          let data = hoursData else { return nil }
    let shifts = shifts ?? hoursShifts
    guard let totals = try? settings.totals(shifts, in: period) else { return nil }
    let knownPeriod = stub.period != nil
    let paid = StubTotals(regularMinutes: knownPeriod ? stub.regularHours.flatMap { Int(exactly: ($0 * 60).rounded()) } : nil,
                          overtimeMinutes: stub.overtimeHours.flatMap { Int(exactly: ($0 * 60).rounded()) },
                          grossCents: stub.gross.flatMap { Int(exactly: ($0 * 100).rounded()) })
    guard let gap = try? Gap.checkGap(totals.loggedMinutes, expectedGross: totals.expectedGrossCents,
                                      stub: paid, rateCents: rate, currency: settings.currency, data: data) else { return nil }
    // Shown at every rounding, 0 included, as on web and the board ("With 0 min rounding: ...").
    let rounded = try? Gap.roundedPay(shifts.map(\.input.timing), weekStart: settings.weekStart, rule: settings.overtime,
                                      rateCents: rate, rounding: settings.rounding, period: period)
    let roundingLine = try? Gap.roundingLine(rounded, rounding: settings.rounding, currency: settings.currency, data: data)
    return HoursReview(period: period, gap: gap, totals: totals, roundingLine: roundingLine)
  }
}

extension OvertimeRule {
  /// The event word of the rule: none, weekly or daily.
  var kindWord: String {
    switch self {
    case .none: "none"
    case .weekly: "weekly"
    case .daily: "daily"
    }
  }
}
