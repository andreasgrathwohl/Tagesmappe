import FrontstageCore
import SwiftUI

/// Legt das Modell von „Einrichten › Schuljahre“ an; es entsteht je Datenort neu (`ScopedAppContent`).
struct SchoolYearSettingsScreen: View {
  @Environment(DataStore.self) private var dataStore
  @Environment(AppEnvironment.self) private var environment

  var body: some View {
    SchoolYearSettingsHost(dataStore: dataStore, today: environment.today())
  }
}

/// Das Modell entsteht genau einmal (`ModelHost`), nicht bei jeder Auswertung der Elternansicht.
private struct SchoolYearSettingsHost: View {
  let dataStore: DataStore
  let today: CalendarDay

  var body: some View {
    ModelHost { SchoolYearSettingsModel(store: dataStore, today: today) } content: { model in
      SchoolYearSettingsView(model: model)
        // Neuer Stand von diesem oder dem anderen Gerät → neu lesen.
        .onChange(of: dataStore.revision) { model.reload() }
    }
  }
}

/// „Einrichten › Schuljahre“ (FR-15.1): Liste der Schuljahre, Bearbeiten im Sheet.
/// Systemstandard (`List`, `Form`, `DatePicker`, `Picker`); Gestaltung ist offen.
struct SchoolYearSettingsView: View {
  @Bindable var model: SchoolYearSettingsModel
  /// Schuljahr, dessen Entfernen auf die Rückfrage wartet.
  @State private var pendingRemoval: SchoolYear?

  var body: some View {
    List {
      if let key = model.listErrorKey {
        Section { InlineErrorLabel(Text(LocalizedStringKey(key))) }
      }
      Section {
        ForEach(model.years, id: \.startYear) { year in
          Button {
            model.edit(startYear: year.startYear)
          } label: {
            VStack(alignment: .leading) {
              Text(verbatim: year.title)
              Text(verbatim: Self.rangeText(year)).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          }
          .buttonStyle(.plain)
          // Entfernen fragt nach: Ohne Schuljahr verlieren seine Planwochen die Zuordnung, und die Jahrgänge von Hand
          // gehen verloren (FR-15.2).
          .swipeActions {
            Button("setup.schoolYears.remove", role: .destructive) { pendingRemoval = year }
          }
          // Am Mac gibt es keine Wischgeste: dieselben Aktionen im Kontextmenü (UI-26).
          .contextMenu {
            Button("setup.schoolYears.edit", systemImage: "pencil") { model.edit(startYear: year.startYear) }
            Button("setup.schoolYears.remove", systemImage: "trash", role: .destructive) { pendingRemoval = year }
          }
        }
      } footer: {
        Text("setup.schoolYears.removeHint")
      }
    }
    .themedBackground()
    .navigationTitle(Text("setup.schoolYears.title"))
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("setup.schoolYears.add", systemImage: "plus") { model.newYear() }
          .help(Text("setup.schoolYears.add"))
      }
      ToolbarItem { HelpButton(topic: .schoolYears) }
    }
    .sheet(isPresented: isEditing) {
      SchoolYearEditSheet(model: model)
    }
    .confirmationDialog(
      Text("setup.schoolYears.removeConfirm"), isPresented: isConfirmingRemoval, titleVisibility: .visible,
      presenting: pendingRemoval
    ) { year in
      Button("setup.schoolYears.remove", role: .destructive) {
        pendingRemoval = nil
        model.remove(startYear: year.startYear)
      }
    } message: { year in
      Text("setup.schoolYears.removeMessage \(year.title)")
    }
  }

  private var isConfirmingRemoval: Binding<Bool> {
    Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
  }

  private var isEditing: Binding<Bool> {
    Binding(
      get: { model.draft != nil },
      set: { if !$0 { model.cancelDraft() } })
  }

  private static func rangeText(_ year: SchoolYear) -> String {
    let style = Date.FormatStyle(date: .abbreviated, time: .omitted)
    let from = SchoolYearDates.date(year.firstDay).formatted(style)
    let to = SchoolYearDates.date(year.lastDay).formatted(style)
    return "\(from) – \(to)"
  }
}

