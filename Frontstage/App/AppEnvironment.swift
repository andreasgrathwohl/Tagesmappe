import FrontstageCore
import Foundation
import Observation

/// Abhängigkeitsbündel der Oberfläche. Entsteht je Datenort in `ScopedAppContent`, weil es einen
/// `DataStore` hält; die View-Modelle bekommen es im `init`.
///
/// Swift-Hinweis: `@Observable` beobachtet die veränderlichen Eigenschaften (`viewerAvailable`,
/// `penNotes`); die `let`-Eigenschaften ändern sich nie und brauchen keine Beobachtung.
@MainActor @Observable final class AppEnvironment {
  let store: any PreparationStore
  let storage: any MaterialStorage
  /// Setzt Teilplan 06; `false` (Vorgabe): PDF und Bild werden wie jedes Material übergeben.
  var viewerAvailable: Bool = false
  /// Der Bau hat einen Schlüssel für YouTube (FR-26); `false`: YouTube-Links öffnen im Browser. Setzt `ScopedAppContent`.
  var youTubeAvailable = false
  /// Setzt Teilplan 06; Vorgabe `NoPenNoteFileRelocation()`.
  var penNotes: any PenNoteFileRelocating = NoPenNoteFileRelocation()
  /// Notiz-Dateien neben dem Material, auch neben direkt gewähltem aus OneDrive (ADR-0022). Setzt `ScopedAppContent`.
  @ObservationIgnored var penNoteFiles: (any PenNoteFileAccessing)?
  /// Direktes Speichern neuer Striche in die Präsentation (ADR-0026); `nil` in Tests und ohne OneDrive.
  @ObservationIgnored var inkAutoSaver: InkAutoSaver?
  /// Geschlossene Anzeigen, die im Hintergrund noch schreiben.
  let viewerClosings = ViewerClosings()
  let today: @MainActor () -> CalendarDay
  /// Aktueller Datenort (Teilplan 08) – für den Hinweis beim Abmelden von Microsoft.
  let dataLocation: @MainActor () -> DataLocation
  /// Aktueller Zeitpunkt – für „Jetzt“ und die automatische Auswahl der Tagesansicht (UI-3, UI-12);
  /// in Tests festgesetzt.
  let now: @MainActor () -> Date

  init(
    store: any PreparationStore, storage: any MaterialStorage,
    today: @escaping @MainActor () -> CalendarDay,
    dataLocation: @escaping @MainActor () -> DataLocation = { .iCloud },
    now: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.store = store
    self.storage = storage
    self.today = today
    self.dataLocation = dataLocation
    self.now = now
  }
}

extension AppEnvironment {
  /// Die App spielt dieses Material als Video ab: Datei, Adresse oder mit Schlüssel YouTube.
  func playsVideo(_ item: MaterialLinkItem) -> Bool {
    item.reference.fileKind == .video && (item.webLink?.kind != .youTube || youTubeAvailable)
  }

  /// Laufende, sonst nächste stattfindende Unterrichtsstunde (UI-35); `nil` ohne Stundenplan oder bei einem Lesefehler.
  func currentOrNextLesson() -> Lesson? {
    guard let timetable = try? store.timetable(), let periods = try? store.nonTeachingPeriods(),
      let changes = try? store.scheduleChanges()
    else { return nil }
    return UpcomingLessons.currentOrNext(
      from: today(), now: TimeOfDay(now(), calendar: .current), timetable: timetable, nonTeachingPeriods: periods,
      changes: changes)
  }

  /// Material der Stunden des eingestellten Zeitraums (FR-3.8); leer ohne Stundenplan oder bei einem Lesefehler.
  func upcomingMaterial() -> [MaterialReference] {
    guard let timetable = try? store.timetable() else { return [] }
    return storage.material(
      for: PrefetchPlanner.lessonKeys(
        today: today(), timetable: timetable, nonTeachingPeriods: (try? store.nonTeachingPeriods()) ?? [],
        changes: (try? store.scheduleChanges()) ?? [], horizon: storage.preloadHorizon))
  }
}
