/// Welche Datensätze ein Gerät mit dem Datenordner in OneDrive abgleicht (FR-20.10, ADR-0025).
///
/// Dateien außerhalb des Umfangs liest, schreibt und entfernt das Gerät nie. Eltern und Kinder (Beziehungen im
/// Datenmodell) müssen auf derselben Seite liegen: Das Zusammenführen Doppelter entscheidet auch nach den Kindern und
/// löschte sonst Eltern, deren Kinder das Gerät nur nicht kennt.
public enum SyncScope: Hashable, Sendable {
  case full
  /// iPhone: Stundenplan und Arbeitszeit, ohne Material, Stiftnotizen, Tafel und Sitzplan-Daten.
  case workTime

  public var models: Set<SyncModel> {
    switch self {
    case .full: Set(SyncModel.allCases)
    case .workTime:
      [
        .timetable, .timetableEntry, .nonTeachingPeriod, .scheduleChange, .schoolYear, .coursePlan, .planWeek,
        .assessment, .theme, .workTimeEntry, .workTimeSettings,
      ]
    }
  }

  public func contains(_ model: SyncModel) -> Bool { models.contains(model) }

  /// `library.json` gehört immer dazu, fremde Dateien nie.
  public func contains(path: String) -> Bool {
    switch RemoteLayout.classify(path: path) {
    case .library?: true
    case .record(let model, _)?, .conflictCopy(let model, _)?, .attachment(let model, _, _, _)?,
      .attachmentCopy(let model, _)?:
      contains(model)
    case nil: false
    }
  }
}
