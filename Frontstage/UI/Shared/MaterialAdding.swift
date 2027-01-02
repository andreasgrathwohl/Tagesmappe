import FrontstageCore
import SwiftUI
import UniformTypeIdentifiers

/// Woher neues Material kommt.
enum MaterialAddingSource: Hashable {
  case oneDrive
  case files
  /// Neuer Link (FR-26).
  case link
  /// Vorhandenen Link ändern: derselbe Ablauf und dasselbe Blatt.
  case editLink(MaterialLinkItem)
}

/// Ziel des Ablaufs „Material hinzufügen“ in „Heute“ (UI-49): die Stunde und die Quelle.
struct MaterialAddingTarget: Identifiable, Equatable {
  let key: LessonKey
  let source: MaterialAddingSource
  var id: String { key.storageText }
}

/// Ablauf „Material hinzufügen“ (FR-3, FR-26): Auswahl in OneDrive oder in Dateien oder ein Link, danach Zuordnen wie in „Vorbereiten“.
///
/// Swift-Hinweis: Dateiauswahl und Blatt hängen an je einem eigenen unsichtbaren Knoten, weil sich mehrere
/// Präsentationen am selben Knoten stören (wie `SolutionPicking`).
private struct MaterialAdding: ViewModifier {
  @Binding var target: MaterialAddingTarget?
  let actions: LessonActions
  let onChange: () -> Void

  @State private var filesTarget: MaterialAddingTarget?
  /// Eigener Schalter statt `filesTarget != nil`: SwiftUI setzt `isPresented` auf `false`, **bevor** es den Abschluss
  /// ruft. Leerte das den Zielwert, ginge die Auswahl verloren.
  @State private var isImporting = false
  @State private var oneDriveTarget: MaterialAddingTarget?
  @State private var linkTarget: WebLinkTarget?
  @State private var notice: PreparationNotice?

  func body(content: Content) -> some View {
    content
      .onChange(of: target) { _, new in
        guard let new else { return }
        target = nil
        switch new.source {
        case .files:
          filesTarget = new
          isImporting = true
        case .oneDrive: oneDriveTarget = new
        case .link: linkTarget = WebLinkTarget(key: new.key, item: nil)
        case .editLink(let item): linkTarget = WebLinkTarget(key: new.key, item: item)
        }
      }
      .background {
        Color.clear
          .fileImporter(
            isPresented: $isImporting, allowedContentTypes: [.item], allowsMultipleSelection: true
          ) { result in
            guard let current = filesTarget else { return }
            filesTarget = nil
            guard case .success(let urls) = result else { return }
            Task { await assign(urls, to: current.key) }
          }
      }
      .background {
        Color.clear
          .sheet(item: $oneDriveTarget) { current in
            OneDrivePickerSheet(kinds: nil) { reference in
              Task { await assign(reference, to: current.key) }
            }
          }
      }
      .background {
        Color.clear
          .sheet(item: $linkTarget) { current in
            WebLinkSheet(target: current, actions: actions, onChange: onChange)
          }
      }
      .background { Color.clear.preparationNotice($notice) }
  }

  private func assign(_ urls: [URL], to key: LessonKey) async {
    do throws(AssignError) {
      try await actions.assign(fileURLs: urls, to: key)
    } catch {
      notice = PreparationNotice(error)
    }
    // Auch nach einem Fehler: Vorher zugeordnete Dateien bleiben zugeordnet.
    onChange()
  }

  private func assign(_ reference: MaterialReference, to key: LessonKey) async {
    do throws(AssignError) {
      try await actions.assign(references: [reference], to: key)
    } catch {
      notice = PreparationNotice(error)
    }
    onChange()
  }
}

extension View {
  /// Hängt den Ablauf „Material hinzufügen“ an; `target` setzen startet ihn.
  func materialAdding(
    target: Binding<MaterialAddingTarget?>, actions: LessonActions, onChange: @escaping () -> Void
  ) -> some View {
    modifier(MaterialAdding(target: target, actions: actions, onChange: onChange))
  }
}

