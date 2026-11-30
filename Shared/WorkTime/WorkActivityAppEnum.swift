import AppIntents
import FrontstageCore

/// Tätigkeit als Parameter von Kurzbefehlen, Siri und Widget-Knöpfen (FR-20.7). Spiegelt `WorkActivity` Fall für
/// Fall; die Rohwerte sind dieselben, die Titel dieselben Schlüssel `workTime.activity.<raw>`.
///
/// Swift-Hinweis: Die App-Intents-Metadaten werden beim Bauen aus dem Quelltext gelesen. Titel müssen deshalb
/// wörtliche Schlüssel sein; aus `rawValue` zusammengesetzte Schlüssel würde das Werkzeug nicht finden.
enum WorkActivityAppEnum: String, AppEnum, CaseIterable {
  case teaching, preparation, grading, meetings, conversations, supervision, training
  case administration, events, other

  // Swift-Hinweis: Berechnete Eigenschaften mit wörtlichem Wert wie in Apples Landmarks-Beispiel. Eine gespeicherte
  // `static var … = …` wäre unter Swift 6 veränderlicher globaler Zustand, `static let` verlangte `Sendable`.
  static var typeDisplayRepresentation: TypeDisplayRepresentation {
    TypeDisplayRepresentation(name: "workTime.intent.activity.type")
  }

  static var caseDisplayRepresentations: [WorkActivityAppEnum: DisplayRepresentation] {
    [
      .teaching: DisplayRepresentation(title: "workTime.activity.teaching"),
      .preparation: DisplayRepresentation(title: "workTime.activity.preparation"),
      .grading: DisplayRepresentation(title: "workTime.activity.grading"),
      .meetings: DisplayRepresentation(title: "workTime.activity.meetings"),
      .conversations: DisplayRepresentation(title: "workTime.activity.conversations"),
      .supervision: DisplayRepresentation(title: "workTime.activity.supervision"),
      .training: DisplayRepresentation(title: "workTime.activity.training"),
      .administration: DisplayRepresentation(title: "workTime.activity.administration"),
      .events: DisplayRepresentation(title: "workTime.activity.events"),
      .other: DisplayRepresentation(title: "workTime.activity.other"),
    ]
  }

  init(_ activity: WorkActivity) {
    // Gleiche Rohwerte (Test `appEnumMirrorsWorkActivity`); der Rückfall greift nie.
    self = WorkActivityAppEnum(rawValue: activity.rawValue) ?? .other
  }

  var workActivity: WorkActivity { WorkActivity(raw: rawValue) }
}
