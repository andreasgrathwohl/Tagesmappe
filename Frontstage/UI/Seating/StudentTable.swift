import FrontstageCore
import SwiftUI

/// Feld der Tabelle, in dem gerade getippt wird. Zugleich die Kennung, zu der die Seite rollt.
enum StudentField: Hashable {
  case name(UUID)
  /// Die leere Zeile am Ende.
  case newStudent
}

/// Klassenliste als Tabelle (FR-22.1, UI-60): Name und Geschlecht ändert man in der Zeile, neue Personen trägt man in
/// der leeren Zeile am Ende ein. Löschen steht je Zeile unter „…“.
///
/// Swift-Hinweis: Eigene Zeilen statt `Table`: Eine `Table` rollt für sich in der schon rollenden Seite und zeigt am iPad
/// bei schmaler Breite nur ihre erste Spalte. `VStack` statt `LazyVStack`, weil eine träge Liste Zeilen außerhalb des
/// Bildes verwerfen darf, samt dem Text, der dort gerade getippt wird; 35 Zeilen sind dafür wenig genug.
struct StudentTable: View {
  let model: ClassListModel
  let classYear: ClassYear
  let students: [Student]
  /// Swift-Hinweis: `@FocusState` gehört der Seite, damit auch ihr Knopf „Namen hinzufügen“ den Fokus setzen kann.
  /// `FocusState<…>.Binding` ist die Form, in der er an Unteransichten geht.
  let focus: FocusState<StudentField?>.Binding
  /// Rollt zur leeren Zeile; `ScrollViewProxy` kommt vom `ScrollViewReader` der Seite.
  let scroll: ScrollViewProxy
  /// Erste Eingabe auf diesem Gerät: zuerst der Datenschutz-Hinweis (ADR-0021, E3).
  let onNeedsNotice: @MainActor () -> Void
  let onRemove: @MainActor (Student) -> Void

  @State private var width: CGFloat = 0
  /// Schalter „Geschlecht zeigen“. Wird nicht gemerkt: Wer die Seite öffnet, sieht zuerst nur Namen (ADR-0021).
  @State private var wantsGender = false
  #if os(iOS)
    /// `nil`, bis das System es gemeldet hat; so lange bleibt das Geschlecht verborgen.
    @State private var isCaptured: Bool?
  #endif
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  /// Mindestbreite eines Namens; wächst mit der Schriftgröße des Systems.
  @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 160

  /// Breiter wird eine Zeile nicht, sonst liegen Name und Geschlecht zu weit auseinander (wie UI-39).
  static let maxWidth: CGFloat = 720

  var body: some View {
    let layout = self.layout
    let showsGender = wantsGender && isMirrored == false
    let sharing = Student.idsSharingName(in: students)
    VStack(alignment: .leading, spacing: 0) {
      if !students.isEmpty {
        Toggle("seating.students.showGender", isOn: $wantsGender)
          .frame(minHeight: DayViewLayout.controlHeight)
          .padding(.bottom, 4)
          .accessibilityIdentifier("seating.showGender")
      }
      if layout == .columns, !students.isEmpty { header(showsGender: showsGender) }
      ForEach(students) { student in
        StudentRow(
          student: student, layout: layout, showsGender: showsGender, sharesName: sharing.contains(student.id),
          focus: focus,
          rename: { rename(student, to: $0) },
          setGender: { model.setGender($0, for: student.id, in: classYear) },
          goToNext: { focus.wrappedValue = field(after: student.id) },
          remove: { onRemove(student) })
        Divider()
      }
      lastRow
        .id(StudentField.newStudent)
      VStack(alignment: .leading, spacing: 4) {
        Text("seating.students.nameFooter")
        if showsGender {
          Text("seating.students.genderFooter")
        } else if wantsGender, isMirrored == true {
          Text("seating.students.genderHidden")
        }
      }
      .scaledFont(.detailMeta)
      .padding(.top, 8)
    }
    .frame(maxWidth: Self.maxWidth, alignment: .leading)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    #if DEBUG
      // Nur für die Bildschirmfotos im CI-Lauf: die Tabelle mit allen Spalten.
      .onAppear { if DebugLaunch.showsClassTable { wantsGender = true } }
    #endif
    #if os(iOS)
      .background { ScreenCaptureReader(isCaptured: $isCaptured) }
    #endif
    // Die leere Zeile rückt mit jeder neuen Person nach unten und soll über der Tastatur bleiben.
    .onChange(of: students.count) {
      if focus.wrappedValue == StudentField.newStudent { scroll.scrollTo(StudentField.newStudent) }
    }
    .onChange(of: focus.wrappedValue) { _, field in
      if field == StudentField.newStudent { scroll.scrollTo(StudentField.newStudent) }
    }
  }

