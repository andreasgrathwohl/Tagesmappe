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

/// Eine Anfrage, einen Sitzplan am Zweitbildschirm zu zeigen, die auf die Bestätigung im Dialog wartet (ADR-0024).
struct SeatingPlanRequest: Equatable {
  /// Die Ansicht, die angefragt hat und den Dialog zeigt (`seatingPlanConfirmation(host:)`).
  let host: UUID
  /// Klasse und Name des Sitzplans für den Dialog, etwa „8b – Ab Herbst“.
  let title: String
}

/// Wo am Gerät das Video offen ist. Davon hängt ab, ob die Lehrkraft dort aus „Dunkel“ herauskommt.
enum VideoPlace {
  /// Regieansicht: „Dunkel“ ist dort eine eigene Taste.
  case controlRoom
  /// Anzeige am iPad mit der Smartboard-Leiste.
  case viewerWithBar
  /// Blatt am Mac: Es liegt über dem einzigen Knopf für „Dunkel“, und ohne Bildschirm gibt es den Knopf gar nicht.
  case sheet
}

/// Was die Lehrkraft vom Bildschirm genommen hat.
enum PlayerHiding {
  /// Die ganze App: am iPad in den Hintergrund, am Mac ausgeblendet (⌘H). Dort verschwindet das Fenster am Smartboard mit.
  case app
  /// Nur das Fenster am Mac (minimiert); das Smartboard bleibt, wie es ist.
  case window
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
  /// Am Mac ist ein Bildschirm da, trägt aber gerade keinen Klassenbildschirm und bleibt frei zum Arbeiten (FR-11.11).
  /// `isConnected` ist dann `false`.
  private(set) var isStandby = false
  /// Bildformat (Breite/Höhe) des verbundenen Bildschirms, Vorgabe 16:9.
  private(set) var screenAspectRatio: Double = 16.0 / 9.0
  /// Das gezeigte Material, solange eines geöffnet ist.
  private(set) var material: MaterialPresentation?
  /// Das gezeigte Video, solange eines geöffnet ist (FR-25). Immer höchstens eines von `material` und `video`.
  private(set) var video: (any VideoPlayback)?
  /// Wo `video` am Gerät offen ist; ohne Video bedeutungslos.
  @ObservationIgnored private var videoPlace = VideoPlace.controlRoom
  /// Stunde, deren Tafel gezeigt werden kann; `nil` = keine Tafel verfügbar.
  private(set) var boardLessonKey: LessonKey?
  /// Der gezeigte Sitzplan, schon in der Sicht der Klasse; nur Aufbau und Anzeigenamen (FR-22.6, ADR-0021).
  private(set) var seatingDisplay: SeatingDisplay?
  /// Klasse und Name des gezeigten Sitzplans, für den Dialog beim erneuten Zeigen.
  private(set) var seatingTitle: String?
  /// Angefragt, aber noch nicht bestätigt (ADR-0024); gilt nur, solange der Kern die Anfrage offen hält.
  private var seatingRequest: SeatingPlanRequest?
  /// Der Sitzplan einer neuen Anfrage; erst die Bestätigung macht ihn zu `seatingDisplay`.
  private var requestedSeatingDisplay: SeatingDisplay?

  init() {}

  /// Aktuell gezeigter Inhalt.
  var content: SecondScreenContent { state.mode }

  /// Zuordnung, die gerade am verbundenen Zweitbildschirm steht (UI-12); sonst `nil`.
  var shownMaterialLinkID: UUID? {
    isConnected && content == .material ? openMaterialLinkID : nil
  }

  /// Zuordnung des offenen Materials oder Videos, unabhängig davon, ob es gerade zu sehen ist.
  var openMaterialLinkID: UUID? { video?.linkID ?? material?.linkID }

  /// Die Tafel steht gerade am verbundenen Zweitbildschirm (UI-12).
  var isBoardShown: Bool { isConnected && content == .board }

  /// Ein Sitzplan steht gerade am verbundenen Zweitbildschirm.
  var isSeatingPlanShown: Bool { isConnected && content == .seatingPlan }

  /// Die offene Anfrage, einen Sitzplan zu zeigen; `nil`, solange keine auf Bestätigung wartet.
  var pendingSeatingPlanRequest: SeatingPlanRequest? {
    state.isSeatingPlanRequestPending ? seatingRequest : nil
  }

