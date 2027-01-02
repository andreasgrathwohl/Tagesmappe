import Foundation
import SwiftData

/// Versionen des Datenmodells (ADR-0020).
///
/// Swift-Hinweis: Ein `VersionedSchema` benennt eine Version des Datenmodells (Versionsnummer und die
/// Modelltypen dieser Version). Ein `SchemaMigrationPlan` listet alle Versionen in zeitlicher Reihenfolge
/// auf und beschreibt, wie SwiftData beim Öffnen eines älteren Speichers auf die neue Version hebt.
/// Ohne Plan gilt jede Änderung am Modell als unversioniert.
///
/// Stand: Version 8 (Links an der Stunde; Version 7: verschlüsselter Inhalt; Version 6: Ausschnitte am Video; Version 5: Tischangaben am Sitzplan; Version 4: Klassenliste, Sitzregel und Sitzplan, FR-22, ADR-0021).
/// Version 1 bis 7 sind eingefroren (`FrontstageSchemaV1.swift` bis `FrontstageSchemaV7.swift`): je alle Modelltypen
/// der Version (15, ab Version 4 18) als verschachtelte Kopien. Ob unveränderte Typen in zwei Versionen dieselbe Klasse sein dürfen, ließ sich nicht
/// belegen (Context7: /websites/developer_apple_swiftdata, /vanab/swiftdata-agent-skill — kein eindeutiger Beleg;
/// sicherer Weg gewählt).
///
/// So kommt eine weitere Version N + 1 dazu:
/// 1. Version N einfrieren: die Modelltypen, wie sie in N aussehen, als verschachtelte Typen in
///    `FrontstageSchemaVN` kopieren (gleiche Klassennamen, Beziehungen auf die Kopien) und `models` darauf
///    umstellen. VN muss die alte Form weiter beschreiben, auch wenn der echte Typ sich ändert.
/// 2. `FrontstageSchemaVN+1` mit `Schema.Version(N + 1, 0, 0)` und `models { ModelContainerFactory.modelTypes }`
///    anlegen; das neue Feld optional (oder mit Vorgabewert) ergänzen. `ModelContainerFactory.schema` auf die
///    neue Version umstellen.
/// 3. In `FrontstageMigrationPlan.schemas` die neue Version anhängen und in `stages`
///    `MigrationStage.lightweight(fromVersion: FrontstageSchemaVN.self, toVersion: FrontstageSchemaVN+1.self)`
///    eintragen. Nur leichtgewichtige Stufen, wegen der CloudKit-Spiegelung (ADR-0002).
/// 4. `FrontstageSchema.currentVersionNumber` erhöhen. Mehr ist für den Datenordner nicht zu tun: Beim ersten
///    Abgleich danach übernimmt `DataFolderSync` (`absorbKnownExtras`) die gemerkten Zusatzfelder
///    (`LedgerEntry.extraPayloadFields`), die das Modell jetzt kennt, in die lokale Datenbank (Q-53).
///
/// Neue Felder nur auf der obersten Ebene des `payload`: Verschachtelte Typen (`MaterialReference`, `BellSchedule`,
/// `AttachmentRef`) werden nie erweitert, denn der Datenordner erhält unbekannte Felder nur auf oberster Ebene.
/// Stattdessen ein neues Feld auf oberster Ebene anlegen.
///
/// Alles ist berechnet (`static var`), damit unter Swift 6 kein nicht-`Sendable` statischer Speicher entsteht.
enum FrontstageSchemaV1: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV1.swift`, nicht die Typen der App.
  /// Swift-Hinweis: `Self.TimetableRecord` ist ausdrücklich die verschachtelte Kopie; der unqualifizierte Name
  /// meinte hier dasselbe, `Self.` macht es beim Lesen eindeutig.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
    ]
  }
}

/// Version 2: `AssessmentRecord` trägt die fünf Felder des Notenschlüssels (FR-21.2).
enum FrontstageSchemaV2: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV2.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
    ]
  }
}

/// Version 3: `NonTeachingPeriodRecord` trägt die Herkunft `originRaw` (FR-7.1, ADR-0023). Eingefroren in
/// `FrontstageSchemaV3.swift`.
enum FrontstageSchemaV3: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV3.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
    ]
  }
}

/// Version 4: drei neue Modelle ohne Beziehungen – `StudentRecord`, `SeatingRuleRecord`, `SeatingPlanRecord`
/// (FR-22, ADR-0021). Neue Entitäten mit Vorgabewerten sind eine leichte Migration. Eingefroren in
/// `FrontstageSchemaV4.swift`.
enum FrontstageSchemaV4: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV4.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
      Self.StudentRecord.self, Self.SeatingRuleRecord.self, Self.SeatingPlanRecord.self,
    ]
  }
}

/// Version 5: `SeatingPlanRecord` trägt die Tischangaben `tablesText` und `frontRows` (Sitzplan-Raumvorlagen,
/// ADR-0020: nur neue optionale Felder). Eingefroren in `FrontstageSchemaV5.swift`.
enum FrontstageSchemaV5: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV5.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
      Self.StudentRecord.self, Self.SeatingRuleRecord.self, Self.SeatingPlanRecord.self,
    ]
  }
}

/// Version 6: `MaterialLinkRecord` trägt die Ausschnitte eines Videos `videoClipsData` (FR-25.1, ADR-0030).
/// Eingefroren in `FrontstageSchemaV6.swift` (geschlossen mit v0.1.11).
enum FrontstageSchemaV6: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV6.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
      Self.StudentRecord.self, Self.SeatingRuleRecord.self, Self.SeatingPlanRecord.self,
    ]
  }
}

/// Version 7: Jeder Datensatz trägt `sealedContent`, die Anhänge dazu `sealedDrawing` und `sealedBackgroundImage`
/// (NFR-5, ADR-0031). Die früheren Felder bleiben im Schema und sind nach der Umstellung leer.
/// Eingefroren in `FrontstageSchemaV7.swift`.
enum FrontstageSchemaV7: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(7, 0, 0) }

  /// Die eingefrorenen Kopien aus `FrontstageSchemaV7.swift`, nicht die Typen der App.
  static var models: [any PersistentModel.Type] {
    [
      Self.TimetableRecord.self, Self.TimetableEntryRecord.self, Self.NonTeachingPeriodRecord.self,
      Self.ScheduleChangeRecord.self, Self.MaterialLinkRecord.self, Self.PenNoteRecord.self,
      Self.LessonInfoRecord.self, Self.BoardPageRecord.self, Self.SchoolYearRecord.self,
      Self.CoursePlanRecord.self, Self.PlanWeekRecord.self, Self.AssessmentRecord.self,
      Self.ThemeRecord.self, Self.WorkTimeEntryRecord.self, Self.WorkTimeSettingsRecord.self,
      Self.StudentRecord.self, Self.SeatingRuleRecord.self, Self.SeatingPlanRecord.self,
    ]
  }
}

/// Version 8: neues Modell `WebLinkRecord` ohne Beziehungen – Links an der Stunde (FR-26, ADR-0030 E3).
enum FrontstageSchemaV8: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(8, 0, 0) }

  static var models: [any PersistentModel.Type] { ModelContainerFactory.modelTypes }
}

/// Migrationsplan der App: V1 → V2 → V3 → V4 → V5 → V6 → V7 → V8, jede Stufe leichtgewichtig (nur neue optionale Felder bzw. neue Modelle).
enum FrontstageMigrationPlan: SchemaMigrationPlan {
  static var schemas: [any VersionedSchema.Type] {
    [FrontstageSchemaV1.self, FrontstageSchemaV2.self, FrontstageSchemaV3.self, FrontstageSchemaV4.self,
      FrontstageSchemaV5.self, FrontstageSchemaV6.self, FrontstageSchemaV7.self,
      FrontstageSchemaV8.self,
    ]
  }

  static var stages: [MigrationStage] {
    [
      .lightweight(fromVersion: FrontstageSchemaV1.self, toVersion: FrontstageSchemaV2.self),
      .lightweight(fromVersion: FrontstageSchemaV2.self, toVersion: FrontstageSchemaV3.self),
      .lightweight(fromVersion: FrontstageSchemaV3.self, toVersion: FrontstageSchemaV4.self),
      .lightweight(fromVersion: FrontstageSchemaV4.self, toVersion: FrontstageSchemaV5.self),
      .lightweight(fromVersion: FrontstageSchemaV5.self, toVersion: FrontstageSchemaV6.self),
      .lightweight(fromVersion: FrontstageSchemaV6.self, toVersion: FrontstageSchemaV7.self),
      .lightweight(fromVersion: FrontstageSchemaV7.self, toVersion: FrontstageSchemaV8.self),
    ]
  }
}

/// Aktuelle Schemaversion als Zahl für das Buch des Datenordners (`SyncLedger.schemaVersion`, Q-53).
enum FrontstageSchema {
  /// Bei jeder neuen Version erhöhen (Schritt 4 oben).
  static let currentVersionNumber = 8
}
