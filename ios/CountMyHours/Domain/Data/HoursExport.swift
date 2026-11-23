import CoreText
import CountMyHoursLogic
import Foundation
import UIKit

enum HoursExport: String {
  case csv, pdf, copy

  var extensionName: String { self == .copy ? "pdf" : rawValue }

  func content(for records: [ShiftRecord], data: SharedData) throws -> Data {
    switch self {
    case .csv: try Record.buildCSV(records, data: data)
    case .pdf, .copy: Self.pdf(records)
    }
  }

  private static func pdf(_ records: [ShiftRecord]) -> Data {
    let page = CGRect(x: 0, y: 0, width: 612, height: 792)
    let margin: CGFloat = 40
    let width = page.width - margin * 2
    let normal: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black]
    let heading: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 19), .foregroundColor: UIColor.black]
    let contents = NSMutableAttributedString()
    func line(_ value: String) {
      contents.append(NSAttributedString(string: value + "\n", attributes: normal))
    }
    func field(_ key: String, _ value: String) { line(S.t(key) + ": " + value) }
    if records.isEmpty { line(S.t("s11.empty")) }
    for record in records {
      let shift = record.shift.input
      field("s11.col_date", shift.date)
      field("s11.col_start", shift.start)
      field("s11.col_end", shift.end)
      field("s11.col_break", String(shift.unpaidBreakMinutes))
      field("s11.col_source", S.t("s11.source_" + shift.source.rawValue))
      field("s11.col_entered", record.shift.enteredAt)
      if shift.struck { line(S.t("s05.deleted")) }
      if shift.planned { field("s11.col_planned", S.t("s11.yes")) }
      if !shift.note.isEmpty { field("s11.col_note", shift.note) }
      for revision in record.revisions {
        field("s11.col_changed", revision.at)
        field("s11.col_field", revision.hoursTitle)
        field("s11.col_old", revision.old.hoursDescription)
        field("s11.col_new", revision.new.hoursDescription)
      }
      line("")
    }

    let framesetter = CTFramesetterCreateWithAttributedString(contents)
    let area = CGPath(rect: CGRect(x: margin, y: margin, width: width, height: page.height - margin * 2 - 34), transform: nil)
    return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
      var offset = 0
      while offset < contents.length {
        context.beginPage()
        (S.t("s11.title") as NSString).draw(at: CGPoint(x: margin, y: margin), withAttributes: heading)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), area, nil)
        let count = CTFrameGetVisibleStringRange(frame).length
        guard count > 0 else { break }
        let drawing = context.cgContext
        drawing.saveGState()
        drawing.translateBy(x: 0, y: page.height)
        drawing.scaleBy(x: 1, y: -1)
        drawing.textMatrix = .identity
        CTFrameDraw(frame, drawing)
        drawing.restoreGState()
        offset += count
      }
    }
  }
}

extension AppModel {
  func exportHours(_ format: HoursExport) -> URL? {
    guard !hoursExportBlocked, !storeUnreadable, !deletingData, !accountSwitching, let data = hoursData else { return nil }
    do {
      let file = exportFolder.appending(path: Dates.newId()).appending(path: "count-my-hours-" + today())
        .appendingPathExtension(format.extensionName)
      let content = try format.content(for: hoursRecord, data: data)
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try content.write(to: file, options: [.atomic, .completeFileProtection])
      log("hours_record_export", ["format": .word(format.rawValue), "result": .word("success")])
      return file
    } catch {
      log("hours_record_export", ["format": .word(format.rawValue), "result": .word("failed")])
      return nil
    }
  }
}

extension Revision {
  var hoursTitle: String {
    S.t(field == .unpaidBreakMinutes ? "s11.col_break" : "s11.col_" + field.rawValue)
  }
}

extension RevisionValue {
  var hoursDescription: String {
    switch self {
    case let .text(value): value
    case let .minutes(value): String(value)
    case let .flag(value): S.t(value ? "s11.yes" : "s11.no")
    }
  }
}
