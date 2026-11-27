import CountMyHoursLogic
import Foundation
import FoundationModels
import HybridKit

nonisolated enum HoursFeature: String {
  case shift = "f1_shift"
  case schedule = "f2_schedule"
  case stub = "f3_stub"
  case rules = "f4_rules"
  case note = "f5_note"

  var promptFile: String { rawValue + ".txt" }

  var mode: InferenceMode {
    switch self {
    case .shift: .preferOnDevice
    case .schedule, .stub: .onlyOnDevice
    case .rules: .onlyInCloud
    case .note: .preferInCloud
    }
  }

  var title: String { S.t("up.feature_" + rawValue) }
}

enum ShiftReading {
  case manual
  case refused
  case noTimes
  case preview(CloudLine)
  case proposals([ProposedShift], SourceChip.Side?)
  /// Read by the shared rules with no model call: not an AI answer, so the Ledger does not count it.
  case ruled([ProposedShift])
}

private nonisolated struct HoursRulesJobResult: Codable {
  let cards: [RuleAnswer.Card]
  let readSource: AnswerSource?
}

extension AppModel {
  var hoursZone: String { TimeZone.current.identifier }

  func hoursCredentialWaitKey(for feature: HoursFeature) -> String? {
    hoursCredentialWaits.values.first { $0.feature == feature }?.key
  }

  private func showHoursCredentialWait(for feature: HoursFeature, call: UUID) {
    let key = linker?.currentUID == nil ? "wait.sign_in" : "s12.waiting_cloud"
    hoursCredentialWaits[call] = (feature, key)
  }

  private func hoursRouter(credentialClock: any HybridKit.Clock = SystemClock(),
                           onCredentialWait: (@Sendable (String) async -> Void)? = nil) -> HybridRouter {
    HybridRouter(backend: ai.backend, gate: ai.gate, signal: flags, cloudSwitch: flags, ledger: ai.ledger,
                 credentialClock: credentialClock, onCredentialWait: onCredentialWait)
  }

  func runHoursRead<T: Generable>(_ spec: FeatureSpec, prompt: String, generating type: T.Type,
                                 credentialClock: any HybridKit.Clock = SystemClock(),
                                 check: @escaping @Sendable (T) -> CheckResult = { _ in .pass }) async -> RunOutcome<T> {
    await hoursAnswer(spec, prompt: prompt, approved: true, generating: type, credentialClock: credentialClock, check: check)
  }

  private func prompt(_ feature: HoursFeature, values: [String: String] = [:]) -> String? {
    let file = shared.appending(path: "prompts/" + feature.promptFile)
    guard let template = try? String(contentsOf: file, encoding: .utf8) else { return nil }
    return Sentences.fill(template, values)
  }

  /// One feature's spec with no cloud models yet. Callers write `hoursSpec(.stub)` so the wiring gate sees the feature.
  func hoursSpec(_ feature: HoursFeature) -> FeatureSpec {
    FeatureSpec(id: feature.rawValue, mode: feature.mode, cloudModels: [],
                instructions: feature == .stub || feature == .note ? prompt(feature) : nil,
                deviceTimeout: .seconds(feature == .shift ? 20 : 90),
                deviceAnswerTokens: feature == .stub ? 1_200 : 900, deviceAfterCloud: false)
  }

  /// Every cloud capable read goes through here: when the route goes to the cloud the person is asked first (or the
  /// caller already showed the exact text: `approved`), and Not now keeps the read on the phone.
  func hoursAnswer<T: Generable>(_ spec: FeatureSpec, prompt: String, approved: Bool = false, generating type: T.Type,
                                 credentialClock: any HybridKit.Clock = SystemClock(),
                                 check: @escaping @Sendable (T) -> CheckResult = { _ in .pass }) async -> RunOutcome<T> {
    var spec = spec
    let feature = HoursFeature(rawValue: spec.id)
    let call = UUID()
    let router = hoursRouter(credentialClock: credentialClock) { [weak self] _ in
      guard let feature else { return }
      await self?.showHoursCredentialWait(for: feature, call: call)
    }
    if case let .success(route) = router.plan(spec), let name = route.cloudModel, let feature {
      let request = SendRequest(feature: feature.rawValue, title: feature.title, modelName: name, text: prompt)
      let yes = approved ? alreadyLogged(request) || recordSend(request) : await askBeforeCloud(request)
      if !yes { spec.cloudModels = [] }
    }
    defer {
      if hoursCredentialWaits[call] != nil { hoursCredentialWaits.removeValue(forKey: call) }
    }
    return await router.run(spec, prompt: prompt, generating: type, check: check)
  }

