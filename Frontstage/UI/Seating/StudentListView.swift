import FrontstageCore
import SwiftUI

/// Seite einer Klasse (FR-22.1, UI-38): oben ihr Sitzplan groß und mit Namen, darunter weitere Sitzpläne als Kacheln,
/// zuletzt die Personen in ihrer Reihenfolge, mehrspaltig. „Namen hinzufügen“ (eine Zeile je Name), Bearbeiten und
/// Löschen im Blatt. Vor der ersten Namenseingabe auf diesem Gerät erscheint einmal der Datenschutz-Hinweis
/// (ADR-0021, E3).
struct StudentListView: View {
  @Bindable var model: ClassListModel
  let store: any SeatingStore
  let summary: ClassListSummary

  @State private var showsNotice = false
  @State private var showsAdd = false
  @State private var editing: Student?
  @State private var planToRemove: SeatingPlan?
  /// Geöffneter Editor. Der Zustand liegt hier und nicht in einem `NavigationLink` am Knopf: „Als aktuellen Sitzplan
  /// nutzen“ oder Umbenennen im Editor ordnet diese Seite um, und mit dem Link verschwände womöglich auch sein Ziel.
  @State private var openEditor: EditorTarget?
  /// Blatt „Sitzplan“ ohne Stunde (UI-31): dasselbe Blatt wie aus der Unterrichtsstunde (FR-22.5).
  @State private var showsPlan = false
  /// Person, deren Löschen auf die Rückfrage wartet: Sie nimmt ihre Sitzregeln mit und lässt sich nicht
  /// wiederherstellen (FR-22.1).
  @State private var studentToRemove: Student?
  @Environment(\.themeStyle) private var theme
  /// Mindestbreite eines Namens; wächst mit der Schriftgröße des Systems.
  @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 160

  private var students: [Student] {
    _ = model.current  // nach `reload()` neu lesen
    return model.students(of: summary.classYear)
  }

  private var plans: [SeatingPlan] {
    _ = store.revision  // nach jeder Änderung neu lesen
    return (try? store.seatingPlans(of: summary.classYear)) ?? []
  }

