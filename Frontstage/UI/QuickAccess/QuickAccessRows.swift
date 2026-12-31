import FrontstageCore
import Foundation

/// Was eine Zeile der Befehlspalette tut (Schnellzugriff am Mac, FR-23.4).
enum QuickAccessAction: Hashable {
  /// Stunde, Tafel oder Material in „Heute“.
  case open(QuickAccessRequest)
  case show(AppSection)
  case stopWork
  case pauseWork
  case resumeWork
  case startWork(WorkActivity)
  /// Setzt „Arbeitszeit starten“ ins Suchfeld; darunter stehen dann die Tätigkeiten.
  case chooseWork
  case classScreen
}

/// Eine Zeile der Befehlspalette.
struct QuickAccessRow: Identifiable, Hashable {
  /// Eindeutig über alle Gruppen: Dasselbe Material kann bei der laufenden Stunde und unter „Angeheftet“ stehen.
  let id: String
  let title: String
  var subtitle: String?
  let systemImage: String
  let action: QuickAccessAction
  /// Material hinter der Zeile, für Anheften und „In die laufende Stunde legen“.
  var material: QuickAccessMaterial?
  /// Tastenkürzel, das ohne Palette dasselbe tut („⌘4“).
  var shortcut: String?
}

struct QuickAccessRowGroup: Identifiable, Hashable {
  let id: String
  let title: String
  let rows: [QuickAccessRow]
}

/// Baut die Zeilen der Befehlspalette aus dem Modell des Schnellzugriffs. Plattformneutral, damit die Tests im
/// App-Testziel laufen; gezeigt wird die Palette nur am Mac.
@MainActor enum QuickAccessRows {
  /// So viel Material der laufenden Stunde steht oben.
  static let focusMaterialLimit = 4

  /// Stand der Handgriffe außerhalb des Modells.
  struct Commands {
    var running: WorkActivity?
    /// Tätigkeit der pausierten Erfassung (FR-20.13).
    var paused: WorkActivity?
    var startable: [WorkActivity] = []
    /// Ein Bildschirm ist verbunden; ohne ihn fehlt die Zeile.
    var hasSecondScreen = false
  }

  static func groups(model: QuickAccessModel, query: String, commands: Commands) -> [QuickAccessRowGroup] {
    let groups = model.isSearching ? hits(model, query: query, commands: commands) : start(model, commands: commands)
    return groups.filter { !$0.rows.isEmpty }
  }

  // MARK: Startseite

  private static func start(_ model: QuickAccessModel, commands: Commands) -> [QuickAccessRowGroup] {
    // Was schon bei der laufenden Stunde steht, braucht unter „Zuletzt geöffnet“ keine zweite Zeile.
    let shown = Set(model.focus?.row.materials.prefix(focusMaterialLimit).map(\.id) ?? [])
    var groups: [QuickAccessRowGroup] = []
    if let focus = model.focus { groups.append(focusGroup(focus, model: model)) }
    groups.append(materials("pinned", String(localized: "quickAccess.pinned"), model.pinned))
    groups.append(
      materials("recent", String(localized: "quickAccess.recent"), model.recent.filter { !shown.contains($0.id) }))
    groups.append(commandGroup(startCommands(commands)))
    groups.append(lessons("classes", String(localized: "quickAccess.classes"), model.classes))
    return groups
  }

  /// Laufende oder nächste Stunde. Das erste Material steht zuoberst und ist vorgewählt: ⌘K und ↩ öffnen es.
  private static func focusGroup(_ focus: QuickAccessFocus, model: QuickAccessModel) -> QuickAccessRowGroup {
    let lesson = focus.row.lesson
    let key = lesson.key
    let name = "\(key.schoolClass.normalized) \(key.subject.display)"
    let title: String
    if case .running(let minutes, _)? = focus.moment {
      title = String(localized: "quickAccess.palette.now \(name) \(minutes)")
    } else {
      let when = "\(model.dayText(key.date)), \(QuickAccessModel.periodText(lesson))"
      title = String(localized: "quickAccess.palette.next \(name) \(when)")
    }
    var rows = focus.row.materials.prefix(focusMaterialLimit).map { row in
      let material = QuickAccessMaterial(
        item: row.item, key: key, subtitle: MaterialTile.fileTypeLabel(row.item.reference))
      return self.row(material, group: "focus")
    }
    rows.append(
      QuickAccessRow(
        id: "focus.board", title: String(localized: "board.title"), systemImage: "pencil.and.scribble",
        action: .open(.board(key))))
    rows.append(
      QuickAccessRow(
        id: "focus.lesson", title: String(localized: "quickAccess.showLesson"),
        subtitle: focus.row.info.topic ?? focus.row.planHint?.plannedTopic,
        systemImage: AppSection.dayView.systemImage, action: .open(.lesson(key))))
    return QuickAccessRowGroup(id: "focus", title: title, rows: rows)
  }

