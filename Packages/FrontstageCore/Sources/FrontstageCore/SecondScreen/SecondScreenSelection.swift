import Foundation

/// Inhalt, den der Zweitbildschirm zeigen kann. Nie die Tagesansicht (FR-6.2).
public enum SecondScreenContent: String, Sendable, Hashable, CaseIterable {
  /// Klassenbildschirm (FR-11), Startzustand.
  case classScreen
  /// Das geöffnete Material (PDF oder Bild).
  case material
  /// Die Tafel (Teilplan 07).
  case board
  /// Der Sitzplan der Klasse aus ihrer Sicht, nur Aufbau und Anzeigenamen (FR-22.6, ADR-0021).
  case seatingPlan
  /// Dunkel (FR-11.4): der Bildschirm bleibt verbunden, zeigt aber nichts.
  case dark
}

/// Reiner Zustand des Zweitbildschirms: welcher Inhalt gezeigt wird und welche
/// Inhalte gerade wählbar sind (FR-11.4, FR-11.5, FR-6.2).
///
/// Der Zustand ist flüchtig und hält weder Dateien noch Daten. „Dunkel“ merkt sich
/// den davor sichtbaren Inhalt, damit der Rückweg dasselbe zeigt (AK-28).
public struct SecondScreenSelection: Sendable, Hashable {
  /// Aktuell gezeigter Inhalt.
  public private(set) var mode: SecondScreenContent = .classScreen
  /// Inhalt, zu dem „Dunkel“ zurückführt. Nie `.dark`; solange nicht dunkel, gleich `mode`.
  private var modeBeforeDark: SecondScreenContent = .classScreen
  private var materialAvailable = false
  private var boardAvailable = false
  private var seatingPlanAvailable = false
  /// Eine Anfrage, den Sitzplan zu zeigen, wartet auf die Bestätigung im Dialog (ADR-0024).
  private var seatingPlanRequested = false

  public init() {}

  /// Ein Material ist geöffnet und damit wählbar.
  public var isMaterialOpen: Bool { materialAvailable }
  /// Die Tafel ist verfügbar und damit wählbar.
  public var isBoardAvailable: Bool { boardAvailable }
  /// Ein Sitzplan ist gezeigt worden und noch nicht geschlossen, damit wählbar.
  public var isSeatingPlanShown: Bool { seatingPlanAvailable }
  /// Der Sitzplan soll erscheinen, der Dialog ist aber noch nicht bestätigt (ADR-0024). Bis dahin ändert sich nichts.
  public var isSeatingPlanRequestPending: Bool { seatingPlanRequested }

  /// Wählbare Inhalte in fester Reihenfolge: Klassenbildschirm, Material, Tafel, Sitzplan, Dunkel.
  public var availableModes: [SecondScreenContent] {
    var modes: [SecondScreenContent] = [.classScreen]
    if materialAvailable { modes.append(.material) }
    if boardAvailable { modes.append(.board) }
    if seatingPlanAvailable { modes.append(.seatingPlan) }
    modes.append(.dark)
    return modes
  }

  /// Ein Material wurde geöffnet: es erscheint, außer der Bildschirm ist dunkel –
  /// dann zeigt der Rückweg aus „Dunkel“ das Material.
  public mutating func materialOpened() {
    materialAvailable = true
    if mode == .dark { modeBeforeDark = .material } else { mode = .material }
  }

  /// Das Material wurde geschlossen: zurück zum Klassenbildschirm, nie zur Tagesansicht (AK-23).
  /// Ist der Bildschirm dunkel, bleibt er es; nur der Rückweg ändert sich.
  public mutating func materialClosed() {
    materialAvailable = false
    fallBack(from: .material)
  }

  /// Ein Sitzplan soll gezeigt werden („Am Smartboard zeigen“, FR-22.6). Es ändert sich noch nichts: Erst
  /// `confirmSeatingPlan()` nach der Bestätigung im Dialog zeigt ihn (ADR-0024). Jede Anfrage braucht ihre eigene
  /// Bestätigung; gespeichert wird sie nicht.
  public mutating func requestSeatingPlan() {
    seatingPlanRequested = true
  }

  /// Der Dialog wurde bestätigt: Der Sitzplan erscheint – auch wenn der Bildschirm dunkel ist. „Zeigen“ ist eine
  /// ausdrückliche Wahl wie jeder andere helle Knopf der Leiste (`select(_:)`), keine Folge eines Öffnens; sonst
  /// bliebe der Bildschirm nach „Zeigen“ schwarz, und ein erneuter Tipp fragte nur wieder (Review 2026-12-16).
  /// Ohne offene Anfrage wirkungslos; `false` dann.
  @discardableResult
  public mutating func confirmSeatingPlan() -> Bool {
    guard seatingPlanRequested else { return false }
    seatingPlanRequested = false
    seatingPlanAvailable = true
    mode = .seatingPlan
    modeBeforeDark = .seatingPlan
    return true
  }

