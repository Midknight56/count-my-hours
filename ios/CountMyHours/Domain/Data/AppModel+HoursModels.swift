import CountMyHoursLogic
import Foundation
import HybridKit

nonisolated enum HoursFeature: String {
  case shift = "f1_shift"
  case schedule = "f2_schedule"
  case stub = "f3_stub"
  case rules = "f4_rules"
  case note = "f5_note"

  var promptFile: String { rawValue + ".txt" }

  func spec(cloudModels: [String] = [], instructions: String? = nil, reviewed: Bool = false) -> FeatureSpec {
    let mode: InferenceMode
    switch self {
    case .shift: mode = reviewed ? .onlyInCloud : .preferOnDevice
    case .schedule, .stub: mode = .onlyOnDevice
    case .rules: mode = .onlyInCloud
    case .note: mode = .preferInCloud
    }
    return FeatureSpec(id: rawValue, mode: mode, cloudModels: cloudModels, instructions: instructions,
                       deviceAnswerTokens: self == .stub ? 1_200 : 900, deviceAfterCloud: false)
  }
}

enum ShiftReading {
  case manual
  case refused
  case noTimes
  case preview(CloudLine)
  case proposals([ProposedShift])
}

extension AppModel {
  var hoursZone: String { TimeZone.current.identifier }

  private var hoursRouter: HybridRouter {
    HybridRouter(backend: ai.backend, gate: ai.gate, signal: flags, cloudSwitch: flags, ledger: ai.ledger)
  }

  private func prompt(_ feature: HoursFeature, values: [String: String] = [:]) -> String? {
    let file = shared.appending(path: "prompts/" + feature.promptFile)
    guard let template = try? String(contentsOf: file, encoding: .utf8) else { return nil }
    return Sentences.fill(template, values)
  }

  var shiftLineLimit: Int {
    let configured = config.number("line_max_chars").flatMap(Int.init(exactly:)) ?? 300
    return configured > 0 ? configured : 300
  }

  func readShiftLine(_ line: String) async -> ShiftReading {
    guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, line.count <= shiftLineLimit,
          let weekday = try? DayRef.weekday(today()) else { return .refused }
    let date = today()
    let text = CloudLine(line: line, date: date, weekday: S.t(HoursWords.weekdays[weekday]))
    let result = await runShift(text, spec: HoursFeature.shift.spec())
    switch result {
    case .answer:
      return shiftReading(result, text: text)
    case let .failed(kind, _):
      guard [.deviceMissing, .deviceBusy, .deviceQuota, .contextTooLong].contains(kind) else { return .refused }
      if online, flags.isCloudOn, !config.modelList(ModelLists.lightKey).isEmpty,
         !privateStubWords.contains(where: { RuleCheck.containsDeviceOnly(line, fields: DeviceOnlyText(stubText: $0)) }),
         let preview = ShiftCheck.cloudPreview(line, today: date, deviceOnly: hoursNames.privateText) {
        return .preview(preview)
      }
      return .manual
    }
  }

  func sendShiftLine(_ preview: CloudLine) async -> ShiftReading {
    let models = config.modelList(ModelLists.lightKey)
    guard online, flags.isCloudOn, !models.isEmpty,
          !containsHoursPrivateText(preview.line),
          let input = ShiftCheck.cloudBody(preview.line, today: today(), deviceOnly: hoursNames.privateText,
                                         shownAndApproved: preview),
          let prompt = shiftPrompt(input),
          recordSend(SendRequest(feature: HoursFeature.shift.rawValue, title: S.t("s04.title"),
                                 modelName: models[0], text: prompt)) else { return .manual }
    let result = await runShift(input, spec: HoursFeature.shift.spec(cloudModels: models, reviewed: true))
    return shiftReading(result, text: input)
  }

  private func shiftPrompt(_ input: CloudLine) -> String? {
    prompt(.shift, values: ["line": input.line, "date": input.date, "weekday": input.weekday])
  }

  private func runShift(_ input: CloudLine, spec: FeatureSpec) async -> RunOutcome<HoursShiftAnswer> {
    guard let prompt = shiftPrompt(input) else { return .failed(.badRequest, detail: HoursFeature.shift.rawValue) }
    let zone = hoursZone
    #if DEBUG
    HoursDemo.scriptShift(input, on: self, reviewed: spec.mode == .onlyInCloud)
    #endif
    return await hoursRouter.run(spec, prompt: prompt, generating: HoursShiftAnswer.self) { answer in
      if let _ = try? ShiftCheck.checkShiftLine(input.line, answer: answer.checkedInput, today: input.date, zone: zone) {
        return .pass
      }
      return .reject(reason: "shift_check", rule: "Use only the exact time words in the line.")
    }
  }

  private func shiftReading(_ result: RunOutcome<HoursShiftAnswer>, text: CloudLine) -> ShiftReading {
    guard let answer = result.answer,
          let shifts = try? ShiftCheck.checkShiftLine(text.line, answer: answer.value.checkedInput,
                                                      today: text.date, zone: hoursZone) else { return .refused }
    log("shift_read", ["source": .word(answer.source == .onDevice ? "device" : "cloud"),
                       "rows": .number(shifts.count), "result": .word("success")])
    return shifts.isEmpty ? .noTimes : .proposals(shifts)
  }