  private func header(showsGender: Bool) -> some View {
    HStack(spacing: StudentRow.spacing) {
      Text("seating.students.name")
        .padding(.leading, StudentFieldStyle.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
      if showsGender {
        Text("seating.students.gender")
          .frame(width: StudentRow.genderWidth, alignment: .leading)
      }
      Color.clear.frame(width: StudentRow.menuWidth, height: 1)
    }
    .scaledFont(.listMeta, weight: .semibold)
    .padding(.bottom, 4)
    // Jedes Feld nennt seine Spalte selbst.
    .accessibilityHidden(true)
  }

  @ViewBuilder private var lastRow: some View {
    if students.count >= SeatingGenerator.studentLimit {
      Text("seating.students.full \(SeatingGenerator.studentLimit)")
        .frame(minHeight: DayViewLayout.controlHeight)
    } else if model.needsPrivacyNotice {
      Button("seating.students.add", systemImage: "plus") { onNeedsNotice() }
        .buttonStyle(CapsuleActionButtonStyle())
        .padding(.vertical, 6)
    } else {
      NewStudentRow(count: students.count, focus: focus) { model.enter($0, in: classYear) }
    }
  }

  // MARK: - Eingaben

  private func rename(_ student: Student, to name: String) -> StudentEntryIssue? {
    let issue = model.rename(student.id, to: name, in: classYear)
    // Ein umbenannter Name steht nicht weiter am Zweitbildschirm (ADR-0021).
    if issue == nil { SecondScreenState.shared.closeSeatingPlan(ifShowingAnyOf: [student.displayName]) }
    return issue
  }

  /// Return führt zum nächsten Namen, nach dem letzten in die leere Zeile.
  private func field(after id: UUID) -> StudentField? {
    if let index = students.firstIndex(where: { $0.id == id }), index + 1 < students.count {
      return .name(students[index + 1].id)
    }
    return students.count < SeatingGenerator.studentLimit && !model.needsPrivacyNotice ? .newStudent : nil
  }

  // MARK: - Form

  private var layout: StudentRow.RowLayout {
    if dynamicTypeSize.isAccessibilitySize { return .stacked }
    // Vor der ersten Messung die breite Form: Sie passt am Mac und am iPad im ganzen Bild.
    if width == 0 { return .columns }
    let fixed = StudentRow.spacing * 2 + StudentRow.menuWidth
    if width >= nameWidth + StudentRow.genderWidth + fixed { return .columns }
    return width >= nameWidth + StudentRow.genderMenuWidth + fixed ? .compact : .stacked
  }

  /// Gespiegelt heißt: Die Klasse sieht dieses Bild (wie `ViewerView.isMirrored`). Das Geschlecht gehört nicht dorthin
  /// (FR-22.7, ADR-0021).
  private var isMirrored: Bool? {
    let screen = SecondScreenState.shared
    #if os(iOS)
      return isCaptured.map { $0 && !screen.isConnected }
    #else
      return screen.isMirroring && !screen.isConnected
    #endif
  }
}

// MARK: - Zeile

/// Eine Person: Name, Geschlecht, „…“. Der Name wird beim Verlassen des Felds gesichert, nicht bei jedem Tastendruck:
/// Jedes Sichern liest Klassenliste und Sitzpläne neu.
private struct StudentRow: View {
  /// Spalten mit Segmenten, Menü neben dem Namen oder Menü darunter.
  enum RowLayout { case columns, compact, stacked }

