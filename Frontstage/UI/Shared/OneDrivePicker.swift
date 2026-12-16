import FrontstageCore
import Observation
import SwiftUI

/// Ordner in der OneDrive-Auswahl, bestimmt über seinen Pfad ab der Wurzel des eigenen OneDrive (`""` = Wurzel).
/// Über den Pfad statt über die Kennung, damit die Auswahl auch direkt in einem Unterordner beginnen kann (Lösung,
/// Neu verknüpfen: im Ordner des Blatts).
struct OneDriveFolder: Hashable, Identifiable, Sendable {
  let path: String
  var id: String { path }

  static let root = OneDriveFolder(path: "")

  /// Letzter Pfadteil; `nil` für die Wurzel.
  var name: String? { path.split(separator: "/").last.map(String.init) }

  func child(_ name: String) -> OneDriveFolder {
    OneDriveFolder(path: path.isEmpty ? name : path + "/" + name)
  }

  /// Ordnerstapel von der Wurzel bis `path` (ohne die Wurzel selbst) – Startpunkt der Auswahl in einem Unterordner.
  static func stack(to path: String) -> [OneDriveFolder] {
    var result: [OneDriveFolder] = []
    var current = root
    for component in path.split(separator: "/") {
      current = current.child(String(component))
      result.append(current)
    }
    return result
  }
}

/// Was die Auswahl für einen Ordner oder eine Suche zeigt (UI-25).
enum OneDrivePickerState: Equatable {
  case loading
  case entries([OneDriveEntry])
  /// Leerer Ordner bzw. keine Treffer.
  case empty
  /// Den Ordner gibt es nicht (mehr), etwa weil das Blatt verschoben wurde.
  case notFound
  case offline
  case signInRequired
  case failed
}

/// Logik der OneDrive-Auswahl (FR-3.5, UI-25): Ordner laden, im ganzen OneDrive suchen, Dateiarten filtern.
///
/// Swift-Hinweis: `@Observable` macht jede gelesene Eigenschaft beobachtbar; die Ansicht zeichnet neu, sobald sich
/// `listings` oder `searchResult` ändern.
@MainActor @Observable final class OneDrivePickerModel {
  @ObservationIgnored private let client: (any DirectOneDriveAccessing)?
  @ObservationIgnored private let isSignedIn: @MainActor () -> Bool
  @ObservationIgnored private let isOnline: @MainActor () -> Bool
  @ObservationIgnored private let searchDelay: Duration
  /// `nil` = alle Dateiarten; bei der Lösung nur PDF und Bild.
  let kinds: Set<MaterialFileKind>?

  private(set) var listings: [OneDriveFolder: OneDrivePickerState] = [:]
  /// Suchtext (gebunden an `.searchable`).
  var query = ""
  /// `nil`, solange nicht gesucht wird.
  private(set) var searchResult: OneDrivePickerState?

  init(
    client: (any DirectOneDriveAccessing)?, kinds: Set<MaterialFileKind>?,
    isSignedIn: @escaping @MainActor () -> Bool, isOnline: @escaping @MainActor () -> Bool,
    searchDelay: Duration = .milliseconds(300)
  ) {
    self.client = client
    self.kinds = kinds
    self.isSignedIn = isSignedIn
    self.isOnline = isOnline
    self.searchDelay = searchDelay
  }

  convenience init(storage: any MaterialStorage, kinds: Set<MaterialFileKind>?) {
    self.init(
      client: storage.directOneDrive, kinds: kinds, isSignedIn: { storage.isMicrosoftSignedIn },
      isOnline: { storage.isOnline })
  }

  func state(of folder: OneDriveFolder) -> OneDrivePickerState {
    listings[folder] ?? .loading
  }

  /// Lädt den Ordner, wenn er noch nicht geladen ist (oder mit `force` erneut, etwa nach „Erneut versuchen“).
  func load(_ folder: OneDriveFolder, force: Bool = false) async {
    if !force, case .entries? = listings[folder] { return }
    if !force, listings[folder] == .empty { return }
    guard let client, isSignedIn() else {
      listings[folder] = .signInRequired
      return
    }
    guard isOnline() else {
      listings[folder] = .offline
      return
    }
    listings[folder] = .loading
    do {
      guard let entries = try await client.children(atRootPath: folder.path) else {
        listings[folder] = .notFound
        return
      }
      listings[folder] = Self.state(for: OneDriveListing.sorted(entries, kinds: kinds))
    } catch {
      listings[folder] = Self.state(for: error)
    }
  }

