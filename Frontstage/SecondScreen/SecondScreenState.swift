import Foundation
import FrontstageCore
import Observation
import PencilKit

/// Das Material, das der Zweitbildschirm gerade zeigt. Flüchtig; die Notizen gehören dem Betrachter
/// und werden von dort per `SecondScreenState.updateDrawing(_:pageIndex:)` nachgeführt.
struct MaterialPresentation: Equatable {
  /// Verknüpfung des Materials mit der Stunde.
  let linkID: UUID
  /// Dateiinhalt des Dokuments (PDF oder Bild).
  let documentData: Data
  let kind: MaterialFileKind
  /// Gezeigte Seite, ab 0.
  var pageIndex: Int
  /// Sichtbarer Ausschnitt in **PDFKit-Seitenkoordinaten** (ungedrehte `mediaBox`, Ursprung unten links),
  /// `nil` = ganze Seite. Anders als die Notizen nicht in Seitenkoordinaten (oben links, Drehung angewandt):
  /// Erzeuger (`PDFCanvasView`) und Abnehmer (`PDFDisplayView`, `PDFView.go(to:on:)`) arbeiten beide in PDFKit.
  var visibleRect: CGRect?
  /// Stiftnotizen je Seite, in Seitenkoordinaten.
  var drawings: [Int: PKDrawing]
}

/// Gemeinsamer, flüchtiger Zustand beider Szenen (Hauptfenster und Zweitbildschirm).
///
/// `@Observable` (Framework Observation) macht jede gespeicherte Eigenschaft beobachtbar: Liest eine
/// SwiftUI-Ansicht sie im `body`, wird sie bei Änderung neu gezeichnet – in beiden Szenen, weil beide
/// dasselbe Objekt (`shared`) halten. `@MainActor` stellt unter Swift 6 sicher, dass nur der
/// Haupt-Thread es ändert. Der Zustand hält keinen `DataStore`.
@MainActor @Observable final class SecondScreenState {
  /// App-weite Instanz, die beide Szenen halten.
  static let shared = SecondScreenState()

  /// Welcher Inhalt gezeigt wird und welche wählbar sind (reine Logik im Kern-Paket).
  private(set) var state = SecondScreenSelection()
  /// Ein externer Bildschirm ist verbunden.
  private(set) var isConnected = false
  /// Der Bildschirm ist nur gespiegelt (Mac, AirPlay ohne „Als separaten Bildschirm verwenden“): Die Bühne hat
  /// keinen eigenen Bildschirm. Nur ohne Verbindung bedeutsam.
  private(set) var isMirroring = false
  /// Bildformat (Breite/Höhe) des verbundenen Bildschirms, Vorgabe 16:9.
  private(set) var screenAspectRatio: Double = 16.0 / 9.0
  /// Das gezeigte Material, solange eines geöffnet ist.
  private(set) var material: MaterialPresentation?
  /// Stunde, deren Tafel gezeigt werden kann; `nil` = keine Tafel verfügbar.
  private(set) var boardLessonKey: LessonKey?
  /// Der gezeigte Sitzplan, schon in der Sicht der Klasse; nur Aufbau und Anzeigenamen (FR-22.6, ADR-0021).
  private(set) var seatingDisplay: SeatingDisplay?

  init() {}

  /// Aktuell gezeigter Inhalt.
  var content: SecondScreenContent { state.mode }

  /// Zuordnung, die gerade am verbundenen Zweitbildschirm steht (UI-12); sonst `nil`.
  var shownMaterialLinkID: UUID? {
    isConnected && content == .material ? material?.linkID : nil
  }

  /// Die Tafel steht gerade am verbundenen Zweitbildschirm (UI-12).
  var isBoardShown: Bool { isConnected && content == .board }

  /// Ein Sitzplan steht gerade am verbundenen Zweitbildschirm.
  var isSeatingPlanShown: Bool { isConnected && content == .seatingPlan }

  /// Wählt einen Inhalt; nicht verfügbare Inhalte werden ignoriert.
  func select(_ mode: SecondScreenContent) {
    state.select(mode)
  }

  /// „Dunkel“ ein- oder ausschalten (FR-11.4).
  func toggleDark() {
    state.toggleDark()
  }