  static let spacing: CGFloat = 12
  /// „Weiblich | Männlich | Keine Angabe“ in drei gleich breiten Segmenten.
  static let genderWidth: CGFloat = 296
  static let genderMenuWidth: CGFloat = 150
  /// Kantenlänge des Knopfs „…“, die Mindestgröße für Tippflächen.
  static let menuWidth: CGFloat = 44

  let student: Student
  let layout: RowLayout
  let showsGender: Bool
  /// Eine weitere Person heißt genauso.
  let sharesName: Bool
  let focus: FocusState<StudentField?>.Binding
  // Swift-Hinweis: `@MainActor` im Typ erlaubt es, die Closures in den ebenfalls `Sendable` verlangenden Closures von
  // `Binding` zu benutzen.
  let rename: @MainActor (String) -> StudentEntryIssue?
  let setGender: @MainActor (Gender?) -> StudentEntryIssue?
  let goToNext: @MainActor () -> Void
  let remove: @MainActor () -> Void

  @State private var draft: StudentNameDraft
  @State private var issue: StudentEntryIssue?
  @Environment(\.themeStyle) private var theme
  @Environment(\.scenePhase) private var scenePhase

  init(
    student: Student, layout: RowLayout, showsGender: Bool, sharesName: Bool, focus: FocusState<StudentField?>.Binding,
    rename: @escaping @MainActor (String) -> StudentEntryIssue?,
    setGender: @escaping @MainActor (Gender?) -> StudentEntryIssue?,
    goToNext: @escaping @MainActor () -> Void, remove: @escaping @MainActor () -> Void
  ) {
    self.student = student
    self.layout = layout
    self.showsGender = showsGender
    self.sharesName = sharesName
    self.focus = focus
    self.rename = rename
    self.setGender = setGender
    self.goToNext = goToNext
    self.remove = remove
    _draft = State(initialValue: StudentNameDraft(stored: student.displayName))
  }

