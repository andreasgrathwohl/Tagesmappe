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

  private var students: [Student] {
    _ = model.current  // nach `reload()` neu lesen
    return model.students(of: summary.classYear)
  }

  var body: some View {
    List {
      Section {
        if students.isEmpty {
          Text("seating.students.empty")
            .foregroundStyle(.secondary)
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
            Button("seating.students.remove", role: .destructive) { model.remove(student.id) }
          }
        }
      } header: {
        Text("seating.students.count \(students.count) \(SeatingGenerator.studentLimit)")
      } footer: {
        if let key = model.errorKey {
          Text(LocalizedStringKey(key)).foregroundStyle(.red)
        }
      }
    }
    .themedBackground()
    .navigationTitle(Text(verbatim: summary.displayClass))
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("seating.students.add", systemImage: "plus") { startAdding() }
          .disabled(students.count >= SeatingGenerator.studentLimit)
      }
    }
    .sheet(isPresented: $showsNotice) {
      SeatingPrivacyNotice {
        model.acknowledgePrivacyNotice()
        showsNotice = false
        showsAdd = true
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
    .onAppear { model.clearError() }
    .containsPersonalData()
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

/// Mehrere Namen auf einmal, eine Zeile je Name.
private struct AddStudentsSheet: View {
  let add: (String) -> Void
  @State private var text = ""
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("seating.students.namePlaceholder", text: $text, axis: .vertical)
            .lineLimit(8...20)
            #if os(iOS)
              .textInputAutocapitalization(.words)
            #endif
            .autocorrectionDisabled()
        } footer: {
          Text("seating.students.addFooter")
        }
      }
      .navigationTitle(Text("seating.students.add"))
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
    .containsPersonalData()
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
          Text("seating.students.nameFooter")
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
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.done") {
            if model.rename(student.id, to: name, in: classYear) {
              if gender != student.gender { model.setGender(gender, for: student.id, in: classYear) }
              dismiss()
            }
          }
          .disabled(Student.normalizedName(name) == nil)
        }
      }
    }
    .containsPersonalData()
  }
}
