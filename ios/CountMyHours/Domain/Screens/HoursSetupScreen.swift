import CountMyHoursLogic
import SwiftUI

struct HoursSetupScreen: View {
  @Environment(AppModel.self) private var app
  let done: () -> Void
  @State private var rate = ""
  @State private var currency = Locale.current.currency?.identifier ?? "USD"
  @State private var period = PeriodKind.weekly
  @State private var anchor: Date?
  @State private var weekStart = 1
  @State private var ruleChoice = RuleChoice.preset
  @State private var threshold = ""
  @State private var multiplier = ""
  @State private var rounding = RoundingMinutes.none
  @State private var names = HoursNames()
  @State private var problem: String?

  private enum RuleChoice { case preset, weekly, daily, none }

  private var preset: FederalRule? { app.hoursData?.federalRules.first }

  var body: some View {
    HoursPageView(title: "s02.title") {
      HoursField(key: "s02.rate", value: $rate, keyboard: .decimalPad)
      HoursField(key: "s02.currency", value: $currency, keyboard: .asciiCapable)
      HStack {
        Text(S.t("s02.period")).font(T.body)
        Spacer()
        Picker(S.t("s02.period"), selection: $period) {
          Text(S.t("s02.period_weekly")).tag(PeriodKind.weekly)
          Text(S.t("s02.period_biweekly")).tag(PeriodKind.biweekly)
          Text(S.t("s02.period_semimonthly")).tag(PeriodKind.semimonthly)
          Text(S.t("s02.period_monthly")).tag(PeriodKind.monthly)
        }
        .labelsHidden()
        .accessibilityIdentifier("s02.period")
      }
      DatePicker(S.t("s02.anchor"), selection: Binding(
        get: { anchor ?? HoursPickerDate.date(app.today()) }, set: { anchor = $0 }), displayedComponents: .date)
        .accessibilityIdentifier("s02.anchor")
      HStack {
        Text(S.t("s02.week_start")).font(T.body)
        Spacer()
        Picker(S.t("s02.week_start"), selection: $weekStart) {
          ForEach(HoursWords.weekdays.indices, id: \.self) { day in
            Text(S.t(HoursWords.weekdays[day])).tag(day)
          }
        }
        .labelsHidden()
      }
      CardBox {
        VStack(alignment: .leading, spacing: T.space.cozy) {
          Text(S.t("s02.overtime")).font(T.bodyBold)
          if ruleChoice == .preset, let preset {
            Text(S.t("s02.preset")).font(T.smallBold)
            HoursRuleSource(source: preset.source, expanded: false)
            HoursAction(key: "s02.custom") { ruleChoice = .weekly }
          } else {
            Picker(S.t("s02.overtime"), selection: $ruleChoice) {
              if preset != nil { Text(S.t("s02.preset")).tag(RuleChoice.preset) }
              Text(S.t("s02.weekly")).tag(RuleChoice.weekly)
              Text(S.t("s02.daily")).tag(RuleChoice.daily)
              Text(S.t("s02.none")).tag(RuleChoice.none)
            }
            .labelsHidden()
            if ruleChoice == .weekly || ruleChoice == .daily {
              HoursField(key: "s02.threshold", value: $threshold, keyboard: .decimalPad)
              HoursField(key: "s02.multiplier", value: $multiplier, keyboard: .decimalPad)
            }
          }
        }
      }
      HStack {
        Text(S.t("s02.rounding")).font(T.body)
        Spacer()
        Picker(S.t("s02.rounding"), selection: $rounding) {
          ForEach(app.hoursData?.rounding.options ?? [], id: \.minutes) { option in
            Text(option.words ?? S.t("s02.rounding_off")).tag(option.minutes)
          }
        }
        .labelsHidden()
        .accessibilityIdentifier("s02.rounding")
      }
      HoursField(key: "s02.own_name", value: $names.ownName)
      HoursField(key: "s02.employer_name", value: $names.employerName)
      HoursField(key: "s06.name", value: $names.nameOnSchedule)
    } footer: {
      VStack(spacing: T.space.cozy) {
        if let problem { ErrorLine(text: S.t(problem)) }
        HoursAction(key: "s02.start", primary: true, action: start)
      }
    }
  }

  private var overtime: OvertimeRule? {
    switch ruleChoice {
    case .preset:
      return preset?.rule
    case .none:
      return OvertimeRule.none
    case .weekly, .daily:
      guard let threshold = Double(threshold), threshold.isFinite, threshold >= 0,
            let multiplier = Double(multiplier), multiplier.isFinite, multiplier >= 0 else { return nil }
      return ruleChoice == .weekly ? .weekly(thresholdHours: threshold, multiplier: multiplier)
                                   : .daily(thresholdHours: threshold, multiplier: multiplier)
    }
  }

  private func start() {
    let code = currency.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard rate.wholeMatch(of: /[0-9]+(?:[.,][0-9]{1,2})?/) != nil,
          let amount = Decimal(string: rate.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US")),
          code.wholeMatch(of: /[A-Z]{3}/) != nil, let overtime else {
      problem = "s02.invalid"
      return
    }
    let setup = HoursSettings(rate: amount, currency: code, periodKind: period,
                              periodAnchor: anchor.map(HoursPickerDate.day) ?? app.today(), weekStart: weekStart,
                              overtime: overtime, rounding: rounding)
    if app.startHours(setup, names: names) { done() }
    else { problem = "setup.save_failed" }
  }
}
