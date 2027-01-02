import Foundation
import FrontstageCore
import Observation
import Testing

@testable import Frontstage

@MainActor struct SecondScreenStateTests {
  let presentation = MaterialPresentation(
    linkID: UUID(), documentData: Data(), kind: .pdf, pageIndex: 0, visibleRect: nil, drawings: [:])

  @Test("Material öffnen und schließen (AK-23)")
  func openAndClose() {
    let m = SecondScreenState()
    m.openMaterial(presentation)
    #expect(m.state.mode == .material && m.material != nil)
    m.closeMaterial()
    #expect(m.state.mode == .classScreen && m.material == nil)
  }

  @Test("FR-25: Video und Material schließen einander aus; das Schließen des einen lässt das andere stehen")
  func videoReplacesMaterial() {
    let m = SecondScreenState()
    let video = VideoPlaybackModel(linkID: UUID()) { throw StorageReadError.unresolvable }
    m.openMaterial(presentation)
    m.openVideo(video)
    #expect(m.material == nil && m.video === video && m.openMaterialLinkID == video.linkID)
    // Die alte Anzeige schließt nach dem Wechsel über den Titel erst jetzt.
    m.closeMaterial()
    #expect(m.state.mode == .material && m.video === video)
    m.openMaterial(presentation)
    #expect(m.video == nil && m.openMaterialLinkID == presentation.linkID)
    #expect(!m.closeVideo(video))
    #expect(m.state.mode == .material && m.material != nil)
    m.openVideo(video)
    #expect(m.closeVideo(video))
    #expect(m.state.mode == .classScreen && m.openMaterialLinkID == nil)
  }

