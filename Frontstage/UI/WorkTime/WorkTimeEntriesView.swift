import FrontstageCore
import SwiftUI

/// „Einträge“ (FR-20.2): alle Einträge rückwärts nach Tagen mit Tagessumme. Tippen (Mac: Doppelklick) öffnet das
/// Blatt zum Ändern. Löschen – Wischen, Kontextmenü, am Mac die Entf-Taste auf dem ausgewählten Eintrag – wirkt sofort,
/// ohne Rückfrage; danach bietet ein Hinweis unten „Rückgängig“ an, dazu ⌘Z über den Rückgängig-Manager des Fensters
/// (UI-19, FR-20.8; HIG: umkehrbare Aktionen nicht bestätigen lassen).
struct WorkTimeEntriesView: View {
  let model: WorkTimeModel
  /// Am iPhone eine Seite mit Zurück statt eines Blatts (UI-37); den Rahmen stellt dann der Aufrufer.
  let isPushed: Bool

  @Environment(\.dismiss) private var dismiss
  @Environment(\.themeStyle) private var style
  // Swift-Hinweis: Der Rückgängig-Manager des Fensters bzw. der Szene; `nil`, wenn es keinen gibt (dann bleibt nur
  // der Hinweis). Am Mac hängen „Bearbeiten › Widerrufen“ und ⌘Z daran.
  @Environment(\.undoManager) private var undoManager
  /// „Bewegung reduzieren“: der Hinweis blendet nur ein, statt von unten hereinzufahren.
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var editing: WorkTimeEntry?
  /// Ausgewählter Eintrag (Mac: Entf-Taste löscht ihn).
  @State private var selection: UUID?

  // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
  init(model: WorkTimeModel, isPushed: Bool = false) {
    self.model = model
    self.isPushed = isPushed
  }

  var body: some View {
    Group {
      if isPushed {
        list
      } else {
        NavigationStack { list }
      }
    }
    #if os(macOS)
      .frame(minWidth: 460, minHeight: 480)
    #endif
    // Der Hinweis gehört zu dieser Liste; ⌘Z bleibt danach möglich.
    .onDisappear { model.dismissUndo() }
  }