  var body: some View {
    // Einmal je Auswertung lesen: Beides kommt aus dem Speicher und wird unten mehrfach gebraucht.
    let students = self.students
    let plans = self.plans
    return ScrollView {
      VStack(alignment: .leading, spacing: DayViewLayout.sectionSpacing) {
        // Fehler oben und in Textfarbe, Signalfarbe nur im Symbol (UI-11); so bleibt er nach dem Schließen eines
        // Blatts sichtbar.
        if let key = model.errorKey {
          InlineErrorLabel(Text(LocalizedStringKey(key)))
        }
        if !students.isEmpty || !plans.isEmpty {
          planSection(plans, students: students)
        }
        nameSection(students)
      }
      .foregroundStyle(theme.text)
      .padding(.horizontal, DayViewLayout.detailHorizontalPadding)
      .padding(.vertical, DayViewLayout.detailVerticalPadding)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .navigationDestination(item: $openEditor) { target in
      SeatingEditorScreen(store: store, classYear: summary.classYear, planID: target.planID)
    }
    .themedBackground()
    .navigationTitle(Text(verbatim: summary.displayClass))
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("seating.students.add", systemImage: "plus") { startAdding() }
          .help(Text("seating.students.add"))
          .disabled(students.count >= SeatingGenerator.studentLimit)
      }
      ToolbarItem { HelpButton(topic: .seatingPlan) }
    }
    // Erst wenn der Hinweis zu ist, öffnet das nächste Blatt (HIG: nie zwei Blätter auf einmal).
    .sheet(isPresented: $showsNotice, onDismiss: { if !model.needsPrivacyNotice { showsAdd = true } }) {
      SeatingPrivacyNotice {
        model.acknowledgePrivacyNotice()
        showsNotice = false
      }
    }
    .sheet(isPresented: $showsAdd) {
      AddStudentsSheet { text in
        _ = model.addStudents(fromText: text, to: summary.classYear)
      }
    }
    .sheet(item: $editing) { student in
      StudentEditSheet(model: model, classYear: summary.classYear, student: student) { removeStudent(student) }
    }
    // Wie `SeatingPlanButton` in der Stunde; `Unlock` und `SecondScreenState` erbt das Blatt aus der Umgebung des
    // Fensters (`secondScreenEnvironment()` in `FrontstageApp`).
    .sheet(isPresented: $showsPlan) {
      SeatingPlanSheet(store: store, classYear: summary.classYear, displayClass: summary.displayClass)
    }
    // Ein Sitzplan lässt sich nicht wiederherstellen; Klassenliste und Sitzregeln bleiben.
    .confirmationDialog(
      Text("seating.plans.removeConfirm"), isPresented: isConfirmingPlanRemoval, titleVisibility: .visible,
      presenting: planToRemove
    ) { plan in
      Button("seating.plans.remove", role: .destructive) { removePlan(plan) }
    } message: { plan in
      Text("seating.plans.removeMessage \(plan.name)")
    }
    // Eine Person lässt sich nicht wiederherstellen; ihre Sitzregeln gehen mit, ihr Platz bleibt leer (FR-22.1).
    .confirmationDialog(
      Text("seating.students.removeConfirm"), isPresented: isConfirmingStudentRemoval, titleVisibility: .visible,
      presenting: studentToRemove
    ) { student in
      Button("seating.students.remove", role: .destructive) { removeStudent(student) }
    } message: { student in
      Text("seating.students.removeMessage \(student.displayName)")
    }
    .onAppear { model.clearError() }
    .containsPersonalData()
  }

  // MARK: - Sitzpläne

  /// Der Sitzplan der Klasse zuerst (aktuell, sonst der erste), weitere darunter als Kacheln.
  @ViewBuilder private func planSection(_ plans: [SeatingPlan], students: [Student]) -> some View {
    let leading = leadingPlan(plans)
    let currentID = latestActivatedPlan(plans)?.id
    VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
      if let leading {
        HStack(alignment: .firstTextBaseline) {
          VStack(alignment: .leading, spacing: 2) {
            SeatingSectionTitle(Text(verbatim: leading.name))
            planMeta(leading, isCurrent: leading.id == currentID)
          }
          Spacer()
          planMenu(leading)
        }
        SeatingPlanPreview(plan: leading, students: students)
          // Die Namen stehen unten und im Blatt „Sitzplan ansehen“; VoiceOver liest sie nicht dreimal.
          .accessibilityHidden(true)
      } else {
        SeatingSectionTitle(Text("seating.plans.title"))
        // Ruhige Aussage statt leerer Fläche (UI-13).
        Text("seating.plans.empty")
      }
      // Nebeneinander, bei großer Schrift oder schmaler Breite untereinander.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: DayViewLayout.tileSpacing) { planActions(leading, students: students) }
        VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) { planActions(leading, students: students) }
      }
    }
    let others = plans.filter { $0.id != leading?.id }
    if !others.isEmpty {
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        SeatingSectionTitle(Text("seating.plans.others"))
        LazyVGrid(
          columns: [
            GridItem(
              .adaptive(minimum: DayViewLayout.tileMinWidth), spacing: DayViewLayout.tileSpacing, alignment: .top)
          ],
          alignment: .leading, spacing: DayViewLayout.tileSpacing
        ) {
          ForEach(others) { plan in planTile(plan) }
        }
        Text("seating.plans.footer")
          .scaledFont(.detailMeta)
      }
    }
  }

  @ViewBuilder private func planActions(_ plan: SeatingPlan?, students: [Student]) -> some View {
    // Ansehen ohne Stunde (UI-31): nur mit Klassenliste, wie der Knopf „Sitzplan“ in der Stunde. Lesend, mit
    // „Sicht der Klasse“, „Drucken …“ und „Am Smartboard zeigen“ samt Rückfrage (ADR-0024).
    if plan != nil, !students.isEmpty {
      Button("seating.plans.show", systemImage: "person.3.sequence") { showsPlan = true }
        .buttonStyle(CapsuleActionButtonStyle())
        .accessibilityIdentifier("seating.plans.show")
    }
    if let plan {
      Button("seating.plans.edit", systemImage: "pencil") { openEditor = EditorTarget(planID: plan.id) }
        .buttonStyle(CapsuleActionButtonStyle())
    }
    // Ohne Personen gibt es nichts zu setzen (nur, wenn nach dem Löschen aller Namen noch ein Sitzplan steht).
    if !students.isEmpty {
      Button("seating.plans.new", systemImage: "plus") { openEditor = EditorTarget(planID: nil) }
        .buttonStyle(CapsuleActionButtonStyle())
    }
  }

  /// „Aktuell · Raum 12“; ohne beides nichts.
  @ViewBuilder private func planMeta(_ plan: SeatingPlan, isCurrent: Bool) -> some View {
    if isCurrent || plan.roomName != nil {
      HStack(spacing: 4) {
        if isCurrent { Text("seating.plans.current") }
        if isCurrent, plan.roomName != nil { Text(verbatim: "·") }
        if let room = plan.roomName { Text(verbatim: room) }
      }
      .scaledFont(.listMeta)
    }
  }

  private func planTile(_ plan: SeatingPlan) -> some View {
    Button {
      openEditor = EditorTarget(planID: plan.id)
    } label: {
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        SeatingMiniature(plan: plan)
          .frame(maxWidth: .infinity)
          .frame(height: DayViewLayout.previewHeight)
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: plan.name)
            .scaledFont(.listTitle)
            .foregroundStyle(theme.accent)
          planMeta(plan, isCurrent: false)
            .foregroundStyle(theme.text)
        }
        .multilineTextAlignment(.leading)
        // Platz für „…“, das die Kachel unten rechts darüberlegt.
        .padding(.trailing, Self.menuWidth)
      }
      .padding(DayViewLayout.tilePadding)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .contentShape(Rectangle())
    }
    .buttonStyle(TileButtonStyle())
    // Über der Kachel statt darin: Ein Menü im Knopf käme an seinen Tipp nicht heran.
    .overlay(alignment: .bottomTrailing) { planMenu(plan) }
    .contextMenu { removePlanButton(plan) }
  }

  /// Kantenlänge des Knopfs „…“, die Mindestgröße für Tippflächen.
  private static let menuWidth: CGFloat = 44

  private func planMenu(_ plan: SeatingPlan) -> some View {
    Menu {
      removePlanButton(plan)
    } label: {
      Image(systemName: "ellipsis")
        .foregroundStyle(theme.accent)
        .frame(width: Self.menuWidth, height: Self.menuWidth)
        .contentShape(Rectangle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel(Text("seating.plans.more \(plan.name)"))
  }

  private func removePlanButton(_ plan: SeatingPlan) -> some View {
    Button("seating.plans.remove", systemImage: "trash", role: .destructive) { planToRemove = plan }
  }

  // MARK: - Personen

  private func nameSection(_ students: [Student]) -> some View {
    VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
      SeatingSectionTitle(Text("seating.students.count \(students.count) \(SeatingGenerator.studentLimit)"))
      if students.isEmpty {
        Text("seating.students.empty")
        Button("seating.students.add", systemImage: "plus") { startAdding() }
          .buttonStyle(CapsuleActionButtonStyle())
      }
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: nameWidth), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8
      ) {
        ForEach(students) { student in
          Button {
            editing = student
          } label: {
            Text(verbatim: student.displayName)
              .foregroundStyle(theme.text)
              .multilineTextAlignment(.leading)
              .padding(.horizontal, 12)
              .padding(.vertical, 6)
              .frame(maxWidth: .infinity, minHeight: DayViewLayout.rowHeight, alignment: .leading)
              .contentShape(Rectangle())
          }
          .buttonStyle(TileButtonStyle())
          // Löschen steht sichtbar im Blatt; hier der kurze Weg für Maus, Trackpad und langes Drücken.
          .contextMenu {
            Button("seating.students.remove", systemImage: "trash", role: .destructive) { studentToRemove = student }
          }
        }
      }
    }
  }

  private var isConfirmingPlanRemoval: Binding<Bool> {
    Binding(get: { planToRemove != nil }, set: { if !$0 { planToRemove = nil } })
  }

  private var isConfirmingStudentRemoval: Binding<Bool> {
    Binding(get: { studentToRemove != nil }, set: { if !$0 { studentToRemove = nil } })
  }

  private func removePlan(_ plan: SeatingPlan) {
    planToRemove = nil
    // Namen des Plans vor dem Löschen merken; zeigt der Zweitbildschirm ihn, endet die Anzeige (ADR-0021).
    let names = Set(SeatingDisplay(classViewOf: plan, students: students).names.values)
    do {
      try store.removeSeatingPlan(id: plan.id)
      SecondScreenState.shared.closeSeatingPlan(ifShowingAnyOf: names)
    } catch {
      model.showError("seating.error.save")
    }
  }

  private func removeStudent(_ student: Student) {
    studentToRemove = nil
    model.remove(student.id)
    // Der Zweitbildschirm zeigt eine gelöschte Person nicht weiter (ADR-0021).
    SecondScreenState.shared.closeSeatingPlan(ifShowingAnyOf: [student.displayName])
  }

  private func startAdding() {
    model.clearError()
    if model.needsPrivacyNotice {
      showsNotice = true
    } else {
      showsAdd = true
    }
  }
}