  /// Apple's on device model takes text only (the router sends a call with files to the cloud), and a schedule photo
  /// never goes up: F2 is device only. So an iPhone types the shifts until the kit has a device model that reads
  /// pictures; the screen and the read stay wired for that day.
  static let deviceReadsPictures = false
  var canReadSchedulePhoto: Bool { Self.deviceReadsPictures && gateState == .ready }

  private var hoursReadCloudModels: [String] {
    online && flags.isCloudOn ? config.modelList(ModelLists.lightKey) : []
  }

  func hoursReadModelCard(for feature: HoursFeature, line: String = "", demoPicture: Bool = false) -> Bool {
    if feature == .schedule { return !canReadSchedulePhoto && !demoPicture }
    guard gateState != .ready else { return false }
    switch feature {
    case .shift:
      return hoursReadCloudModels.isEmpty || (!line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                             && shiftCloudPreview(line, today: today()) == nil)
    case .note: return hoursReadCloudModels.isEmpty
    case .stub: return true
    case .schedule, .rules: return false
    }
  }

  /// Reads the row for the name as written from a schedule photo, on the device only. Rows are proposals: each one is
  /// saved as a planned shift only when the person confirms it.
  func readSchedule(_ picture: FilePart, name: String) async -> (days: [ScheduleAnswer.Day], side: SourceChip.Side?)? {
    let written = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !written.isEmpty, let instructions = prompt(.schedule, values: ["name_on_schedule": written]) else { return nil }
    let prompt = instructions + """

    For each day, also copy the start and end exactly as printed (including AM or PM, if present)
    as start_written and end_written. Keep start and end as your own 24 hour conversion.
    For example, a shift shown as 7:00–3:30 could have start_written "7:00", end_written "3:30",
    start "07:00", and end "15:30" if that is how the schedule reads.
    """
    var names = hoursNames
    if names.nameOnSchedule != written {
      names.nameOnSchedule = written
      guard saveHoursNames(names) else { return nil }
    }
    var files = [picture]
    #if DEBUG
    // The scripted device handles the fixture as text because the router accepts files only on cloud routes.
    if HoursDemo.scriptSchedule(picture, on: self) { files = [] }
    #endif
    let call = UUID()
    defer { hoursCredentialWaits.removeValue(forKey: call) }
    let router = hoursRouter { [weak self] _ in
      await self?.showHoursCredentialWait(for: .schedule, call: call)
    }
    let result = await router.run(hoursSpec(.schedule), prompt: prompt, files: files) { text in
      (try? JSONDecoder().decode(ScheduleAnswer.self, from: Data(text.utf8))) == nil
        ? .reject(reason: "schema", rule: "Return JSON with a days list.") : .pass
    }
    guard let answer = result.answer,
          let schedule = try? JSONDecoder().decode(ScheduleAnswer.self, from: Data(answer.value.utf8)) else {
      log("schedule_read", ["source": .word("none"), "rows": .number(0),
                            "result": .word(result.failure == .deviceMissing ? "blocked" : "failed")])
      return nil
    }
    let days = ScheduleCheck.checkSchedule(schedule, device: true)
    log("schedule_read", ["source": .word("device"), "rows": .number(min(999, days.count)),
                          "result": .word(days.isEmpty ? "blocked" : "success")])
    return (days, Self.side(answer.source, reported: answer.sourceReported))
  }

  /// One read row confirmed: saved as a planned shift from the schedule.
  func confirmScheduleShift(_ shift: ShiftInput) -> Bool {
    guard addShifts([shift]) else { return false }
    log("schedule_confirm", ["rows": .number(1)])
    return true
  }

