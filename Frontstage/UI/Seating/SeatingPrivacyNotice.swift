import FrontstageCore
import SwiftUI

/// Hinweis vor der ersten Namenseingabe auf diesem Gerät (FR-22.1, ADR-0021, E3): Die Namen liegen am Datenort,
/// die Regelung der Schule gilt, mehr im Hilfeartikel „Datenschutz“. Erscheint als Blatt; nur „Verstanden“ schließt.
struct SeatingPrivacyNotice: View {
  let acknowledge: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Label("seating.notice.location", systemImage: "externaldrive")
          Label("seating.notice.school", systemImage: "building.columns")
          Label("seating.notice.minimal", systemImage: "person.text.rectangle")
        }
        Section {
          HStack {
            Text("seating.notice.help")
            Spacer()
            HelpButton(topic: .privacy)
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("seating.notice.title"))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.notice.confirm") { acknowledge() }
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; ein `Form` möchte wenig (vgl. `SeatingPlanSheet`).
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 360, idealHeight: 420)
    #endif
    .interactiveDismissDisabled()
  }
}