/// Ziel des Editors auf der Klassenseite; ohne `planID` ein neuer Sitzplan.
private struct EditorTarget: Hashable {
  let planID: UUID?
}

/// Der Sitzplan der Klasse groß auf ihrer Seite (UI-38), Lehrersicht mit Namen. Reicht die Breite nicht für lesbare
/// Namen, steht dort die Miniatur.
private struct SeatingPlanPreview: View {
  let plan: SeatingPlan
  let students: [Student]

  /// Ab dieser Breite je Platz passt ein üblicher Anzeigename.
  private static let minimumSeatWidth: CGFloat = 72

  var body: some View {
    let byID = Dictionary(students.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
    let minimum = SeatingGridView.minimumSize(of: plan.layout, minimumSeatWidth: Self.minimumSeatWidth)
    // Bei wenigen Reihen etwas höhere Plätze als die 44 pt der Mindestgröße.
    let extra: CGFloat = plan.layout.rowCount > 5 ? 0 : 14 * CGFloat(plan.layout.rowCount)
    // Swift-Hinweis: `ViewThatFits` nimmt die erste Ansicht, deren *ideale* Größe passt; das Raster hat von sich aus
    // keine (`GeometryReader`), deshalb steht sie hier ausdrücklich.
    ViewThatFits(in: .horizontal) {
      SeatingGridView(
        layout: plan.layout, names: plan.arrangement.seats.compactMapValues { byID[$0] }, scrolls: false
      )
      .frame(minWidth: minimum.width, idealWidth: minimum.width, maxWidth: max(960, minimum.width))
      .frame(height: minimum.height + extra)
      SeatingMiniature(plan: plan)
        .frame(maxWidth: .infinity)
        .frame(height: 180)
    }
    .frame(maxWidth: .infinity)
  }
}

/// Mehrere Namen auf einmal, eine Zeile je Name; „Aus Datei …“ übernimmt Namen aus Excel, CSV oder Textdatei
/// (FR-22.9) in das Eingabefeld.
private struct AddStudentsSheet: View {
  let add: (String) -> Void
  @State private var text = ""
  @State private var isPickingFile = false
  @State private var isReading = false
  @State private var imported: ImportedNameTable?
  @State private var readFailed = false
  @Environment(\.dismiss) private var dismiss
  /// Höhe des Eingabefelds, etwa acht Zeilen; wächst mit der Schriftgröße des Systems.
  @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 180

