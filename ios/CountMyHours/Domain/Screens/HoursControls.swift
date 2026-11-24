import CountMyHoursLogic
import SwiftUI

struct HoursPageView<Content: View, Footer: View>: View {
  let title: String
  var back: (() -> Void)?
  @ViewBuilder var content: () -> Content
  @ViewBuilder var footer: () -> Footer

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      HStack {
        Text(S.t(title)).font(T.title).accessibilityAddTraits(.isHeader)
        Spacer()
        if let back {
          Button(S.t("common.back"), action: back)
            .buttonStyle(QuietButtonStyle()).accessibilityIdentifier("common.back")
        }
      }
      .padding(.horizontal, T.edge)
      .padding(.top, T.pad)
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap) { content() }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
      .scrollDismissesKeyboard(.interactively)
      footer().padding(.horizontal, T.edge).padding(.bottom, T.pad)
    }
    .foregroundStyle(T.p.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(T.p.background)
  }
}

extension HoursPageView where Footer == EmptyView {
  init(title: String, back: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
    self.init(title: title, back: back, content: content, footer: { EmptyView() })
  }
}

struct HoursAction: View {
  let key: String
  var id: String?
  var primary = false
  let action: () -> Void

  var body: some View {
    if primary {
      button.buttonStyle(.sandbag)
    } else {
      button.buttonStyle(.sandbagSecond)
    }
  }

  private var button: some View {
    Button(S.t(key), action: action).accessibilityIdentifier(id ?? key)
  }
}

struct HoursField: View {
  let key: String
  @Binding var value: String
  var hint = ""
  var label: String?
  var keyboard = UIKeyboardType.default
  var multiline = false

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      let title = label ?? S.t(key)
      Text(title).font(T.smallBold).foregroundStyle(T.p.secondText)
      TextField(title, text: $value, prompt: Text(hint).foregroundStyle(T.p.secondText),
                axis: multiline ? .vertical : .horizontal)
        .font(T.body)
        .accessibilityIdentifier(key)
        .keyboardType(keyboard)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(T.pad)
        .frame(minHeight: T.size.field)
        .background(T.p.raised, in: RoundedRectangle(cornerRadius: T.radius.field))
    }
  }
}

struct HoursValue: View {
  let key: String
  let value: String
  var id: String?

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(S.t(key)).font(T.smallBold).foregroundStyle(T.p.secondText)
      Spacer(minLength: T.gap)
      Text(value).font(T.moneySmall).multilineTextAlignment(.trailing)
        .accessibilityIdentifier(id ?? key + ".value")
    }
  }
}

struct HoursRuleSource: View {
  let source: RuleSource
  var expanded = true

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Link(destination: source.url) {
        Text(source.sourceName).font(T.smallBold).multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if expanded {
        Text(source.section).font(T.small)
        Text(source.quote).font(T.small).foregroundStyle(T.p.secondText)
        Text(S.t("s12.read_date", ["date": HoursFormat.day(source.readDate)])).font(T.small)
      }
    }
  }
}

enum HoursPickerDate {
  static func date(_ day: String) -> Date {
    if let parts = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false)
      .parse(day + "T12:00:00Z") {
      let utc = Calendar(identifier: .iso8601)
      var calendar = utc
      calendar.timeZone = .gmt
      return Calendar.current.date(from: calendar.dateComponents([.year, .month, .day], from: parts)) ?? parts
    }
    return .now
  }

  static func day(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }

  static func clock(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
  }

  static func time(_ clock: String) -> Date {
    let parts = clock.split(separator: ":").compactMap { Int($0) }
    return Calendar.current.date(bySettingHour: parts.first ?? 0, minute: parts.last ?? 0, second: 0, of: .now) ?? .now
  }
}

/// A label and its control side by side; at the accessibility sizes the label sits above, so no word breaks.
struct HoursLabeledRow<Control: View>: View {
  let label: String
  @ViewBuilder var control: () -> Control
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: T.space.cozy) {
        Text(label).font(T.body)
        control()
      }
    } else {
      HStack {
        Text(label).font(T.body)
        Spacer()
        control()
      }
    }
  }
}

/// A date or time picker whose label moves above it at the accessibility sizes.
struct HoursDatePicker: View {
  let label: String
  @Binding var selection: Date
  let components: DatePickerComponents
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: T.space.cozy) {
        Text(label).font(T.body).accessibilityHidden(true)
        DatePicker(label, selection: $selection, displayedComponents: components).labelsHidden()
      }
    } else {
      DatePicker(label, selection: $selection, displayedComponents: components)
    }
  }
}