  var body: some View {
    // Swift-Hinweis: `AnyLayout` wechselt die Anordnung, ohne die Felder neu anzulegen; beim Drehen des iPads bleiben
    // Text und Fokus stehen.
    let pair =
      layout == .stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(spacing: Self.spacing))
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: layout == .stacked ? .top : .center, spacing: Self.spacing) {
        pair {
          nameField
          if showsGender { genderPicker }
        }
        moreMenu
      }
      if let shown = shownIssue {
        StudentIssueLabel(issue: shown)
      } else if sharesName {
        Text("seating.students.sharedName")
          .scaledFont(.detailMeta)
          .padding(.leading, StudentFieldStyle.inset)
      }
    }
    .padding(.vertical, 4)
    .onChange(of: student.displayName) { _, name in draft.storedNameChanged(to: name) }
    .onChange(of: isFocused) { _, focused in
      if focused { issue = nil } else { commit() }
    }
    .onChange(of: draft.text) { old, new in
      // Nicht schon, wenn `finish()` nur Leerraum am Rand entfernt oder den alten Namen zurückholt.
      if draft.isEdited, !isSameEntry(old, new) { issue = nil }
    }
    // Seite verlassen oder App in den Hintergrund, während noch getippt wird: Der Name geht nicht verloren.
    .onDisappear { saveIfValid() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background { saveIfValid() }
    }
  }

  private var nameField: some View {
    TextField(
      "seating.students.name", text: $draft.text, prompt: Text("seating.students.namePlaceholder")
    )
    .focused(focus, equals: StudentField.name(student.id))
    .submitLabel(.next)
    .onSubmit { if commit() { goToNext() } }
    #if os(macOS)
      // Esc verwirft die Eingabe.
      .onExitCommand {
        draft.discard()
        issue = nil
      }
    #endif
    .modifier(StudentFieldStyle(isFocused: isFocused))
  }

  /// Segmente, wo sie passen: ein Tipp je Person. Sonst ein Menü mit denselben drei Angaben.
  @ViewBuilder private var genderPicker: some View {
    if layout == .columns {
      genderChoices
        .pickerStyle(.segmented)
        .frame(width: Self.genderWidth)
    } else {
      genderChoices
        .pickerStyle(.menu)
        .fixedSize()
        .frame(minHeight: DayViewLayout.controlHeight)
    }
  }

  private var genderChoices: some View {
    Picker(selection: Binding(get: { student.gender }, set: { issue = setGender($0) })) {
      Text("seating.gender.female").tag(Gender?.some(.female))
      Text("seating.gender.male").tag(Gender?.some(.male))
      Text("seating.gender.none").tag(Gender?.none)
    } label: {
      // Nur für VoiceOver: in jeder Zeile dieselben drei Angaben, deshalb mit Namen.
      Text("seating.students.genderOf \(student.displayName)")
    }
    .labelsHidden()
  }

  private var moreMenu: some View {
    Menu {
      Button("seating.students.remove", systemImage: "trash", role: .destructive) { remove() }
    } label: {
      Image(systemName: "ellipsis")
        .foregroundStyle(theme.accent)
        .frame(width: Self.menuWidth, height: DayViewLayout.controlHeight)
        .contentShape(Rectangle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel(Text("seating.plans.more \(student.displayName)"))
  }

  private var isFocused: Bool { focus.wrappedValue == StudentField.name(student.id) }

  /// „Höchstens 40 Zeichen“ steht schon beim Tippen da, das übrige nach dem Versuch zu sichern.
  private var shownIssue: StudentEntryIssue? { draft.isTooLong ? .tooLong : issue }

  /// Sichert den Namen; `false`, wenn die Zeile noch etwas braucht.
  @discardableResult private func commit() -> Bool {
    let found: StudentEntryIssue
    switch draft.finish() {
    case .unchanged:
      if issue == .notSaved { issue = nil }
      return true
    case .empty:
      found = .empty
      issue = found
    case .tooLong:
      // `shownIssue` zeigt es, solange der Text zu lang ist.
      found = .tooLong
    case .save(let name):
      guard let failure = rename(name) else {
        issue = nil
        draft.storedNameChanged(to: name)
        return true
      }
      found = failure
      issue = found
    }
    StudentIssueLabel.announce(found)
    return false
  }

  /// Ohne Meldung, weil die Seite gerade verschwindet; ein leeres oder zu langes Feld bleibt, wie es ist.
  private func saveIfValid() {
    guard draft.isEdited, let name = Student.normalizedName(draft.text), name != draft.stored else { return }
    issue = rename(name)
    if issue == nil { draft.storedNameChanged(to: name) }
  }
}

/// Die leere Zeile am Ende: Name tippen, Return, nächster Name. Auch beim Verlassen des Felds wird übernommen.
private struct NewStudentRow: View {
  let count: Int
  let focus: FocusState<StudentField?>.Binding
  let enter: @MainActor (String) -> ClassListModel.EntryResult

  @State private var text = ""
  @State private var issue: StudentEntryIssue?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: StudentRow.spacing) {
        TextField(
          "seating.students.newName", text: $text, prompt: Text("seating.students.newPlaceholder")
        )
        .focused(focus, equals: StudentField.newStudent)
        .submitLabel(.next)
        .onSubmit { submit() }
        #if os(macOS)
          .onExitCommand {
            text = ""
            issue = nil
          }
        #endif
        .modifier(StudentFieldStyle(isFocused: isFocused))
        // Gleich breit wie die Namen darüber, soweit dort „…“ steht.
        Color.clear.frame(width: StudentRow.menuWidth, height: 1)
      }
      if let issue { StudentIssueLabel(issue: issue) }
    }
    .padding(.vertical, 4)
    .onChange(of: isFocused) { _, focused in if !focused { take() } }
    .onChange(of: text) { old, new in
      // Das Leeren nach dem Übernehmen nimmt einen Hinweis zu ausgelassenen Namen nicht gleich wieder weg.
      if !new.isEmpty, !isSameEntry(old, new) { issue = nil }
    }
    .onDisappear { take(announces: false) }
  }

  private var isFocused: Bool { focus.wrappedValue == StudentField.newStudent }

  private func submit() {
    // Return in der leeren Zeile beendet die Eingabe.
    guard !isBlank else {
      text = ""
      focus.wrappedValue = nil
      return
    }
    take()
    // UIKit-Hinweis: Return nimmt dem Feld am iPad nach `onSubmit` den Fokus. Deshalb gleich und noch einmal im
    // nächsten Durchlauf setzen, damit der nächste Name ohne Tipp folgt.
    focus.wrappedValue = .newStudent
    Task { focus.wrappedValue = .newStudent }
  }

  /// Übernimmt den Text; Abgelehntes bleibt zum Ändern stehen.
  private func take(announces: Bool = true) {
    guard !isBlank else { return }
    let result = enter(text)
    issue = result.issue
    if result.added > 0 { text = "" }
    guard announces else { return }
    if let issue = result.issue {
      StudentIssueLabel.announce(issue)
    } else {
      // Der Fokus bleibt im Feld; VoiceOver erführe sonst nicht, dass die Person dazukam. Ohne Namen.
      AccessibilityNotification.Announcement(
        String(
          localized: "seating.students.added \(count + result.added) \(SeatingGenerator.studentLimit)")
      ).post()
    }
  }

  private var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - Bausteine

