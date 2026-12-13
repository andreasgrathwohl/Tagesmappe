/// Bearbeiten des Zeitrasters ohne Zwischenfehler (FR-1.2, UI-22).
///
/// Wer am Rad dreht, durchläuft Zwischenstände. Statt jeden davon abzulehnen („Ende vor Beginn“, „Überschneidung“),
/// folgen die Änderungen festen Regeln wie im Kalender:
/// - **Beginn verschieben:** Die Stunde behält ihre Dauer, das Ende wandert mit.
/// - **Ende verschieben:** Die Dauer ändert sich. Landet das Ende auf oder vor dem Beginn, rutscht die Stunde als
///   Ganzes so, dass sie dort endet, und behält ihre Dauer.
/// - **Nachbarn weichen aus:** Eine Stunde, die danach mit einer anderen kollidiert, wird gerade so weit verschoben,
///   dass sie anstößt; ihre Dauer bleibt. Das setzt sich nach hinten bzw. vorn fort, solange es kollidiert.
/// - Kein Ergebnis (`nil`) nur, wenn dabei eine Stunde vor 0:00 beginnen oder nach 23:59 enden müsste, oder die
///   Stunde fehlt.
///
/// Die Reihenfolge der Stunden ist die ihrer Nummern.
extension BellSchedule {
  /// Beginn der Stunde `period` auf `start`; Dauer bleibt.
  public func movingStart(of period: Int, to start: TimeOfDay) -> BellSchedule? {
    guard let range = periods[period] else { return nil }
    let duration = range.upperBound.minutesSinceMidnight - range.lowerBound.minutesSinceMidnight
    let newStart = start.minutesSinceMidnight
    return resolving(period: period, start: newStart, end: newStart + duration)
  }

  /// Ende der Stunde `period` auf `end`; ändert die Dauer, liegt `end` nicht nach dem Beginn, rutscht die Stunde.
  public func movingEnd(of period: Int, to end: TimeOfDay) -> BellSchedule? {
    guard let range = periods[period] else { return nil }
    let oldStart = range.lowerBound.minutesSinceMidnight
    let newEnd = end.minutesSinceMidnight
    if newEnd > oldStart {
      return resolving(period: period, start: oldStart, end: newEnd)
    }
    let duration = range.upperBound.minutesSinceMidnight - oldStart
    return resolving(period: period, start: newEnd - duration, end: newEnd)
  }

  // MARK: - Intern

  /// Setzt die Stunde auf `start…end` (Minuten seit Mitternacht) und lässt die Nachbarn ausweichen.
  private func resolving(period: Int, start: Int, end: Int) -> BellSchedule? {
    let order = periods.keys.sorted()
    guard let index = order.firstIndex(of: period) else { return nil }
    // Swift-Hinweis: Ein Wörterbuch aus Tupeln `(start:, end:)` hält die Zwischenstände in Minuten; erst am Ende
    // entstehen wieder `TimeOfDay`-Werte, die außerhalb des Tages gar nicht darstellbar wären.
    var minutes: [Int: (start: Int, end: Int)] = [:]
    for key in order {
      if let range = periods[key] {
        minutes[key] = (range.lowerBound.minutesSinceMidnight, range.upperBound.minutesSinceMidnight)
      }
    }
    minutes[period] = (start, end)

    // Nach hinten: jede folgende Stunde beginnt frühestens am Ende der vorigen.
    var previousEnd = end
    for key in order[(index + 1)...] {
      guard let current = minutes[key] else { continue }
      if current.start < previousEnd {
        let shift = previousEnd - current.start
        minutes[key] = (current.start + shift, current.end + shift)
      }
      previousEnd = minutes[key]?.end ?? previousEnd
    }

    // Nach vorn: jede vorige Stunde endet spätestens am Beginn der nächsten.
    var nextStart = start
    for key in order[..<index].reversed() {
      guard let current = minutes[key] else { continue }
      if current.end > nextStart {
        let shift = current.end - nextStart
        minutes[key] = (current.start - shift, current.end - shift)
      }
      nextStart = minutes[key]?.start ?? nextStart
    }

    let lastMinute = 23 * 60 + 59
    var result: [Int: ClosedRange<TimeOfDay>] = [:]
    for (key, value) in minutes {
      guard value.start >= 0, value.end <= lastMinute, value.start < value.end else { return nil }
      result[key] =
        TimeOfDay(hour: value.start / 60, minute: value.start % 60)...TimeOfDay(
          hour: value.end / 60, minute: value.end % 60)
    }
    return BellSchedule(periods: result)
  }
}