  /// Wählt einen Inhalt; nicht verfügbare Inhalte werden ignoriert.
  ///
  /// Der Sitzplan erscheint nie auf diesem Weg allein (ADR-0024): Seine Wahl wird zur Anfrage, die die Ansicht `host`
  /// im Dialog bestätigen lässt. Ohne `host` kann niemand bestätigen, dann geschieht nichts.
  func select(_ mode: SecondScreenContent, confirmationHost host: UUID? = nil) {
    if mode == .seatingPlan {
      guard let host, isConnected else { return }
      state.select(.seatingPlan)
      if state.isSeatingPlanRequestPending {
        requestedSeatingDisplay = nil
        seatingRequest = SeatingPlanRequest(host: host, title: seatingTitle ?? "")
      }
      return
    }
    state.select(mode)
    dropSeatingRequest()
    pauseHiddenVideo()
  }

  /// „Dunkel“ ein- oder ausschalten (FR-11.4).
  func toggleDark() {
    state.toggleDark()
    pauseHiddenVideo()
  }

  /// Ein Material wird gezeigt.
  func openMaterial(_ presentation: MaterialPresentation) {
    video?.pause()
    video = nil
    material = presentation
    state.materialOpened()
  }

  /// Ein Video wird gezeigt (FR-25); es ersetzt offenes Material. Abspielen startet die Anzeige.
  ///
  /// „Dunkel“ bleibt dabei, außer `place` ließe einen Player mit `pausesWhenCovered` sonst schwarz und ohne Ausweg stehen.
  func openVideo(_ model: any VideoPlayback, at place: VideoPlace = .controlRoom) {
    if let video, video !== model { video.pause() }
    material = nil
    video = model
    videoPlace = place
    state.materialOpened()
    leaveDarkWithoutWayOut()
  }

  /// „Dunkel“ endet, wenn es einen Player mit `pausesWhenCovered` verbirgt und die Lehrkraft es dort nicht aufheben kann
  /// (FR-26). Ohne Smartboard gilt das auch für die Anzeige am iPad: Dann gibt es nichts abzudunkeln. Eigene Videos
  /// spielen trotz „Dunkel“ am Gerät.
  private func leaveDarkWithoutWayOut() {
    guard content == .dark, let video, video.pausesWhenCovered else { return }
    switch videoPlace {
    case .controlRoom: return
    case .viewerWithBar: if isConnected { return }
    case .sheet: break
    }
    select(.material)
  }

  /// Das Video wird geschlossen. Zeigt der Bildschirm inzwischen ein anderes Material, bleibt es, und das Ergebnis ist
  /// `false`.
  @discardableResult func closeVideo(_ model: any VideoPlayback) -> Bool {
    guard video === model else { return false }
    video = nil
    state.materialClosed()
    return true
  }

  /// Die Klasse sieht das Video nicht mehr (Tafel, Klassenbildschirm, „Dunkel“): anhalten, sonst liefe der Ton weiter.
  /// Ohne Smartboard spielt das eigene Video am Gerät und bleibt davon unberührt; ein Player mit `pausesWhenCovered`
  /// hält auch dann an, weil „Dunkel“ & Co. sein Bild in der Regieansicht verdecken (FR-26).
  private func pauseHiddenVideo() {
    guard let video, content != .material else { return }
    if isConnected || video.pausesWhenCovered { video.pause() }
  }

  /// Das Bild dieses Videos steht am Smartboard, nicht am Gerät.
  func isAtSmartboard(_ model: any VideoPlayback) -> Bool { isConnected && video === model }

  /// Das Video ist offen, gewählt ist aber etwas anderes (Tafel, Klassenbildschirm, „Dunkel“). Ein Player mit
  /// `pausesWhenCovered` steht dann nirgends, und seine Tasten sind gesperrt: Sonst liefe er ungesehen.
  func hidesPlayer(_ model: any VideoPlayback) -> Bool {
    model.pausesWhenCovered && video === model && content != .material
  }

  /// Gleich legt sich ein Blatt oder Popover über das Gerät. Steht dort ein Player mit `pausesWhenCovered`, hält er an
  /// (FR-26); am Smartboard ist er weiter zu sehen und läuft.
  func pauseCoveredPlayer() {
    guard !isConnected, let video, video.pausesWhenCovered else { return }
    video.pause()
  }

