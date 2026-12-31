import FrontstageCore
import SwiftUI

extension SubjectTint {
  /// Farbe zum Index der Fachfarbe (UI-29.3): sechs ruhige Töne, kein Gelb (Gelb gehört „jetzt“, UI-28.1).
  static func color(at index: Int) -> Color {
    let tints: [(Double, Double, Double)] = [
      (0.36, 0.55, 0.94),  // Blau
      (0.88, 0.48, 0.37),  // Terrakotta
      (0.56, 0.42, 0.78),  // Violett
      (0.20, 0.62, 0.58),  // Petrol
      (0.42, 0.64, 0.30),  // Grün
      (0.84, 0.42, 0.62),  // Rosé
    ]
    let tint = tints[((index % tints.count) + tints.count) % tints.count]
    return Color(.sRGB, red: tint.0, green: tint.1, blue: tint.2, opacity: 1)
  }

  /// Farbe eines Fachs unter allen Fächern des Stundenplans: An jedem Tag und in jeder Ansicht dieselbe (UI-43).
  static func color(for subject: Subject, among subjects: [String]) -> Color {
    color(at: index(for: subject.normalized, among: subjects))
  }

  /// Fächer des Stundenplans; bei einem Lesefehler leer, dann entscheidet der Name allein.
  @MainActor static func subjects(in store: any PreparationStore) -> [String] {
    ((try? store.timetable())?.entries ?? []).map(\.subject.normalized)
  }
}

extension EnvironmentValues {
  /// Fächer, unter denen Zeitstrahl und Bühne die Fachfarbe vergeben; `DayView` setzt sie.
  @Entry var timetableSubjects: [String] = []
}

/// Hauch der Fachfarbe, der oben links beginnt und ausläuft (UI-43). Bei „Kontrast erhöhen“ entfällt er: Er trägt keine
/// Aussage, die nicht auch als Wort dasteht.
struct SubjectWash: View {
  let color: Color

  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    if contrast != .increased {
      LinearGradient(
        colors: [color.opacity(0.22), color.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }
}

extension MaterialFileKind {
  /// Symbol der Dateiart, überall dasselbe: Kachel, Materialregal, Schnellzugriff.
  var symbolName: String {
    switch self {
    case .pdf: "doc.richtext"
    case .image: "photo"
    case .video: "film"
    case .presentation: "rectangle.on.rectangle"
    case .document: "doc.text"
    case .spreadsheet: "tablecells"
    case .other: "doc"
    }
  }
}
