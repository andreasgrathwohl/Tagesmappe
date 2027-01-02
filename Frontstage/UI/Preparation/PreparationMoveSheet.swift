import FrontstageCore
import SwiftUI

/// Zielstunde für „Vorbereitung verschieben …“ (FR-8.1, UI-57) – der Weg ohne Ziehen, auch in eine andere Woche.
struct PreparationMoveSheet: View {
  let source: LessonKey
  let targets: PreparationMoveModel.Targets
  let onPick: (LessonKey) -> Void

  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style

  var body: some View {
    NavigationStack {
      List {
        if targets.sameClass.isEmpty && targets.others.isEmpty {
          Text("preparation.move.empty").scaledFont(.detailMeta).foregroundStyle(style.text)
        } else {
          Section {
            Text("preparation.move.explanation \(PreparationMoveModel.label(source))")
              .scaledFont(.detailMeta)
              .foregroundStyle(style.text)
          }
        }
        section(Text(verbatim: source.schoolClass.normalized), targets.sameClass)
        section(Text("preparation.move.others"), targets.others)
      }
      .navigationTitle(Text("preparation.move.title"))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("common.cancel") { dismiss() }
        }
      }
    }
    // Eine `List` möchte am Mac wenig Platz und fiele im Blatt zusammen (wie `AssignLessonSheet`).
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 420, idealHeight: 560)
    #endif
  }

  @ViewBuilder private func section(_ title: Text, _ lessons: [Lesson]) -> some View {
    if !lessons.isEmpty {
      Section {
        ForEach(lessons, id: \.key) { lesson in
          Button {
            onPick(lesson.key)
            dismiss()
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(
                "dayView.assign.lesson \(PreparationFormat.shortDate(lesson.key.date)) \(lesson.period) \(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)"
              )
              if targets.prepared.contains(lesson.key) {
                Label("preparation.move.swaps", systemImage: "arrow.left.arrow.right")
                  .scaledFont(.listMeta)
                  .foregroundStyle(style.text)
              }
            }
            .frame(minHeight: DayViewLayout.rowHeight, alignment: .leading)
          }
        }
      } header: {
        title
      }
    }
  }
}

/// Zielauswahl, Hinweis mit „Rückgängig“ und ⌘Z für beide Vorbereiten-Ansichten.
private struct PreparationMoving: ViewModifier {
  @Bindable var model: PreparationMoveModel
  let week: [Lesson]
  @Binding var notice: PreparationNotice?

  @Environment(\.undoManager) private var undoManager
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      // Eigener Knoten: zwei Präsentationen am selben Knoten stören sich.
      .background {
        Color.clear.sheet(item: $model.request) { request in
          PreparationMoveSheet(source: request.source, targets: model.targets(for: request.source, week: week)) {
            notice = model.move(from: request.source, to: $0)
          }
        }
      }
      // Über dem Inhalt statt als Rand: Das Raster soll beim Erscheinen nicht springen.
      .overlay(alignment: .bottom) {
        if let move = model.last {
          WorkTimeUndoBanner(
            id: move.id.uuidString, text: PreparationMoveModel.hint(for: move),
            undo: { notice = model.undo(move) }, dismiss: { model.dismissHint() }
          )
          .frame(maxWidth: 640)
          .transition(
            reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.default, value: model.last?.id)
      .onChange(of: model.last?.id) {
        if let move = model.last { registerUndo(move) }
      }
  }

  private func registerUndo(_ move: PreparationMove) {
    PreparationMoveUndoCenter.shared.model = model
    // Swift-Hinweis: `assumeIsolated` wie in `WorkTimeEntriesView.delete`: Rückgängig läuft immer auf dem Hauptthread, je nach
    // SDK weiß das der Compiler aber nicht. Mitgenommen wird nur ein `Sendable`-Wert.
    undoManager?.registerUndo(withTarget: PreparationMoveUndoCenter.shared) { center in
      MainActor.assumeIsolated { center.undo(move) }
    }
    undoManager?.setActionName(String(localized: "preparation.move.title"))
  }
}

extension View {
  /// Verschieben der Vorbereitung (FR-8.1); `week` sind die stattfindenden Stunden der angezeigten Woche.
  func preparationMoving(
    _ model: PreparationMoveModel, week: [Lesson], notice: Binding<PreparationNotice?>
  ) -> some View {
    modifier(PreparationMoving(model: model, week: week, notice: notice))
  }
}
