import FrontstageCore
import SwiftUI

/// Stand des Vorladens in Worten (FR-3.8, UI-55): eine Hauptzeile, darunter nur, was Aufmerksamkeit braucht.
struct PreloadStatusView: View {
  let summary: PreloadSummary
  let isRunning: Bool
  let isOnline: Bool
  /// Nur die Hauptzeile (Fußleiste am Mac).
  var compact = false

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      headline
      if !compact {
        if !isOnline && !summary.isComplete && summary.total > 0 { Text("preload.status.offline") }
        if outdated > 0 { Text("preload.status.outdated \(outdated)") }
        if summary.needsNetwork > 0 { Text("preload.status.needsNetwork \(summary.needsNetwork)") }
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var outdated: Int { summary.open.count { $0.state == .outdated } }

  private var headline: Text {
    if summary.items.isEmpty { return Text("preload.status.empty") }
    if summary.total == 0 { return Text("preload.status.nothingToLoad") }
    if isRunning { return Text("preload.status.running \(summary.ready) \(summary.total)") }
    guard summary.isComplete else { return Text("preload.status.partial \(summary.ready) \(summary.total)") }
    guard let checkedAt = summary.checkedAt else { return Text("preload.status.ready") }
    return Text("preload.status.checked \(checkedAt.formatted(date: .omitted, time: .shortened))")
  }
}

/// Zeichen neben dem Stand: läuft, vollständig oder laden.
struct PreloadStatusIcon: View {
  let summary: PreloadSummary
  let isRunning: Bool

  var body: some View {
    Group {
      if isRunning {
        ProgressView().controlSize(.small)
      } else {
        Image(systemName: summary.isComplete ? "checkmark.circle" : "arrow.down.circle")
      }
    }
    .accessibilityHidden(true)
  }
}

/// Abschnitt „Material vorladen“ in Einrichten › Ablage (FR-3.8): Zeitraum, Stand, „Jetzt laden“ und was noch fehlt.
struct PreloadSettingsSection: View {
  let environment: AppEnvironment

  @State private var material: [MaterialReference] = []

  /// Mehr Namen zeigt der Abschnitt nicht; der Stand nennt die Zahl.
  private static let nameLimit = 10

  var body: some View {
    let storage = environment.storage
    let summary = storage.preloadSummary(for: material)
    Section {
      Picker(
        "preload.horizon",
        selection: Binding(
          get: { storage.preloadHorizon },
          set: { horizon in
            storage.preloadHorizon = horizon
            load()
          })
      ) {
        Text("preload.horizon.nextTeachingDay").tag(PreloadHorizon.nextTeachingDay)
        Text("preload.horizon.week").tag(PreloadHorizon.week)
        Text("preload.horizon.twoWeeks").tag(PreloadHorizon.twoWeeks)
      }
      // An einer Zeile statt am Abschnitt: Dort liefe beides je Zeile einmal.
      .onAppear { reload() }
      // Umbenannte Dateien tragen nach dem Lauf einen neuen Ort: neu lesen.
      .onChange(of: storage.isPreloading) { _, isRunning in
        if !isRunning { reload() }
      }
      HStack {
        PreloadStatusView(summary: summary, isRunning: storage.isPreloading, isOnline: storage.isOnline)
        Spacer(minLength: 8)
        PreloadStatusIcon(summary: summary, isRunning: storage.isPreloading)
      }
      if !storage.isPreloading {
        ForEach(summary.open.prefix(Self.nameLimit), id: \.reference.locationKey) { item in
          LabeledContent {
            Text(Self.reason(item.state))
          } label: {
            Text(verbatim: item.reference.displayName)
              .lineLimit(1)
              .truncationMode(.middle)
          }
        }
      }
      Button("preload.now") { load() }
        .disabled(storage.isPreloading || !storage.isOnline || material.isEmpty)
    } header: {
      Text("preload.title")
    } footer: {
      Text("preload.footer")
    }
  }

  private func reload() {
    material = environment.upcomingMaterial()
    environment.storage.refreshPreloadStates(for: material)
  }

  private func load() {
    reload()
    let wanted = material
    Task { await environment.storage.preload(wanted) }
  }

  private static func reason(_ state: PreloadState) -> LocalizedStringKey {
    switch state {
    case .outdated: "preload.reason.outdated"
    case .unavailable: "preload.reason.unavailable"
    case .missing, .ready, .needsNetwork: "preload.reason.missing"
    }
  }
}
