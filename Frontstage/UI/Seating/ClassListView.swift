import FrontstageCore
import SwiftUI

/// Bereich „Sitzpläne“ (UI-31, FR-22.1): die Klassenübersicht mit eigenem Navigationsstapel. Bis 2026-12-17 stand sie
/// unter „Einrichten › Klassen“ und lag im Stapel von `SetupView`; als eigener Tab braucht sie einen eigenen.
///
/// Der Stapel steht innerhalb von `ScopedAppContent`: Ein Wechsel des Datenorts baut ihn neu auf und führt zurück zur
/// Übersicht, statt eine Klasse des alten Datenorts offen zu lassen.
struct SeatingPlansScreen: View {
  var body: some View {
    NavigationStack {
      ClassListScreen()
    }
  }
}

/// Legt das Modell der Klassenübersicht an; es entsteht je Datenort neu (`ScopedAppContent`).
///
/// Als eigener Bereich bleibt die Übersicht stehen, solange die App läuft (vorher entstand sie bei jedem Öffnen aus
/// „Einrichten“ neu). Das Modell liest die Klassen des Stundenplans und den Tag nur beim Anlegen; ändern sich diese,
/// entsteht es deshalb neu (`id`). Andere Änderungen (Namen, Sitzpläne) lädt es selbst nach.
struct ClassListScreen: View {
  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    // Swift-Hinweis: Das Lesen von `revision` meldet diese Ansicht bei der Beobachtung an; nach jedem Speichern wird
    // `body` neu ausgewertet und die Klassen des Stundenplans neu gelesen.
    _ = dataStore.revision
    let today = environment.today()
    let classes = (try? dataStore.timetableClasses()) ?? []
    return ClassListHost(dataStore: dataStore, today: today, timetableClasses: classes)
      .id(ClassListIdentity(today: today, timetableClasses: classes))
  }
}

/// Was das Modell der Klassenübersicht beim Anlegen festhält; ändert es sich, entsteht das Modell neu.
private struct ClassListIdentity: Hashable {
  let today: CalendarDay
  let timetableClasses: [SchoolClass]
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung der Elternansicht.
private struct ClassListHost: View {
  let dataStore: DataStore
  let today: CalendarDay
  let timetableClasses: [SchoolClass]

  var body: some View {
    ModelHost {
      ClassListModel(store: dataStore, timetableClasses: timetableClasses, today: today)
    } content: { model in
      ClassListView(model: model, store: dataStore)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: dataStore.revision) { model.reload() }
    }
  }
}