  /// Sucht nach einer Pause von 300 ms im ganzen OneDrive; nur Dateien (ein Ordner aus der Suche hätte keinen
  /// Platz im Ordnerstapel).
  ///
  /// Swift-Hinweis: Die Ansicht ruft das in `.task(id: query)` auf. Ändert sich der Text, bricht SwiftUI die
  /// laufende Aufgabe ab; `Task.sleep` wirft dann, und die veraltete Suche geht gar nicht erst ans Netz.
  func search() async {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      searchResult = nil
      return
    }
    do { try await Task.sleep(for: searchDelay) } catch { return }
    guard let client, isSignedIn() else {
      searchResult = .signInRequired
      return
    }
    guard isOnline() else {
      searchResult = .offline
      return
    }
    searchResult = .loading
    do {
      let found = try await client.search(text).filter { !$0.isFolder }
      guard !Task.isCancelled else { return }
      searchResult = Self.state(for: OneDriveListing.sorted(found, kinds: kinds))
    } catch {
      guard !Task.isCancelled else { return }
      searchResult = Self.state(for: error)
    }
  }

  private static func state(for entries: [OneDriveEntry]) -> OneDrivePickerState {
    entries.isEmpty ? .empty : .entries(entries)
  }

  /// Fehler → Zustand: fehlende Anmeldung, kein Netz, sonst „ging nicht“ mit „Erneut versuchen“.
  static func state(for error: any Error) -> OneDrivePickerState {
    if let account = error as? MicrosoftAccountError {
      switch account {
      case .interactionRequired, .notConfigured: return .signInRequired
      case .offline: return .offline
      default: return .failed
      }
    }
    if let url = error as? URLError,
      [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .dataNotAllowed]
        .contains(url.code)
    {
      return .offline
    }
    if case GraphError.httpStatus(401)? = error as? GraphError { return .signInRequired }
    return .failed
  }
}

// MARK: - Ansicht

/// OneDrive-Auswahl als Blatt (UI-25). Ein Tipp auf eine Datei wählt sie und schließt das Blatt.
struct OneDrivePickerSheet: View {
  /// `nil` = alle Dateiarten.
  let kinds: Set<MaterialFileKind>?
  /// Ordner, in dem die Auswahl beginnt (`""` = Wurzel).
  let startPath: String
  let onPick: (MaterialReference) -> Void

  @Environment(AppEnvironment.self) private var environment

  /// Swift-Hinweis: Ein `private` gespeichertes Feld (hier die Umgebung) macht den automatisch erzeugten
  /// Initialisierer privat; deshalb ein eigener.
  init(kinds: Set<MaterialFileKind>?, startPath: String = "", onPick: @escaping (MaterialReference) -> Void) {
    self.kinds = kinds
    self.startPath = startPath
    self.onPick = onPick
  }

  var body: some View {
    OneDrivePickerHost(storage: environment.storage, kinds: kinds, startPath: startPath, onPick: onPick)
      // Ein Blatt am Mac ist so groß, wie sein Inhalt sein möchte; Liste und Ladeanzeige möchten wenig, das Blatt fiel
      // zusammen (wie beim Sitzplan-Blatt, 3538dc0). Deshalb eine Größe wie bei den übrigen Blättern.
      #if os(macOS)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 420, idealHeight: 560)
      #endif
  }
}

/// Hält das Modell über Neuzeichnen hinweg (`@State`), angelegt aus der Umgebung.
private struct OneDrivePickerHost: View {
  let storage: any MaterialStorage
  let onPick: (MaterialReference) -> Void

  @State private var model: OneDrivePickerModel
  @State private var stack: [OneDriveFolder]
  @State private var consentMissing = false
  @State private var holder = AnchorHolder()
  @Environment(\.dismiss) private var dismiss

  init(
    storage: any MaterialStorage, kinds: Set<MaterialFileKind>?, startPath: String,
    onPick: @escaping (MaterialReference) -> Void
  ) {
    self.storage = storage
    self.onPick = onPick
    _model = State(initialValue: OneDrivePickerModel(storage: storage, kinds: kinds))
    _stack = State(initialValue: OneDriveFolder.stack(to: startPath))
  }

  var body: some View {
    // Swift-Hinweis: `NavigationStack(path:)` mit vorbelegtem Stapel öffnet direkt im Unterordner; „Zurück“ führt
    // trotzdem Ordner für Ordner bis zur Wurzel.
    NavigationStack(path: $stack) {
      folderList(.root)
        .searchable(text: $model.query, prompt: Text("oneDrivePicker.search"))
        .task(id: model.query) { await model.search() }
        .navigationDestination(for: OneDriveFolder.self) { folder in folderList(folder) }
    }
    .background(AnchorReader(holder: holder).frame(width: 0, height: 0))
    .task { consentMissing = await storage.directWriteConsentMissing() }
  }