  private static func startCommands(_ commands: Commands) -> [QuickAccessRow] {
    var rows: [QuickAccessRow] = []
    if let running = commands.running {
      rows += [pauseRow(running), stopRow(running)]
    } else if let paused = commands.paused {
      rows += [resumeRow(paused), stopRow(paused)]
    } else if !commands.startable.isEmpty {
      rows.append(
        QuickAccessRow(
          id: "command.choose", title: String(localized: "quickAccess.workTime.start"),
          systemImage: AppSection.workTime.systemImage, action: .chooseWork))
    }
    if commands.hasSecondScreen { rows.append(classScreenRow) }
    return rows
  }

  // MARK: Treffer

  private static func hits(_ model: QuickAccessModel, query: String, commands: Commands) -> [QuickAccessRowGroup] {
    let sections = model.results.sections.map { section in
      QuickAccessRow(
        id: "section.\(section.rawValue)", title: section.title, systemImage: section.systemImage,
        action: .show(section), shortcut: shortcut(section))
    }
    return [
      materials("materials", String(localized: "quickAccess.results.materials"), model.results.materials),
      lessons("lessons", String(localized: "quickAccess.results.lessons"), model.results.lessons),
      QuickAccessRowGroup(id: "sections", title: String(localized: "quickAccess.results.sections"), rows: sections),
      commandGroup(commandHits(query, commands: commands)),
    ]
  }

  /// Handgriffe nach derselben Treffer-Regel wie alles andere; „Arbeitszeit starten“ findet alle Tätigkeiten.
  private static func commandHits(_ query: String, commands: Commands) -> [QuickAccessRow] {
    var rows: [QuickAccessRow] = []
    if let running = commands.running {
      rows += [pauseRow(running), stopRow(running)]
    } else if let paused = commands.paused {
      rows += [resumeRow(paused), stopRow(paused)]
    }
    rows += commands.startable.filter { $0 != commands.running }.map { activity in
      QuickAccessRow(
        id: "command.start.\(activity.rawValue)", title: activity.titleText,
        subtitle: String(localized: "quickAccess.workTime.start"), systemImage: activity.systemImage,
        action: .startWork(activity))
    }
    if commands.hasSecondScreen { rows.append(classScreenRow) }
    let entries = rows.map { QuickAccessEntry(id: $0.id, title: $0.title, subtitle: $0.subtitle ?? "") }
    let ids = QuickAccessSearch.matches(for: query, in: entries, limit: rows.count)
    return ids.compactMap { id in rows.first { $0.id == id } }
  }

  // MARK: Bausteine

  /// „⌘1“ bis „⌘6“ wie im Menü „Darstellung“ (UI-26.1).
  private static func shortcut(_ section: AppSection) -> String? {
    AppSection.allCases.firstIndex(of: section).map { "⌘\($0 + 1)" }
  }

  private static func pauseRow(_ activity: WorkActivity) -> QuickAccessRow {
    QuickAccessRow(
      id: "command.pause", title: String(localized: "quickAccess.workTime.pause"), subtitle: activity.titleText,
      systemImage: "pause.circle", action: .pauseWork)
  }

  private static func resumeRow(_ activity: WorkActivity) -> QuickAccessRow {
    QuickAccessRow(
      id: "command.resume", title: String(localized: "quickAccess.workTime.resume"), subtitle: activity.titleText,
      systemImage: "play.circle", action: .resumeWork)
  }

  private static func stopRow(_ activity: WorkActivity) -> QuickAccessRow {
    QuickAccessRow(
      id: "command.stop", title: String(localized: "quickAccess.workTime.stop"), subtitle: activity.titleText,
      systemImage: "stop.circle", action: .stopWork)
  }

