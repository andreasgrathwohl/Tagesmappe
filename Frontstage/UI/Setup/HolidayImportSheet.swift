import FrontstageCore
import SwiftUI

/// Blatt „Ferien übernehmen“ (FR-7.1, UI-27): Auswahl oben, Vorschau darunter, Namensnennung der Quelle als Fußzeile.
/// Übernommen wird erst mit „Übernehmen“; „Abbrechen“ ändert nichts.
struct HolidayImportSheet: View {
  @State private var model: HolidayImportModel
  @Environment(\.dismiss) private var dismiss
  /// Nach erfolgreichem Übernehmen (die Liste liest neu).
  private let onApplied: () -> Void

  init(environment: AppEnvironment, source: any SchoolHolidaySource = OpenHolidaysClient(), onApplied: @escaping () -> Void) {
    _model = State(initialValue: HolidayImportModel(environment: environment, source: source))
    self.onApplied = onApplied
  }

  /// Was einen neuen Abruf auslöst. Schulart und Feiertage nicht: Sie filtern nur, was schon geladen ist.
  private struct LoadKey: Equatable {
    let state: GermanState?
    let window: SchoolYearWindow
  }

  var body: some View {
    NavigationStack {
      Form {
        selection
        preview
      }
      .formStyle(.grouped)
      .navigationTitle(Text("holidays.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("holidays.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("holidays.apply") {
            if model.apply() {
              onApplied()
              dismiss()
            }
          }
          .disabled(!model.canApply)
        }
      }
      // Swift-Hinweis: `.task(id:)` startet die Aufgabe neu, sobald sich der Wert ändert, und bricht die alte ab.
      .task(id: LoadKey(state: model.state, window: model.window)) { await model.load() }
      .alert(Text("holidays.error.saveFailed.title"), isPresented: $model.saveFailed) {
        Button("holidays.ok", role: .cancel) {}
      } message: {
        Text("holidays.error.saveFailed")
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, idealWidth: 480, minHeight: 520, idealHeight: 640)
    #endif
  }

  // MARK: - Auswahl

  private var selection: some View {
    Section {
      Picker("holidays.state", selection: $model.state) {
        Text("holidays.state.choose").tag(GermanState?.none)
        ForEach(GermanState.sortedByName, id: \.self) { state in
          Text(state.nameResource).tag(Optional(state))
        }
      }
      if !model.groupCodes.isEmpty {
        Picker("holidays.group", selection: groupBinding) {
          ForEach(model.groupCodes, id: \.self) { code in
            Text(verbatim: model.groupName(code)).tag(code)
          }
        }
      }
      Picker("holidays.schoolYear", selection: $model.window) {
        ForEach(model.windows, id: \.self) { window in
          Text(verbatim: window.title).tag(window)
        }
      }
      .pickerStyle(.segmented)
      Toggle("holidays.includePublicHolidays", isOn: $model.includePublicHolidays)
    }
  }

  /// Die angezeigte Schulart ist die wirksame (ohne Wahl die erste); eine Wahl wird gemerkt.
  private var groupBinding: Binding<String> {
    Binding(get: { model.effectiveGroupCode ?? "" }, set: { model.groupCode = $0 })
  }

  // MARK: - Vorschau

  @ViewBuilder private var preview: some View {
    switch model.phase {
    case .idle:
      Section {
        Text("holidays.chooseStateHint").foregroundStyle(.secondary)
      } footer: {
        attribution
      }
    case .loading:
      Section {
        HStack(spacing: 12) {
          ProgressView()
          Text("holidays.loading").foregroundStyle(.secondary)
        }
      } footer: {
        attribution
      }
    case .failed(let error):
      Section {
        Label {
          Text(failureText(error))
        } icon: {
          Image(systemName: "wifi.exclamationmark")
        }
        Button("holidays.retry") { Task { await model.load() } }
          .frame(minHeight: 44)
        Text("holidays.manualHint").font(.footnote).foregroundStyle(.secondary)
      } footer: {
        attribution
      }
    case .loaded:
      loadedSections
    }
  }

  @ViewBuilder private var loadedSections: some View {
    if model.hasNoSchoolHolidays {
      Section {
        Text("holidays.noHolidays")
        Text("holidays.manualHint").font(.footnote).foregroundStyle(.secondary)
      } footer: {
        attribution
      }
    } else if let plan = model.plan {
      if plan.isEmpty {
        Section {
          Text("holidays.upToDate")
        }
      }
      if !plan.additions.isEmpty {
        Section {
          ForEach(plan.additions, id: \.self) { row($0) }
        } header: {
          Text("holidays.preview.additions \(plan.additions.count)")
        }
      }
      if !plan.removals.isEmpty {
        Section {
          ForEach(plan.removals, id: \.self) { row($0) }
        } header: {
          Text("holidays.preview.removals \(plan.removals.count)")
        }
      }
      if !plan.coveredByManual.isEmpty {
        Section {
          ForEach(plan.coveredByManual, id: \.self) { row($0) }
        } header: {
          Text("holidays.preview.covered \(plan.coveredByManual.count)")
        } footer: {
          Text("holidays.preview.coveredNote")
        }
      }
      if !plan.unchanged.isEmpty {
        Section {
          DisclosureGroup {
            ForEach(plan.unchanged, id: \.self) { row($0) }
          } label: {
            Text("holidays.preview.unchanged \(plan.unchanged.count)")
          }
        }
      }
      Section {
        EmptyView()
      } footer: {
        VStack(alignment: .leading, spacing: 8) {
          Text("holidays.preview.manualStays")
          attribution
        }
      }
    }
  }

  private func row(_ period: NonTeachingPeriod) -> some View {
    VStack(alignment: .leading) {
      Text(verbatim: period.title)
      Text(verbatim: NonTeachingPeriodsView.rangeText(period)).font(.footnote).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }

  private func failureText(_ error: HolidayFetchError) -> LocalizedStringKey {
    switch error {
    case .network: "holidays.error.network"
    case .server, .unexpectedResponse: "holidays.error.server"
    }
  }

  /// Namensnennung nach der ODbL (ADR-0023) und was das Gerät verlässt.
  private var attribution: some View {
    Text("holidays.attribution")
  }
}
