import AuthenticationServices
import SwiftUI

/// Ruhige Zeile am unteren Rand von „Heute“: Striche werden in die Präsentation gespeichert, sind gespeichert oder
/// warten, mit Grund (ADR-0026, UI-20). „Gespeichert“ verschwindet von selbst; fehlt nur die Erlaubnis, steht der Knopf
/// dafür daneben und die Zeile bleibt.
struct InkSaveStatusView: View {
  @Environment(AppEnvironment.self) private var environment
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Fenster für die Anmeldung bei Microsoft.
  @State private var anchor: AuthPresentationAnchor?

  init() {}

  private var status: InkAutoSaver.Status? {
    #if DEBUG
      if DebugLaunch.showsInkSaveWaiting { return .waiting(name: "Praesentation_8b.pptx", .offline) }
    #endif
    return environment.inkAutoSaver?.status
  }

  var body: some View {
    ZStack {
      if let status {
        row(status)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
          .padding(.horizontal, 24)
          .padding(.bottom, 12)
          .transition(.opacity)
      }
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: status)
    .background(HandOffAnchorReader { _, auth in anchor = auth })
    // Swift-Hinweis: `.task(id:)` bricht ab und startet neu, sobald sich der Wert ändert – so läuft die Frist immer ab
    // der letzten Meldung.
    .task(id: status) { await announceAndExpire() }
  }

  @ViewBuilder private func row(_ status: InkAutoSaver.Status) -> some View {
    switch status {
    case .saving(let name):
      Label {
        Text("inkSave.saving \(name)")
      } icon: {
        ProgressView().controlSize(.small)
      }
      .accessibilityElement(children: .combine)
    case .saved(let name):
      Label("inkSave.saved \(name)", systemImage: "checkmark")
    case .savedNotesKept(let name):
      HStack(spacing: 16) {
        Text("inkSave.notesKept \(name)")
        closeButton
      }
    case .waiting(let name, .notAuthorized):
      HStack(spacing: 16) {
        Text("inkSave.notAuthorized \(name)")
        Button("inkSave.allow") { allow() }
          .buttonStyle(.borderedProminent)
        closeButton
      }
    case .waiting(let name, let reason):
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 2) {
          Text("inkSave.waiting \(name)")
          Text(Self.reasonKey(reason)).foregroundStyle(.secondary)
        }
        closeButton
      }
    }
  }

  private var closeButton: some View {
    Button("inkSave.dismiss", systemImage: "xmark") { environment.inkAutoSaver?.dismissStatus() }
      .labelStyle(.iconOnly)
      .buttonStyle(.plain)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
  }

  private func allow() {
    guard let saver = environment.inkAutoSaver else { return }
    let target = anchor
    Task {
      if await saver.ensureAccess(anchor: target) == nil { await saver.retry() }
    }
  }

  /// Folge und nächster Schritt; dass die Striche in der Stunde bleiben, sagt schon der erste Satz (UI-15).
  private static func reasonKey(_ reason: InkCommitFailure) -> LocalizedStringKey {
    switch reason {
    case .offline: "inkSave.reason.offline"
    case .locked, .conflict: "inkSave.reason.open"
    case .slideMissing, .slidesUnclear: "inkSave.reason.slidesUnclear"
    case .notesNotWritable: "inkSave.reason.notesNotWritable"
    case .notAuthorized, .unreadablePresentation, .noStrokes, .failed: "inkSave.reason.other"
    }
  }

  private func announceAndExpire() async {
    guard let status, let saver = environment.inkAutoSaver else { return }
    let seconds: Int
    switch status {
    case .saving, .waiting(_, .notAuthorized): return
    case .saved(let name):
      AccessibilityNotification.Announcement(String(localized: "inkSave.saved \(name)")).post()
      seconds = 4
    case .savedNotesKept(let name):
      AccessibilityNotification.Announcement(String(localized: "inkSave.notesKept \(name)")).post()
      seconds = 12
    case .waiting(let name, _):
      AccessibilityNotification.Announcement(String(localized: "inkSave.waiting \(name)")).post()
      seconds = 12
    }
    try? await Task.sleep(for: .seconds(seconds))
    if !Task.isCancelled, saver.status == status { saver.dismissStatus() }
  }
}
