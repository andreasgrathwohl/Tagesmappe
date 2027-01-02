import Foundation
import FrontstageCore

/// Ein ausgeführtes Verschieben der Vorbereitung (FR-8.1), mit allem, was das Rückgängigmachen braucht. Nur Werte: So
/// überlebt es den Wechsel der Ansicht und lässt sich in den Rückgängig-Manager mitnehmen.
struct PreparationMove: Identifiable, Hashable, Sendable {
  let id = UUID()
  let source: LessonKey
  let target: LessonKey
  /// Dateien und Links von der Ausgangs- an die Zielstunde, mit ihrem alten Schlüssel.
  let moved: [MaterialLinkItem]
  /// Beim Tauschen: was von der Zielstunde zurückkam.
  let returned: [MaterialLinkItem]
  fileprivate let movedPages: [UUID]
  fileprivate let returnedPages: [UUID]
  /// Stundenangaben vor dem Verschieben.
  fileprivate let sourceInfo: LessonInfo
  fileprivate let targetInfo: LessonInfo
  let isSwap: Bool
}

enum PreparationMoveResult: Hashable, Sendable {
  case moved(PreparationMove)
  case rejected(PreparationMoveRule.Rejection)
}

/// Was beim Rückgängigmachen wirklich zurückging (für die Notiz-Dateien).
struct PreparationMoveUndo: Hashable, Sendable {
  let toSource: [MaterialLinkItem]
  let toTarget: [MaterialLinkItem]
}

/// Die ganze Vorbereitung einer Stunde verschieben oder tauschen (FR-8.1): Dateien und Links, Stundenangaben, Tafelseiten.
/// Stiftnotizen, Lösung und Ausschnitte hängen an der Zuordnung und wandern mit ihr. Jeder Schritt ist **ein**
/// Speichervorgang: Scheitert er, nimmt `saveAndBump` alles zurück.
extension DataStore {
  /// Steht an der Stunde etwas, das beim Verschieben mitgeht?
  func hasPreparation(_ key: LessonKey) throws -> Bool {
    if try !lessonItems(for: key).isEmpty { return true }
    if try !lessonInfo(for: key).isEmpty { return true }
    return try !boardPages(for: key).isEmpty
  }

  func movePreparation(from source: LessonKey, to target: LessonKey) throws -> PreparationMoveResult {
    let outcome = PreparationMoveRule.outcome(
      from: source, to: target, sourceIsPrepared: try hasPreparation(source),
      targetIsPrepared: try hasPreparation(target),
      targetTakesPlace: try lessons(on: target.date).contains { $0.key == target && !$0.isCancelled })
    if case .rejected(let reason) = outcome { return .rejected(reason) }

    // Alles vor der ersten Änderung lesen.
    let (here, there) = (try lessonItems(for: source), try lessonItems(for: target))
    let (pagesHere, pagesThere) = (try boardPages(for: source), try boardPages(for: target))
    let (infoHere, infoThere) = (try lessonInfo(for: source), try lessonInfo(for: target))
    let move = PreparationMove(
      source: source, target: target, moved: here.compactMap { MaterialLinkItem($0) },
      returned: there.compactMap { MaterialLinkItem($0) }, movedPages: pagesHere.map(\.id),
      returnedPages: pagesThere.map(\.id), sourceInfo: infoHere, targetInfo: infoThere, isSwap: outcome == .swap)

    hang(here, at: target)
    hang(there, at: source)
    hang(pagesHere, at: target)
    hang(pagesThere, at: source)
    try writeInfoIfChanged(infoHere, over: infoThere, for: target)
    try writeInfoIfChanged(infoThere, over: infoHere, for: source)
    try saveAndBump()
    return .moved(move)
  }

  /// Macht ein Verschieben rückgängig. Zurück geht, was noch dort steht, wohin es verschoben wurde; was seitdem
  /// dazukam, weiterwanderte oder geändert wurde, bleibt.
  func undoPreparationMove(_ move: PreparationMove) throws -> PreparationMoveUndo {
    let (atSource, atTarget) = (try lessonItems(for: move.source), try lessonItems(for: move.target))
    let (pagesAtSource, pagesAtTarget) = (try boardPages(for: move.source), try boardPages(for: move.target))
    let (infoAtSource, infoAtTarget) = (try lessonInfo(for: move.source), try lessonInfo(for: move.target))
    let movedIDs = Set(move.moved.map(\.id))
    let returnedIDs = Set(move.returned.map(\.id))

    let back = atTarget.filter { movedIDs.contains($0.id) }
    let forth = atSource.filter { returnedIDs.contains($0.id) }
    let undone = PreparationMoveUndo(
      toSource: back.compactMap { MaterialLinkItem($0) }, toTarget: forth.compactMap { MaterialLinkItem($0) })
    hang(back + atSource.filter { !returnedIDs.contains($0.id) }, at: move.source)
    hang(forth + atTarget.filter { !movedIDs.contains($0.id) }, at: move.target)
    hang(
      pagesAtTarget.filter { move.movedPages.contains($0.id) }
        + pagesAtSource.filter { !move.returnedPages.contains($0.id) }, at: move.source)
    hang(
      pagesAtSource.filter { move.returnedPages.contains($0.id) }
        + pagesAtTarget.filter { !move.movedPages.contains($0.id) }, at: move.target)
    try writeInfoIfChanged(
      PreparationMoveRule.restored(
        current: infoAtSource, afterMove: move.targetInfo, beforeMove: move.sourceInfo),
      over: infoAtSource, for: move.source)
    try writeInfoIfChanged(
      PreparationMoveRule.restored(
        current: infoAtTarget, afterMove: move.sourceInfo, beforeMove: move.targetInfo),
      over: infoAtTarget, for: move.target)
    try saveAndBump()
    // Wie beim Weiterreichen: Seitdem kann dieselbe Datei noch einmal an der Stunde stehen.
    mergeDuplicatesLoggingFailure()
    return undone
  }

  // MARK: - Hilfen

  /// Hängt die Einträge in dieser Reihenfolge an die Stunde. Geschrieben wird nur, was sich ändert.
  private func hang(_ items: [any LessonOrdered], at key: LessonKey) {
    for item in items where item.lessonKey != key { item.setLessonKey(key) }
    renumber(items)
  }

  private func hang(_ pages: [BoardPageRecord], at key: LessonKey) {
    for (index, page) in pages.enumerated() {
      var content = page.content
      guard content.lessonKeyText != key.storageText || content.position != index else { continue }
      content.lessonKeyText = key.storageText
      content.position = index
      page.content = content
      page.updatedAt = .now
    }
  }

  /// Ohne Unterschied entsteht kein leerer Datensatz.
  private func writeInfoIfChanged(_ info: LessonInfo, over current: LessonInfo, for key: LessonKey) throws {
    if info != current { try writeLessonInfo(info, for: key) }
  }
}
