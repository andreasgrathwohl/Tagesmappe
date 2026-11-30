import FrontstageCore
import SwiftUI

/// „Einträge“ (FR-20.2): alle Einträge rückwärts nach Tagen mit Tagessumme. Tippen öffnet das Blatt zum Ändern,
/// Wischen bzw. Kontextmenü löscht nach Rückfrage – Löschen nimmt erfasste Zeit auf allen Geräten weg und lässt
/// sich nicht rückgängig machen (HIG-Gutachten I-5; Muster wie „Tafelbild löschen“).
struct WorkTimeEntriesView: View {
  let model: WorkTimeModel

  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style
  @State private var editing: WorkTimeEntry?
  /// Eintrag, dessen Löschen gerade bestätigt werden soll.
  @State private var deleting: WorkTimeEntry?

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel) {
    self.model = model
  }

  var body: some View {
    NavigationStack {
      List {
        ForEach(model.entriesByDay, id: \.day) { group in
          Section {
            ForEach(group.entries) { entry in
              Button {
                editing = entry
              } label: {
                row(entry)
              }
              .buttonStyle(.plain)
              // Swift-Hinweis: Ohne `role: .destructive` an der Wischaktion – die Rolle ließe die Zeile sofort
              // verschwinden, bevor die Rückfrage beantwortet ist; die rote Fläche kommt über `.tint`.
              .swipeActions {
                Button {
                  deleting = entry
                } label: {
                  Label("workTime.delete", systemImage: "trash")
                }
                .tint(.red)
              }
              .contextMenu {
                Button(role: .destructive) {
                  deleting = entry
                } label: {
                  Label("workTime.delete", systemImage: "trash")
                }
              }
            }
          } header: {
            HStack {
              Text(verbatim: WorkTimeFormat.longDate(group.day))
              Spacer()
              Text(verbatim: WorkTimeFormat.duration(minutes: group.minutes))
                .monospacedDigit()
            }
          }
        }
      }
      .themedBackground()
      .overlay {
        if model.entriesByDay.isEmpty {
          ContentUnavailableView {
            Label("workTime.entries.empty", systemImage: "clock")
          } description: {
            Text("workTime.entries.emptyHint")
          }
        }
      }
      .navigationTitle(Text("workTime.entries"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.done") { dismiss() }
        }
      }
      .sheet(item: $editing) { entry in
        WorkTimeEntrySheet(model: model, entry: entry)
      }
      .confirmationDialog(
        Text("workTime.delete.confirm"), isPresented: deleteDialogShown, titleVisibility: .visible,
        presenting: deleting
      ) { entry in
        Button("workTime.delete.entry", role: .destructive) { model.remove(id: entry.id) }
        Button("workTime.cancel", role: .cancel) {}
      } message: { _ in
        Text("workTime.delete.message")
      }
    }
    #if os(macOS)
      .frame(minWidth: 460, minHeight: 480)
    #endif
  }

  private var deleteDialogShown: Binding<Bool> {
    Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
  }

  private func row(_ entry: WorkTimeEntry) -> some View {
    HStack(spacing: 12) {
      Circle()
        .fill(entry.activity.color(style))
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(entry.activity.title)
          .scaledFont(.listTitle)
        Text(verbatim: Self.detail(entry))
          .scaledFont(.listMeta)
          .monospacedDigit()
      }
      Spacer()
      if entry.isRunning {
        Text("workTime.entries.running")
          .scaledFont(.detailMeta)
      } else {
        Text(verbatim: WorkTimeFormat.duration(minutes: Int((entry.duration(now: Date()) / 60).rounded())))
          .scaledFont(.detailMeta)
          .monospacedDigit()
      }
    }
    .frame(minHeight: 44)
    .contentShape(Rectangle())
  }

  /// „14:05–15:30 · 8b · Deutsch · KA 1“.
  private static func detail(_ entry: WorkTimeEntry) -> String {
    let time =
      entry.end.map { "\(WorkTimeFormat.time(entry.start))–\(WorkTimeFormat.time($0))" }
      ?? WorkTimeFormat.time(entry.start)
    let parts = [time, entry.schoolClassText, entry.subjectText, entry.note].compactMap { $0 }.filter {
      !$0.isEmpty
    }
    return parts.joined(separator: " · ")
  }
}
