import Foundation
import FrontstageCore
import Observation

/// Logik des Sitzplan-Editors (FR-22.2 bis FR-22.4, UI-24): Aufbau zeichnen, erzeugen, tauschen, festhalten,
/// Sitzregeln und Wünsche pflegen. Jede Änderung am Sitzplan wird sofort gespeichert; ein neuer Sitzplan erst bei
/// der ersten Änderung.
///
/// Datenschutz (ADR-0021): Namen gehen nie in `Logger` oder `print`.
@MainActor @Observable final class SeatingEditorModel {
  /// Vier Reihen aus je vier Doppeltischen mit Gängen (FR-22.2). Nur noch Rückfall; der Startaufbau kommt aus
  /// `startLayout`.
  static let defaultLayoutText = "xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx/xx.xx.xx.xx"

  /// Startaufbau eines neuen Sitzplans: Vorlage „Reihen“, vier Reihen aus je vier Doppeltischen, mit Tischangaben.
  static var startLayout: SeatingLayout {
    SeatingTemplate.rows(rowCount: 4, tablesPerRow: 4).layout(kind: .double)
      ?? SeatingLayout(text: defaultLayoutText) ?? SeatingLayout(rows: 4, columns: 11)
  }

  /// Was „Übernehmen“ einer Vorlage am Plan ändert (Rückfrage im Vorlagenblatt).
  struct TemplateImpact: Equatable {
    /// Der Plan hat mindestens eine belegte Position; sie wird geleert.
    let clearsAssignments: Bool
    /// Eingeschaltete Regeln „fester Platz“, deren Platz es im neuen Aufbau nicht gibt.
    let fixedSeatsWithoutSeat: Int

    var isEmpty: Bool { !clearsAssignments && fixedSeatsWithoutSeat == 0 }
  }

  enum Mode: Hashable { case seating, layout }

  let classYear: ClassYear
  private let store: any SeatingStore
  private let now: () -> Date
  private let makeSeed: () -> UInt64

  private(set) var plan: SeatingPlan
  private(set) var students: [Student] = []
  private(set) var rules: [StoredSeatingRule] = []
  private(set) var unseated: [Student] = []
  /// Verletzte Sitzregeln unter den Personen mit Platz, nach jeder Änderung neu.
  private(set) var violations: [SeatingRule] = []
  private(set) var unmetWishes: [SeatingWishMiss] = []
  /// Ergebnis des letzten Erzeugens; leer, wenn es einen Sitzplan gab. Ändert sich danach, was das Erzeugen
  /// bestimmt (Aufbau oder Sitzregeln), verfällt es: Der alte Grund stimmte womöglich nicht mehr (UI-24).
  private(set) var problems: [SeatingProblem] = []
  /// Schlüssel einer Meldung (`Localizable.xcstrings`); `nil` ohne Meldung.
  private(set) var errorKey: String?
  private(set) var isCurrent = false
  /// Die übrigen Sitzpläne der Klasse (für „Aufbau übernehmen“).
  private(set) var otherPlans: [SeatingPlan] = []

  /// „Belegung“ oder „Aufbau“ (UI-24).
  private(set) var mode: Mode = .seating
  /// Gewählter Platz (erster Tipp zum Tauschen).
  private(set) var selection: SeatPosition?
  /// Gewählte Person aus „Ohne Platz“.
  private(set) var selectedUnseated: UUID?

  init(
    store: any SeatingStore, classYear: ClassYear, planID: UUID?, now: @escaping () -> Date = Date.init,
    makeSeed: @escaping () -> UInt64 = { UInt64.random(in: .min ... .max) }
  ) {
    self.store = store
    self.classYear = classYear
    self.now = now
    self.makeSeed = makeSeed
    let existing = planID.flatMap { id in (try? store.seatingPlans(of: classYear))?.first { $0.id == id } }
    self.plan =
      existing
      ?? SeatingPlan(
        name: String(localized: "seating.plan.defaultName"),
        layout: Self.startLayout,
        updatedAt: now())
    refresh()
  }

  // MARK: - Lesen

