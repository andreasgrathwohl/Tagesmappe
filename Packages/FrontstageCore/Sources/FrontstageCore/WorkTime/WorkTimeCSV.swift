import Foundation

/// Beschriftungen der CSV (aus der App, lokalisiert); der Kern kennt keine Oberflächentexte.
public struct WorkTimeCSVLabels: Sendable {
  public var activity: [WorkActivity: String]
  public var timer: String
  public var manual: String
  public var timetable: String

  public init(activity: [WorkActivity: String], timer: String, manual: String, timetable: String) {
    self.activity = activity
    self.timer = timer
    self.manual = manual
    self.timetable = timetable
  }
}

/// CSV-Export der Arbeitszeit: UTF-8 mit BOM, CRLF, Semikolon (Excel-tauglich).
public enum WorkTimeCSV {
  public static let header = "Datum;Beginn;Ende;Stunden;Tätigkeit;Klasse;Fach;Notiz;Herkunft"

  public static func make(
    entries: [WorkTimeEntry], teaching: [TeachingSession], range: ClosedRange<CalendarDay>,
    calendar: Calendar, labels: WorkTimeCSVLabels
  ) -> Data {
    // Sortierschlüssel: Tag, Minute (ohne Uhrzeit = 0), Eingangsreihenfolge.
    var rows: [(day: Int, minute: Int, fields: [String])] = []

    for entry in entries {
      guard let end = entry.end else { continue }
      // Wie im Bericht (`WorkTimeReport`): an Mitternacht geteilt, je Tagesanteil eine Zeile, am Zeitraum
      // abgeschnitten; ein Anteil unter einer halben Minute entfällt.
      for slice in WorkTimeSlicer.slices(start: entry.start, end: end, calendar: calendar)
      where range.contains(slice.day) {
        let minutes = Int(slice.minutes.rounded())
        guard minutes > 0 else { continue }
        let begin = TimeOfDay(slice.start, calendar: calendar)
        rows.append(
          (
            slice.day.dayNumber, begin.minutesSinceMidnight,
            [
              dateText(slice.day), timeText(begin), timeText(TimeOfDay(slice.end, calendar: calendar)),
              hoursText(minutes), labels.activity[entry.activity] ?? entry.activity.rawValue,
              entry.schoolClass?.normalized ?? "", entry.subjectText ?? "", entry.note ?? "",
              entry.origin == .manual ? labels.manual : labels.timer,
            ]
          ))
      }
    }
    for session in teaching where range.contains(session.day) {
      rows.append(
        (
          session.day.dayNumber, session.time?.lowerBound.minutesSinceMidnight ?? 0,
          [
            dateText(session.day), session.time.map { timeText($0.lowerBound) } ?? "",
            session.time.map { timeText($0.upperBound) } ?? "", hoursText(session.minutes),
            labels.activity[.teaching] ?? WorkActivity.teaching.rawValue,
            session.schoolClass.normalized, session.subject.display, "", labels.timetable,
          ]
        ))
    }

    // Swift-Hinweis: `sorted` ist nicht stabil; der Index als dritter Schlüssel macht es eindeutig.
    let sorted = rows.enumerated().sorted {
      ($0.element.day, $0.element.minute, $0.offset)
        < ($1.element.day, $1.element.minute, $1.offset)
    }.map(\.element)

    var text = header + "\r\n"
    for row in sorted { text += row.fields.map(quote).joined(separator: ";") + "\r\n" }
    return Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8)
  }

  // Zahlen und Datum von Hand, nicht über Formatter: unabhängig von Locale und Plattform.
  private static func pad2(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }

  private static func dateText(_ day: CalendarDay) -> String {
    let year = String(day.year)
    let paddedYear = String(repeating: "0", count: max(0, 4 - year.count)) + year
    return "\(pad2(day.day)).\(pad2(day.month)).\(paddedYear)"
  }

  private static func timeText(_ time: TimeOfDay) -> String {
    "\(pad2(time.hour)):\(pad2(time.minute))"
  }

  /// Minuten als Stunden mit zwei Nachkommastellen und Komma (kaufmännisch gerundet).
  private static func hoursText(_ minutes: Int) -> String {
    let hundredths = (minutes * 200 + 60) / 120
    return "\(hundredths / 100),\(pad2(hundredths % 100))"
  }

  private static func quote(_ field: String) -> String {
    // Swift-Hinweis: "\r\n" ist ein einzelnes Character und gleicht weder "\n" noch "\r";
    // deshalb über die Unicode-Skalare prüfen.
    guard field.unicodeScalars.contains(where: { $0 == ";" || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
      return field
    }
    return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
  }
}
