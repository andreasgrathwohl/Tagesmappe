import FrontstageCore
import SwiftUI

/// Legt das Modell von „Einrichten › Klassen“ an; es entsteht je Datenort neu (`ScopedAppContent`).
struct ClassListScreen: View {
  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    ClassListHost(dataStore: dataStore, today: environment.today())
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung der Elternansicht.
/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung der Elternansicht.
private struct ClassListHost: View {
  let dataStore: DataStore
  let today: CalendarDay

  var body: some View {
    ModelHost {
      ClassListModel(
        store: dataStore, timetableClasses: (try? dataStore.timetableClasses()) ?? [], today: today)
    } content: { model in
      ClassListView(model: model, store: dataStore)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: dataStore.revision) { model.reload() }
    }
  }
}

/// „Einrichten › Klassen“ (FR-22.1, FR-22.7): Klassen des laufenden Schuljahrs mit der Zahl der Personen, darunter
/// vergangene Schuljahre mit „Klassenliste löschen“. Systemstandard im Rahmen UI-4 bis UI-15. Zeigt keine Namen.
struct ClassListView: View {
  @Bindable var model: ClassListModel
  let store: any SeatingStore
  @State private var pendingRemoval: ClassListSummary?
  @Environment(\.themeStyle) private var theme

  var body: some View {
    List {
      // Fehler oben und in Textfarbe, Signalfarbe nur im Symbol (UI-11), wie in der Klassenliste einer Klasse;
      // sonst scheiterte etwa „Klassenliste löschen“ lautlos.
      if let key = model.errorKey {
        Section {
          Label {
            Text(LocalizedStringKey(key))
          } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.unavailableSymbol)
          }
        }
      }
      Section {
        if model.current.isEmpty {
          // Ruhige Aussage statt leerer Fläche (UI-13).
          Text("seating.classes.empty")
            .foregroundStyle(theme.text)
        }
        ForEach(model.current) { summary in
          NavigationLink {
            StudentListView(model: model, store: store, summary: summary)
          } label: {
            LabeledContent {
              Text("seating.classes.count \(summary.studentCount)")
            } label: {
              // Klasse als Listentitel (mittel), Zahl der Schüler als Angabe (UI-28.2).
              Text(verbatim: summary.displayClass)
                .scaledFont(.listTitle)
            }
          }
          // UI-Rauchtest: Die Klasse steht auch im Stundenplan anderer Bereiche.
          .accessibilityIdentifier("seating.class.\(summary.displayClass)")
        }
      } header: {
        Text("seating.classes.current \(Self.yearTitle(model.startYear))")
      } footer: {
        Text("seating.classes.footer")
      }

      if !model.expired.isEmpty {
        Section {
          ForEach(model.expired) { summary in
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: summary.displayClass)
                  .scaledFont(.listTitle)
                HStack(spacing: 4) {
                  Text("seating.classes.current \(Self.yearTitle(summary.classYear.startYear))")
                  Text(verbatim: "·")
                  Text("seating.classes.count \(summary.studentCount)")
                }
                .scaledFont(.listMeta, tabular: true)
              }
              .foregroundStyle(theme.text)
              Spacer()
              Button("seating.classes.remove", role: .destructive) { pendingRemoval = summary }
                .buttonStyle(.borderless)
                // VoiceOver: mehrere gleichlautende Knöpfe, deshalb mit Klasse und Schuljahr.
                .accessibilityLabel(
                  Text("seating.classes.removeAccessibility \(summary.displayClass) \(Self.yearTitle(summary.classYear.startYear))"))
            }
            .frame(minHeight: 44)
          }
        } header: {
          Text("seating.classes.expired")
        } footer: {
          Text("seating.classes.expiredFooter")
        }
      }
    }
    .themedBackground()
    .navigationTitle(Text("setup.classes.title"))
    .toolbar { ToolbarItem { HelpButton(topic: .privacy) } }
    .confirmationDialog(
      Text("seating.classes.removeConfirm"), isPresented: isConfirmingRemoval, titleVisibility: .visible,
      presenting: pendingRemoval
    ) { summary in
      Button("seating.classes.remove", role: .destructive) {
        // Namen vor dem Löschen merken: Der Zweitbildschirm hält einen Schnappschuss; zeigt er Namen dieser Klasse,
        // endet die Anzeige. Ein Sitzplan einer anderen Klasse bleibt stehen.
        let names = Set(model.students(of: summary.classYear).map(\.displayName))
        model.removeClassList(summary.classYear)
        SecondScreenState.shared.closeSeatingPlan(ifShowingAnyOf: names)
      }
    } message: { summary in
      Text(
        "seating.classes.removeMessage \(summary.displayClass) \(Self.yearTitle(summary.classYear.startYear))")
    }
  }

  private var isConfirmingRemoval: Binding<Bool> {
    Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
  }

  /// „2026/27“.
  static func yearTitle(_ startYear: Int) -> String {
    "\(startYear)/\(String(format: "%02d", (startYear + 1) % 100))"
  }
}

extension SecondScreenState {
  /// Datenschutz (ADR-0021, ADR-0024): Der Zweitbildschirm hält einen Schnappschuss der Namen. Wird eine Person
  /// gelöscht oder umbenannt, ein Sitzplan oder eine Klassenliste gelöscht, endet die Anzeige, sobald sie einen der
  /// betroffenen Namen zeigt. Lieber einmal zu oft schließen (gleicher Name in anderer Klasse) als einen gelöschten
  /// Namen vor der Klasse stehen lassen.
  func closeSeatingPlan(ifShowingAnyOf names: Set<String>) {
    guard let shown = seatingDisplay, !names.isEmpty else { return }
    if shown.names.values.contains(where: { names.contains($0) }) { closeSeatingPlan() }
  }
}