  var shiftLineLimit: Int {
    let configured = config.number("line_max_chars").flatMap(Int.init(exactly:)) ?? 300
    return configured > 0 ? configured : 300
  }

  func readShiftLine(_ line: String) async -> ShiftReading {
    guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, line.count <= shiftLineLimit,
          let weekday = try? DayRef.weekday(today()) else { return .refused }
    let date = today()
    if let shifts = ShiftRules.readShiftByRules(line, today: date, zone: hoursZone) {
      log("shift_read", ["source": .word("rules"), "rows": .number(shifts.count), "result": .word("success")])
      return .ruled(shifts)
    }
    let text = CloudLine(line: line, date: date, weekday: S.t(HoursWords.weekdays[weekday]))
    let result = await runShift(text, spec: hoursSpec(.shift))
    switch result {
    case .answer:
      return shiftReading(result, text: text)
    case let .failed(kind, _):
      guard [.deviceMissing, .deviceBusy, .deviceQuota, .contextTooLong].contains(kind) else { return .refused }
      if !hoursReadCloudModels.isEmpty, let preview = shiftCloudPreview(line, today: date) {
        return .preview(preview)
      }
      return .manual
    }
  }

  private func shiftCloudPreview(_ line: String, today: String) -> CloudLine? {
    guard !privateStubWords.contains(where: { RuleCheck.containsDeviceOnly(line, fields: DeviceOnlyText(stubText: $0)) })
    else { return nil }
    return ShiftCheck.cloudPreview(line, today: today, deviceOnly: hoursNames.privateText)
  }

  func sendShiftLine(_ preview: CloudLine) async -> ShiftReading {
    let models = hoursReadCloudModels
    guard !models.isEmpty,
          !containsHoursPrivateText(preview.line),
          let input = ShiftCheck.cloudBody(preview.line, today: today(), deviceOnly: hoursNames.privateText,
                                         shownAndApproved: preview),
          shiftPrompt(input) != nil else { return .manual }
    // The person reviewed this exact line on the preview, so the send is only logged.
    var spec = hoursSpec(.shift)
    spec.mode = .onlyInCloud
    spec.allowedModes = [.onlyInCloud]
    spec.cloudModels = models
    let result = await runShift(input, spec: spec, approved: true)
    return shiftReading(result, text: input)
  }

  private func shiftPrompt(_ input: CloudLine) -> String? {
    prompt(.shift, values: ["line": input.line, "date": input.date, "weekday": input.weekday])
  }

  private func runShift(_ input: CloudLine, spec: FeatureSpec, approved: Bool = false) async -> RunOutcome<HoursShiftAnswer> {
    guard let prompt = shiftPrompt(input) else { return .failed(.badRequest, detail: HoursFeature.shift.rawValue) }
    let zone = hoursZone
    let deviceAnswer = spec.mode != .onlyInCloud
    #if DEBUG
    HoursDemo.scriptShift(input, on: self, reviewed: spec.mode == .onlyInCloud)
    #endif
    return await hoursAnswer(spec, prompt: prompt, approved: approved, generating: HoursShiftAnswer.self) { answer in
      if let _ = try? ShiftCheck.checkShiftLine(input.line, answer: answer.checkedInput, today: input.date, zone: zone,
                                               deviceAnswer: deviceAnswer) {
        return .pass
      }
      return .reject(reason: "shift_check", rule: "Use only the exact time words in the line.")
    }
  }

  private func shiftReading(_ result: RunOutcome<HoursShiftAnswer>, text: CloudLine) -> ShiftReading {
    guard let answer = result.answer,
          let shifts = try? ShiftCheck.checkShiftLine(text.line, answer: answer.value.checkedInput,
                                                      today: text.date, zone: hoursZone,
                                                      deviceAnswer: answer.source == .onDevice) else { return .refused }
    log("shift_read", ["source": .word(answer.source == .onDevice ? "device" : "cloud"),
                       "rows": .number(shifts.count), "result": .word("success")])
    return shifts.isEmpty ? .noTimes : .proposals(shifts, Self.side(answer.source, reported: answer.sourceReported))
  }

