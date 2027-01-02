import FrontstageCore
import SwiftUI
import UniformTypeIdentifiers

/// Ziel des Ablaufs „Lösung hinzufügen/ersetzen“ (FR-6.3): die Zuordnung und ihr Blatt.
struct SolutionTarget: Identifiable, Equatable {
  let linkID: UUID
  let sheet: MaterialReference
  var id: UUID { linkID }
}

/// Ablauf „Lösung hinzufügen“ (FR-6.3): erst der Vorschlag aus dem Ordner des Blatts, sonst oder auf Wunsch die
/// Dateiauswahl (nur PDF und Bild). Gespeichert wird über `PreparationStore.setSolution(_:forLinkID:)`.
///
/// Swift-Hinweis: Zwei `.fileImporter` am selben Knoten stören sich in SwiftUI (nur einer öffnet). Deshalb hängt die
/// Dateiauswahl hier an einem unsichtbaren Hintergrund – einem eigenen Knoten neben dem der Ansicht.
struct SolutionPicking: ViewModifier {
  @Binding var target: SolutionTarget?
  /// Nach dem Speichern (z. B. neu laden).
  var onChange: () -> Void = {}

  @Environment(AppEnvironment.self) private var environment
  @Environment(\.showSetup) private var showSetup
  @State private var suggestion: Suggestion?
  @State private var importTarget: SolutionTarget?
  /// Eigener Schalter: SwiftUI setzt `isPresented` auf `false`, bevor es den Abschluss ruft; `importTarget` muss dort
  /// noch stehen.
  @State private var isImporting = false
  /// Blatt direkt aus OneDrive (FR-3.5): Lösung über die OneDrive-Auswahl im Ordner des Blatts.
  @State private var oneDriveTarget: SolutionTarget?
  @State private var failure: Failure?

  private struct Suggestion: Identifiable {
    let target: SolutionTarget
    let solution: MaterialReference
    var id: UUID { target.linkID }
  }

  private enum Failure: Identifiable {
    case outsideGrants
    case saveFailed
    var id: Self { self }
    var messageKey: LocalizedStringKey {
      switch self {
      case .outsideGrants: "dayView.outsideGrants"
      case .saveFailed: "solution.saveFailed"
      }
    }
  }

  func body(content: Content) -> some View {
    content
      .onChange(of: target) { _, new in
        guard let new else { return }
        target = nil
        if new.sheet.isDirectOneDrive {
          // Kein Vorschlag (bräuchte Graph im synchronen Ablauf); die Auswahl beginnt im Ordner des Blatts.
          oneDriveTarget = new
        } else if let found = environment.storage.suggestedSolution(for: new.sheet) {
          suggestion = Suggestion(target: new, solution: found)
        } else {
          importTarget = new
          isImporting = true
        }
      }
      .confirmationDialog(
        Text("solution.suggestion.title \(suggestion?.solution.displayName ?? "")"),
        isPresented: Binding(get: { suggestion != nil }, set: { if !$0 { suggestion = nil } }),
        titleVisibility: .visible, presenting: suggestion
      ) { offer in
        Button("solution.suggestion.use") { save(offer.solution, for: offer.target) }
        Button("solution.suggestion.other") {
          // Die Dateiauswahl erst öffnen, wenn der Dialog abgebaut ist: Eine Präsentation, die startet, während die
          // vorige noch schließt, erscheint mitunter gar nicht. Die kurze Pause schadet auch dann nicht, wenn das
          // System beides sauber hintereinander zeigt.
          let next = offer.target
          Task {
            try? await Task.sleep(for: .milliseconds(350))
            importTarget = next
            isImporting = true
          }
        }
        // Neutraler Abbruch: `dayView.cancel` heißt „Ausfall markieren“ und gehört zur Stunde.
        Button("common.cancel", role: .cancel) {}
      }
      .background {
        Color.clear
          .fileImporter(
            isPresented: $isImporting, allowedContentTypes: [.pdf, .image]
          ) { result in
            guard let current = importTarget else { return }
            importTarget = nil
            guard case .success(let url) = result else { return }
            Task {
              guard let reference = await environment.storage.assignableReference(forPickedFile: url) else {
                failure = .outsideGrants
                return
              }
              save(reference, for: current)
            }
          }
      }
      .background {
        Color.clear
          .sheet(item: $oneDriveTarget) { current in
            OneDrivePickerSheet(kinds: [.pdf, .image], startPath: DirectOneDrive.folderPath(of: current.sheet)) {
              save($0, for: current)
            }
          }
      }
      .alert(
        Text(failure?.messageKey ?? ""),
        isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }), presenting: failure
      ) { failure in
        if failure == .outsideGrants {
          Button("dayView.grantFolder") { showSetup() }
        }
        Button("dayView.ok", role: .cancel) {}
      }
  }

  private func save(_ solution: MaterialReference, for target: SolutionTarget) {
    do {
      try environment.store.setSolution(solution, forLinkID: target.linkID)
      environment.storage.refreshAvailability(for: [solution])
      onChange()
    } catch {
      failure = .saveFailed
    }
  }
}

extension View {
  /// Hängt den Ablauf „Lösung hinzufügen“ an (FR-6.3); `target` setzen startet ihn.
  func solutionPicking(target: Binding<SolutionTarget?>, onChange: @escaping () -> Void = {}) -> some View {
    modifier(SolutionPicking(target: target, onChange: onChange))
  }
}