  private var list: some View {
    // Swift-Hinweis: `List(selection:)` macht Zeilen auswählbar; die id aus `ForEach` (hier `WorkTimeEntry.id`)
    // dient als Auswahlwert. Am iPad wählt ein Tippen ohne Bearbeitungsmodus nichts aus, sondern löst die
    // Hauptaktion von `contextMenu(forSelectionType:)` aus.
    List(selection: $selection) {
      ForEach(model.entriesByDay, id: \.day) { group in
        Section {
          ForEach(group.entries) { entry in
            row(entry)
              // Swift-Hinweis: `role: .destructive` färbt die Wischaktion rot und lässt die Zeile sofort
              // verschwinden – passend, seit Löschen ohne Rückfrage wirkt (UI-19).
              .swipeActions {
                Button(role: .destructive) {
                  delete(entry)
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
    // Swift-Hinweis: Kontextmenü und Hauptaktion für ausgewählte Zeilen: am Mac öffnet ein Doppelklick, am iPad ein
    // Tippen das Blatt; ein leerer Satz heißt Rechtsklick ins Leere – dann kein Menü.
    .contextMenu(forSelectionType: UUID.self) { ids in
      if let entry = selectedEntry(for: ids) {
        Button(role: .destructive) {
          delete(entry)
        } label: {
          Label("workTime.delete", systemImage: "trash")
        }
      }
    } primaryAction: { ids in
      editing = selectedEntry(for: ids)
    }
    #if os(macOS)
      // Swift-Hinweis: Nur am Mac verfügbar: reagiert auf ⌫/⌦ und „Bearbeiten › Löschen“, solange die Liste den
      // Fokus hat.
      .onDeleteCommand {
        if let id = selection, let entry = model.entries.first(where: { $0.id == id }) { delete(entry) }
      }
    #endif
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
    // Swift-Hinweis: `safeAreaInset` legt den Hinweis unter die Liste, ohne die letzte Zeile zu verdecken.
    .safeAreaInset(edge: .bottom) {
      if let deleted = model.lastDeleted {
        WorkTimeUndoBanner(
          id: deleted.id.uuidString, text: String(localized: "workTime.undo.deleted"),
          announcement: String(localized: "workTime.undo.deletedAnnouncement"), undo: { model.undoDelete() },
          dismiss: { model.dismissUndo() }
        )
        .transition(
          reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .animation(.default, value: model.lastDeleted?.id)
    .navigationTitle(Text("workTime.entries"))
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if !isPushed {
        ToolbarItem(placement: .confirmationAction) {
          Button("workTime.done") { dismiss() }
        }
      }
    }
    .sheet(item: $editing) { entry in
      WorkTimeEntrySheet(model: model, entry: entry)
    }
  }

  /// Eintrag zu einer Auswahl mit genau einer id; sonst `nil`.
  private func selectedEntry(for ids: Set<UUID>) -> WorkTimeEntry? {
    guard ids.count == 1, let id = ids.first else { return nil }
    return model.entries.first { $0.id == id }
  }

  /// Löscht sofort und meldet das Rückgängigmachen beim Rückgängig-Manager an (⌘Z, auch nach dem Hinweis).
  private func delete(_ entry: WorkTimeEntry) {
    if selection == entry.id { selection = nil }
    model.remove(id: entry.id)
    guard model.lastDeleted?.id == entry.id else { return }  // Löschen gescheitert: nichts anzumelden.
    // Ziel ist die langlebige `WorkTimeCommandCenter.shared`, nicht `model`: Der Manager hält sein Ziel nicht fest
    // (unowned), das Modell aber verschwindet mit dem Bereich – ⌘Z danach liefe sonst ins Leere oder stürzte ab.
    // Mitgenommen werden nur Werte: der Eintrag und die Kennung des Datenorts.
    // Swift-Hinweis: Je nach SDK erklärt `registerUndo(withTarget:handler:)` die Closure als `@MainActor` oder als
    // `@Sendable`. Ohne eigene Angabe passt die Closure zu beiden; `MainActor.assumeIsolated` sagt dem Compiler, dass
    // Rückgängig auf dem Hauptthread läuft (das tut es immer), und prüft das zur Laufzeit. Mitgenommen werden nur
    // `Sendable`-Werte (Eintrag, Kennung des Datenorts).
    let storeID = model.storeID
    undoManager?.registerUndo(withTarget: WorkTimeCommandCenter.shared) { center in
      MainActor.assumeIsolated {
        center.restore(entry, storeID: storeID)
      }
    }
    undoManager?.setActionName(String(localized: "workTime.delete.entry"))
    // Stellt „Rückgängig“ im Hinweis den Eintrag schon wieder her, bleibt der Schritt im Manager stehen; ⌘Z tut
    // dann nichts (gleiche id existiert). Bewusst nicht `removeAllActions(withTarget:)`: das nähme auch das
    // Rückgängigmachen früherer Löschungen weg.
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
        if let pause = model.pauses[entry.id], let end = pause.end {
          Label {
            Text(
              "workTime.entries.pauseAfter \(WorkTimeFormat.time(pause.start)) \(WorkTimeFormat.time(end)) \(WorkTimeFormat.duration(minutes: Int((end.timeIntervalSince(pause.start) / 60).rounded())))"
            )
            .monospacedDigit()
          } icon: {
            Image(systemName: "pause.fill").accessibilityHidden(true)
          }
          .scaledFont(.listMeta)
        } else if model.pauses[entry.id] != nil {
          Label("workTime.entries.paused", systemImage: "pause.fill")
            .scaledFont(.listMeta)
        }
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
    // VoiceOver: eine Zeile, ein Element („Korrektur, 14:05–15:30 · 8b, 1 Std.“); Doppeltippen löst die Hauptaktion
    // (Blatt öffnen) aus, deshalb als Knopf ausgewiesen. Löschen bieten die Wischaktionen als VoiceOver-Aktion an.
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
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