  /// Ein Material wird gezeigt.
  func openMaterial(_ presentation: MaterialPresentation) {
    material = presentation
    state.materialOpened()
  }

  /// Dasselbe Material in neuer Fassung (z. B. Präsentation nach dem Übernehmen, FR-6.6): ersetzt Dokument, Seite und
  /// Notizen, ohne die Auswahl des Bildschirms zu ändern (Tafel oder „Dunkel“ bleiben). Ohne offenes Material
  /// wirkungslos.
  func replaceMaterial(_ presentation: MaterialPresentation) {
    guard material != nil else { return }
    material = presentation
  }

  /// Das Material wird geschlossen; der Bildschirm zeigt wieder den Klassenbildschirm (AK-23).
  func closeMaterial() {
    material = nil
    state.materialClosed()
  }

  /// Seitenwechsel oder Zoom des Betrachters; `visibleRect` in PDFKit-Seitenkoordinaten (siehe
  /// `MaterialPresentation.visibleRect`). Ohne offenes Material wirkungslos.
  func showPage(_ pageIndex: Int, visibleRect: CGRect?) {
    guard material != nil else { return }
    material?.pageIndex = pageIndex
    material?.visibleRect = visibleRect
  }

  /// Notiz einer Seite nachführen (Seitenkoordinaten); ohne offenes Material wirkungslos.
  func updateDrawing(_ drawing: PKDrawing, pageIndex: Int) {
    guard material != nil else { return }
    material?.drawings[pageIndex] = drawing
  }

  /// Zeigt einen Sitzplan, nur auf ausdrücklichen Tipp („Am Smartboard zeigen“, FR-22.6). Ein schon gezeigter
  /// wird ersetzt.
  func showSeatingPlan(_ display: SeatingDisplay) {
    seatingDisplay = display
    state.seatingPlanShown()
  }

  /// Schließt den Sitzplan; der Bildschirm zeigt wieder den Klassenbildschirm.
  func closeSeatingPlan() {
    seatingDisplay = nil
    state.seatingPlanClosed()
  }

  /// Die Stunde, deren Tafel gezeigt werden kann (Teilplan 07); `nil` nimmt die Tafel weg.
  func setBoardLesson(_ key: LessonKey?) {
    boardLessonKey = key
    state.setBoardAvailable(key != nil)
  }

  /// Verfügbarkeit der Tafel direkt setzen (Teilplan 07).
  func setBoardAvailable(_ available: Bool) {
    state.setBoardAvailable(available)
  }

  /// Ein Bildschirm wurde verbunden. Der aktuelle Inhalt bleibt, nur „Dunkel“ wird aufgehoben (AK-35).
  /// Ein Bildformat ≤ 0 oder nicht endlich wird ignoriert.
  func displayConnected(aspectRatio: Double) {
    isConnected = true
    if aspectRatio.isFinite, aspectRatio > 0 { screenAspectRatio = aspectRatio }
    state.displayConnected()
  }

  /// Nur das Bildformat aktualisieren (Drehung, Auflösung). Hebt „Dunkel“ nicht auf und ändert `isConnected` nicht.
  func updateAspectRatio(_ aspectRatio: Double) {
    if aspectRatio.isFinite, aspectRatio > 0 { screenAspectRatio = aspectRatio }
  }

  /// Meldet, ob ein Bildschirm nur gespiegelt wird (Mac). Schreibt nur bei echter Änderung, damit beobachtende
  /// Ansichten nicht ohne Grund neu zeichnen.
  func setMirroring(_ mirroring: Bool) {
    if isMirroring != mirroring { isMirroring = mirroring }
  }

  /// Der Bildschirm wurde getrennt; Zustand und Zeichnungen bleiben für das Wiederverbinden erhalten.
  func displayDisconnected() {
    isConnected = false
    // Namen erscheinen nur auf ausdrücklichen Tipp (ADR-0021, E4): Nach dem Abstecken zeigt ein späteres Verbinden
    // keinen Sitzplan von früher, womöglich vor einer anderen Klasse.
    if seatingDisplay != nil || content == .seatingPlan { closeSeatingPlan() }
  }
}
