import CountMyHoursLogic
import SwiftUI

struct HoursWeekScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dynamicTypeSize) private var textSize
  let workspace: Workspace
  let add: () -> Void
  let schedule: () -> Void
  let check: () -> Void
  let openShift: (String) -> Void
  @Binding var selectedDay: String?

  static func scheduleKey(canReadSchedulePhoto: Bool) -> String {
    canReadSchedulePhoto ? "s03.schedule" : "s03.schedule_typed"
  }

  private var firstDay: String {
    let dayToShow = selectedDay ?? app.today()
    let starts = app.hoursSettings?.weekStart ?? 1
    let day = (try? DayRef.weekday(dayToShow)) ?? starts
    return (try? DayRef.addDays(dayToShow, -((day - starts + 7) % 7))) ?? dayToShow
  }

  var body: some View {
    let days = (0..<7).compactMap { try? DayRef.addDays(firstDay, $0) }
    let shifts = app.hoursShifts
    let weekShifts = shifts.filter { shift in
      guard !shift.input.struck else { return false }
      if days.contains(shift.input.date) { return true }
      return ((try? Time.splitShiftDays(shift.input.timing)) ?? []).contains { days.contains($0.date) }
    }
    let dayMinutes = workedDays(shifts)
    let period = app.hoursSettings?.period(on: selectedDay ?? app.today())
    let weekTotal = days.reduce(0) { $0 + dayMinutes[$1, default: 0] }
    let periodTotal = period.flatMap { period in
      try? app.hoursSettings?.totals(shifts, in: period).loggedMinutes
    }
    let short = app.hoursStubs.contains { stub in
      guard stub.verdict.state == .short, let period = stub.period, let last = days.last else { return false }
      return period.start <= last && period.end >= firstDay
    }

    HoursPageView(title: "s03.title") {
      if app.hoursSettings == nil { Text(workspace.name).font(T.bodyBold) }
      PunchCard {
        HStack {
          Button { move(-7) } label: { SymbolIcon(T.icon.chevronLeft).frame(minWidth: T.size.touch, minHeight: T.size.touch) }
            .accessibilityLabel(S.t("s03.previous_week"))
          Spacer()
          Text(HoursFormat.week(firstDay)).font(T.bodyBold)
          Spacer()
          Button { move(7) } label: { SymbolIcon(T.icon.chevronRight).frame(minWidth: T.size.touch, minHeight: T.size.touch) }
            .accessibilityLabel(S.t("s03.next_week"))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -T.pad)
        // Seven day names do not fit one row at the accessibility sizes on a 320 point phone: four per row then.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: textSize.isAccessibilitySize ? 4 : max(days.count, 1))) {
          ForEach(days, id: \.self) { day in
            let minutes = dayMinutes[day, default: 0]
            let weekday = (try? DayRef.weekday(day)) ?? 0
            let label = S.t(HoursWords.weekdays[weekday])
            let outline = short && day == days.last(where: { dayMinutes[$0, default: 0] > 0 })
            VStack(spacing: T.space.cozy) {
              Text(label.prefix(2)).font(T.smallBold)
              WeekPunch(worked: minutes > 0, outline: outline)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(S.t("s03.day_hours", ["day": label, "hours": HoursFormat.hours(minutes)]))
          }
        }
        VStack(alignment: .leading, spacing: T.space.none) {
          Text(S.t("s03.week_hours")).font(T.smallBold)
          Text(HoursFormat.hours(weekTotal)).font(T.hours).minimumScaleFactor(0.5).lineLimit(1)
            .accessibilityIdentifier("s03.week_total")
        }
        TearRule()
        VStack(spacing: T.space.tight) {
          HoursValue(key: "s03.period_hours", value: periodTotal.map(HoursFormat.hours) ?? S.t("s08.blank"), large: true)
          if let period, let next = try? DayRef.addDays(period.end, 1) {
            HoursValue(key: "s03.next_period_start", value: HoursFormat.day(next), large: true)
          }
        }
      }

      HoursAction(key: "s03.add_shift", primary: true, icon: T.icon.plus, action: add)
      HoursButtonPair {
        HoursAction(key: Self.scheduleKey(canReadSchedulePhoto: app.canReadSchedulePhoto), id: "s03.schedule", action: schedule)
        HoursAction(key: "s03.check_stub", action: check).disabled(app.hoursSettings == nil)
      }
      if weekShifts.isEmpty {
        Text(S.t("s03.empty")).font(T.small).foregroundStyle(T.p.secondText)
      } else {
        ListCard {
          ForEach(weekShifts, id: \.input.id) { shift in
            HoursShiftRow(shift: shift) { openShift(shift.input.id) }
          }
        }
      }
    }
  }

  private func move(_ days: Int) {
    if let day = try? DayRef.addDays(selectedDay ?? app.today(), days) { selectedDay = day }
  }

  private func workedDays(_ shifts: [Shift]) -> [String: Int] {
    var result: [String: Int] = [:]
    for shift in shifts where !shift.input.struck && !shift.input.planned {
      let days = (try? Time.splitShiftDays(shift.input.timing)) ?? []
      for day in days { result[day.date, default: 0] += day.minutes }
    }
    return result
  }
}

struct HoursShiftRow: View {
  let shift: Shift
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      HStack {
        VStack(alignment: .leading, spacing: T.space.tight) {
          Text(HoursFormat.day(shift.input.date)).font(T.bodyBold)
          Text(HoursFormat.timeRange(shift.input.start, shift.input.end))
            .font(T.money(17, .medium))
          if shift.input.struck { Text(S.t("s05.deleted")).font(T.smallBold).foregroundStyle(T.p.error) }
          if shift.input.planned { Text(S.t("s06.planned")).font(T.smallBold).foregroundStyle(T.p.waiting) }
        }
        Spacer()
        SymbolIcon(T.icon.chevronRight)
      }
      .strikethrough(shift.input.struck)
      .padding(.vertical, T.pad).padding(.leading, T.space.choice).padding(.trailing, T.pad)
      .frame(minHeight: T.size.cardRowTall)
      .foregroundStyle(T.p.text)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("shift." + shift.input.id)
  }
}
