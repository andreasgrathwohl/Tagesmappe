import Foundation
import SwiftData

/// Version 1 des Datenmodells (ADR-0020).
///
/// Swift-Hinweis: Ein `VersionedSchema` benennt eine Version des Datenmodells (Versionsnummer und die
/// Modelltypen dieser Version). Ein `SchemaMigrationPlan` listet alle Versionen in zeitlicher Reihenfolge
/// auf und beschreibt, wie SwiftData beim Öffnen eines älteren Speichers auf die neue Version hebt.
/// Ohne Plan gilt jede Änderung am Modell als unversioniert.
///
/// So kommt später eine Version 2 dazu:
/// 1. V1 einfrieren: die Modelltypen, wie sie in V1 aussahen, als verschachtelte Typen in
///    `FrontstageSchemaV1` kopieren und `models` darauf umstellen. V1 muss die alte Form weiter
///    beschreiben, auch wenn der echte Typ sich ändert.
/// 2. `FrontstageSchemaV2` mit `Schema.Version(2, 0, 0)` anlegen; das neue Feld optional (oder mit
///    Vorgabewert) ergänzen.
/// 3. In `FrontstageMigrationPlan.schemas` V2 anhängen und in `stages`
///    `MigrationStage.lightweight(fromVersion: FrontstageSchemaV1.self, toVersion: FrontstageSchemaV2.self)`
///    eintragen. Nur leichtgewichtige Stufen, wegen der CloudKit-Spiegelung (ADR-0002).
///
/// Alles ist berechnet (`static var`), damit unter Swift 6 kein nicht-`Sendable` statischer Speicher entsteht.
enum FrontstageSchemaV1: VersionedSchema {
  static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

  static var models: [any PersistentModel.Type] { ModelContainerFactory.modelTypes }
}

/// Migrationsplan der App; vorerst nur V1, also keine Stufen.
enum FrontstageMigrationPlan: SchemaMigrationPlan {
  static var schemas: [any VersionedSchema.Type] { [FrontstageSchemaV1.self] }

  static var stages: [MigrationStage] { [] }
}
