import CoreGraphics
import Observation
import SwiftUI

/// Zählt die sichtbaren Ansichten mit Namen von Schülerinnen und Schülern (FR-22.7, ADR-0021). Solange eine
/// sichtbar ist, bietet die Rückmeldung kein Fensterfoto an (FR-17.4): `guarding(_:)` umhüllt die Aufnahme.
///
/// Swift-Hinweis: Eine geteilte Instanz statt eines Umgebungswerts, weil Blätter und Navigationsziele die Umgebung
/// nicht in jedem Fall erben und ein fehlendes `@Observable`-Objekt in der Umgebung zur Laufzeit abstürzt.
@MainActor @Observable final class PersonalDataVisibility {
  static let shared = PersonalDataVisibility()

  /// Zahl der gerade sichtbaren Ansichten mit Namen.
  private(set) var count = 0

  var isVisible: Bool { count > 0 }

  init() {}

  func appeared() { count += 1 }

  func disappeared() { count = max(count - 1, 0) }

  /// Die Aufnahme, solange keine Namen sichtbar sind; sonst `nil` (kein Fensterfoto).
  func guarding(_ capture: @escaping @MainActor () -> CGImage?) -> @MainActor () -> CGImage? {
    { [self] in isVisible ? nil : capture() }
  }
}

extension View {
  /// Kennzeichnet eine Ansicht, die Namen von Schülerinnen und Schülern zeigt (FR-22.7, ADR-0021). Solange eine
  /// solche Ansicht sichtbar ist, bietet die Rückmeldung kein Fensterfoto an.
  func containsPersonalData() -> some View {
    onAppear { PersonalDataVisibility.shared.appeared() }
      .onDisappear { PersonalDataVisibility.shared.disappeared() }
  }
}
