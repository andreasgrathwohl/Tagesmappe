import Foundation
import FrontstageCore
import SwiftData

/// Gemeinsamer Zugriff auf die Kennung der achtzehn Datensatz-Klassen.
/// Swift-Hinweis: Ein Protokoll mit `var id` ist nötig, weil `@Model`-Klassen sonst keinen
/// gemeinsamen Typ für die schreibbare Eigenschaft haben.
protocol HasRecordID: AnyObject {
  var id: UUID { get set }
}

/// Ein Datensatz, dessen Inhalt verschlüsselt sein kann (ADR-0031).
///
/// **Inhalt nur über `content` lesen und schreiben.** Vor der Umstellung stehen die Werte in den bisherigen Feldern, danach in
/// `sealedContent`; die bisherigen Felder sind dann leer. Außerhalb des Inhalts stehen `id`, `createdAt`, `updatedAt` und die Beziehungen:
/// Sie braucht der Abgleich, sie bleiben lesbar.
protocol SealedRecord: PersistentModel, HasRecordID {
  associatedtype Content: Codable & Hashable & Sendable
  static var syncModel: SyncModel { get }
  /// Was nach der Umstellung in den bisherigen Feldern steht.
  static var blankContent: Content { get }

  var sealedContent: Data? { get set }
  /// Die bisherigen Felder. Der Setter lässt Zeitpunkte, Beziehungen und Anhänge aus.
  var plainContent: Content { get set }
  /// Setzt ein, was außerhalb des Inhalts steht: Zeitpunkte und Kennung des Elterndatensatzes.
  func adoptMetadata(into content: inout Content)
  /// Übernimmt die Zeitpunkte aus dem Inhalt; Beziehungen setzt der Aufrufer.
  func applyMetadata(of content: Content)

  /// Anhänge im Klartext (Feldname → Bytes). Wirft, wenn sich einer nicht öffnen lässt.
  func attachmentData() throws -> [String: Data]
  /// Verschlüsselt Anhänge, die noch lesbar gespeichert sind.
  func sealPlainAttachments(with vault: DataVault) throws
  var hasPlainAttachments: Bool { get }
  /// Schreibt schon verschlüsselte Anhänge mit dem aktiven Schlüssel neu.
  func rekeyAttachments()
  /// Inhalt für den Datenordner, mit den Verweisen auf die Anhänge.
  static func payload(_ content: Content, attachments: [String: AttachmentRef]) -> RecordPayload
}

extension SealedRecord {
  /// `id` ist über `Identifiable` und `HasRecordID` doppelt deklariert; dieser Name ist eindeutig.
  var recordID: UUID { (self as any HasRecordID).id }
  var vault: DataVault { modelContext?.vault ?? .shared }

  func attachmentData() throws -> [String: Data] { [:] }
  func sealPlainAttachments(with vault: DataVault) throws {}
  var hasPlainAttachments: Bool { false }
  func rekeyAttachments() {}

  private func opened() -> OpenedPayload<Content>? {
    guard let sealedContent else { return nil }
    return vault.open(Content.self, from: sealedContent, model: Self.syncModel, id: recordID)
  }

  /// `false`: Der Schlüssel fehlt oder die Bytes sind verändert. Solche Datensätze bleiben liegen und werden überall übergangen – nie
  /// zusammengeführt, überschrieben oder als gelöscht gemeldet.
  var isReadable: Bool { sealedContent == nil || opened() != nil }

  var content: Content {
    get {
      // Unlesbar: `plainContent` ist dann leer. Aufrufer filtern vorher mit `isReadable`.
      var value = opened()?.payload ?? plainContent
      adoptMetadata(into: &value)
      return value
    }
    set {
      guard isReadable else { return }
      applyMetadata(of: newValue)
      var value = newValue
      adoptMetadata(into: &value)
      if vault.isSealing || sealedContent != nil,
        let sealed = try? vault.seal(
          OpenedPayload(payload: value, extras: opened()?.extras), model: Self.syncModel, id: recordID)
      {
        sealedContent = sealed
        if hasPlainContent { plainContent = Self.blankContent }
      } else {
        // Ließ sich nicht verschlüsseln: `sealIfNeeded()` versucht es beim Speichern erneut und bricht es sonst ab.
        sealedContent = nil
        plainContent = value
      }
    }
  }