  @Test("FR-26: Ein Player mit `pausesWhenCovered` hält beim Verdecken auch ohne Smartboard an")
  func coveredPlayerPausesWithoutDisplay() {
    let m = SecondScreenState()
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video)
    #expect(m.video === video && !m.isConnected)
    video.play()
    m.toggleDark()
    #expect(!video.isPlaying)
    m.toggleDark()
    video.play()
    m.select(.classScreen)
    #expect(!video.isPlaying)
  }

  @Test("FR-26: Der Player ist nur verborgen, solange zu seinem offenen Video etwas anderes gewählt ist")
  func hidesPlayer() {
    let m = SecondScreenState()
    let video = FakeVideo(pausesWhenCovered: true)
    // Frage und Laden: Das Video ist noch nicht gemeldet, der Player steht sichtbar am Gerät.
    #expect(!m.hidesPlayer(video) && !m.isAtSmartboard(video))
    m.openVideo(video)
    #expect(!m.hidesPlayer(video))
    m.toggleDark()
    #expect(m.hidesPlayer(video))
    m.toggleDark()
    m.select(.classScreen)
    #expect(m.hidesPlayer(video))
    m.closeVideo(video)
    #expect(!m.hidesPlayer(video))

    let own = FakeVideo(pausesWhenCovered: false)
    m.openVideo(own)
    m.toggleDark()
    #expect(!m.hidesPlayer(own))
  }

  @Test(
    "FR-26: „Dunkel“ endet beim Öffnen eines YouTube-Videos nur dort, wo man es nicht aufheben kann",
    arguments: [
      (.sheet, false, .material), (.sheet, true, .material),
      (.viewerWithBar, false, .material), (.viewerWithBar, true, .dark),
      (.controlRoom, false, .dark), (.controlRoom, true, .dark),
    ] as [(VideoPlace, Bool, SecondScreenContent)])
  func openingLeavesDark(place: VideoPlace, isConnected: Bool, expected: SecondScreenContent) {
    let m = SecondScreenState()
    if isConnected { m.displayConnected(aspectRatio: 16.0 / 9.0) }
    m.toggleDark()
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video, at: place)
    #expect(m.content == expected)
    #expect(m.hidesPlayer(video) == (expected == .dark))
    #expect(!video.isPlaying)
  }

  @Test(
    "FR-26: Eigene Videos lassen „Dunkel“ überall stehen",
    arguments: [VideoPlace.sheet, .viewerWithBar, .controlRoom])
  func ownVideoKeepsDark(place: VideoPlace) {
    let m = SecondScreenState()
    m.toggleDark()
    m.openVideo(FakeVideo(pausesWhenCovered: false), at: place)
    #expect(m.content == .dark)
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.toggleDark()
    m.displayDisconnected()
    #expect(m.content == .dark)
  }

  @Test(
    "FR-26: Nach dem Abstecken bei „Dunkel“ ist das offene YouTube-Video wieder da, angehalten",
    arguments: [
      (.sheet, .material), (.viewerWithBar, .material), (.controlRoom, .dark),
    ] as [(VideoPlace, SecondScreenContent)])
  func unpluggingLeavesDark(place: VideoPlace, expected: SecondScreenContent) {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video, at: place)
    video.play()
    m.toggleDark()
    #expect(m.content == .dark)
    m.displayDisconnected()
    #expect(m.content == expected && !video.isPlaying)
  }

  @Test("FR-26: Ohne Smartboard bleibt „Dunkel“ aus der Leiste der Anzeige, bis die Lehrkraft es aufhebt")
  func darkFromBarStays() {
    let m = SecondScreenState()
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video, at: .viewerWithBar)
    m.toggleDark()
    #expect(m.hidesPlayer(video))
    m.toggleDark()
    #expect(m.content == .material && !m.hidesPlayer(video))
  }

  @Test("FR-26: Ein Blatt hält den Player nur an, wenn er am Gerät steht; eigene Videos laufen weiter")
  func sheetPausesPlayerOnDevice() {
    let m = SecondScreenState()
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video)
    video.play()
    m.pauseCoveredPlayer()
    #expect(!video.isPlaying)

    m.displayConnected(aspectRatio: 16.0 / 9.0)
    #expect(m.isAtSmartboard(video))
    video.play()
    m.pauseCoveredPlayer()
    #expect(video.isPlaying)

    m.displayDisconnected()
    let own = FakeVideo(pausesWhenCovered: false)
    m.openVideo(own)
    own.play()
    m.pauseCoveredPlayer()
    #expect(own.isPlaying)
  }

  @Test(
    "FR-26: App ausgeblendet hält den Player immer an, ein minimiertes Fenster nur am Gerät",
    arguments: [
      (.app, false, false), (.app, true, false), (.window, false, false), (.window, true, true),
    ] as [(PlayerHiding, Bool, Bool)])
  func hidingPausesPlayer(hidden: PlayerHiding, isConnected: Bool, keepsPlaying: Bool) {
    let m = SecondScreenState()
    if isConnected { m.displayConnected(aspectRatio: 16.0 / 9.0) }
    let video = FakeVideo(pausesWhenCovered: true)
    m.openVideo(video)
    video.play()
    m.pauseUnseenPlayer(video, hidden: hidden)
    #expect(video.isPlaying == keepsPlaying)

    // Der Player im Blatt „Ausschnitte“ ist am Smartboard nie gemeldet, steht also immer am Gerät.
    let clipsPlayer = FakeVideo(pausesWhenCovered: true)
    clipsPlayer.play()
    m.pauseUnseenPlayer(clipsPlayer, hidden: hidden)
    #expect(!clipsPlayer.isPlaying)

    let own = FakeVideo(pausesWhenCovered: false)
    own.play()
    m.pauseUnseenPlayer(own, hidden: hidden)
    #expect(own.isPlaying)
  }

  @Test("FR-25: Das eigene Video läuft ohne Smartboard auch verdeckt weiter")
  func ownVideoKeepsPlayingWithoutDisplay() {
    let own = VideoPlaybackModel(linkID: UUID()) { throw StorageReadError.unresolvable }
    // Ein echter Player liefe erst nach dem Laden; für die Regel zählt nur diese Eigenschaft, der Ersatz stellt ihn nach.
    #expect(!own.pausesWhenCovered)
    let m = SecondScreenState()
    let video = FakeVideo(pausesWhenCovered: false)
    m.openVideo(video)
    video.play()
    m.toggleDark()
    #expect(video.isPlaying)
    m.toggleDark()
    m.select(.classScreen)
    #expect(video.isPlaying)
  }

  @Test("Trennen behält Zustand und Zeichnungen (Review Focus 2)")
  func disconnectKeepsStateAndDrawings() {
    let m = SecondScreenState()
    m.openMaterial(presentation)
    m.updateDrawing(TestDrawings.word, pageIndex: 0)
    m.displayDisconnected()
    #expect(!m.isConnected && m.state.mode == .material)
    #expect(m.material?.drawings[0]?.strokes.count == TestDrawings.word.strokes.count)
  }

  @Test("Seitenwechsel und Zoom werden übertragen")
  func showPageUpdatesPresentation() {
    let m = SecondScreenState()
    m.openMaterial(presentation)
    m.showPage(1, visibleRect: CGRect(x: 0, y: 0, width: 200, height: 100))
    #expect(m.material?.pageIndex == 1 && m.material?.visibleRect?.width == 200)
  }

  @Test("Bildformat des Bildschirms wird übernommen, Vorgabe 16:9")
  func aspectRatio() {
    let m = SecondScreenState()
    #expect(abs(m.screenAspectRatio - 16.0 / 9.0) < 0.001)
    m.displayConnected(aspectRatio: 4.0 / 3.0)
    #expect(abs(m.screenAspectRatio - 4.0 / 3.0) < 0.001)
    m.displayConnected(aspectRatio: 0)
    #expect(abs(m.screenAspectRatio - 4.0 / 3.0) < 0.001)
  }

  @Test("Bildformat-Update übernimmt gültige Werte, ignoriert ungültige")
  func ratioUpdate() {
    let m = SecondScreenState()
    m.updateAspectRatio(4.0 / 3.0)
    #expect(abs(m.screenAspectRatio - 4.0 / 3.0) < 0.001)
    m.updateAspectRatio(.nan)
    #expect(abs(m.screenAspectRatio - 4.0 / 3.0) < 0.001)
  }

  @Test("Zeichnung ohne offenes Material wird ignoriert")
  func drawingWithoutMaterialIsIgnored() {
    let m = SecondScreenState()
    m.updateDrawing(TestDrawings.word, pageIndex: 0)
    #expect(m.material == nil)
  }

  @Test("UI-12: gezeigtes Material nur verbunden und im Modus Material")
  func shownMaterialLinkIDOnlyWhenShown() {
    let m = SecondScreenState()
    m.openMaterial(presentation)
    #expect(m.shownMaterialLinkID == nil)  // kein Bildschirm verbunden
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    #expect(m.shownMaterialLinkID == presentation.linkID)
    m.toggleDark()
    #expect(m.shownMaterialLinkID == nil)
    m.toggleDark()
    m.closeMaterial()
    #expect(m.shownMaterialLinkID == nil)
    #expect(!m.isBoardShown)
    m.setBoardLesson(TestKeys.tue8aEnglish)
    m.select(.board)
    #expect(m.isBoardShown)
    m.setBoardLesson(nil)
    #expect(!m.isBoardShown)
    m.setBoardLesson(TestKeys.tue8aEnglish)
    m.select(.board)
    #expect(m.isBoardShown)
    m.displayDisconnected()
    #expect(!m.isBoardShown)
  }

  @Test("FR-22.6, ADR-0021: Der Zweitbildschirm bekommt nur Aufbau und Namen, in der Sicht der Klasse")
  func secondScreenContentCarriesOnlyNames() {
    // Erfundene Namen (Datenhygiene); Regeln und Geschlecht gehören zum Auftrag, nicht zur Anzeige.
    let maxM = Student(displayName: "Max M.", gender: .male, position: 0)
    let lena = Student(displayName: "Lena K.", gender: .female, position: 1)
    let layout = SeatingLayout(text: "xx.xx/xx.xx")!
    let plan = SeatingPlan(
      name: "Ab Herbst", layout: layout,
      arrangement: SeatingArrangement(seats: [
        SeatPosition(row: 0, column: 0): maxM.id, SeatPosition(row: 1, column: 4): lena.id,
      ]),
      seed: 42, activatedAt: nil, updatedAt: Date(timeIntervalSince1970: 0))
    let display = SeatingDisplay(classViewOf: plan, students: [maxM, lena])
    #expect(display.layout == layout.rotated())
    // „Max M.“ sitzt vorne links aus Sicht der Lehrkraft, aus Sicht der Klasse auf dem gedrehten Platz.
    #expect(display.names == [SeatPosition(row: 1, column: 4): "Max M.", SeatPosition(row: 0, column: 0): "Lena K."])
    // Genau diese zwei Eigenschaften, nichts weiter (keine Regeln, kein Geschlecht, keine Kennungen).
    #expect(Mirror(reflecting: display).children.compactMap { $0.label } == ["layout", "names"])

    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(display)
    #expect(m.state.mode == .seatingPlan)
    #expect(m.seatingDisplay == display)
    m.closeSeatingPlan()
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
  }

  @Test("ADR-0021, E4: Abstecken schließt den Sitzplan; ein späteres Verbinden zeigt ihn nicht ungefragt")
  func disconnectClosesSeatingPlan() {
    let display = SeatingDisplay(layout: SeatingLayout(text: "xx")!, names: [SeatPosition(row: 0, column: 0): "Mia S."])
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(display)
    #expect(m.isSeatingPlanShown)
    m.displayDisconnected()
    #expect(m.seatingDisplay == nil)
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    #expect(!m.isSeatingPlanShown)
    #expect(m.state.mode == .classScreen)
  }

  // MARK: Bestätigungsdialog (ADR-0024)

  private static let mia = SeatingDisplay(
    layout: SeatingLayout(text: "xx")!, names: [SeatPosition(row: 0, column: 0): "Mia S."])

  @Test("ADR-0024: Ohne Bestätigung schaltet die Anfrage nicht auf den Sitzplan, mit Bestätigung schon")
  func requestNeedsConfirmation() {
    let m = SecondScreenState()
    let host = UUID()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.requestSeatingPlan(Self.mia, title: "8b – Ab Herbst", host: host)
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
    #expect(m.pendingSeatingPlanRequest == SeatingPlanRequest(host: host, title: "8b – Ab Herbst"))
    m.confirmSeatingPlan()
    #expect(m.state.mode == .seatingPlan)
    #expect(m.seatingDisplay == Self.mia)
    #expect(m.pendingSeatingPlanRequest == nil)
  }

  @Test("ADR-0024: Abbrechen lässt den Bildschirm, wie er ist")
  func cancelKeepsScreen() {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.requestSeatingPlan(Self.mia, title: "8b", host: UUID())
    m.cancelSeatingPlanRequest()
    #expect(m.pendingSeatingPlanRequest == nil)
    m.confirmSeatingPlan()
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
  }

  @Test("ADR-0024: Nur auf dem Klassenbildschirm – ohne Verbindung keine Anfrage")
  func noRequestWithoutDisplay() {
    let m = SecondScreenState()
    m.requestSeatingPlan(Self.mia, title: "8b", host: UUID())
    #expect(m.pendingSeatingPlanRequest == nil)
    m.confirmSeatingPlan()
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
  }

  @Test("ADR-0024: Abstecken während des Dialogs lässt die Anfrage verfallen")
  func disconnectDropsRequest() {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.requestSeatingPlan(Self.mia, title: "8b", host: UUID())
    m.displayDisconnected()
    #expect(m.pendingSeatingPlanRequest == nil)
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.confirmSeatingPlan()
    #expect(m.state.mode == .classScreen)
  }

  @Test("ADR-0024: Erneutes Wählen fragt wieder, nur mit Dialog-Kennung, und nennt den Sitzplan")
  func reselectAsksAgain() {
    let m = SecondScreenState()
    let host = UUID()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(Self.mia, title: "8b – Ab Herbst")
    m.select(.classScreen)
    // Ohne Kennung kann niemand bestätigen: nichts geschieht.
    m.select(.seatingPlan)
    #expect(m.pendingSeatingPlanRequest == nil)
    #expect(m.state.mode == .classScreen)
    m.select(.seatingPlan, confirmationHost: host)
    #expect(m.pendingSeatingPlanRequest == SeatingPlanRequest(host: host, title: "8b – Ab Herbst"))
    #expect(m.state.mode == .classScreen)
    m.confirmSeatingPlan()
    #expect(m.state.mode == .seatingPlan)
    #expect(m.seatingDisplay == Self.mia)
  }

  // MARK: Stundenwechsel (FR-22.6)

  private static let lesson8b = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Mathe"),
    ordinal: 1)
  private static let lesson8bNext = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Physik"),
    ordinal: 1)
  private static let lesson9c = LessonKey(
    date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("9c"), subject: Subject("Mathe"),
    ordinal: 1)

  @Test("FR-22.6: In der Pause gezeigt, beginnt die Stunde – der Sitzplan bleibt; ebenso bei derselben Klasse")
  func seatingPlanStaysIntoLessonAndSameClass() {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(Self.mia)
    m.runningLessonChanged(from: nil, to: Self.lesson8b)
    #expect(m.state.mode == .seatingPlan)
    m.runningLessonChanged(from: Self.lesson8b, to: Self.lesson8bNext)
    #expect(m.state.mode == .seatingPlan)
    #expect(m.seatingDisplay == Self.mia)
    // Die Stunde endet: jetzt schließt er.
    m.runningLessonChanged(from: Self.lesson8bNext, to: nil)
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
  }

  @Test("FR-22.6: Stundenwechsel schließt den Sitzplan; erneutes Zeigen fragt wieder")
  func lessonChangeClosesSeatingPlan() {
    let m = SecondScreenState()
    let host = UUID()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(Self.mia, title: "8b – Ab Herbst")
    m.runningLessonChanged(from: Self.lesson8b, to: Self.lesson9c)
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
    #expect(m.seatingTitle == nil)
    #expect(!m.state.availableModes.contains(.seatingPlan))
    // Ohne gespeicherten Sitzplan gibt es nichts erneut zu zeigen: die Wahl ist weg.
    m.select(.seatingPlan, confirmationHost: host)
    #expect(m.pendingSeatingPlanRequest == nil)
  }

  @Test("FR-22.6: Stundenwechsel bei „Dunkel“ – der Rückweg zeigt nicht den alten Sitzplan")
  func lessonChangeWhileDark() {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.showConfirmed(Self.mia)
    m.toggleDark()
    m.runningLessonChanged(from: Self.lesson8b, to: Self.lesson9c)
    #expect(m.state.mode == .dark)
    m.toggleDark()
    #expect(m.state.mode == .classScreen)
    #expect(m.seatingDisplay == nil)
  }

  @Test("FR-22.6: Stundenwechsel lässt eine offene Anfrage verfallen, Material bleibt")
  func lessonChangeDropsRequestKeepsMaterial() {
    let m = SecondScreenState()
    m.displayConnected(aspectRatio: 16.0 / 9.0)
    m.openMaterial(presentation)
    m.requestSeatingPlan(Self.mia, title: "8b", host: UUID())
    m.runningLessonChanged(from: Self.lesson8b, to: Self.lesson9c)
    #expect(m.pendingSeatingPlanRequest == nil)
    m.confirmSeatingPlan()
    #expect(m.state.mode == .material)
    #expect(m.seatingDisplay == nil)
  }
}

/// Ersatz für einen Player: merkt sich nur, ob er läuft.
@MainActor @Observable private final class FakeVideo: VideoPlayback {
  let linkID = UUID()
  let phase = VideoPhase.ready
  let duration = 60.0
  let currentTime = 0.0
  private(set) var isPlaying = false
  let isMuted = false
  let activeClipID: UUID? = nil
  let range = VideoRange(start: 0, end: 60)
  let aspectRatio = 16.0 / 9.0
  let pausesWhenCovered: Bool

  init(pausesWhenCovered: Bool) { self.pausesWhenCovered = pausesWhenCovered }

  func load() async {}
  func close() {}
  func playWhole() { play() }
  func play(_ clip: VideoClip) { play() }
  func selectWhole() {}
  func play() { isPlaying = true }
  func pause() { isPlaying = false }
  func seek(to time: Double) {}
  func toggleMute() {}
}

private extension SecondScreenState {
  /// Anfrage und Bestätigung in einem Schritt – „Am Smartboard zeigen“ → „Zeigen“.
  func showConfirmed(_ display: SeatingDisplay, title: String = "8b") {
    let host = UUID()
    requestSeatingPlan(display, title: title, host: host)
    confirmSeatingPlan()
  }
}