  func readStub(_ text: String) async -> (stub: CheckedStub, side: SourceChip.Side?)? {
    func logRead(_ source: String, _ result: String) {
      log("stub_read", ["source": .word(source), "input": .word("paste"), "result": .word(result)])
    }
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, ai.gate.isReady,
          !accountSwitching, !deletingData, prompt(.stub) != nil,
          putHoursPrivate("hours_stub_text", Self.sha(text), HoursStubText(stubText: text)) else {
      logRead("none", "blocked")
      return nil
    }
    #if DEBUG
    HoursDemo.scriptStub(text, on: self)
    #endif
    let call = UUID()
    defer { hoursCredentialWaits.removeValue(forKey: call) }
    let router = hoursRouter { [weak self] _ in
      await self?.showHoursCredentialWait(for: .stub, call: call)
    }
    let result = await router.run(hoursSpec(.stub), prompt: text, generating: HoursStubAnswer.self)
    guard let answer = result.answer else {
      logRead("none", "failed")
      return nil
    }
    logRead("device", "success")
    return (StubCheck.checkStub(answer.value.checkedInput, sourceText: text, device: true),
            Self.side(answer.source, reported: answer.sourceReported))
  }

  func prepareHoursQueue() async {
    await registerJob(kind: "f4_rules") { [weak self] job, model in
      guard let self else { throw HybridError(.cloudOff) }
      return try await self.readRulesJob(job, model: model)
    }
  }

  /// What the send sheet shows before a rule page goes up: the exact prompt, its model and size. Nil when the page holds
  /// a name or stub words, or when cloud help is not ready.
  func rulesSendRequest(_ text: String) -> SendRequest? {
    guard workspace != nil, !storeUnreadable, !accountSwitching, !deletingData, !containsHoursPrivateText(text),
          let body = RuleCheck.cloudBody(text, deviceOnly: hoursNames.privateText),
          let prompt = prompt(.rules, values: ["text": body.text]) else { return nil }
    let heavy = config.modelList(ModelLists.heavyKey)
    let models = heavy.isEmpty ? config.modelList(ModelLists.lightKey) : heavy
    return SendRequest(feature: HoursFeature.rules.rawValue, title: S.t("up.feature_f4_rules"),
                       modelName: models.first ?? "", text: prompt)
  }

  /// Called after Send on the sheet: the page is queued with a consent record for exactly that page.
  func sendRules(_ request: SendRequest, page: String) async -> Bool {
    guard let again = rulesSendRequest(page), again.text == request.text,
          let body = RuleCheck.cloudBody(page, deviceOnly: hoursNames.privateText) else { return false }
    await prepareHoursQueue()
    await queueChain?.value
    guard !accountSwitching, !deletingData else { return false }
    let before = Set(jobs.map(\.id))
    do {
      try await enqueue(kind: "f4_rules", feature: HoursFeature.rules.rawValue, payload: body.text)
    } catch {
      return false
    }
    guard jobs.contains(where: { !before.contains($0.id) }) else { return false }
    await runQueue()
    for job in jobs { _ = applyHoursRulesJob(job) }
    return true
  }

  private func readRulesJob(_ job: CloudJob, model: String) async throws -> String {
    guard workspace != nil, !accountSwitching, !deletingData, job.isApproved,
          !containsHoursPrivateText(job.payload),
          RuleCheck.cloudBody(job.payload, deviceOnly: hoursNames.privateText) != nil,
          let data = hoursData, let prompt = prompt(.rules, values: ["text": job.payload]) else { throw HybridError(.guardrail) }
    #if DEBUG
    HoursDemo.scriptRules(job.payload, on: self)
    #endif
    let heavy = config.modelList(ModelLists.heavyKey)
    var spec = hoursSpec(.rules)
    spec.cloudModels = heavy.isEmpty ? [model] : heavy
    // The send sheet showed this exact prompt before the job was queued, so the send is only logged.
    let result = await hoursAnswer(spec, prompt: prompt, approved: true, generating: HoursRulesAnswer.self)
    guard let answer = result.answer else { throw HybridError(result.failure ?? .other) }
    let checked = RuleCheck.checkRules(job.payload, answer: answer.value.checkedInput, data: data)
    let safe = checked.filter { !containsHoursPrivateText($0.quote) && !HoursWords.hasAccusation($0.quote) }
    let output = HoursRulesJobResult(cards: safe, readSource: answer.sourceReported ? answer.source : nil)
    return String(decoding: try JSONEncoder().encode(output), as: UTF8.self)
  }