  /// Liest Personen, Regeln und den gespeicherten Stand neu (auch nach Änderungen vom anderen Gerät).
  func refresh() {
    students = (try? store.students(of: classYear)) ?? []
    rules = (try? store.rules(of: classYear)) ?? []
    let plans = (try? store.seatingPlans(of: classYear)) ?? []
    if let stored = plans.first(where: { $0.id == plan.id }) { plan = stored }
    otherPlans = plans.filter { $0.id != plan.id }
    isCurrent = (try? store.currentSeatingPlan(of: classYear))?.id == plan.id
    recompute()
  }

  /// Anzeigename je belegtem Platz.
  var seatNames: [SeatPosition: String] {
    let names = Dictionary(students.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
    return plan.arrangement.seats.compactMapValues { names[$0] }
  }

  /// Plätze von Personen, die eine verletzte Sitzregel betrifft.
  var flaggedSeats: Set<SeatPosition> {
    Set(violations.flatMap(\.students).compactMap { plan.arrangement.seat(of: $0) })
  }

  var hardRules: [StoredSeatingRule] { rules.filter { !$0.rule.isWish } }
  var wishRules: [StoredSeatingRule] { rules.filter { $0.rule.isWish } }

  /// Ob „Junge/Mädchen gemischt“ eingeschaltet ist.
  var mixesGenders: Bool {
    rules.contains { $0.rule == .alternateGender && $0.isEnabled }
  }

  func name(of id: UUID) -> String {
    students.first { $0.id == id }?.displayName ?? String(localized: "seating.unknownPerson")
  }

  /// Die Person auf einem Platz.
  func student(at seat: SeatPosition) -> Student? {
    plan.arrangement.seats[seat].flatMap { id in students.first { $0.id == id } }
  }

  /// Ob die Person auf diesem Platz dort festgehalten ist.
  func isPinned(_ seat: SeatPosition) -> Bool {
    guard let id = plan.arrangement.seats[seat] else { return false }
    return rules.contains { $0.isEnabled && $0.rule == .fixedSeat(student: id, seat: seat) }
  }

  // MARK: - Raster

  /// Tipp ins Raster nach UI-24: im Aufbau Platz an/aus; in der Belegung wählen, tauschen oder setzen.
  func tap(_ position: SeatPosition) {
    switch mode {
    case .layout:
      toggleSeat(at: position)
    case .seating:
      guard plan.layout.hasSeat(at: position) else { return }
      if let student = selectedUnseated {
        place(student, at: position)
        clearSelection()
      } else if let first = selection {
        if first != position { swap(first, position) }
        clearSelection()
      } else {
        selection = position
      }
    }
  }

  func setMode(_ newMode: Mode) {
    guard newMode != mode else { return }
    mode = newMode
    clearSelection()
  }

  func selectUnseated(_ id: UUID?) {
    selection = nil
    selectedUnseated = selectedUnseated == id ? nil : id
  }

  func clearSelection() {
    selection = nil
    selectedUnseated = nil
  }

  /// Platz an oder aus; eine Person auf einem entfernten Platz ist danach „ohne Platz“.
  func toggleSeat(at position: SeatPosition) {
    problems = []
    plan.layout = plan.layout.toggled(at: position)
    restrictArrangement()
    persist()
  }

  func copyLayout(from other: SeatingPlan) {
    problems = []
    plan.layout = other.layout
    restrictArrangement()
    persist()
  }

  /// Folgen von `applyTemplate(_:)` für diesen Plan.
  func templateImpact(of layout: SeatingLayout) -> TemplateImpact {
    let lostFixedSeats = rules.filter { stored in
      guard stored.isEnabled, case .fixedSeat(_, let seat) = stored.rule else { return false }
      return !layout.hasSeat(at: seat)
    }.count
    return TemplateImpact(
      clearsAssignments: !plan.arrangement.seats.isEmpty, fixedSeatsWithoutSeat: lostFixedSeats)
  }

  /// Ersetzt den Aufbau durch eine Vorlage und leert die Belegung; Sitzregeln bleiben, wie sie sind (sie gelten für
  /// die Klasse, FR-22.3). Ein fester Platz ohne Platz im neuen Aufbau meldet der Vorabcheck beim Erzeugen.
  func applyTemplate(_ layout: SeatingLayout) {
    clearSelection()
    problems = []
    plan.layout = layout
    plan.arrangement = SeatingArrangement()
    persist()
  }

  func swap(_ a: SeatPosition, _ b: SeatPosition) {
    guard plan.layout.hasSeat(at: a), plan.layout.hasSeat(at: b) else { return }
    plan.arrangement.swap(a, b)
    persist()
  }

  /// Setzt eine Person auf einen Platz. Hat sie schon einen, wird getauscht; sonst ist, wer dort saß, danach
  /// „ohne Platz“.
  func place(_ student: UUID, at seat: SeatPosition) {
    guard plan.layout.hasSeat(at: seat) else { return }
    if let current = plan.arrangement.seat(of: student) {
      plan.arrangement.swap(current, seat)
    } else {
      plan.arrangement.seats[seat] = student
    }
    persist()
  }

  // MARK: - Erzeugen

  /// Neuer Startwert. Ist der Auftrag unerfüllbar, bleibt der Plan, wie er war, und `problems` nennt den Grund.
  func generate() {
    clearSelection()
    let seed = makeSeed()
    switch SeatingGenerator.generate(request(seed: seed)) {
    case .seated(let result):
      problems = []
      plan.arrangement = result.arrangement
      plan.seed = seed
      persist()
      UsageRecorder.shared.record(.seatingGenerate)
    case .impossible(let found):
      problems = found
    }
  }

  // MARK: - Regeln

  /// Hält die Person auf diesem Platz fest (Sitzregel „fester Platz“); ein anderer fester Platz derselben Person
  /// wird ersetzt.
  func pin(_ seat: SeatPosition) {
    guard let id = plan.arrangement.seats[seat] else { return }
    let rule = SeatingRule.fixedSeat(student: id, seat: seat)
    if var existing = rules.first(where: { stored in
      if case .fixedSeat(let student, _) = stored.rule { return student == id }
      return false
    }) {
      existing.rule = rule
      existing.isEnabled = true
      save(existing)
    } else {
      save(StoredSeatingRule(rule: rule))
    }
  }

  /// Löst „Festhalten“ für die Person auf diesem Platz.
  func unpin(_ seat: SeatPosition) {
    guard let id = plan.arrangement.seats[seat] else { return }
    for stored in rules where stored.rule == .fixedSeat(student: id, seat: seat) {
      removeRule(stored.id)
    }
  }

  /// Eine gleiche Regel gibt es nur einmal; eine ausgeschaltete gleiche wird eingeschaltet.
  func addRule(_ rule: SeatingRule) {
    if var existing = rules.first(where: { $0.rule == rule }) {
      guard !existing.isEnabled else { return }
      existing.isEnabled = true
      save(existing)
    } else {
      save(StoredSeatingRule(rule: rule))
    }
  }

  func setRuleEnabled(_ id: UUID, _ enabled: Bool) {
    guard var stored = rules.first(where: { $0.id == id }), stored.isEnabled != enabled else { return }
    stored.isEnabled = enabled
    save(stored)
  }

  func removeRule(_ id: UUID) {
    problems = []
    do {
      try store.removeRule(id: id)
    } catch {
      errorKey = "seating.error.save"
    }
    refresh()
  }

  /// „Junge/Mädchen gemischt“ an oder aus.
  func setMixesGenders(_ on: Bool) {
    if let stored = rules.first(where: { $0.rule == .alternateGender }) {
      setRuleEnabled(stored.id, on)
    } else if on {
      save(StoredSeatingRule(rule: .alternateGender))
    }
  }

  // MARK: - Sitzplan

  /// Macht diesen Sitzplan zum aktuellen der Klasse (FR-22.4).
  func activate() {
    plan.activatedAt = now()
    persist()
  }

  /// Leer bleibt der bisherige Name.
  func rename(_ name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed != plan.name else { return }
    plan.name = String(trimmed.prefix(60))
    persist()
  }

  func setRoomName(_ name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let value = trimmed.isEmpty ? nil : String(trimmed.prefix(60))
    guard value != plan.roomName else { return }
    plan.roomName = value
    persist()
  }

  // MARK: - Texte

  /// Grund eines unerfüllbaren Auftrags in ganzen Sätzen, mit Namen statt Kennungen (FR-22.3).
  func problemText(_ problem: SeatingProblem) -> String {
    switch problem {
    case .tooManyStudents(let count, let limit):
      String(localized: "seating.problem.tooManyStudents \(count) \(limit)")
    case .tooFewSeats(let students, let seats):
      String(localized: "seating.problem.tooFewSeats \(students) \(seats)")
    case .frontOverbooked(let required, let available, _):
      String(localized: "seating.problem.front \(required) \(available)")
    case .aloneOverbooked(let required, let available, _):
      String(localized: "seating.problem.alone \(required) \(available)")
    case .seatMissing(let rule):
      String(localized: "seating.problem.seatMissing \(ruleText(rule))")
    case .contradiction(let rules):
      String(localized: "seating.problem.contradiction \(listText(rules))")
    case .noArrangement(let blocking) where blocking.isEmpty:
      String(localized: "seating.problem.noArrangement")
    case .noArrangement(let blocking):
      String(localized: "seating.problem.blocking \(listText(blocking))")
    case .searchLimitReached:
      String(localized: "seating.problem.searchLimit")
    }
  }

  /// Unerfüllte Wünsche als Zahl (FR-22.3).
  var wishTexts: [String] {
    let mixed = unmetWishes.filter { if case .sameGenderNeighbors = $0 { true } else { false } }.count
    let front = unmetWishes.count - mixed
    var texts: [String] = []
    if mixed > 0 { texts.append(String(localized: "seating.wish.mixed \(mixed)")) }
    if front > 0 { texts.append(String(localized: "seating.wish.front \(front)")) }
    return texts
  }

  /// Eine Regel als kurzer Satz mit Namen.
  func ruleText(_ rule: SeatingRule) -> String {
    switch rule {
    case .fixedSeat(let student, let seat):
      String(localized: "seating.rule.fixedSeat \(name(of: student)) \(seat.row + 1) \(seat.column + 1)")
    case .front(let student):
      String(localized: "seating.rule.front \(name(of: student))")
    case .alone(let student):
      String(localized: "seating.rule.alone \(name(of: student))")
    case .apart(let first, let second):
      String(localized: "seating.rule.apart \(name(of: first)) \(name(of: second))")
    case .alternateGender:
      String(localized: "seating.rule.alternateGender")
    case .preferFront(let student):
      String(localized: "seating.rule.preferFront \(name(of: student))")
    }
  }

  private func listText(_ rules: [SeatingRule]) -> String {
    ListFormatter.localizedString(byJoining: rules.map(ruleText))
  }

  // MARK: - Intern

  private func request(seed: UInt64) -> SeatingRequest {
    SeatingRequest(
      layout: plan.layout, students: students, rules: rules.filter(\.isEnabled).map(\.rule), seed: seed)
  }

  private func restrictArrangement() {
    plan.arrangement = plan.arrangement.restricted(to: plan.layout, students: Set(students.map(\.id)))
  }

  private func recompute() {
    restrictArrangement()
    let seated = Set(plan.arrangement.seats.values)
    unseated = students.filter { !seated.contains($0.id) }
    let request = request(seed: plan.seed ?? 0)
    // Wer keinen Platz hat, steht unter „Ohne Platz“; als verletzt gelten nur Regeln unter Personen mit Platz.
    violations = SeatingGenerator.violations(of: plan.arrangement, request: request)
      .filter { $0.students.allSatisfy(seated.contains) }
    unmetWishes = SeatingGenerator.wishMisses(of: plan.arrangement, request: request)
      .filter { miss in
        switch miss {
        case .sameGenderNeighbors: true
        case .notInFront(let id): seated.contains(id)
        }
      }
    if let selection, !plan.layout.hasSeat(at: selection) { self.selection = nil }
    if let selectedUnseated, seated.contains(selectedUnseated) { self.selectedUnseated = nil }
  }

  private func persist() {
    plan.updatedAt = now()
    errorKey = nil
    do {
      try store.saveSeatingPlan(plan, classYear: classYear)
    } catch {
      errorKey = "seating.error.save"
    }
    refresh()
  }

  private func save(_ rule: StoredSeatingRule) {
    problems = []
    errorKey = nil
    do {
      try store.saveRule(rule, classYear: classYear)
    } catch {
      errorKey = "seating.error.save"
    }
    refresh()
  }
}