  var body: some View {
    NavigationStack {
      Form {
        Section {
          // Swift-Hinweis: `TextEditor` statt `TextField(axis: .vertical)`: Am Mac löst Return in einem Textfeld die
          // Standardtaste des Blatts („Hinzufügen“) aus, statt eine neue Zeile zu beginnen. Im `TextEditor` ist Return
          // ein Zeilenumbruch – eine Zeile je Name.
          TextEditor(text: $text)
            .frame(minHeight: editorHeight)
            #if os(iOS)
              .textInputAutocapitalization(.words)
            #endif
            .autocorrectionDisabled()
            .overlay(alignment: .topLeading) {
              if text.isEmpty {
                Text("seating.students.namePlaceholder")
                  .foregroundStyle(.secondary)
                  .padding(.top, 8)
                  .padding(.leading, 5)
                  .allowsHitTesting(false)
                  .accessibilityHidden(true)
              }
            }
            .accessibilityLabel(Text("seating.students.add"))
        } footer: {
          Text("seating.students.addFooter")
        }
        Section {
          Button {
            isPickingFile = true
          } label: {
            if isReading {
              Label {
                Text("seating.import.reading")
              } icon: {
                ProgressView()
              }
            } else {
              Label("seating.import.fromFile", systemImage: "doc.badge.plus")
            }
          }
          .disabled(isReading)
        } footer: {
          Text("seating.import.fromFile.footer")
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("seating.students.add"))
      .fileImporter(isPresented: $isPickingFile, allowedContentTypes: NameFileReader.contentTypes) { result in
        guard case .success(let url) = result else { return }
        read(url)
      }
      .sheet(item: $imported) { file in
        NameImportSheet(table: file.table) { names in append(names) }
      }
      .alert(Text("seating.import.error"), isPresented: $readFailed) {
        Button("dayView.ok", role: .cancel) {}
      }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.students.addConfirm") {
            add(text)
            dismiss()
          }
          .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; ein `Form` möchte wenig (vgl. `SeatingPlanSheet`).
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 420, idealHeight: 520)
    #endif
    .containsPersonalData()
  }