  private static var classScreenRow: QuickAccessRow {
    QuickAccessRow(
      id: "command.classScreen", title: String(localized: "quickAccess.classScreen"),
      systemImage: SecondScreenContent.classScreen.symbolName, action: .classScreen)
  }

  private static func commandGroup(_ rows: [QuickAccessRow]) -> QuickAccessRowGroup {
    QuickAccessRowGroup(id: "commands", title: String(localized: "quickAccess.actions"), rows: rows)
  }

  private static func materials(_ id: String, _ title: String, _ items: [QuickAccessMaterial]) -> QuickAccessRowGroup {
    QuickAccessRowGroup(id: id, title: title, rows: items.map { row($0, group: id) })
  }

  private static func row(_ material: QuickAccessMaterial, group: String) -> QuickAccessRow {
    QuickAccessRow(
      id: "\(group).\(material.id.uuidString)", title: material.title, subtitle: material.subtitle,
      systemImage: material.item.reference.fileKind.symbolName,
      action: .open(.material(linkID: material.id, key: material.key)), material: material)
  }

  private static func lessons(_ id: String, _ title: String, _ items: [QuickAccessLesson]) -> QuickAccessRowGroup {
    QuickAccessRowGroup(
      id: id, title: title,
      rows: items.enumerated().map { index, item in
        // Die Stelle statt der Stunde: Der Schlüssel einer Stunde hat keine kurze Textform.
        QuickAccessRow(
          id: "\(id).\(index)", title: item.title, subtitle: item.subtitle,
          systemImage: AppSection.dayView.systemImage, action: .open(.lesson(item.lesson.key)))
      })
  }


  // MARK: Treffer zeigen

  /// Stück eines Titels; `isMatch` zeigt die Palette fett.
  struct TitlePart: Equatable {
    let text: String
    let isMatch: Bool
  }

  /// `title`, zerlegt an den Wortanfängen, die zur Eingabe passen („**8b** · **Eng**lisch“), nach der Regel der Suche.
  static func titleParts(_ title: String, query: String) -> [TitlePart] {
    let wanted = HelpText.words(query)
    var result: [TitlePart] = []
    var rest = title[...]
    while let first = rest.first {
      // Swift-Hinweis: `prefix(while:)` nimmt das nächste Wort bzw. die Zeichen dazwischen, ohne zu kopieren.
      let isWord = first.isLetter || first.isNumber
      let part = rest.prefix(while: { ($0.isLetter || $0.isNumber) == isWord })
      rest = rest[part.endIndex...]
      let hits = isWord ? wanted.filter { HelpText.fold(String(part)).hasPrefix($0) } : []
      guard let hit = hits.max(by: { $0.count < $1.count }) else {
        result.append(TitlePart(text: String(part), isMatch: false))
        continue
      }
      // Die Faltung kann Zeichen verlängern („ß“ wird „ss“): so viele Zeichen, bis die Eingabe gedeckt ist.
      var length = 1
      while length < part.count && !HelpText.fold(String(part.prefix(length))).hasPrefix(hit) { length += 1 }
      result.append(TitlePart(text: String(part.prefix(length)), isMatch: true))
      let tail = String(part.dropFirst(length))
      if !tail.isEmpty { result.append(TitlePart(text: tail, isMatch: false)) }
    }
    return result
  }

  // MARK: Auswahl

  /// Die gewählte Zeile; ohne gültige Wahl die erste, damit ↩ immer etwas Sichtbares auslöst.
  static func selection(_ id: String?, in groups: [QuickAccessRowGroup]) -> QuickAccessRow? {
    let rows = groups.flatMap(\.rows)
    return rows.first { $0.id == id } ?? rows.first
  }

  /// Die Zeile `steps` weiter, über Gruppen hinweg; am Anfang und am Ende bleibt die Wahl stehen.
  static func selection(_ id: String?, movedBy steps: Int, in groups: [QuickAccessRowGroup]) -> QuickAccessRow? {
    let rows = groups.flatMap(\.rows)
    guard !rows.isEmpty else { return nil }
    let current = rows.firstIndex { $0.id == id } ?? 0
    return rows[min(max(current + steps, 0), rows.count - 1)]
  }
}
