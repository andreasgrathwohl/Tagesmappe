import FrontstageCore
import SwiftUI

/// Klassenliste einer Klasse (FR-22.1): Personen in ihrer Reihenfolge, „Namen hinzufügen“ (eine Zeile je Name),
/// Bearbeiten im Blatt, Löschen per Wischen. Vor der ersten Namenseingabe auf diesem Gerät erscheint einmal der
/// Datenschutz-Hinweis (ADR-0021, E3). Systemstandard im Rahmen UI-4 bis UI-15.
struct StudentListView: View {
  @Bindable var model: ClassListModel
  let store: any SeatingStore
  let summary: ClassListSummary

  @State private var showsNotice = false
  @State private var showsAdd = false
  @State private var editing: Student?
  @State private var planToRemove: SeatingPlan?
  /// Blatt „Sitzplan“ ohne Stunde (UI-31): dasselbe Blatt wie aus der Unterrichtsstunde (FR-22.5).
  @State private var showsPlan = false
  /// Person, deren Löschen auf die Rückfrage wartet: Sie nimmt ihre Sitzregeln mit und lässt sich nicht
  /// wiederherstellen (FR-22.1).
  @State private var studentToRemove: Student?
  @Environment(\.themeStyle) private var theme

  private var students: [Student] {
    _ = model.current  // nach `reload()` neu lesen
    return model.students(of: summary.classYear)
  }

  private var plans: [SeatingPlan] {
    _ = store.revision  // nach jeder Änderung neu lesen
    return (try? store.seatingPlans(of: summary.classYear)) ?? []
  }

  private var currentPlanID: UUID? {
    _ = store.revision
    return (try? store.currentSeatingPlan(of: summary.classYear))?.id
  }

  var body: some View {
    List {
      // Fehler oben und in Textfarbe, Signalfarbe nur im Symbol (UI-11); so bleibt er nach dem Schließen eines
      // Blatts sichtbar, auch bei langer Liste.
      if let key = model.errorKey {
        Section {
          Label {
            Text(LocalizedStringKey(key))
          } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.unavailableSymbol)
          }
        }
      }
      Section {
        if students.isEmpty {
          Text("seating.students.empty")
            .foregroundStyle(theme.text)
        }
        ForEach(students) { student in
          Button {
            editing = student
          } label: {
            Text(verbatim: student.displayName)
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .swipeActions {
            Button("seating.students.remove", role: .destructive) { studentToRemove = student }
          }
          // Maus, Trackpad und Mac: Wischen ist dort kaum zu finden (HIG).
          .contextMenu {
            Button("seating.students.remove", systemImage: "trash", role: .destructive) { studentToRemove = student }
          }
        }
      } header: {
        Text("seating.students.count \(students.count) \(SeatingGenerator.studentLimit)")
      }

      Section {
        ForEach(plans) { plan in
          NavigationLink {
            SeatingEditorScreen(store: store, classYear: summary.classYear, planID: plan.id)
          } label: {
            LabeledContent {
              if plan.id == currentPlanID {
                Text("seating.plans.current")
              }
            } label: {
              Text(verbatim: plan.name)
              if let room = plan.roomName {
                Text(verbatim: room)
              }
            }
          }
          .swipeActions {
            Button("seating.plans.remove", role: .destructive) { planToRemove = plan }
          }
          .contextMenu {
            Button("seating.plans.remove", systemImage: "trash", role: .destructive) { planToRemove = plan }
          }
        }
        NavigationLink {
          SeatingEditorScreen(store: store, classYear: summary.classYear, planID: nil)
        } label: {
          Label("seating.plans.new", systemImage: "plus")
        }
        .disabled(students.isEmpty)
        // Ansehen ohne Stunde (UI-31): nur mit Klassenliste, wie der Knopf „Sitzplan“ in der Stunde. Lesend, mit
        // „Sicht der Klasse“, „Drucken …“ und „Am Smartboard zeigen“ samt Rückfrage (ADR-0024).
        if !students.isEmpty {
          Button {
            showsPlan = true
          } label: {
            Label("seating.plans.show", systemImage: "person.3.sequence")
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .contentShape(Rectangle())
          }
          // Randlos: am Mac sonst ein umrandeter Knopf über die ganze Zeilenbreite.
          .buttonStyle(.borderless)
          .accessibilityIdentifier("seating.plans.show")
        }
      } header: {
        Text("seating.plans.title")
      } footer: {
        Text("seating.plans.footer")
      }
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
      StudentEditSheet(model: model, classYear: summary.classYear, student: student)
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
  @State private var name: String
  @State private var gender: Gender?
  @Environment(\.dismiss) private var dismiss

  init(model: ClassListModel, classYear: ClassYear, student: Student) {
    self.model = model
    self.classYear = classYear
    self.student = student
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
      }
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
      .frame(minWidth: 380, idealWidth: 440, minHeight: 300, idealHeight: 360)
    #endif
    .containsPersonalData()
  }
}