  /// Der Dialog wurde abgebrochen: Die Anfrage verfällt, der Bildschirm bleibt, wie er ist.
  public mutating func cancelSeatingPlanRequest() {
    seatingPlanRequested = false
  }

  /// Der Sitzplan wurde geschlossen: zurück zum Klassenbildschirm. Ist der Bildschirm dunkel, bleibt er es; nur
  /// der Rückweg ändert sich. Wie `materialClosed()`. Eine offene Anfrage verfällt.
  public mutating func seatingPlanClosed() {
    seatingPlanRequested = false
    seatingPlanAvailable = false
    fallBack(from: .seatingPlan)
  }

  /// Ob ein Wechsel der laufenden Stunde von `previous` zu `current` den Sitzplan beendet (FR-22.6, RISK-18): wenn
  /// eine laufende Stunde endet (`current == nil`) oder von einer Stunde einer **anderen** Klasse abgelöst wird.
  /// Er bleibt, wenn eine Stunde aus der Pause heraus beginnt (`previous == nil`) – die Lehrkraft zeigt ihn oft in der
  /// Pause, damit die Klasse beim Hereinkommen ihre Plätze findet –, und bei einer weiteren Stunde derselben Klasse
  /// ohne Pause (Doppelstunde, anderer Schlüssel).
  public static func seatingPlanEnds(from previous: LessonKey?, to current: LessonKey?) -> Bool {
    guard let previous else { return false }
    guard let current else { return true }
    return current.schoolClass != previous.schoolClass
  }

  /// Die laufende Unterrichtsstunde hat von `previous` zu `current` gewechselt: Beendet das den Sitzplan
  /// (`seatingPlanEnds(from:to:)`), schließt ein gezeigter, abgedunkelter oder angefragter Sitzplan wie bei
  /// `seatingPlanClosed()` – sonst stünden die Namen der einen Klasse vor der nächsten, oder der Rückweg aus „Dunkel“
  /// zeigte sie. Ein erneutes Zeigen fragt wie immer neu (ADR-0024). `true`, wenn ein Sitzplan oder eine Anfrage
  /// geschlossen wurde; sonst ändert sich nichts.
  @discardableResult
  public mutating func runningLessonChanged(from previous: LessonKey?, to current: LessonKey?) -> Bool {
    guard Self.seatingPlanEnds(from: previous, to: current) else { return false }
    let holdsSeatingPlan =
      seatingPlanAvailable || seatingPlanRequested || mode == .seatingPlan || modeBeforeDark == .seatingPlan
    guard holdsSeatingPlan else { return false }
    seatingPlanClosed()
    return true
  }

  /// Die Tafel ist verfügbar oder nicht mehr; fällt sie weg, zeigt der Bildschirm den Klassenbildschirm.
  public mutating func setBoardAvailable(_ available: Bool) {
    boardAvailable = available
    if !available { fallBack(from: .board) }
  }

  /// „Dunkel“ ein- oder ausschalten (FR-11.4); aus führt zum zuvor sichtbaren Inhalt.
  public mutating func toggleDark() {
    if mode == .dark {
      mode = modeBeforeDark
    } else {
      modeBeforeDark = mode
      mode = .dark
    }
  }

  /// Wählt einen Inhalt. `false` und unveränderter Zustand, wenn er nicht verfügbar ist.
  /// `.dark` verhält sich wie ein Einschalten; ein heller Inhalt hebt „Dunkel“ auf.
  ///
  /// Der Sitzplan wird nicht sofort gewählt, sondern angefragt (`requestSeatingPlan()`, ADR-0024): Auch ein schon
  /// einmal gezeigter erscheint erst nach erneuter Bestätigung. Steht er schon, bleibt alles, wie es ist. Jede andere
  /// Wahl lässt eine offene Anfrage verfallen.
  @discardableResult
  public mutating func select(_ content: SecondScreenContent) -> Bool {
    guard availableModes.contains(content) else { return false }
    if content == .seatingPlan {
      if mode != .seatingPlan { requestSeatingPlan() }
      return true
    }
    seatingPlanRequested = false
    if content == .dark {
      if mode != .dark { toggleDark() }
    } else {
      mode = content
      modeBeforeDark = content
    }
    return true
  }

  /// Ein Bildschirm wurde verbunden: „Dunkel“ wird aufgehoben, damit der Inhalt
  /// ohne Handgriff erscheint (AK-35). Ein sichtbarer Inhalt bleibt.
  public mutating func displayConnected() {
    if mode == .dark { mode = modeBeforeDark }
  }

  /// Ersetzt einen weggefallenen Inhalt in `mode` und `modeBeforeDark` durch den Klassenbildschirm.
  private mutating func fallBack(from lost: SecondScreenContent) {
    if mode == lost { mode = .classScreen }
    if modeBeforeDark == lost { modeBeforeDark = .classScreen }
  }
}