  private func folderList(_ folder: OneDriveFolder) -> some View {
    OneDriveFolderList(
      folder: folder, model: model, consentMissing: consentMissing, onAllow: allow, onPick: pick,
      onCancel: { dismiss() })
  }

  private func pick(_ entry: OneDriveEntry) {
    guard let reference = entry.directReference else { return }
    onPick(reference)
    dismiss()
  }

  private func allow() {
    guard let anchor = holder.anchor else { return }
    Task {
      if await storage.requestDirectWriteAccess(anchor: anchor) { consentMissing = false }
    }
  }
}

/// Inhalt eines Ordners oder – an der Wurzel mit Suchtext – die Treffer der Suche.
private struct OneDriveFolderList: View {
  let folder: OneDriveFolder
  let model: OneDrivePickerModel
  let consentMissing: Bool
  let onAllow: () -> Void
  let onPick: (OneDriveEntry) -> Void
  let onCancel: () -> Void
  @Environment(\.themeStyle) private var style

  private var isSearching: Bool { folder == .root && !model.query.trimmingCharacters(in: .whitespaces).isEmpty }

  var body: some View {
    content(isSearching ? (model.searchResult ?? .loading) : model.state(of: folder))
      .navigationTitle(folder.name.map { Text(verbatim: $0) } ?? Text("oneDrivePicker.title"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("oneDrivePicker.cancel", action: onCancel)
        }
      }
      .task { await model.load(folder) }
  }

  @ViewBuilder private func content(_ state: OneDrivePickerState) -> some View {
    switch state {
    case .loading:
      ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
    case .entries(let entries):
      List {
        Section {
          ForEach(entries) { entry in row(entry) }
        }
        if consentMissing {
          Section {
            Button("oneDrivePicker.consent.allow", action: onAllow)
          } footer: {
            Text("oneDrivePicker.consent.detail")
          }
        }
      }
    case .empty:
      if isSearching {
        ContentUnavailableView.search(text: model.query)
      } else {
        ContentUnavailableView(
          "oneDrivePicker.empty", systemImage: "folder",
          description: model.kinds == nil
            ? Text("oneDrivePicker.empty.detail") : Text("oneDrivePicker.empty.filtered"))
      }
    case .notFound:
      ContentUnavailableView(
        "oneDrivePicker.notFound", systemImage: "questionmark.folder",
        description: Text("oneDrivePicker.notFound.detail"))
    case .offline:
      ContentUnavailableView {
        Label("oneDrivePicker.offline", systemImage: "wifi.slash")
      } description: {
        Text("oneDrivePicker.offline.detail")
      } actions: {
        Button("oneDrivePicker.retry") { Task { await retry() } }
      }
    case .signInRequired:
      ContentUnavailableView(
        "oneDrivePicker.signIn", systemImage: "person.crop.circle.badge.exclamationmark",
        description: Text("oneDrivePicker.signIn.detail"))
    case .failed:
      ContentUnavailableView {
        Label("oneDrivePicker.failed", systemImage: "exclamationmark.icloud")
      } description: {
        Text("oneDrivePicker.failed.detail")
      } actions: {
        Button("oneDrivePicker.retry") { Task { await retry() } }
      }
    }
  }

  @ViewBuilder private func row(_ entry: OneDriveEntry) -> some View {
    if entry.isFolder {
      NavigationLink(value: folder.child(entry.name)) {
        Label(entry.name, systemImage: "folder")
      }
    } else {
      Button {
        onPick(entry)
      } label: {
        Label {
          VStack(alignment: .leading, spacing: 2) {
            Text(entry.name)
            // In der Suche fehlt der Ordner als Zusammenhang: er steht klein darunter.
            if isSearching, let reference = entry.directReference {
              let path = DirectOneDrive.folderPath(of: reference)
              Text(path.isEmpty ? String(localized: "oneDrivePicker.title") : path)
                // Kein Grau als Rangmittel (UI-6, UI-28.7): Textfarbe und Meta-Stufe der Skala.
                .scaledFont(.listMeta)
                .foregroundStyle(style.text)
            }
          }
        } icon: {
          Image(systemName: Self.symbol(for: entry.fileKind))
        }
      }
      .foregroundStyle(.primary)
      .frame(minHeight: DayViewLayout.rowHeight)
    }
  }

  private func retry() async {
    if isSearching {
      await model.search()
    } else {
      await model.load(folder, force: true)
    }
  }

  private static func symbol(for kind: MaterialFileKind) -> String {
    switch kind {
    case .pdf: "doc.richtext"
    case .image: "photo"
    case .presentation: "rectangle.on.rectangle"
    case .document: "doc.text"
    case .spreadsheet: "tablecells"
    case .other: "doc"
    }
  }
}