/// Einträge des Menüs „Material hinzufügen“ (UI-25, FR-26); OneDrive nur mit Microsoft-Anmeldung.
struct MaterialSourceButtons: View {
  let onAdd: (MaterialAddingSource) -> Void

  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    if environment.storage.isMicrosoftSignedIn, environment.storage.directOneDrive != nil {
      Button("oneDrivePicker.fromOneDrive", systemImage: "cloud") { onAdd(.oneDrive) }
    }
    Button("oneDrivePicker.fromFiles", systemImage: "folder") { onAdd(.files) }
    Button("webLink.add", systemImage: "link") { onAdd(.link) }
  }
}

/// Kachel „Material hinzufügen“ in der Form der Material-Kacheln; ein Menü fragt nach der Quelle.
struct AddMaterialTile: View {
  let onAdd: (MaterialAddingSource) -> Void

  @Environment(\.themeStyle) private var style
  @Environment(\.isMaterialListRow) private var isListRow
  @ScaledMetric(relativeTo: .title3) private var height = DayViewLayout.tileHeight

  init(onAdd: @escaping (MaterialAddingSource) -> Void) {
    self.onAdd = onAdd
  }

  var body: some View {
    Menu {
      MaterialSourceButtons(onAdd: onAdd)
    } label: {
      label
    }
    .buttonStyle(.plain)
  }

  /// Nur Umriss statt Tönung: Hier liegt noch nichts, was sich öffnen ließe.
  private var label: some View {
    let shape = RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous)
    return Label("preparation.addMaterial", systemImage: "plus")
      .scaledFont(.materialName)
      .foregroundStyle(style.accent)
      .multilineTextAlignment(.leading)
      .padding(.horizontal, DayViewLayout.tilePadding)
      .padding(.vertical, isListRow ? 8 : DayViewLayout.tilePadding)
      .frame(maxWidth: .infinity, minHeight: isListRow ? 60 : height, alignment: isListRow ? .leading : .center)
      .overlay(shape.strokeBorder(style.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
      .contentShape(shape)
  }
}

/// Menü „…“ einer Stunde auf der Stundenbühne (UI-49): Ausfall und Material weiterreichen. Ohne einen einzigen Eintrag
/// entfällt es.
struct LessonMoreMenu: View {
  let row: LessonRow
  let actions: DayRowActions

  @Environment(\.themeStyle) private var style

  init(row: LessonRow, actions: DayRowActions) {
    self.row = row
    self.actions = actions
  }

  var body: some View {
    if hasEntries {
      Menu {
        if !row.materials.isEmpty {
          Button("dayView.passOn", systemImage: "arrow.right.circle") { actions.passOn(row.lesson.key) }
        }
        cancelEntry
      } label: {
        Image(systemName: "ellipsis")
          .font(.title3.weight(.semibold))
          .foregroundStyle(style.accent)
          .frame(width: 52, height: 52)
          .background(Circle().fill(style.accentTint))
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("lesson.moreActions"))
    }
  }

  /// Ein Ausfall aus der Stundenplan-Quelle lässt sich nicht von Hand aufheben (FR-8).
  @ViewBuilder private var cancelEntry: some View {
    switch row.status {
    case .cancelled(let origin):
      if origin == .manual {
        Button("dayView.uncancel", systemImage: "arrow.uturn.backward") { actions.setCancelled(row.lesson.key, false) }
      }
    case .regular, .substitute:
      Button("dayView.cancel", systemImage: "xmark.circle") { actions.setCancelled(row.lesson.key, true) }
    }
  }

  private var hasEntries: Bool {
    if !row.materials.isEmpty { return true }
    if case .cancelled(let origin) = row.status { return origin == .manual }
    return true
  }
}
