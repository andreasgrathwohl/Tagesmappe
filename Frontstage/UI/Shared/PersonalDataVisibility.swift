import SwiftUI

extension View {
  /// Kennzeichnet eine Ansicht, die Namen von Schülerinnen und Schülern zeigt (FR-22.7, ADR-0021). Solange eine
  /// solche Ansicht sichtbar ist, bietet die Rückmeldung kein Fensterfoto an. Bis Task 10 ohne Wirkung.
  func containsPersonalData() -> some View {
    self
  }
}