/// Ob sich nur Leerraum am Rand unterscheidet.
private func isSameEntry(_ old: String, _ new: String) -> Bool {
  old.trimmingCharacters(in: .whitespacesAndNewlines) == new.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Hinweis unter der Zeile, um die es geht (UI-11: Signalfarbe nur im Symbol).
private struct StudentIssueLabel: View {
  let issue: StudentEntryIssue

  var body: some View {
    InlineErrorLabel(Text(LocalizedStringKey(issue.rowKey)))
      .scaledFont(.detailMeta)
      .padding(.leading, StudentFieldStyle.inset)
  }

  /// Spricht den Hinweis für VoiceOver; er erscheint abseits des Fokus.
  static func announce(_ issue: StudentEntryIssue) {
    AccessibilityNotification.Announcement(String(localized: String.LocalizationValue(issue.rowKey))).post()
  }
}

/// Textfeld der Tabelle: getönte Fläche wie die Kacheln (UI-9), mit Rahmen, solange darin getippt wird. So ist jede Zeile
/// als Feld zu erkennen, ohne 35 Rahmen untereinander.
private struct StudentFieldStyle: ViewModifier {
  /// Abstand des Texts vom Rand; Überschrift und Hinweise richten sich danach.
  static let inset: CGFloat = 10

  let isFocused: Bool
  @Environment(\.themeStyle) private var theme

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous)
    content
      .textFieldStyle(.plain)
      .autocorrectionDisabled()
      #if os(iOS)
        .textInputAutocapitalization(.words)
      #endif
      .foregroundStyle(theme.text)
      .padding(.horizontal, Self.inset)
      .padding(.vertical, 4)
      .frame(maxWidth: .infinity, minHeight: DayViewLayout.controlHeight)
      .background(shape.fill(theme.accentTint))
      .overlay { shape.strokeBorder(theme.accent, lineWidth: 2).opacity(isFocused ? 1 : 0) }
  }
}