  private func read(_ url: URL) {
    isReading = true
    Task {
      defer { isReading = false }
      do {
        imported = ImportedNameTable(table: try await NameFileReader.read(url))
      } catch {
        readFailed = true
      }
    }
  }

  /// Hängt die Namen an das Eingabefeld an, eine Zeile je Name.
  private func append(_ names: [String]) {
    guard !names.isEmpty else { return }
    let current = text.trimmingCharacters(in: .whitespacesAndNewlines)
    text = ((current.isEmpty ? [] : [current]) + names).joined(separator: "\n")
  }
}

/// Name und wahlweise Geschlecht einer Person. Kein Notizfeld, kein Freitext (ADR-0021).
private struct StudentEditSheet: View {
  let model: ClassListModel
  let classYear: ClassYear
  let student: Student
  let onRemove: () -> Void
  @State private var name: String
  @State private var gender: Gender?
  @State private var isConfirmingRemoval = false
  @Environment(\.dismiss) private var dismiss

  init(model: ClassListModel, classYear: ClassYear, student: Student, onRemove: @escaping () -> Void) {
    self.model = model
    self.classYear = classYear
    self.student = student
    self.onRemove = onRemove
    _name = State(initialValue: student.displayName)
    _gender = State(initialValue: student.gender)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("seating.students.namePlaceholder", text: $name)
            #if os(iOS)
              .textInputAutocapitalization(.words)
            #endif
            .autocorrectionDisabled()
        } footer: {
          // Scheitert das Speichern, bleibt das Blatt offen und sagt hier, warum.
          if let key = model.errorKey {
            Text(LocalizedStringKey(key))
          } else {
            Text("seating.students.nameFooter")
          }
        }
        Section {
          Picker("seating.students.gender", selection: $gender) {
            Text("seating.gender.none").tag(Gender?.none)
            Text("seating.gender.female").tag(Gender?.some(.female))
            Text("seating.gender.male").tag(Gender?.some(.male))
          }
        } footer: {
          Text("seating.students.genderFooter")
        }
        Section {
          Button("seating.students.removeAction", systemImage: "trash", role: .destructive) {
            isConfirmingRemoval = true
          }
          // Eine Person lässt sich nicht wiederherstellen; ihre Sitzregeln gehen mit (FR-22.1).
          .confirmationDialog(
            Text("seating.students.removeConfirm"), isPresented: $isConfirmingRemoval, titleVisibility: .visible
          ) {
            Button("seating.students.remove", role: .destructive) {
              dismiss()
              onRemove()
            }
          } message: {
            Text("seating.students.removeMessage \(student.displayName)")
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("seating.students.edit"))
      .onAppear { model.clearError() }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.done") {
            if model.rename(student.id, to: name, in: classYear) {
              if gender != student.gender { model.setGender(gender, for: student.id, in: classYear) }
              // Ein umbenannter Name steht nicht weiter am Zweitbildschirm (ADR-0021).
              if Student.normalizedName(name) != student.displayName {
                SecondScreenState.shared.closeSeatingPlan(ifShowingAnyOf: [student.displayName])
              }
              dismiss()
            }
          }
          .disabled(Student.normalizedName(name) == nil)
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 360, idealHeight: 440)
    #endif
    .containsPersonalData()
  }
}
