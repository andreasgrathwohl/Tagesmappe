/// Maßstab des Klassenbildschirms (UI-50): Alle Größen gelten für eine Fläche von 960 × 540 Punkten und wachsen mit dem
/// Bildschirm. Feste Schriftgrößen wären auf einem Beamer mit 1920 × 1080 Punkten nur halb so groß wie in der Vorschau
/// am iPad (Rückmeldung zu 0.1.10: „Der Timer ist sehr klein“).
public enum ClassScreenMetrics {
  /// Breite der Bezugsfläche; auch die Vorschau am iPad zeichnet in dieser Breite.
  public static let referenceWidth = 960.0
  public static let referenceHeight = 540.0

  /// Faktor für alle Maße, bestimmt von der engeren Seite; immer größer als 0.
  public static func unit(width: Double, height: Double) -> Double {
    max(0.01, min(width / referenceWidth, height / referenceHeight))
  }
}
