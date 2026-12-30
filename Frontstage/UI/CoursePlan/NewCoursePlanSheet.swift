import FrontstageCore
import SwiftUI

/// „Neuer Jahresplan“ (FR-15.2): Fach, Jahrgang und Schuljahr wählen. Die Auswahl stammt aus dem
/// Stundenplan und aus „Einrichten › Schuljahre“; freie Eingabe gibt es nicht. Fehlt eine Auswahl, sagt das Blatt,
/// woher sie kommt; scheitert das Anlegen, bleibt es offen und sagt das.
struct NewCoursePlanSheet: View {
  let options: (subjects: [Subject], grades: [GradeLevel], startYears: [Int])
  /// `false`, wenn das Anlegen scheiterte.
  let onCreate: (Subject, GradeLevel, Int) -> Bool

  @Environment(\.dismiss) private var dismiss
  @State private var subject: Subject?
  @State private var grade: GradeLevel?
  @State private var startYear: Int?
  @State private var createFailed = false

  init(
    options: (subjects: [Subject], grades: [GradeLevel], startYears: [Int]),
    onCreate: @escaping (Subject, GradeLevel, Int) -> Bool
  ) {
    self.options = options
    self.onCreate = onCreate
    _subject = State(initialValue: options.subjects.first)
    _grade = State(initialValue: options.grades.first)
    // Vorgabe: das jüngste Schuljahr der Liste (die Liste ist aufsteigend sortiert).
    _startYear = State(initialValue: options.startYears.last)
  }

  var body: some View {
    NavigationStack {
      Form {
        Picker("coursePlan.subject", selection: $subject) {
          ForEach(options.subjects, id: \.normalized) { item in
            Text(verbatim: item.display).tag(Optional(item))
          }
        }
        Picker("coursePlan.grade", selection: $grade) {
          ForEach(options.grades, id: \.value) { item in
            Text(verbatim: String(item.value)).tag(Optional(item))
          }
        }
        Picker("coursePlan.schoolYear", selection: $startYear) {
          ForEach(options.startYears, id: \.self) { year in
            Text(verbatim: CoursePlanFormat.yearTitle(year)).tag(Optional(year))
          }
        }
        // Leere Auswahl erklärt sich (UI-13): Fächer und Jahrgänge aus dem Stundenplan, Schuljahre aus Einrichten.
        if options.subjects.isEmpty || options.grades.isEmpty {
          Text("coursePlan.new.needsTimetable")
        }
        if options.startYears.isEmpty {
          Text("coursePlan.new.needsSchoolYear")
        }
        if createFailed {
          InlineErrorLabel(Text("coursePlan.error.save"))
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("coursePlan.new"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("coursePlan.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("coursePlan.create") {
            if let subject, let grade, let startYear {
              if onCreate(subject, grade, startYear) {
                dismiss()
              } else {
                createFailed = true
              }
            }
          }
          .disabled(subject == nil || grade == nil || startYear == nil)
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 300, idealHeight: 340)
    #endif
  }
}