  /// App oder Fenster sind nicht mehr zu sehen: Ein Player mit `pausesWhenCovered` hält an (FR-26). Steht er am
  /// Smartboard, sieht ihn die Klasse trotz minimierten Fensters weiter. Im Blatt „Ausschnitte“ steht er immer am Gerät.
  func pauseUnseenPlayer(_ model: any VideoPlayback, hidden: PlayerHiding) {
    guard model.pausesWhenCovered else { return }
    if hidden == .window, isAtSmartboard(model) { return }
    model.pause()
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
    guard video == nil else { return }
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

  /// Fragt an, einen Sitzplan zu zeigen („Am Smartboard zeigen“, FR-22.6). Gezeigt wird er erst nach der Bestätigung
  /// im Dialog der Ansicht `host` (`confirmSeatingPlan()`, ADR-0024), und nur an einem verbundenen Zweitbildschirm –
  /// ohne Verbindung geschieht nichts. Ein schon gezeigter wird nach der Bestätigung ersetzt.
  func requestSeatingPlan(_ display: SeatingDisplay, title: String, host: UUID) {
    guard isConnected else { return }
    requestedSeatingDisplay = display
    seatingRequest = SeatingPlanRequest(host: host, title: title)
    state.requestSeatingPlan()
  }

  /// Der Dialog wurde bestätigt: Der angefragte Sitzplan erscheint. Für dieses eine Mal; gemerkt wird nichts, das
  /// nächste Zeigen fragt wieder. Ohne offene Anfrage oder ohne Verbindung wirkungslos.
  func confirmSeatingPlan() {
    guard let request = pendingSeatingPlanRequest, isConnected else {
      cancelSeatingPlanRequest()
      return
    }
    if let requestedSeatingDisplay {
      seatingDisplay = requestedSeatingDisplay
      seatingTitle = request.title
    }
    // Ein erneutes Zeigen ohne gespeicherten Sitzplan gibt es nicht: Schließen nimmt die Wahl weg.
    guard seatingDisplay != nil else {
      cancelSeatingPlanRequest()
      return
    }
    dropSeatingRequest()
    state.confirmSeatingPlan()
    pauseHiddenVideo()
  }

  /// Der Dialog wurde abgebrochen: Der Bildschirm bleibt, wie er ist.
  func cancelSeatingPlanRequest() {
    state.cancelSeatingPlanRequest()
    dropSeatingRequest()
  }

  /// Schließt den Sitzplan; der Bildschirm zeigt wieder den Klassenbildschirm. Eine offene Anfrage verfällt.
  func closeSeatingPlan() {
    seatingDisplay = nil
    seatingTitle = nil
    dropSeatingRequest()
    state.seatingPlanClosed()
  }

  /// Die laufende Unterrichtsstunde hat von `previous` zu `current` gewechselt (gemeldet von
  /// `LessonSessionState.lessonDidChange(to:)`). Endet eine Stunde oder folgt eine andere Klasse
  /// (`SecondScreenSelection.seatingPlanEnds(from:to:)`), schließt ein gezeigter, abgedunkelter oder angefragter
  /// Sitzplan wie bei `closeSeatingPlan()` – die Namen der einen Klasse bleiben nicht vor der nächsten stehen (FR-22.6,
  /// RISK-18). Beginnt eine Stunde aus der Pause oder folgt dieselbe Klasse, bleibt er. Erneutes Zeigen fragt wieder
  /// (ADR-0024).
  func runningLessonChanged(from previous: LessonKey?, to current: LessonKey?) {
    guard SecondScreenSelection.seatingPlanEnds(from: previous, to: current) else { return }
    let hadSeatingPlan = state.runningLessonChanged(from: previous, to: current)
    if hadSeatingPlan || seatingDisplay != nil || seatingRequest != nil { closeSeatingPlan() }
  }

  private func dropSeatingRequest() {
    seatingRequest = nil
    requestedSeatingDisplay = nil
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
    UsageRecorder.shared.record(.secondScreenConnect)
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

  /// Meldet, ob ein vorhandener Bildschirm frei bleibt (Mac, FR-11.11). Schreibt wie `setMirroring(_:)` nur bei Änderung.
  func setStandby(_ standby: Bool) {
    if isStandby != standby { isStandby = standby }
  }

  /// Der Bildschirm wurde getrennt; Zustand und Zeichnungen bleiben für das Wiederverbinden erhalten.
  func displayDisconnected() {
    // Sonst liefe das Video am Gerät mit Ton weiter, während die Lehrkraft das Kabel abzieht.
    if isConnected { video?.pause() }
    isConnected = false
    // Namen erscheinen nur auf ausdrücklichen Tipp (ADR-0021, E4): Nach dem Abstecken zeigt ein späteres Verbinden
    // keinen Sitzplan von früher, womöglich vor einer anderen Klasse.
    if seatingDisplay != nil || content == .seatingPlan { closeSeatingPlan() }
    // Eine offene Anfrage gilt nicht für einen späteren Bildschirm (ADR-0024).
    if state.isSeatingPlanRequestPending { cancelSeatingPlanRequest() }
    leaveDarkWithoutWayOut()
  }
}