  func readStub(_ text: String) async -> CheckedStub? {
    func logRead(_ source: String, _ result: String) {
      log("stub_read", ["source": .word(source), "input": .word("paste"), "result": .word(result)])
    }
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, ai.gate.isReady,
          !accountSwitching, !deletingData, let instructions = prompt(.stub),
          putHoursPrivate("hours_stub_text", Self.sha(text), HoursStubText(stubText: text)) else {
      logRead("none", "blocked")
      return nil
    }
    #if DEBUG
    HoursDemo.scriptStub(text, on: self)
    #endif
    let result = await hoursRouter.run(HoursFeature.stub.spec(instructions: instructions),
                                       prompt: text, generating: HoursStubAnswer.self)
    guard let answer = result.answer else {
      logRead("none", "failed")
      return nil
    }
    logRead("device", "success")
    return StubCheck.checkStub(answer.value.checkedInput, sourceText: text)
  }

  func prepareHoursQueue() async {
    await registerJob(kind: HoursFeature.rules.rawValue) { [weak self] job, model in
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
    let result = await hoursRouter.run(HoursFeature.rules.spec(cloudModels: heavy.isEmpty ? [model] : heavy),
                                       prompt: prompt, generating: HoursRulesAnswer.self)
    guard let answer = result.answer else { throw HybridError(result.failure ?? .other) }
    let checked = RuleCheck.checkRules(job.payload, answer: answer.value.checkedInput, data: data)
    let safe = checked.filter { !containsHoursPrivateText($0.quote) && !HoursWords.hasAccusation($0.quote) }
    return String(decoding: try JSONEncoder().encode(RuleAnswer(cards: safe)), as: UTF8.self)
  }

  func applyHoursRulesJob(_ job: CloudJob) -> Bool {
    guard job.kind == HoursFeature.rules.rawValue, job.status == .done else { return false }
    if workspace != nil, store.records["applied_job/\(job.id)"] == nil, let result = job.result,
       let answer = try? JSONDecoder().decode(RuleAnswer.self, from: Data(result.utf8)), let data = hoursData {
      let checked = RuleCheck.checkRules(job.payload, answer: answer, data: data)
      let cards: [(String, String, any Encodable)] = checked.enumerated().compactMap { index, card in
        guard !containsHoursPrivateText(card.quote), !HoursWords.hasAccusation(card.quote) else { return nil }
        let id = "\(job.id)-\(index)"
        let output = HoursRuleCard(id: id, topic: card.topic, quote: card.quote, sourceName: S.t("s12.page"))
        return (Self.cardsKind, id, output)
      }
      let saved = commitHours(cards + [("applied_job", job.id, AppliedJob(id: job.id))])
      log("hours_rules_read", ["source": .word("cloud"), "cards": .number(min(999, cards.count)),
                               "result": .word(saved ? "success" : "failed")])
    }
    return true
  }

  func writeHoursNote(for stub: HoursStub) async -> HoursNote? {
    guard let review = hoursReview(stub), let settings = hoursSettings,
          let request = Slots.cloudBody(kind: review.gap.state.rawValue, tone: "polite"),
          let data = try? JSONEncoder().encode(request) else {
      log("payroll_note_write", ["source": .word("none"), "result": .word("blocked")])
      return nil
    }
    let ready = flags.isCloudOn && online
    let models = ready ? config.modelList(ModelLists.lightKey) : []
    var note: Note?
    if let instructions = prompt(.note), !models.isEmpty {
      let body = String(decoding: data, as: UTF8.self)
      #if DEBUG
      HoursDemo.scriptNote(on: self)
      #endif
      let result = await hoursRouter.run(HoursFeature.note.spec(cloudModels: models, instructions: instructions),
                                         prompt: body, generating: HoursNoteAnswer.self) { answer in
        Slots.checkNote(answer.checkedInput) ? .pass : .reject(reason: "note_slots", rule: "Keep each slot and omit all digits.")
      }
      note = result.answer?.value.checkedInput
    }
    guard let template = try? HoursNote.template(model: note, shared: shared) else {
      log("payroll_note_write", ["source": .word(note == nil ? "builtin" : "cloud"), "result": .word("failed")])
      return nil
    }
    log("payroll_note_write", ["source": .word(note == nil ? "builtin" : "cloud"), "result": .word("success")])
    let names = hoursNames
    let gap = review.gap
    let values = [
      "NAME": names.ownName, "EMPLOYER": names.employerName,
      "PERIOD": HoursFormat.period(review.period),
      "HOURS_LOGGED": HoursFormat.hours(gap.loggedMinutes),
      "HOURS_PAID": gap.paidMinutes.map(HoursFormat.hours) ?? "",
      "GAP_HOURS": gap.gapMinutes.map { HoursFormat.hours(abs($0)) } ?? "",
      "GAP_MONEY": gap.gapMoneyCents.map { HoursFormat.money(abs($0), currency: settings.currency) } ?? "",
    ]
    return HoursNote(id: stub.id, note: HoursNote.fill(template, values: values), sentAt: nil)
  }
}
