import FrontstageCore
import SwiftUI

/// Knopf „Sitzplan“ in einer Unterrichtsstunde (FR-22.5): nur, wenn die Klasse im Schuljahr der Stunde eine
/// Klassenliste hat. Öffnet `SeatingPlanSheet`.
///
/// Swift-Hinweis: Steht der Knopf in einem `ViewThatFits`, legt SwiftUI ihn je Variante einmal an, jede Kopie mit
/// eigenem `@State`. Dann hält der Aufrufer den Zustand (`isPresented`) und hängt das Blatt mit `seatingPlanSheet`
/// außerhalb an; sonst schlösse ein Umbruch des Layouts das offene Blatt.
struct SeatingPlanButton: View {
  let schoolClass: SchoolClass
  let day: CalendarDay
  /// Kapsel in der Tagesansicht (UI-12); sonst eine Zeile wie die übrigen Aktionen im Vorbereiten.
  var capsule = true
  /// Vom Aufrufer gehaltener Zustand; `nil` = der Knopf hält ihn selbst und zeigt das Blatt selbst.
  var isPresented: Binding<Bool>?

  @Environment(DataStore.self) private var store: DataStore?
  @State private var ownPresentation = false

  var body: some View {
    if Self.isAvailable(store: store, schoolClass: schoolClass, day: day) {
      if let isPresented {
        button { isPresented.wrappedValue = true }
      } else {
        button { ownPresentation = true }
          .seatingPlanSheet(isPresented: $ownPresentation, schoolClass: schoolClass, day: day)
      }
    }
  }

  @ViewBuilder private func button(_ open: @escaping () -> Void) -> some View {
    if capsule {
      Button("seating.sheet.open", action: open)
        .buttonStyle(CapsuleActionButtonStyle())
    } else {
      Button("seating.sheet.open", systemImage: "person.3.sequence", action: open)
        .frame(minHeight: 44)
    }
  }

  /// Ob die Klasse im Schuljahr von `day` eine Klassenliste hat (FR-22.5); auch für die große Taste der Regieansicht.
  static func isAvailable(store: DataStore?, schoolClass: SchoolClass, day: CalendarDay) -> Bool {
    guard let store, let startYear = try? store.currentStartYear(today: day) else { return false }
    // Mitlesen, damit eine neue Klassenliste neu zeichnet.
    _ = store.revision
    return !((try? store.students(of: ClassYear(schoolClass: schoolClass, startYear: startYear))) ?? []).isEmpty
  }
}

extension View {
  /// Blatt „Sitzplan“ der Klasse im Schuljahr von `day` (FR-22.5), für `SeatingPlanButton(isPresented:)`.
  func seatingPlanSheet(isPresented: Binding<Bool>, schoolClass: SchoolClass, day: CalendarDay) -> some View {
    modifier(SeatingPlanSheetPresenter(isPresented: isPresented, schoolClass: schoolClass, day: day))
  }
}

private struct SeatingPlanSheetPresenter: ViewModifier {
  @Binding var isPresented: Bool
  let schoolClass: SchoolClass
  let day: CalendarDay
  @Environment(DataStore.self) private var store: DataStore?

  func body(content: Content) -> some View {
    content.sheet(isPresented: $isPresented) {
      if let store, let startYear = try? store.currentStartYear(today: day) {
        SeatingPlanSheet(
          store: store, classYear: ClassYear(schoolClass: schoolClass, startYear: startYear),
          displayClass: schoolClass.normalized)
      }
    }
  }
}

/// Der Sitzplan einer Klasse in der Stunde oder aus dem Bereich „Sitzpläne“ (FR-22.5, UI-24.1, UI-31): nur
/// Anzeigenamen an Plätzen, keine Regeln, kein Geschlecht. Umschalter „Sicht der Klasse“, Titelmenü mit den übrigen
/// Sitzplänen, „Am Smartboard zeigen“ (FR-22.6, Einmalkauf). Ohne Sitzplan eine ruhige Aussage mit dem Weg in den
/// Bereich „Sitzpläne“ (UI-13).
struct SeatingPlanSheet: View {
  let store: any SeatingStore
  let classYear: ClassYear
  let displayClass: String

  @State private var selectedPlanID: UUID?
  @State private var showsClassView = false
  @State private var showsOffer = false
  /// Kennung für den Bestätigungsdialog (`seatingPlanConfirmation`, ADR-0024); er steht im Blatt, nicht dahinter.
  @State private var seatingConfirmationHost = UUID()
  @Environment(\.dismiss) private var dismiss
  @Environment(Unlock.self) private var unlock
  @Environment(SecondScreenState.self) private var secondScreen
  @Environment(\.themeStyle) private var theme

  private var plans: [SeatingPlan] {
    _ = store.revision
    return (try? store.seatingPlans(of: classYear)) ?? []
  }

  private var students: [Student] { (try? store.students(of: classYear)) ?? [] }