/// Wurzel des Bereichs „Sitzpläne“ (FR-22.1, FR-22.7, UI-31, UI-38): Klassen des laufenden Schuljahrs als Kacheln mit
/// der Miniatur ihres Sitzplans, darunter vergangene Schuljahre mit „Klassenliste löschen“. Zeigt keine Namen.
struct ClassListView: View {
  @Bindable var model: ClassListModel
  let store: any SeatingStore
  @State private var pendingRemoval: ClassListSummary?
  #if DEBUG
    /// Bildschirmfotos (`-FrontstageOpenClass YES`): gleich die erste Klasse mit Sitzplan.
    @State private var demoClass: ClassListSummary?
  #endif
  @Environment(\.themeStyle) private var theme

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        // Fehler oben und in Textfarbe, Signalfarbe nur im Symbol (UI-11), wie in der Klassenliste einer Klasse;
        // sonst scheiterte etwa „Klassenliste löschen“ lautlos.
        if let key = model.errorKey {
          InlineErrorLabel(Text(LocalizedStringKey(key)))
            .foregroundStyle(theme.text)
        }
        currentClasses
        if !model.expired.isEmpty { expiredClasses }
      }
      .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
      .padding(.vertical, DayViewLayout.detailVerticalPadding)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    #if DEBUG
      .navigationDestination(item: $demoClass) { summary in
        StudentListView(model: model, store: store, summary: summary)
      }
      .onAppear {
        if DebugLaunch.openClass, demoClass == nil {
          demoClass = model.current.first { model.plans[$0.classYear] != nil }
        }
      }
    #endif
    .themedBackground()
    .navigationTitle(Text("app.section.seatingPlans"))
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

  private var currentClasses: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
      SeatingSectionTitle(Text("seating.classes.current \(Self.yearTitle(model.startYear))"))
      if model.current.isEmpty {
        // Ruhige Aussage statt leerer Fläche (UI-13).
        Text("seating.classes.empty")
          .foregroundStyle(theme.text)
      }
      LazyVGrid(
        columns: [
          GridItem(.adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
        ],
        alignment: .leading, spacing: DayViewLayout.tileSpacing
      ) {
        ForEach(model.current) { summary in
          NavigationLink {
            StudentListView(model: model, store: store, summary: summary)
          } label: {
            ClassTileLabel(summary: summary, plan: model.plans[summary.classYear])
          }
          .buttonStyle(TileButtonStyle())
          // UI-Rauchtest: Die Klasse steht auch im Stundenplan anderer Bereiche.
          .accessibilityIdentifier("seating.class.\(summary.displayClass)")
        }
      }
      Text("seating.classes.footer")
        .scaledFont(.detailMeta)
        .foregroundStyle(theme.text)
    }
  }

  private var expiredClasses: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
      SeatingSectionTitle(Text("seating.classes.expired"))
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
          // Nur die Angaben, nicht die ganze Zeile: „Klassenliste löschen“ behält das Rot des Systems.
          .foregroundStyle(theme.text)
          Spacer()
          Button("seating.classes.remove", role: .destructive) { pendingRemoval = summary }
            .buttonStyle(.borderless)
            // VoiceOver: mehrere gleichlautende Knöpfe, deshalb mit Klasse und Schuljahr.
            .accessibilityLabel(
              Text("seating.classes.removeAccessibility \(summary.displayClass) \(Self.yearTitle(summary.classYear.startYear))"))
        }
        .frame(minHeight: 44)
        Divider()
      }
      Text("seating.classes.expiredFooter")
        .scaledFont(.detailMeta)
        .foregroundStyle(theme.text)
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

/// Überschrift eines Abschnitts im Bereich „Sitzpläne“, wie im Schnellzugriff (UI-28.2).
struct SeatingSectionTitle: View {
  let text: Text
  @Environment(\.themeStyle) private var theme

  init(_ text: Text) {
    self.text = text
  }

  var body: some View {
    text
      .scaledFont(.materialName)
      .foregroundStyle(theme.text)
      .accessibilityAddTraits(.isHeader)
  }
}

/// Kachel einer Klasse (UI-38): Miniatur des Sitzplans, darunter Klasse, Sitzplan und Zahl der Personen. Ohne Namen
/// oder Sitzplan sagt sie das und zeigt statt der Miniatur ein Symbol.
private struct ClassTileLabel: View {
  let summary: ClassListSummary
  let plan: SeatingPlan?
  @Environment(\.themeStyle) private var theme

  var body: some View {
    VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
      Group {
        if let plan {
          SeatingMiniature(plan: plan)
        } else {
          Image(systemName: summary.studentCount == 0 ? "person.badge.plus" : "rectangle.grid.3x2")
            .font(.largeTitle)
            .foregroundStyle(theme.accent.opacity(0.55))
            .accessibilityHidden(true)
        }
      }
      .frame(maxWidth: .infinity)
      .frame(height: DayViewLayout.previewHeight)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: summary.displayClass)
          .scaledFont(.materialName, weight: .semibold)
          .foregroundStyle(theme.accent)
        Group {
          if let plan {
            Text(verbatim: plan.name)
          } else if summary.studentCount > 0 {
            Text("seating.classes.noPlan")
          }
          if summary.studentCount > 0 {
            Text("seating.classes.count \(summary.studentCount)")
          } else {
            Text("seating.classes.noNames")
            // Hält die Kachel so hoch wie ihre Nachbarn: Alle anderen haben zwei Zeilen unter dem Klassennamen.
            if plan == nil { Text(verbatim: " ").accessibilityHidden(true) }
          }
        }
        .scaledFont(.listMeta, tabular: true)
        .foregroundStyle(theme.text)
      }
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(DayViewLayout.tilePadding)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .contentShape(Rectangle())
    // Eine Aussage je Kachel für VoiceOver: „8b, Sitzplan, 24 Personen“.
    .accessibilityElement(children: .combine)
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
