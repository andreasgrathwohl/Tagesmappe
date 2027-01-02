import FrontstageCore
import SwiftUI

/// Die vorige Stunde derselben Klasse im selben Fach mit ihrem Material, für „Letzte Stunde“ auf der Stundenbühne
/// (UI-35).
struct LastLesson: Hashable {
  let lesson: Lesson
  let materials: [MaterialRow]

  /// Höchstens so viele Tage zurück.
  static let daysBack = 60

  /// Vorige stattfindende Stunde vor `key`; `nil`, wenn es keine gibt oder an ihr kein Material hängt.
  @MainActor static func load(
    before key: LessonKey, store: any PreparationStore, storage: any MaterialStorage
  ) -> LastLesson? {
    guard let timetable = try? store.timetable(), let periods = try? store.nonTeachingPeriods(),
      let changes = try? store.scheduleChanges(),
      let lesson = TimetableCalculator.previousLesson(
        before: key, timetable: timetable, nonTeachingPeriods: periods, changes: changes, maxDays: daysBack),
      let items = try? store.materialLinkItems(for: lesson.key), !items.isEmpty
    else { return nil }
    storage.refreshAvailability(for: MaterialLinkItem.files(items))
    return LastLesson(
      lesson: lesson,
      materials: items.map { MaterialRow(item: $0, availability: storage.availability[$0.reference.locationKey]) })
  }
}

/// „Letzte Stunde“ unter den Kacheln der Bühne: ruhige Fläche mit dem Tag und je Material einer Zeile; ein Tipp öffnet
/// die damalige Zuordnung samt ihren Stiftnotizen.
struct LastLessonSection: View {
  let last: LastLesson
  let openingIDs: Set<UUID>
  let onOpen: (MaterialRow, HandOffAnchor) -> Void

  @Environment(\.themeStyle) private var style

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("stage.lastLesson \(PreparationFormat.shortDate(last.lesson.key.date))")
        .scaledFont(.detailMeta, weight: .medium)
        .foregroundStyle(style.text)
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(
        columns: [
          GridItem(.adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: 0
      ) {
        ForEach(last.materials) { material in
          LastLessonMaterialRow(row: material, isOpening: openingIDs.contains(material.id), onOpen: onOpen)
        }
      }
    }
    .padding(DayViewLayout.tilePadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous).fill(style.selection))
  }
}

/// Eine Zeile Material der letzten Stunde.
private struct LastLessonMaterialRow: View {
  let row: MaterialRow
  let isOpening: Bool
  let onOpen: (MaterialRow, HandOffAnchor) -> Void

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.themeStyle) private var style
  /// Ort des „Öffnen in …“-Menüs: die Zeile selbst.
  @State private var anchor = HandOffAnchor()

  /// Zeile mit dem Zustand zur Renderzeit (wie `MaterialTile`).
  private var current: MaterialRow {
    MaterialRow(
      item: row.item,
      availability: environment.storage.availability[row.item.reference.locationKey] ?? row.availability)
  }

  var body: some View {
    Button {
      onOpen(current, anchor)
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(verbatim: row.item.reference.displayName)
          .scaledFont(.action)
          .foregroundStyle(style.accent)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
        if isOpening { ProgressView().controlSize(.small) }
      }
      .frame(maxWidth: .infinity, minHeight: DayViewLayout.rowHeight, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
  }
}