  /// Ersetzt den Inhalt auch dann, wenn der bisherige nicht lesbar ist (Übernahme aus dem Datenordner).
  func replaceContent(_ value: Content) {
    if !isReadable { sealedContent = nil }
    content = value
  }

  /// Steht in den bisherigen Feldern noch etwas anderes als ihre leere Form?
  private var hasPlainContent: Bool {
    var blank = Self.blankContent
    adoptMetadata(into: &blank)
    var plain = plainContent
    adoptMetadata(into: &plain)
    return plain != blank
  }

  /// Mit einem anderen als dem aktiven Schlüssel verschlüsselt: Zwei Geräte haben zugleich eingeschaltet. Anhänge werden immer zusammen
  /// mit dem Inhalt umgeschrieben, sie einzeln zu prüfen hieße, bei jedem Zusammenführen alle Zeichnungen zu laden.
  private func isSealedWithOtherKey(than active: DataKeyID?) -> Bool {
    guard let sealedContent, let active else { return false }
    return SealedFrame(sealedContent)?.keyID != active
  }

  /// Trägt der Datensatz noch Lesbares, das verschlüsselt gehört, oder den falschen Schlüssel?
  var needsSealing: Bool {
    sealedContent == nil || hasPlainAttachments || isSealedWithOtherKey(than: vault.ring.activeKeyID) || hasPlainContent
  }

  /// Verschlüsselt, was noch lesbar ist. Trägt der Datensatz beides, gilt der verschlüsselte Inhalt: Lesbares daneben stammt von einem
  /// Gerät mit einer alten Version, das den Datensatz nur leer sah.
  func sealIfNeeded(with vault: DataVault) throws {
    guard vault.isSealing, isReadable else { return }
    if sealedContent == nil {
      var value = plainContent
      adoptMetadata(into: &value)
      sealedContent = try vault.seal(OpenedPayload(payload: value), model: Self.syncModel, id: recordID)
    } else if isSealedWithOtherKey(than: vault.ring.activeKeyID), let opened = opened() {
      sealedContent = try vault.seal(opened, model: Self.syncModel, id: recordID)
      rekeyAttachments()
    }
    if hasPlainContent { plainContent = Self.blankContent }
    if hasPlainAttachments { try sealPlainAttachments(with: vault) }
  }
}

extension ModelContext {
  /// Alle Datensätze, die dieses Gerät lesen kann.
  func fetchReadable<Record: SealedRecord>(_ descriptor: FetchDescriptor<Record> = FetchDescriptor<Record>()) throws -> [Record] {
    try fetch(descriptor).filter(\.isReadable)
  }
}

/// Alle achtzehn Arten, in der Reihenfolge des Exports.
enum SealedRecords {
  /// Berechnet, weil Metatypen von `PersistentModel` nicht sicher `Sendable` sind (wie `ModelContainerFactory.modelTypes`).
  static var types: [any SealedRecord.Type] {
    [
      TimetableRecord.self, TimetableEntryRecord.self, NonTeachingPeriodRecord.self, ScheduleChangeRecord.self,
      MaterialLinkRecord.self, PenNoteRecord.self, LessonInfoRecord.self, BoardPageRecord.self, SchoolYearRecord.self,
      CoursePlanRecord.self, PlanWeekRecord.self, AssessmentRecord.self, ThemeRecord.self, WorkTimeEntryRecord.self,
      WorkTimeSettingsRecord.self, StudentRecord.self, SeatingRuleRecord.self, SeatingPlanRecord.self,
    ]
  }
}
