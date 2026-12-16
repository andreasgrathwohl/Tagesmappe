import FrontstageCore
import SwiftUI

/// Ruhige Hinweiszeile des OneDrive-Teils im Materialregal statt einer Fehlermeldung (UI-29.3, Review Focus 5):
/// abgemeldet oder offline. Der Ordnerteil des Regals arbeitet davon unberührt weiter. Plattformneutral, damit der
/// Test im Testziel (iPad-Simulator) läuft.
enum MaterialShelfNotice: Equatable {
  case signedOut
  case offline

  /// `nil`, wenn der Zustand kein Hinweis ist (Liste, Laden, leer, Fehler mit „Erneut versuchen“).
  init?(_ state: OneDrivePickerState) {
    switch state {
    case .signInRequired: self = .signedOut
    case .offline: self = .offline
    case .loading, .entries, .empty, .notFound, .failed: return nil
    }
  }
}

#if os(macOS)
  /// Materialregal rechts neben dem Wochenraster (UI-29.3, FR-4.3): Glas, 280 pt breit. Oben die Quelle als Menü
  /// (jede Ordnerfreigabe, „OneDrive“ nur bei Anmeldung bei Microsoft), darunter die Dateien mit Symbol und Name.
  /// Jede Datei lässt sich auf eine Karte ziehen (`MaterialDrop`) oder ohne Ziehen über ihr Kontextmenü „Zuordnen zu“
  /// einer Stunde der angezeigten Woche zuordnen (Tastatur, VoiceOver); unten der Tipp für Dateien aus dem Finder.
  /// Unterordner einer Freigabe öffnen sich wie die Ordner von OneDrive (`MaterialShelfListing`).
  ///
  /// Ordnerdateien werden als URL gezogen und beim Ablegen wie aus dem Finder geprüft
  /// (`LessonActions.assign(fileURLs:to:)`), OneDrive-Einträge als fertiger Verweis (`assign(references:to:)`).
  struct MaterialShelfView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.themeStyle) private var style
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.showSetup) private var showSetup
    /// Swift-Hinweis: Ein optionaler `@Environment(Typ.self)` liefert `nil` statt abzustürzen, wenn kein Objekt
    /// eingesetzt ist (etwa in einer Vorschau); so auch in `MaterialTile`.
    @Environment(StorageService.self) private var storageService: StorageService?

    @State private var source: Source?
    @State private var files: [URL] = []
    /// Unterordner der gerade gezeigten Ebene einer Freigabe.
    @State private var folders: [String] = []
    /// Geöffnete Unterordner der Freigabe, von ihrer Wurzel aus.
    @State private var folderPath: [String] = []
    @State private var listingFailed = false
    /// Modell des OneDrive-Teils; angelegt beim ersten Wechsel auf „OneDrive“.
    @State private var oneDrive: OneDrivePickerModel?
    /// Geöffnete OneDrive-Unterordner, von der Wurzel aus.
    @State private var oneDriveStack: [OneDriveFolder] = []
    /// Verwendung je Ort (`locationKey`) in den Stunden um die angezeigte Woche (UI-29.3).
    @State private var usage: [String: [LessonKey]] = [:]
    /// Zählt Rückkehr in die App; Teil der Aufgaben-Kennung, damit der Ordner neu gelesen wird.
    @State private var activations = 0

    /// Montag der angezeigten Woche; die Verwendung gilt für diese Woche ± `usageWeeks` Wochen.
    let weekStart: CalendarDay
    /// Stattfindende Stunden der angezeigten Woche: Ziele im Kontextmenü „Zuordnen zu“.
    let assignTargets: [Lesson]
    /// Zuordnen wie beim Ablegen auf einer Karte (`MaterialDrop.assign`).
    let actions: LessonActions
    /// Hinweis nach gescheitertem Zuordnen (z. B. Datei außerhalb der Freigaben), wie beim Ablegen.
    let onNotice: (PreparationNotice) -> Void
    private static let usageWeeks = 4

    /// Auslöser des Neu-Lesens (Swift-Hinweis: `task(id:)` startet bei jeder Änderung des Werts neu).
    private struct Refresh: Hashable {
      let source: Source?
      let folderPath: [String]
      let weekStart: CalendarDay
      let revision: Int
      let activations: Int
    }

    /// Breite des Regals (UI-29.3).
    static let width: CGFloat = 280
    /// Eckenradius des Glases, wie die Bühne (UI-29.2).
    private static let radius: CGFloat = 20

    /// Gewählte Quelle des Regals.
    private enum Source: Hashable {
      case grant(UUID)
      case oneDrive
    }

    // Swift-Hinweis: Private `@State`-Felder machen den erzeugten Initialisierer privat; deshalb ein eigener.
    init(
      weekStart: CalendarDay, assignTargets: [Lesson], actions: LessonActions,
      onNotice: @escaping (PreparationNotice) -> Void
    ) {
      self.weekStart = weekStart
      self.assignTargets = assignTargets
      self.actions = actions
      self.onNotice = onNotice
    }

    private var storage: any MaterialStorage { environment.storage }

    /// Gewählte Quelle, sonst die erste verfügbare (erste Freigabe, sonst OneDrive bei Anmeldung).
    private var effectiveSource: Source? {
      if let source, isAvailable(source) { return source }
      if let first = storage.grants.first { return .grant(first.id) }
      return storage.isMicrosoftSignedIn ? .oneDrive : nil
    }

    private func isAvailable(_ source: Source) -> Bool {
      switch source {
      case .grant(let id): storage.grants.contains { $0.id == id }
      case .oneDrive: storage.isMicrosoftSignedIn
      }
    }

    var body: some View {
      let current = effectiveSource
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 4) {
          header(current)
          pathLine(current)
        }
        .padding(12)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 2) {
            content(current)
          }
          .padding(8)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        Divider()
        Label {
          Text("shelf.tip")
        } icon: {
          Image(systemName: "hand.point.up.left")
        }
        .scaledFont(.listMeta)
        .foregroundStyle(style.text.opacity(0.7))
        .padding(12)
      }
      .frame(width: Self.width)
      .frame(maxHeight: .infinity)
      // Swift-Hinweis: `glassEffect(_:in:)` legt Liquid Glass in der Form hinter den Inhalt (wie der Zeitstrahl).
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
      // Swift-Hinweis: `task(id:)` startet neu, sobald sich die Quelle ändert, und bricht die alte Aufgabe ab.
      .task(id: current) { selectSource(current) }
      // Ordner und Verwendung neu lesen: bei Quelle, Woche, Datenänderung (Zuordnen ändert die Verwendung) und
      // Rückkehr in die App (Ordnerinhalt kann sich geändert haben).
      .task(id: Refresh(source: current, folderPath: folderPath, weekStart: weekStart, revision: environment.store.revision, activations: activations)) {
        refresh(current)
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { activations += 1 }
      }
    }

    // MARK: Kopf

    private func header(_ current: Source?) -> some View {
      HStack(spacing: 8) {
        Text("shelf.title")
          .scaledFont(.listTitle, weight: .semibold)
          .foregroundStyle(style.text)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        if !storage.grants.isEmpty || storage.isMicrosoftSignedIn {
          Menu {
            ForEach(storage.grants) { grant in
              Button(grant.name) { source = .grant(grant.id) }
            }
            if storage.isMicrosoftSignedIn {
              Button("shelf.source.oneDrive") { source = .oneDrive }
            }
          } label: {
            sourceTitle(current)
          }
          .fixedSize()
        }
      }
    }

    /// Quelle als Pfad (UI-29.3): Freigabename bzw. „OneDrive › Ordner › Unterordner“, in der Mitte gekürzt (UI-15).
    @ViewBuilder private func pathLine(_ current: Source?) -> some View {
      if let current {
        Text(verbatim: pathText(current))
          .scaledFont(.listMeta)
          .foregroundStyle(style.text.opacity(0.7))
          .lineLimit(1)
          .truncationMode(.middle)
          .help(pathText(current))
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }

    private func pathText(_ current: Source) -> String {
      switch current {
      case .grant(let id):
        MaterialShelfPath.text(root: storage.grants.first { $0.id == id }?.name ?? "", folders: folderPath)
      case .oneDrive:
        MaterialShelfPath.text(
          root: String(localized: "shelf.source.oneDrive"), folders: oneDriveStack.compactMap(\.name))
      }
    }

    @ViewBuilder private func sourceTitle(_ current: Source?) -> some View {
      switch current {
      case .grant(let id):
        Text(verbatim: storage.grants.first { $0.id == id }?.name ?? "")
      case .oneDrive:
        Text("shelf.source.oneDrive")
      case nil:
        EmptyView()
      }
    }

    // MARK: Inhalt

    @ViewBuilder private func content(_ current: Source?) -> some View {
      switch current {
      case .grant:
        folderContent
      case .oneDrive:
        oneDriveContent
      case nil:
        // Keine Freigabe und nicht angemeldet: der Weg zu OneDrive als ruhige Zeile.
        notice(Text("shelf.oneDrive.signedOut"), systemImage: "person.crop.circle")
        Button { showSetup() } label: {
          Label("shelf.setupHint", systemImage: "folder.badge.plus")
            .scaledFont(.listMeta)
        }
        .buttonStyle(.plain)
        .foregroundStyle(style.text)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
      }
    }

    @ViewBuilder private var folderContent: some View {
      // Zurück aus einem Unterordner, wie bei OneDrive; auch nach einem Lesefehler (Ordner inzwischen weg).
      if let name = folderPath.last {
        Button {
          folderPath.removeLast()
        } label: {
          Label(name, systemImage: "chevron.left")
            .scaledFont(.listMeta, weight: .semibold)
        }
        .buttonStyle(.plain)
        .foregroundStyle(style.text)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
      }
      if listingFailed {
        notice(Text("shelf.folderUnavailable"), systemImage: "exclamationmark.triangle")
      } else if files.isEmpty && folders.isEmpty {
        notice(Text("oneDrivePicker.empty"), systemImage: "folder")
      } else {
        ForEach(folders, id: \.self) { name in
          Button {
            folderPath.append(name)
          } label: {
            row(name: name, symbol: "folder", disclosure: true)
          }
          .buttonStyle(.plain)
        }
        ForEach(files, id: \.self) { url in
          let kind = MaterialFileKind(fileExtension: url.pathExtension)
          row(name: url.lastPathComponent, symbol: Self.symbol(for: kind), usage: usageText(forFile: url))
            // Swift-Hinweis: `.draggable` macht die Zeile zur Quelle eines Ziehvorgangs; der Wert wird erst beim
            // Ziehen erzeugt. Ablegen auf einer Karte: `dropDestination(for: MaterialDrop.self)` im Wochenraster.
            .draggable(MaterialDrop.file(url))
            .contextMenu { assignMenu(MaterialDrop.file(url)) }
        }
      }
    }

    /// Zuordnen ohne Ziehen (HIG „Drag and drop“: eine zweite Möglichkeit anbieten): ein Untermenü mit den
    /// stattfindenden Stunden der angezeigten Woche. Ordnet wie das Ablegen auf einer Karte zu.
    ///
    /// Swift-Hinweis: Ein `Menu` innerhalb von `contextMenu` erscheint als Untermenü.
    @ViewBuilder private func assignMenu(_ drop: MaterialDrop) -> some View {
      Menu("dayView.assign") {
        if assignTargets.isEmpty {
          Text("preparation.noLessons")
        }
        ForEach(assignTargets, id: \.key) { lesson in
          Button {
            assign(drop, to: lesson.key)
          } label: {
            Text(
              "dayView.assign.lesson \(PreparationFormat.shortDate(lesson.key.date)) \(lesson.period) \(lesson.key.schoolClass.normalized) \(lesson.key.subject.display)"
            )
          }
        }
      }
    }

    /// Ordnet wie das Ablegen auf einer Karte zu; neu gelesen wird über `store.revision`.
    private func assign(_ drop: MaterialDrop, to key: LessonKey) {
      Task {
        if let notice = await MaterialDrop.assign([drop], to: key, actions: actions) { onNotice(notice) }
      }
    }

    @ViewBuilder private var oneDriveContent: some View {
      if let oneDrive {
        let folder = oneDriveStack.last ?? .root
        VStack(alignment: .leading, spacing: 2) {
          if let name = folder.name {
            Button {
              oneDriveStack.removeLast()
            } label: {
              Label(name, systemImage: "chevron.left")
                .scaledFont(.listMeta, weight: .semibold)
            }
            .buttonStyle(.plain)
            .foregroundStyle(style.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
          }
          oneDriveState(oneDrive.state(of: folder), model: oneDrive, folder: folder)
        }
        .task(id: folder) { await oneDrive.load(folder) }
      }
    }

    @ViewBuilder private func oneDriveState(
      _ state: OneDrivePickerState, model: OneDrivePickerModel, folder: OneDriveFolder
    ) -> some View {
      if let shelfNotice = MaterialShelfNotice(state) {
        switch shelfNotice {
        case .signedOut: notice(Text("shelf.oneDrive.signedOut"), systemImage: "person.crop.circle")
        case .offline: notice(Text("shelf.offline"), systemImage: "wifi.slash")
        }
      } else {
        switch state {
        case .loading:
          ProgressView()
            .controlSize(.small)
            .frame(maxWidth: .infinity, minHeight: 60)
        case .entries(let entries):
          ForEach(entries) { entry in
            oneDriveRow(entry, folder: folder)
          }
        case .empty, .notFound:
          notice(Text("oneDrivePicker.empty"), systemImage: "folder")
        case .failed, .offline, .signInRequired:
          VStack(alignment: .leading, spacing: 6) {
            notice(Text("oneDrivePicker.failed"), systemImage: "exclamationmark.icloud")
            Button("oneDrivePicker.retry") { Task { await model.load(folder, force: true) } }
              .padding(.horizontal, 8)
          }
        }
      }
    }

    @ViewBuilder private func oneDriveRow(_ entry: OneDriveEntry, folder: OneDriveFolder) -> some View {
      if entry.isFolder {
        Button {
          oneDriveStack.append(folder.child(entry.name))
        } label: {
          row(name: entry.name, symbol: "folder", disclosure: true)
        }
        .buttonStyle(.plain)
      } else if let reference = entry.directReference {
        row(name: entry.name, symbol: Self.symbol(for: entry.fileKind), usage: usageText(for: reference))
          .draggable(MaterialDrop.reference(reference))
          .contextMenu { assignMenu(MaterialDrop.reference(reference)) }
      }
    }

    // MARK: Bausteine

    private func row(name: String, symbol: String, disclosure: Bool = false, usage: Text? = nil) -> some View {
      HStack(spacing: 8) {
        Image(systemName: symbol)
          .frame(width: 20)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text(verbatim: name)
            .lineLimit(1)
            .truncationMode(.middle)
          // Zweite Zeile „in 8b Mathe, 9c Englisch“; nichts, wenn die Datei unbenutzt ist.
          if let usage {
            usage
              .foregroundStyle(style.text.opacity(0.6))
              .lineLimit(1)
              .truncationMode(.tail)
          }
        }
        Spacer(minLength: 0)
        if disclosure {
          Image(systemName: "chevron.right")
            .foregroundStyle(style.text.opacity(0.5))
            .accessibilityHidden(true)
        }
      }
      .scaledFont(.listMeta)
      .foregroundStyle(style.text)
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
      // Ganzer Name als Tooltip: In der schmalen Spalte wird er in der Mitte gekürzt.
      .help(name)
      // VoiceOver liest Name und Verwendung („in 8b Mathe“) zusammen.
      .accessibilityElement(children: .combine)
    }

    private func notice(_ text: Text, systemImage: String) -> some View {
      Label {
        text
      } icon: {
        Image(systemName: systemImage)
      }
      .scaledFont(.listMeta)
      .foregroundStyle(style.text.opacity(0.8))
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Laden

    /// Bei Quellenwechsel: OneDrive-Modell anlegen, Ordnerstapel zurücksetzen.
    private func selectSource(_ current: Source?) {
      folderPath = []
      if current == .oneDrive {
        if oneDrive == nil {
          oneDrive = OneDrivePickerModel(storage: storage, kinds: nil)
        }
        oneDriveStack = []
      }
    }

    /// Liest die gewählte Quelle: Ordner sofort (die geöffnete Ebene), OneDrive über sein Modell (lädt in
    /// `oneDriveContent`); dazu einmal je Lauf die Verwendung der Dateien.
    private func refresh(_ current: Source?) {
      switch current {
      case .grant(let id):
        guard let grant = storage.grants.first(where: { $0.id == id }) else {
          files = []
          folders = []
          listingFailed = true
          break
        }
        do {
          let listing = try MaterialShelfListing.read(grant: grant, folders: folderPath)
          files = listing.files
          folders = listing.folders
          listingFailed = false
        } catch {
          files = []
          folders = []
          listingFailed = true
        }
      case .oneDrive:
        break
      case nil:
        files = []
        folders = []
      }
      loadUsage()
    }

    /// Zuordnungen von Woche − 4 bis Woche + 4 → `locationKey → Stunden`. Ein Lesefehler lässt die Zeilen ohne
    /// Verwendung, das Regal bleibt benutzbar.
    private func loadUsage() {
      let from = weekStart.adding(days: -7 * Self.usageWeeks)
      let through = weekStart.adding(days: 7 * Self.usageWeeks + 6)
      let records = (try? environment.store.materialLinkItems(from: from, through: through)) ?? []
      usage = MaterialUsage.make(
        links: records.compactMap { record in
          guard let key = record.lessonKey else { return nil }
          return (key: key, reference: record.reference)
        })
    }

    private func usageText(forFile url: URL) -> Text? {
      storageService?.reference(forPickedFile: url).flatMap(usageText(for:))
    }

    private func usageText(for reference: MaterialReference) -> Text? {
      guard let summary = MaterialUsage.summary(usage[reference.locationKey] ?? []) else { return nil }
      let names = summary.names.joined(separator: ", ")
      return summary.more > 0 ? Text("shelf.usage.more \(names) \(summary.more)") : Text("shelf.usage \(names)")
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
#endif
