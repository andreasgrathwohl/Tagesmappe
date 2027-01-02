import Foundation
import FrontstageCore
import SwiftData

/// Gemeinsamer Zugriff auf die Kennung der neunzehn Datensatz-Klassen.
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
  /// Was nach der Umstellung in den bisherigen Feldern steht; je Datensatz anders, wo die alte App sonst Doppelte sähe.
  static func blankContent(for id: UUID) -> Content

  var sealedContent: Data? { get set }
  /// Die bisherigen Felder. Der Setter lässt Zeitpunkte, Beziehungen und Anhänge aus.
  var plainContent: Content { get set }
  /// Setzt ein, was außerhalb des Inhalts steht: Zeitpunkte und Kennung des Elterndatensatzes.
  func adoptMetadata(into content: inout Content)
  /// Übernimmt die Zeitpunkte aus dem Inhalt; Beziehungen setzt der Aufrufer.
  func applyMetadata(of content: Content)

  /// Anhänge im Klartext (Feldname → Bytes). Wirft, wenn sich einer nicht öffnen lässt.
  func attachmentData() throws -> [String: Data]
  /// Verschlüsselt Anhänge, die noch lesbar gespeichert sind. Liegt Verschlüsseltes daneben, gilt es, außer `plainIsNewer`.
  func sealPlainAttachments(with vault: DataVault, plainIsNewer: Bool) throws
  var hasPlainAttachments: Bool { get }
  /// Schreibt schon verschlüsselte Anhänge mit dem aktiven Schlüssel neu.
  func rekeyAttachments()
  /// Vor der Übernahme aus dem Datenordner: Was dieses Gerät nicht öffnen kann, wird ersetzt.
  func discardUnreadableAttachments()
  /// Inhalt für den Datenordner, mit den Verweisen auf die Anhänge.
  static func payload(_ content: Content, attachments: [String: AttachmentRef]) -> RecordPayload
}

extension SealedRecord {
  /// `id` ist über `Identifiable` und `HasRecordID` doppelt deklariert; dieser Name ist eindeutig.
  var recordID: UUID { (self as any HasRecordID).id }
  var vault: DataVault { modelContext?.vault ?? .shared }

  func attachmentData() throws -> [String: Data] { [:] }
  func sealPlainAttachments(with vault: DataVault, plainIsNewer: Bool) throws {}
  var hasPlainAttachments: Bool { false }
  func rekeyAttachments() {}
  func discardUnreadableAttachments() {}

  private func opened() -> OpenedPayload<Content>? {
    guard let sealedContent else { return nil }
    return vault.open(Content.self, from: sealedContent, model: Self.syncModel, id: recordID)
  }

  /// `false`: Der Schlüssel fehlt oder die Bytes sind verändert. Solche Datensätze bleiben liegen und werden überall übergangen – nie
  /// zusammengeführt, überschrieben oder als gelöscht gemeldet.
  var isReadable: Bool { sealedContent == nil || opened() != nil }

