import AppIntents
import FrontstageCore

/// Tätigkeit als Parameter von Kurzbefehlen, Siri und Widget-Knöpfen (FR-20.7). Spiegelt `WorkActivity` Fall für
/// Fall; die Rohwerte sind dieselben. Siri und Kurzbefehle zeigen den Kurznamen (`workTime.activity.short.<raw>`,
/// leicht zu sprechen), darunter den vollen Titel; der volle Titel zählt zusätzlich als Synonym.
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
      .teaching: DisplayRepresentation(
        title: "workTime.activity.short.teaching", subtitle: "workTime.activity.teaching",
        synonyms: ["workTime.activity.teaching"]),
      .preparation: DisplayRepresentation(
        title: "workTime.activity.short.preparation", subtitle: "workTime.activity.preparation",
        synonyms: ["workTime.activity.preparation"]),
      .grading: DisplayRepresentation(
        title: "workTime.activity.short.grading", subtitle: "workTime.activity.grading",
        synonyms: ["workTime.activity.grading"]),
      .meetings: DisplayRepresentation(
        title: "workTime.activity.short.meetings", subtitle: "workTime.activity.meetings",
        synonyms: ["workTime.activity.meetings"]),
      .conversations: DisplayRepresentation(
        title: "workTime.activity.short.conversations", subtitle: "workTime.activity.conversations",
        synonyms: ["workTime.activity.conversations"]),
      .supervision: DisplayRepresentation(
        title: "workTime.activity.short.supervision", subtitle: "workTime.activity.supervision",
        synonyms: ["workTime.activity.supervision"]),
      .training: DisplayRepresentation(
        title: "workTime.activity.short.training", subtitle: "workTime.activity.training",
        synonyms: ["workTime.activity.training"]),
      .administration: DisplayRepresentation(
        title: "workTime.activity.short.administration", subtitle: "workTime.activity.administration",
        synonyms: ["workTime.activity.administration"]),
      .events: DisplayRepresentation(
        title: "workTime.activity.short.events", subtitle: "workTime.activity.events",
        synonyms: ["workTime.activity.events"]),
      .other: DisplayRepresentation(
        title: "workTime.activity.short.other", subtitle: "workTime.activity.other",
        synonyms: ["workTime.activity.other"]),
    ]
  }

  init(_ activity: WorkActivity) {
    // Gleiche Rohwerte (Test `appEnumMirrorsWorkActivity`); der Rückfall greift nie.
    self = WorkActivityAppEnum(rawValue: activity.rawValue) ?? .other
  }

  var workActivity: WorkActivity { WorkActivity(raw: rawValue) }
}
