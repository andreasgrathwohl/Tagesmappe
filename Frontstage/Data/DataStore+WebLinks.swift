import Foundation
import FrontstageCore
import SwiftData

/// Was an einer Stunde in gemeinsamer Reihenfolge steht: Dateien (`MaterialLinkRecord`) und Links (`WebLinkRecord`).
protocol LessonOrdered: AnyObject {
  var id: UUID { get }
  var createdAt: Date { get }
  var lessonKey: LessonKey? { get }
  var lessonPosition: Int { get set }
  func setLessonKey(_ key: LessonKey)
}

extension MaterialLinkRecord: LessonOrdered {
  var lessonPosition: Int {
    get { content.position }
    set { if content.position != newValue { content.position = newValue } }
  }
}

extension WebLinkRecord: LessonOrdered {
  /// Ohne echte Änderung nichts schreiben: Sonst gälte der Link auf dem anderen Gerät als geändert.
  var lessonPosition: Int {
    get { content.position }
    set {
      guard content.position != newValue else { return }
      content.position = newValue
      updatedAt = .now
    }
  }
}

/// Links an der Stunde (FR-26).
extension DataStore {
  // MARK: - Lesen

  func webLink(id: UUID) throws -> WebLinkRecord? {
    try modelContext.fetchReadable(FetchDescriptor<WebLinkRecord>(predicate: #Predicate { $0.id == id })).first
  }

  func webLinks(for key: LessonKey) throws -> [WebLinkRecord] {
    try records(WebLinkRecord.self, matching: key.storageText).sorted { Self.lessonOrder($0, $1) }
  }

  /// Alle Links der Tage `from` bis `through`, unsortiert.
  func webLinks(from: CalendarDay, through: CalendarDay) throws -> [WebLinkRecord] {
    let range = from.storageText...max(from.storageText, through.storageText)
    return try modelContext.fetchReadable(FetchDescriptor<WebLinkRecord>()).filter { range.contains($0.content.dayText) }
  }

  /// Dateien und Links der Stunde in gemeinsamer Reihenfolge.
  func lessonItems(for key: LessonKey) throws -> [any LessonOrdered] {
    var items: [any LessonOrdered] = try links(for: key)
    for link in try webLinks(for: key) { items.append(link) }
    return items.sorted { Self.lessonOrder($0, $1) }
  }

  /// Dateien und Links der Tage `from` bis `through`, je Stunde in gemeinsamer Reihenfolge.
  func lessonItems(from: CalendarDay, through: CalendarDay) throws -> [any LessonOrdered] {
    var items: [any LessonOrdered] = try links(from: from, through: through)
    let web = try webLinks(from: from, through: through)
    // `links(from:through:)` ist schon sortiert.
    guard !web.isEmpty else { return items }
    for link in web { items.append(link) }
    // Der Text beginnt mit dem Tag (`yyyy-MM-dd`) und ordnet deshalb zuerst nach Tagen.
    return items.map { (item: $0, key: $0.lessonKey?.storageText ?? "") }
      .sorted { lhs, rhs in lhs.key == rhs.key ? Self.lessonOrder(lhs.item, rhs.item) : lhs.key < rhs.key }
      .map { $0.item }
  }

  /// Links des Tages, zu deren Stunde der Stundenplan keine mehr kennt (wie `orphanedLinks(on:)`).
  func orphanedWebLinks(on day: CalendarDay) throws -> [WebLinkRecord] {
    let candidates = try webLinks(from: day, through: day)
    guard !candidates.isEmpty else { return [] }
    let existing = Set(try lessons(on: day).map { $0.key.storageText })
    return candidates.filter { !existing.contains($0.content.lessonKeyText) }.sorted { Self.lessonOrder($0, $1) }
  }

  // MARK: - Ändern

  /// Hängt den Link hinten an. Steht dieselbe Adresse schon an der Stunde, bleibt es bei diesem Link.
  @discardableResult
  func addWebLink(_ link: WebLink, to key: LessonKey) throws -> WebLinkRecord {
    let address = link.url.absoluteString
    if let same = try webLinks(for: key).first(where: { $0.content.urlText == address }) { return same }
    let record = WebLinkRecord()
    modelContext.insert(record)
    record.setLessonKey(key)
    record.setLink(link)
    try place(record, in: key, at: nil)
    try saveAndBump()
    return record
  }

  /// Ändert Adresse und Name. Eine andere Adresse ist ein anderes Video: Die Ausschnitte entfallen dann.
  func updateWebLink(_ link: WebLink, id: UUID) throws {
    guard let record = try webLink(id: id) else { return }
    if record.content.urlText != link.url.absoluteString { record.content.videoClips = nil }
    record.setLink(link)
    record.updatedAt = .now
    try saveAndBump()
  }

  // MARK: - Hilfen

  /// Setzt die Position eines neuen Eintrags: `nil` = ans Ende, sonst an diese Stelle, alle werden 0…n-1 neu nummeriert.
  func place(_ record: any LessonOrdered, in key: LessonKey, at index: Int?) throws {
    var others = try lessonItems(for: key).filter { $0.id != record.id }
    guard let index else {
      record.lessonPosition = (others.map(\.lessonPosition).max() ?? -1) + 1
      return
    }
    others.insert(record, at: min(max(index, 0), others.count))
    renumber(others)
  }

  func renumber(_ ordered: [any LessonOrdered]) {
    for (index, item) in ordered.enumerated() { item.lessonPosition = index }
  }

  /// Position hinter dem letzten Eintrag der Stunde.
  func nextPosition(in key: LessonKey) throws -> Int {
    (try lessonItems(for: key).map(\.lessonPosition).max() ?? -1) + 1
  }

  /// Position, Anlagezeit, Kennung – auf allen Geräten gleich.
  static func lessonOrder(_ lhs: any LessonOrdered, _ rhs: any LessonOrdered) -> Bool {
    let (left, right) = (lhs.lessonPosition, rhs.lessonPosition)
    if left != right { return left < right }
    if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
    return lhs.id.uuidString < rhs.id.uuidString
  }
}
