import FrontstageCore
import SwiftUI

/// Was der Zweitbildschirm vom Sitzplan bekommt (FR-22.6, ADR-0021, E4): nur Aufbau und Anzeigenamen, schon in die
/// Sicht der Klasse gedreht. Keine Regeln, kein Geschlecht, keine Kennungen.
struct SeatingDisplay: Hashable, Sendable {
  var layout: SeatingLayout
  var names: [SeatPosition: String]

  init(layout: SeatingLayout, names: [SeatPosition: String]) {
    self.layout = layout
    self.names = names
  }

  /// Sicht der Klasse (UI-24.1): Aufbau um 180 Grad gedreht, jeder Name auf seinem gedrehten Platz.
  init(classViewOf plan: SeatingPlan, students: [Student]) {
    let byID = Dictionary(students.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
    var names: [SeatPosition: String] = [:]
    for (seat, id) in plan.arrangement.seats {
      guard plan.layout.hasSeat(at: seat), let name = byID[id] else { continue }
      names[plan.layout.rotated(seat)] = name
    }
    self.init(layout: plan.layout.rotated(), names: names)
  }
}

/// Sitzplan am Zweitbildschirm (UI-24.1): Sicht der Klasse, Tafel oben, große Namen. Ohne Kauf die neutrale Fläche
/// (FR-13); ohne Sitzplan der Klassenbildschirm, nie eine leere Fläche.
struct SeatingPlanScreenView: View {
  let display: SeatingDisplay?
  @Environment(Unlock.self) private var unlock

  var body: some View {
    switch SecondScreenRendering.resolve(.seatingPlan, isUnlocked: unlock.isUnlocked) {
    case .seatingPlan:
      if let display {
        SeatingGridView(layout: display.layout, names: display.names, boardAtTop: true, largeNames: true)
          .padding(32)
          .themedBackground()
      } else {
        ClassScreenView()
      }
    default:
      SystemBackground()
    }
  }
}