/// Umrechnung zwischen `CalendarDay` und dem `Date` der `DatePicker`.
private enum SchoolYearDates {
  static func date(_ day: CalendarDay) -> Date {
    Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
  }

  static func day(_ date: Date) -> CalendarDay {
    CalendarDay(date, calendar: .current)
  }
}

/// Bearbeiten und Neuanlegen eines Schuljahrs.
private struct SchoolYearEditSheet: View {
  let model: SchoolYearSettingsModel

  var body: some View {
    NavigationStack {
      Form {
        Section {
          DatePicker(
            "setup.schoolYears.firstDay", selection: dayBinding(\.firstDay),
            displayedComponents: .date)
          DatePicker(
            "setup.schoolYears.secondTerm", selection: dayBinding(\.secondTermStart),
            displayedComponents: .date)
          DatePicker(
            "setup.schoolYears.lastDay", selection: dayBinding(\.lastDay),
            displayedComponents: .date)
        } footer: {
          Text("setup.schoolYears.holidaysHint")
        }
        if let key = model.issueKey {
          // Wort in Textfarbe, Signalfarbe nur im Symbol (UI-11).
          Section { InlineErrorLabel(issueText(key)) }
        }
        gradeSection
      }
      .formStyle(.grouped)
      .navigationTitle(Text(verbatim: model.draft?.title ?? ""))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("setup.schoolYears.cancel") { model.cancelDraft() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("setup.schoolYears.save") { model.saveDraft() }
        }
      }
    }
    // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; ein `Form` möchte wenig (vgl. `GradingKeySheet`).
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 380, idealHeight: 520)
    #endif
  }

  @ViewBuilder private var gradeSection: some View {
    if let startYear = model.draft?.startYear {
      let classes = model.classesNeedingGrade(startYear: startYear)
      if !classes.isEmpty {
        Section {
          ForEach(classes, id: \.schoolClass) { entry in
            Picker(selection: gradeBinding(for: entry.schoolClass, startYear: startYear)) {
              Text("setup.schoolYears.grade.none").tag(GradeLevel?.none)
              ForEach(1...13, id: \.self) { value in
                Text(verbatim: String(value)).tag(GradeLevel(value))
              }
            } label: {
              // Schreibweise wie überall sonst (Klassen, Stundenplan, Druck): die normalisierte, ohne Großschreibung.
              Text(verbatim: entry.schoolClass.normalized)
            }
          }
        } header: {
          Text("setup.schoolYears.grades")
        }
      }
    }
  }

  private func issueText(_ key: String) -> Text {
    switch key {
    case "setup.schoolYears.error.order":
      Text("setup.schoolYears.error.order")
    case "setup.schoolYears.error.secondTerm":
      Text("setup.schoolYears.error.secondTerm")
    case "setup.schoolYears.error.overlap %@":
      Text("setup.schoolYears.error.overlap \(model.issueOverlapTitle ?? "")")
    default:
      Text("setup.schoolYears.error.save")
    }
  }

  private func dayBinding(_ keyPath: WritableKeyPath<SchoolYear, CalendarDay>) -> Binding<Date> {
    Binding(
      get: {
        model.draft.map { SchoolYearDates.date($0[keyPath: keyPath]) } ?? .now
      },
      set: { newValue in
        model.draft?[keyPath: keyPath] = SchoolYearDates.day(newValue)
      })
  }

  private func gradeBinding(for schoolClass: SchoolClass, startYear: Int) -> Binding<GradeLevel?> {
    Binding(
      get: {
        model.classesNeedingGrade(startYear: startYear).first { $0.schoolClass == schoolClass }?.grade
      },
      set: { model.setGrade($0, for: schoolClass, startYear: startYear) })
  }
}
