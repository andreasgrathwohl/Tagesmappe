import Foundation

/// Maße der Tagesansicht.
enum DayViewLayout {
  // MARK: Liste (UI-4; Mac UI-28.8)

  /// Zeilenhöhe der Liste (Mindesthöhe, skaliert mit Dynamic Type). Am Mac 32 pt: zwei Zeilen in 13 und 11 pt
  /// (UI-28.8, „Zeilen 28–32 pt“; 28 trüge die zweite Zeile nicht).
  #if os(macOS)
    static let rowHeight: CGFloat = 32
  #else
    static let rowHeight: CGFloat = 44
  #endif
  /// Mindesthöhe eigener Knöpfe: am iPad die Tippfläche von 44 pt, am Mac 32 pt für den Zeiger (HIG: 28 pt; UI-42).
  #if os(macOS)
    static let controlHeight: CGFloat = 32
  #else
    static let controlHeight: CGFloat = 44
  #endif
  static let rowSpacing: CGFloat = 4
  /// Abstand zwischen Titel und Uhrzeit in einer Listenzeile.
  static let rowColumnSpacing: CGFloat = 16

  // MARK: Detail (UI-28.5: Rand 24–32, Abschnitte 24, Kacheln 12 Abstand, Mindestbreite 240)

  #if os(macOS)
    static let detailHorizontalPadding: CGFloat = 24
    static let detailVerticalPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 20
    /// Am Mac bleibt die Mindestbreite bei 200 pt, damit im kleinsten Fenster zwei Kacheln nebeneinander passen
    /// (UI-26.5 rechnet damit).
    static let tileMinWidth: CGFloat = 200
    static let previewHeight: CGFloat = 96
  #else
    static let detailHorizontalPadding: CGFloat = 32
    static let detailVerticalPadding: CGFloat = 24
    static let sectionSpacing: CGFloat = 24
    /// Mindestbreite einer Kachel im adaptiven Raster.
    static let tileMinWidth: CGFloat = 240
    /// Höhe des Vorschaubilds oben in der Kachel (UI-28.6).
    static let previewHeight: CGFloat = 120
  #endif
  /// Innenabstand von Karten und Rand der übrigen Bereiche (Arbeitszeit); die Tagesansicht nutzt
  /// `detailHorizontalPadding` und `detailVerticalPadding`.
  static let detailPadding: CGFloat = 16
  /// Abstand im Kopf zwischen Titel, Kapsel, Fortschritt und Angaben.
  static let headerSpacing: CGFloat = 6
  static let tileSpacing: CGFloat = 12
  /// Innenabstand einer Kachel.
  static let tilePadding: CGFloat = 16
  static let tileHeight: CGFloat = 120
  static let tileRadius: CGFloat = 16
  static let selectionRadius: CGFloat = 10
  /// Höhe der Fortschrittslinie der laufenden Stunde (UI-28.1).
  static let progressHeight: CGFloat = 4

  // MARK: Stundenbühne am iPad (UI-30.1)

  /// Eckenradius der deckenden Fläche der Bühne.
  static let stageRadius: CGFloat = 30
  /// Thema der Stunde, halbfett; skaliert mit der Schriftgröße des Systems.
  static let stageTopicSize: CGFloat = 40
  /// Mindestbreite einer Kachel auf der Bühne: große Vorschaubilder statt vieler kleiner.
  static let stageTileMinWidth: CGFloat = 300
  /// Höhe des Vorschaubilds einer Kachel auf der Bühne.
  static let stagePreviewHeight: CGFloat = 180
  /// Breite des Akzent-Rahmens um das erste Material (wie die Mac-Bühne, UI-29.2).
  static let stageFirstTileBorder: CGFloat = 2
  /// Abstand zwischen Zeitstrahl und Bühne und zum Rand der Detailspalte.
  static let stageSpacing: CGFloat = 12
}
