import FrontstageCore
import SwiftUI

/// Knopf „Sitzplan“ in einer Unterrichtsstunde (FR-22.5): nur, wenn die Klasse im Schuljahr der Stunde eine
/// Klassenliste hat. Öffnet `SeatingPlanSheet`.
struct SeatingPlanButton: View {
  let schoolClass: SchoolClass
  let day: CalendarDay
  /// Kapsel in der Tagesansicht (UI-12); sonst eine Zeile wie die übrigen Aktionen im Vorbereiten.
  var capsule = true

  @Environment(DataStore.self) private var store: DataStore?
  @State private var isPresented = false

  var body: some View {
    if let store, let classYear = classYear(store), hasClassList(store, classYear) {
      Group {
        if capsule {
          Button("seating.sheet.open") { isPresented = true }
            .buttonStyle(CapsuleActionButtonStyle())
        } else {
          Button("seating.sheet.open", systemImage: "person.3.sequence") { isPresented = true }
            .frame(minHeight: 44)
        }
      }
      .sheet(isPresented: $isPresented) {
        SeatingPlanSheet(store: store, classYear: classYear, displayClass: schoolClass.normalized)
      }
    }
  }

  private func classYear(_ store: DataStore) -> ClassYear? {
    guard let startYear = try? store.currentStartYear(today: day) else { return nil }
    return ClassYear(schoolClass: schoolClass, startYear: startYear)
  }

  private func hasClassList(_ store: DataStore, _ classYear: ClassYear) -> Bool {
    _ = store.revision
    return !((try? store.students(of: classYear)) ?? []).isEmpty
  }
}

/// Der Sitzplan einer Klasse in der Stunde (FR-22.5, UI-24.1): nur Anzeigenamen an Plätzen, keine Regeln, kein
/// Geschlecht. Umschalter „Sicht der Klasse“, Titelmenü mit den übrigen Sitzplänen, „Am Smartboard zeigen“ (FR-22.6,
/// Einmalkauf). Ohne Sitzplan eine ruhige Aussage mit dem Weg zu „Einrichten › Klassen“ (UI-13).
struct SeatingPlanSheet: View {
  let store: any SeatingStore
  let classYear: ClassYear
  let displayClass: String

  @State private var selectedPlanID: UUID?
  @State private var showsClassView = false
  @State private var showsOffer = false
  @Environment(\.dismiss) private var dismiss
  @Environment(Unlock.self) private var unlock
  @Environment(SecondScreenState.self) private var secondScreen

  private var plans: [SeatingPlan] {
    _ = store.revision
    return (try? store.seatingPlans(of: classYear)) ?? []
  }

  private var students: [Student] { (try? store.students(of: classYear)) ?? [] }

  /// Der gewählte Sitzplan, sonst der aktuelle, sonst der erste.
  private var plan: SeatingPlan? {
    let all = plans
    if let selectedPlanID, let chosen = all.first(where: { $0.id == selectedPlanID }) { return chosen }
    return latestActivatedPlan(all) ?? all.first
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
        ForEach(plans) { other in
          Button(other.name) { selectedPlanID = other.id }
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
          }
          ToolbarItem {
            smartboardButton(plan)
          }
        }
      }
    }
    .sheet(isPresented: $showsOffer) {
      NavigationStack {
        PaidGate(feature: .classScreen) { EmptyView() }
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button("seating.done") { showsOffer = false }
            }
          }
      }
    }
    .containsPersonalData()
  }

  private func grid(_ plan: SeatingPlan) -> some View {
    let display = showsClassView ? SeatingDisplay(classViewOf: plan, students: students) : teacherView(plan)
    return SeatingGridView(layout: display.layout, names: display.names, boardAtTop: showsClassView)
      .padding()
  }

  private func teacherView(_ plan: SeatingPlan) -> SeatingDisplay {
    let byID = Dictionary(students.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
    return SeatingDisplay(layout: plan.layout, names: plan.arrangement.seats.compactMapValues { byID[$0] })
  }

  private var emptyStatement: some View {
    VStack(spacing: 8) {
      Text("seating.sheet.empty \(displayClass)")
        .font(.headline)
      Text("seating.sheet.emptyHint")
        .foregroundStyle(.secondary)
    }
    .multilineTextAlignment(.center)
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder private func smartboardButton(_ plan: SeatingPlan) -> some View {
    if secondScreen.content == .seatingPlan {
      Button("seating.sheet.hideOnBoard", systemImage: "rectangle.slash") { secondScreen.closeSeatingPlan() }
    } else {
      Button("seating.sheet.showOnBoard", systemImage: "rectangle.on.rectangle") {
        if unlock.isUnlocked {
          secondScreen.showSeatingPlan(SeatingDisplay(classViewOf: plan, students: students))
        } else {
          showsOffer = true
        }
      }
    }
  }
}