  /// Unlesbar, weil der Schlüssel fehlt, nicht weil die Bytes beschädigt sind: Das kann sich noch ändern.
  var isAwaitingKey: Bool {
    guard let sealedContent, opened() == nil, let keyID = SealedFrame(sealedContent)?.keyID else { return false }
    return !vault.keyIDs.contains(keyID)
  }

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
        // Anhänge ziehen mit um, sonst läge ein Teil des Datensatzes unter dem alten Schlüssel.
        let isRekeyed = isSealedWithOtherKey(than: vault.ring.activeKeyID)
        sealedContent = sealed
        if isRekeyed { rekeyAttachments() }
        if hasPlainContent { plainContent = Self.blankContent(for: recordID) }
      } else if let existing = sealedContent {
        // Nie von Verschlüsseltem auf Lesbares zurückfallen: Das Speichern scheitert dann (`requireWritable`).
        vault.noteMissing(sealedBy: existing)
      } else {
        plainContent = value
      }
    }
  }

  /// Ersetzt den Inhalt auch dann, wenn der bisherige nicht lesbar ist (Übernahme aus dem Datenordner).
  func replaceContent(_ value: Content) {
    if !isReadable { sealedContent = nil }
    discardUnreadableAttachments()
    content = value
  }

  /// Steht in den bisherigen Feldern noch etwas anderes als ihre leere Form?
  private var hasPlainContent: Bool {
    var blank = Self.blankContent(for: recordID)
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
  func needsSealing(rekeying: Bool = true) -> Bool {
    sealedContent == nil || hasPlainAttachments || (rekeying && isSealedWithOtherKey(than: vault.ring.activeKeyID))
      || hasPlainContent
  }

  /// Verschlüsselt, was noch lesbar ist. Trägt der Datensatz beides, gilt der verschlüsselte Inhalt – außer das Lesbare wurde danach
  /// geändert: Dann hatte ein Gerät ohne Schlüssel die Umstellung noch nicht bekommen, und seine Änderung wird übernommen.
  func sealIfNeeded(with vault: DataVault) throws {
    guard vault.isSealing, isReadable else { return }
    var plainIsNewer = false
    if sealedContent == nil {
      var value = plainContent
      adoptMetadata(into: &value)
      sealedContent = try vault.seal(OpenedPayload(payload: value), model: Self.syncModel, id: recordID)
    } else if let opened = opened() {
      let isRekeyed = isSealedWithOtherKey(than: vault.ring.activeKeyID)
      let merged = hasPlainContent || hasPlainAttachments ? newerPlainMerged(into: opened.payload) : nil
      plainIsNewer = merged != nil
      if isRekeyed || plainIsNewer {
        sealedContent = try vault.seal(
          OpenedPayload(payload: merged ?? opened.payload, extras: opened.extras), model: Self.syncModel, id: recordID)
      }
      if isRekeyed { rekeyAttachments() }
    }
    if hasPlainContent { plainContent = Self.blankContent(for: recordID) }
    if hasPlainAttachments { try sealPlainAttachments(with: vault, plainIsNewer: plainIsNewer) }
  }

  /// Der verschlüsselte Inhalt mit den lesbaren Feldern, die von ihrer Leerform abweichen; `nil`, wenn das Lesbare nicht jünger ist oder
  /// die Art keinen Änderungszeitpunkt hat. `updatedAt` steht außerhalb und stammt vom letzten Schreiber, der verschlüsselte Inhalt trägt
  /// den Zeitpunkt seiner eigenen Fassung.
  private func newerPlainMerged(into sealed: Content) -> Content? {
    var plain = plainContent
    adoptMetadata(into: &plain)
    var blank = Self.blankContent(for: recordID)
    adoptMetadata(into: &blank)
    guard var result = Self.fields(sealed), let plainFields = Self.fields(plain), let blankFields = Self.fields(blank),
      let changed = (plainFields["updatedAt"] as? NSNumber)?.doubleValue,
      let written = (result["updatedAt"] as? NSNumber)?.doubleValue, changed > written
    else { return nil }
    for (key, value) in plainFields where (value as? NSObject) != (blankFields[key] as? NSObject) { result[key] = value }
    result["updatedAt"] = plainFields["updatedAt"]
    guard let data = try? JSONSerialization.data(withJSONObject: result) else { return nil }
    return try? JSONDecoder().decode(Content.self, from: data)
  }

  private static func fields(_ content: Content) -> [String: Any]? {
    (try? JSONEncoder().encode(content)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
  }
}

extension ModelContext {
  /// Alle Datensätze, die dieses Gerät lesen kann.
  func fetchReadable<Record: SealedRecord>(_ descriptor: FetchDescriptor<Record> = FetchDescriptor<Record>()) throws -> [Record] {
    try fetch(descriptor).filter(\.isReadable)
  }
}

/// Alle neunzehn Arten, in der Reihenfolge des Exports.
enum SealedRecords {
  /// Berechnet, weil Metatypen von `PersistentModel` nicht sicher `Sendable` sind (wie `ModelContainerFactory.modelTypes`).
  static var types: [any SealedRecord.Type] {
    [
      TimetableRecord.self, TimetableEntryRecord.self, NonTeachingPeriodRecord.self, ScheduleChangeRecord.self,
      MaterialLinkRecord.self, PenNoteRecord.self, LessonInfoRecord.self, BoardPageRecord.self, SchoolYearRecord.self,
      CoursePlanRecord.self, PlanWeekRecord.self, AssessmentRecord.self, ThemeRecord.self, WorkTimeEntryRecord.self,
      WorkTimeSettingsRecord.self, StudentRecord.self, SeatingRuleRecord.self, SeatingPlanRecord.self,
      WebLinkRecord.self,
    ]
  }
}
