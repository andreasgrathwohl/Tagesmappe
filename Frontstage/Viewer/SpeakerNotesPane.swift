import FrontstageCore
import SwiftUI

/// Sprechernotizen der aktuellen Folie neben der Folie (FR-6.7, UI-20), gebaut wie die Lösungsspalte (UI-17): schlichte
/// Kopfzeile mit „Ausblenden“, darunter der Text nur lesend. Nur für die Lehrkraft: erscheint nie auf dem
/// Zweitbildschirm (der bekommt nur die Folien) und zeigt bei erkannter Spiegelung statt des Texts eine ruhige Aussage
/// mit „Trotzdem zeigen“ – dieselbe Regel und derselbe Schalter wie bei der Lösung (`SolutionVisibility`).
struct SpeakerNotesPane: View {
  /// Text der Sprechernotiz; `nil` = die Folie hat keine (die Spalte bleibt stehen und sagt das, HIG-Review I-1).
  let note: String?
  /// `nil` = Aufnahmezustand noch unbekannt.
  let isMirrored: Bool?
  let hide: () -> Void

  @Environment(SolutionVisibility.self) private var visibility

  var body: some View {
    VStack(spacing: 0) {
      header
      Divider()
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  /// Wie bei der Lösung: bei unbekanntem Aufnahmezustand nicht zeigen, bei Spiegelung nur nach „Trotzdem zeigen“.
  private var isVisible: Bool {
    guard let isMirrored else { return false }
    return !isMirrored || visibility.overrideMirroring
  }

  private var header: some View {
    HStack(spacing: 12) {
      Text("viewer.speakerNotes").font(.headline)
      Spacer(minLength: 8)
      // Symbolknopf mit 44-pt-Trefferfläche wie in der Lösungsspalte (Q-48).
      // Eigener Name, damit VoiceOver ihn vom „Lösung ausblenden“ daneben unterscheidet (HIG-Review I-5).
      Button(action: hide) {
        Label("viewer.speakerNotes.hide", systemImage: "eye.slash")
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .help("viewer.speakerNotes.hide")
    }
    .padding(.horizontal)
    .frame(minHeight: 44)
  }

  @ViewBuilder private var content: some View {
    if isMirrored == nil {
      ProgressView()
    } else if note == nil {
      // Leer ist eine Aussage, keine Abwesenheit (DESIGN.md „Wiederkehrende Fallen“); nichts zu verbergen.
      ContentUnavailableView("viewer.speakerNotes.empty", systemImage: "note.text")
    } else if !isVisible {
      ContentUnavailableView {
        Label("solution.mirrored.title", systemImage: "rectangle.on.rectangle.slash")
      } description: {
        Text("viewer.speakerNotes.mirrored.body")
      } actions: {
        Button("solution.mirrored.showAnyway") { visibility.overrideMirroring = true }
      }
    } else if let note {
      ScrollView {
        // Swift-Hinweis: `Text(verbatim:)` zeigt den Text der Folie unverändert; `Text("…")` würde ihn als
        // Übersetzungsschlüssel und Markdown deuten.
        Text(verbatim: note)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding()
          .textSelection(.enabled)
      }
    }
  }
}