  func applyHoursRulesJob(_ job: CloudJob) -> Bool {
    guard job.kind == HoursFeature.rules.rawValue, job.status == .done else { return false }
    if workspace != nil, store.records["applied_job/\(job.id)"] == nil, let result = job.result,
       let output = try? JSONDecoder().decode(HoursRulesJobResult.self, from: Data(result.utf8)), let data = hoursData {
      let checked = RuleCheck.checkRules(job.payload, answer: RuleAnswer(cards: output.cards), data: data)
      let cards: [(String, String, any Encodable)] = checked.enumerated().compactMap { index, card in
        guard !containsHoursPrivateText(card.quote), !HoursWords.hasAccusation(card.quote) else { return nil }
        let id = "\(job.id)-\(index)"
        let output = HoursRuleCard(id: id, topic: card.topic, quote: card.quote, sourceName: S.t("s12.page"))
        return (Self.cardsKind, id, output)
      }
      let saved = commitHours(cards + [("applied_job", job.id, AppliedJob(id: job.id, ruleSource: output.readSource))])
      log("hours_rules_read", ["source": .word("cloud"), "cards": .number(min(999, cards.count)),
                               "result": .word(saved ? "success" : "failed")])
    }
    return true
  }

  func writeHoursNote(for stub: HoursStub) async -> (note: HoursNote, side: SourceChip.Side?)? {
    guard let review = hoursReview(stub), let settings = hoursSettings,
          let request = Slots.cloudBody(kind: review.gap.state.rawValue, tone: "polite"),
          let data = try? JSONEncoder().encode(request) else {
      log("payroll_note_write", ["source": .word("none"), "result": .word("blocked")])
      return nil
    }
    let models = hoursReadCloudModels
    var note: Note?
    var side: SourceChip.Side?
    if prompt(.note) != nil, !models.isEmpty {
      let body = String(decoding: data, as: UTF8.self)
      #if DEBUG
      HoursDemo.scriptNote(on: self)
      #endif
      var spec = hoursSpec(.note)
      spec.cloudModels = models
      let result = await hoursAnswer(spec, prompt: body, generating: HoursNoteAnswer.self) { answer in
        Slots.checkNote(answer.checkedInput) ? .pass : .reject(reason: "note_slots", rule: "Keep each slot and omit all digits.")
      }
      if let answer = result.answer, Slots.checkNote(answer.value.checkedInput) {
        note = answer.value.checkedInput
        side = Self.side(answer.source, reported: answer.sourceReported)
      }
    }
    guard let template = try? HoursNote.template(model: note, shared: shared) else {
      log("payroll_note_write", ["source": .word(note == nil ? "builtin" : "cloud"), "result": .word("failed")])
      return nil
    }
    log("payroll_note_write", ["source": .word(note == nil ? "builtin" : "cloud"), "result": .word("success")])
    let names = hoursNames
    let gap = review.gap
    func noteHours(_ minutes: Int) -> String {
      HoursFormat.hours(minutes) + " h"
    }
    let values = [
      "NAME": names.ownName, "EMPLOYER": names.employerName,
      "PERIOD": HoursFormat.period(review.period),
      "HOURS_LOGGED": noteHours(gap.loggedMinutes),
      "HOURS_PAID": gap.paidMinutes.map(noteHours) ?? "",
      "GAP_HOURS": gap.gapMinutes.map { noteHours(abs($0)) } ?? "",
      "GAP_MONEY": gap.gapMoneyCents.map { HoursFormat.money(abs($0), currency: settings.currency) } ?? "",
    ]
    return (HoursNote(id: stub.id, note: HoursNote.fill(template, values: values), sentAt: nil), side)
  }
}