  /// Der gewählte Sitzplan, sonst der aktuelle, sonst der erste.
  private var plan: SeatingPlan? {
    let all = plans
    if let selectedPlanID, let chosen = all.first(where: { $0.id == selectedPlanID }) { return chosen }
    return leadingPlan(all)
  }

  var body: some View {
    NavigationStack {
      Group {
        if let plan {
          grid(plan)
        } else {
          emptyStatement
        }
      }
      .themedBackground()
      .navigationTitle(Text(verbatim: plan?.name ?? displayClass))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbarTitleMenu {
        // Nur mit Auswahl ein Menü; bei einem einzigen Sitzplan bleibt der Titel schlicht.
        if plans.count > 1 {
          ForEach(plans) { other in
            Button(other.name) { selectedPlanID = other.id }
          }
        }
      }
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.done") { dismiss() }
        }
        if let plan {
          ToolbarItem {
            Toggle(isOn: $showsClassView) {
              Label("seating.sheet.classView", systemImage: "arrow.up.arrow.down")
            }
            .toggleStyle(.button)
            .help(Text("seating.sheet.classView"))
          }
          ToolbarItem {
            // Gedruckt wird die gerade gezeigte Sicht (Lehrersicht oder Sicht der Klasse).
            SeatingPrintButton(jobName: printTitle(plan)) {
              let display = shownDisplay(plan)
              return SeatingPrintout.pdfData(
                title: printTitle(plan), subtitle: SeatingPrintout.subtitle(roomName: plan.roomName),
                layout: display.layout, names: display.names, classView: showsClassView)
            }
          }
          // Nur mit verbundenem Zweitbildschirm, auf iPad und Mac (FR-11.9, FR-22.6); am Mac meldet
          // `MacExternalDisplayController` die Verbindung. Der Weg führt immer über den Dialog (ADR-0024).
          if secondScreen.isConnected {
            ToolbarItem {
              smartboardButton(plan)
            }
          }
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; das Raster (`GeometryReader`) möchte nichts, das
    // Blatt fiel auf einen Streifen zusammen (2026-12-16). Deshalb eine Größe wie bei den übrigen Blättern.
    #if os(macOS)
      .frame(minWidth: 640, idealWidth: 860, minHeight: 480, idealHeight: 640)
    #endif
    .seatingPlanConfirmation(host: seatingConfirmationHost)
    .sheet(isPresented: $showsOffer) {
      NavigationStack {
        PaidGate(feature: .classScreen) { EmptyView() }
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button("seating.done") { showsOffer = false }
            }
          }
      }
      #if os(macOS)
        .frame(minWidth: 420, idealWidth: 480, minHeight: 420, idealHeight: 520)
      #endif
    }
    .containsPersonalData()
  }

  private func grid(_ plan: SeatingPlan) -> some View {
    let display = shownDisplay(plan)
    return SeatingGridView(layout: display.layout, names: display.names, boardAtTop: showsClassView)
      .padding()
  }

  /// Die gerade gezeigte Sicht: Lehrersicht oder (gedreht) Sicht der Klasse.
  private func shownDisplay(_ plan: SeatingPlan) -> SeatingDisplay {
    showsClassView ? SeatingDisplay(classViewOf: plan, students: students) : teacherView(plan)
  }

  private func printTitle(_ plan: SeatingPlan) -> String {
    SeatingPrintout.title(className: displayClass, planName: plan.name)
  }

  private func teacherView(_ plan: SeatingPlan) -> SeatingDisplay {
    let byID = Dictionary(students.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
    return SeatingDisplay(layout: plan.layout, names: plan.arrangement.seats.compactMapValues { byID[$0] })
  }

  private var emptyStatement: some View {
    VStack(spacing: 8) {
      // Grammatik der Tagesansicht (UI-28.2): Aussage größer und halbfett, Hinweis kleiner, beide in Textfarbe.
      Text("seating.sheet.empty \(displayClass)")
        .scaledFont(.topic, weight: .semibold)
      Text("seating.sheet.emptyHint")
        .scaledFont(.detailMeta)
    }
    .foregroundStyle(theme.text)
    .multilineTextAlignment(.center)
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder private func smartboardButton(_ plan: SeatingPlan) -> some View {
    if secondScreen.isSeatingPlanShown {
      Button("seating.sheet.hideOnBoard", systemImage: "rectangle.slash") { secondScreen.closeSeatingPlan() }
        .help(Text("seating.sheet.hideOnBoard"))
    } else {
      Button("seating.sheet.showOnBoard", systemImage: "rectangle.on.rectangle") {
        if unlock.isUnlocked {
          // Erst der Dialog bringt die Namen an den Bildschirm (ADR-0024).
          secondScreen.requestSeatingPlan(
            SeatingDisplay(classViewOf: plan, students: students), title: printTitle(plan),
            host: seatingConfirmationHost)
        } else {
          showsOffer = true
        }
      }
      .help(Text("seating.sheet.showOnBoard"))
    }
  }
}
