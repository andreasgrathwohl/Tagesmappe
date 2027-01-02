#if DEBUG
  import FrontstageCore
  import Foundation
  import OSLog
  #if os(iOS)
    import UIKit
  #else
    import AppKit
  #endif

  /// Startargumente nur für den Debug-Bau, gedacht für die Bildschirmfotos im CI-Lauf (Design-Runden).
  ///
  /// - `-FrontstageDemoData YES`: flüchtiger Speicher (nie echte Daten, keine CloudKit-Spiegelung) mit einer
  ///   erfundenen Woche: Klassen 8b und 9c, Zeitraster, Material, Jahresplan, Arbeitszeit, dazu für die 8b eine
  ///   Klassenliste mit zwölf erfundenen Anzeigenamen und der Sitzplan „Sitzplan“ (Bereich „Sitzpläne“, UI-31).
  ///   „Heute“ ist dann der erste Werktag ab heute um 10:10 Uhr (Stunde 3), damit die Tagesansicht immer eine
  ///   laufende Stunde zeigt.
  /// - `-FrontstageForceLandscape YES`: iPad dreht in die Querlage (`simctl` kann nicht drehen).
  /// - `-FrontstageInitialSection <Bereich>`: siehe `RootView` (alle Bereiche von `AppSection`).
  /// - `-FrontstagePhoneTab today|report|setup`: Bereich am iPhone (`PhoneRootView`), am iPad für die UI-Tests ebenso. „Jetzt“ ist dann 15:10 Uhr, die
  ///   vierte Stunde fehlt und ein Korrekturstapel ist angelegt, damit Rückblick und Stapel etwas zeigen.
  /// - `-FrontstageReportEnd YES`: Die Auswertung der Arbeitszeit steht am Ende der Seite, damit auch die unteren
  ///   Diagramme auf ein Foto kommen.
  /// - `-FrontstageOpenStage YES`: Mac öffnet „Heute“ gleich mit der Stundenbühne der laufenden (sonst der ersten)
  ///   Stunde statt der Übersicht (UI-29.2), nur für die Bildschirmfotos.
  /// - `-FrontstageQuickAccess start|<Suchtext>`: Mac öffnet den Schnellzugriff, mit Suchtext gleich die Treffer (UI-40).
  /// - `-FrontstageClock running|paused`: Die Uhr der Arbeitszeit läuft nach einer Pause oder steht in einer (UI-44).
  /// - `-FrontstageVideo viewer|editor|pdf`: legt an die Physikstunde der 9c ein erzeugtes Video mit zwei Ausschnitten und
  ///   öffnet es beim Start, mit `editor` gleich das Blatt „Ausschnitte“ (UI-46), mit `pdf` stattdessen ein erzeugtes PDF.
  /// - `-FrontstageYouTube consent`: legt an die Physikstunde der 9c einen YouTube-Link und öffnet ihn beim Start; zu sehen
  ///   ist die Frage nach der Erlaubnis (FR-26). Platzhalter statt Schlüssel, vor „Erlauben“ geht nichts ins Netz.
  /// - `-FrontstageUsage ask|preview|on`: Nutzungsdaten eingeschaltet, obwohl nicht freigeschaltet (ADR-0029): mit der
  ///   Frage, mit „Das wird gesendet“ oder nur mit dem Schalter. Eigener Speicher, sendet nie.
  /// - `-FrontstageEncryption notice|intro|code|confirm|on|missing`: Verschlüsselung (UI-47): Hinweis auf „Heute“, das Blatt
  ///   unter „Einrichten“ bis zum genannten Schritt, eingeschaltet oder ohne Schlüssel. Der Code ist erfunden.
  /// - `-FrontstageDark YES`: Mac startet im dunklen Erscheinungsbild.
  /// - `-FrontstageOpenClass YES`: „Sitzpläne“ öffnet gleich die Seite der ersten Klasse mit Sitzplan (UI-38).
  /// - `-FrontstageInkSaveWaiting YES`: „Heute“ zeigt unten die Zeile „Striche warten“ (ADR-0026), die sonst eine
  ///   Präsentation in OneDrive braucht.
  /// - `-FrontstageFakeSecondScreen YES`: iPad und Mac tun so, als sei ein Bildschirm mit eigenem Bild verbunden
  ///   (`SecondScreenState.displayConnected`, 16:9) – für die Bildschirmfotos der Regieansicht, ohne Beamer.
  /// - `-FrontstageUnlocked YES`: Klassenbildschirm, Tafel und Timer gelten als freigeschaltet, sonst zeigen die Fotos nur
  ///   die gesperrte Form. Ausgewertet von `ClassroomServices`.
  /// - `-FrontstagePurchaseOffer YES`: öffnet das Kaufangebot mit Beispielpreisen (Bildschirmfotos, App-Prüfung).
  /// - `-FrontstageOpenBoard YES`: öffnet beim Start die Tafel der laufenden Stunde.
  /// - `-FrontstageMaterialList YES`: klappt in der Regieansicht die Materialliste auf (UI-52).
  /// - `-FrontstageLandscapeCanvas YES`: zeichnet die App verkleinert im Querformat (`DebugLandscapeCanvas`).
  /// - `-FrontstageShowcase YES`: Beispielschule für Website und Werbung statt der einfachen Woche (`DebugShowcase`).
  /// - `-FrontstageUITestSeed` (ohne Wert): für die UI-Rauchtests (`FrontstageUITests`). Wirkt wie
  ///   `-FrontstageDemoData YES` (flüchtiger Speicher, erfundene Woche, fester Tag und feste Uhrzeit), aber statt
  ///   der zwölf Namen und des Sitzplans die Klassenliste 8b mit drei erfundenen Namen und ohne Sitzplan, dazu der
  ///   Datenschutz-Hinweis der Klassenliste als gesehen. Kurz-Tipps
  ///   bleiben aus (`FrontstageApp`), damit keine Tipp-Blase über einem Knopf liegt, den der Test antippt.
  ///
  /// Swift-Hinweis: Startargumente der Form `-Schlüssel Wert` landen in der Argument-Domäne von
  /// `UserDefaults`; `bool(forKey:)` liest „YES“ als `true`.
  enum DebugLaunch {
    private static let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "DebugLaunch")

    static var demoData: Bool { UserDefaults.standard.bool(forKey: "FrontstageDemoData") || uiTestSeed }

    /// UI-Rauchtests (`-FrontstageUITestSeed`). Swift-Hinweis: Ein Argument ohne Wert landet nicht verlässlich in der
    /// Argument-Domäne von `UserDefaults`, deshalb hier der Blick in die rohe Argumentliste.
    static var uiTestSeed: Bool { ProcessInfo.processInfo.arguments.contains("-FrontstageUITestSeed") }

    /// Kaufangebot mit Beispielpreisen öffnen; ausgewertet von `UnlockRefresh` und `PurchaseOfferView`.
    static var purchaseOffer: Bool { UserDefaults.standard.bool(forKey: "FrontstagePurchaseOffer") }

    /// Stundenbühne beim Start öffnen (`-FrontstageOpenStage YES`); ausgewertet von der Mac-Übersicht.
    static var openStage: Bool { UserDefaults.standard.bool(forKey: "FrontstageOpenStage") }

    /// Schnellzugriff beim Start öffnen; `nil` ohne Startargument, leer für die Startseite.
    static var quickAccessText: String? {
      UserDefaults.standard.string(forKey: "FrontstageQuickAccess").map { $0 == "start" ? "" : $0 }
    }

    enum UsageMode: String { case ask, preview, on }

    /// Nutzungsdaten für Bildschirmfotos (`-FrontstageUsage`); ausgewertet von `UsageRecorder` und `UsageTracking`.
    static var usage: UsageMode? {
      UserDefaults.standard.string(forKey: "FrontstageUsage").flatMap(UsageMode.init(rawValue:))
    }

    enum EncryptionMode: String { case notice, intro, code, confirm, on, missing }

    static var encryption: EncryptionMode? {
      UserDefaults.standard.string(forKey: "FrontstageEncryption").flatMap(EncryptionMode.init(rawValue:))
    }

    static let encryptionSecret = RecoverySecret(bytes: Data((0..<16).map { UInt8($0 * 13 + 7) }))!

    enum VideoMode: String { case viewer, editor, pdf }

    /// Beispielvideo öffnen (`-FrontstageVideo`); ausgewertet von `RootView`, `QuickAccessPaletteHost` und `VideoViewer`.
    static var video: VideoMode? {
      UserDefaults.standard.string(forKey: "FrontstageVideo").flatMap(VideoMode.init(rawValue:))
    }

    enum YouTubeMode: String { case consent }

    /// Frage vor dem ersten YouTube-Video (`-FrontstageYouTube`); ausgewertet von `YouTubeAccess`.
    static var youTube: YouTubeMode? {
      UserDefaults.standard.string(forKey: "FrontstageYouTube").flatMap(YouTubeMode.init(rawValue:))
    }

    /// Wunsch, der das Beispielvideo öffnet; gesetzt beim Anlegen der Beispieldaten.
    @MainActor private(set) static var videoRequest: QuickAccessRequest?

    /// Das Beispielvideo gilt als auf dem Gerät vorhanden.
    static func isDemoVideo(_ reference: MaterialReference) -> Bool { video != nil && reference.fileKind == .video }

    private static let demoDocumentName = "Arbeitsblatt Linsen.pdf"

    /// Ebenso das Beispiel-PDF (`-FrontstageVideo pdf`).
    static func isDemoDocument(_ reference: MaterialReference) -> Bool {
      video == .pdf && reference.displayName == demoDocumentName
    }

    static func demoDocumentFile() throws -> URL {
      let url = FileManager.default.temporaryDirectory.appending(path: "frontstage-demo-\(UUID().uuidString).pdf")
      try DebugDocument.write(to: url)
      return url
    }

    /// Schritte bis zum Beispielvideo auf der Standardausgabe; `ci.yml` zeigt sie neben dem Bildschirmfoto.
    static func traceVideo(_ step: String) {
      guard video != nil else { return }
      FileHandle.standardError.write(Data("Video-Foto: \(step)\n".utf8))
    }

    /// Datei des Beispielvideos; entsteht beim ersten Öffnen.
    @MainActor static func demoVideoFile(for reference: MaterialReference) async throws -> ScopedFile {
      let folder = FileManager.default.temporaryDirectory
      let url = folder.appending(path: "frontstage-demo-\(UUID().uuidString).mp4")
      // Klein und mit zwei Bildern je Sekunde: Der Simulator kodiert in Software; 400 Bilder in 640 × 360 dauerten auf den
      // Intel-Rechnern 65 s (Lauf 52833809292).
      try await DebugVideo.write(
        to: url, seconds: 40, framesPerSecond: 2, size: CGSize(width: 480, height: 270))
      return ScopedFile(url: url, reference: reference, grantURL: folder)
    }

    /// Klassenseite in „Sitzpläne“ öffnen (`-FrontstageOpenClass YES`); ausgewertet von `ClassListView`.
    static var openClass: Bool { UserDefaults.standard.bool(forKey: "FrontstageOpenClass") }

    /// Dort das Ende der Tabelle zeigen (`-FrontstageClassTable YES`, UI-60); ausgewertet von `StudentListView`.
    static var showsClassTable: Bool { UserDefaults.standard.bool(forKey: "FrontstageClassTable") }

    #if os(iOS)
      static var phoneTab: PhoneTab? {
        UserDefaults.standard.string(forKey: "FrontstagePhoneTab").flatMap(PhoneTab.init(rawValue:))
      }
    #endif

    /// Fotos vom iPhone (`-FrontstagePhoneTab`): Nachmittag mit Lücken statt laufender Stunde.
    static var showsPhone: Bool { UserDefaults.standard.string(forKey: "FrontstagePhoneTab") != nil }

    /// Auswertung am Ende der Seite öffnen (`-FrontstageReportEnd YES`); ausgewertet von `WorkTimeView`.
    static var showsReportEnd: Bool { UserDefaults.standard.bool(forKey: "FrontstageReportEnd") }

    /// Wartendes Speichern vortäuschen (`-FrontstageInkSaveWaiting YES`); ausgewertet von `InkSaveStatusView`.
    static var showsInkSaveWaiting: Bool { UserDefaults.standard.bool(forKey: "FrontstageInkSaveWaiting") }

    /// Materialliste der Regieansicht aufklappen (`-FrontstageMaterialList YES`); ausgewertet von `ControlRoomView`.
    static var showsMaterialList: Bool { UserDefaults.standard.bool(forKey: "FrontstageMaterialList") }

    /// Zweitbildschirm vortäuschen (`-FrontstageFakeSecondScreen YES`); siehe `applyOnAppear()`.
    static var fakeSecondScreen: Bool { UserDefaults.standard.bool(forKey: "FrontstageFakeSecondScreen") }

    /// Erster Werktag ab dem Kalendertag von jetzt (Sa/So → Montag).
    static var demoDay: CalendarDay {
      if DebugShowcase.isOn { return DebugShowcase.day }
      var day = CalendarDay(Date(), calendar: .current)
      while day.weekday == .saturday || day.weekday == .sunday { day = day.adding(days: 1) }
      return day
    }

    /// Fester „Jetzt“-Zeitpunkt: `demoDay` um 10:10 Uhr, mitten in Stunde 3; fürs iPhone 15:10 Uhr.
    static var demoNow: Date {
      let day = demoDay
      let parts = DateComponents(
        year: day.year, month: day.month, day: day.day,
        hour: DebugShowcase.isOn ? DebugShowcase.hour : showsPhone ? 15 : 10, minute: 10)
      return Calendar.current.date(from: parts) ?? Date()
    }

    /// Täuscht auf Wunsch einen Zweitbildschirm vor (iPad und Mac) und dreht das iPad in die Querlage.
    @MainActor static func applyOnAppear() {
      #if os(macOS)
        // `-FrontstageDark YES`: Die Umstellung des Systems erreicht die gestartete App am CI-Rechner nicht.
        if UserDefaults.standard.bool(forKey: "FrontstageDark") { NSApplication.shared.appearance = NSAppearance(named: .darkAqua) }
        DebugShowcase.renderWindowIfRequested()
      #endif
      if fakeSecondScreen { SecondScreenState.shared.displayConnected(aspectRatio: 16.0 / 9.0) }
      DebugShowcase.startLesson()
      #if os(iOS)
        if let videoRequest {
          Task {
            // Beispielschule: erst freischalten und die Tagesansicht aufbauen lassen, sonst blieb das Foto im
            // Übergang zur Regieansicht hängen (Lauf 53155014213).
            if DebugShowcase.isOn {
              for _ in 0..<100 where !ClassroomServices.shared.unlock.isUnlocked {
                try? await Task.sleep(for: .milliseconds(50))
              }
              try? await Task.sleep(for: .seconds(4))
            }
            QuickAccessRouter.shared.open(videoRequest)
          }
        }
        if UserDefaults.standard.bool(forKey: "FrontstageOpenBoard") {
          Task {
            // Erst freigeschaltet öffnet die Tafel im Bild der Regieansicht; vorher käme das Vollbild mit dem Angebot.
            for _ in 0..<100 where !ClassroomServices.shared.unlock.isUnlocked {
              try? await Task.sleep(for: .milliseconds(50))
            }
            QuickAccessRouter.shared.open(
              .board(
                LessonKey(date: demoDay, schoolClass: SchoolClass("9c"), subject: Subject("Mathematik"), ordinal: 1)))
          }
        }
        guard UserDefaults.standard.bool(forKey: "FrontstageForceLandscape") else { return }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { error in
          logger.error("Querlage nicht möglich: \(LogSafeError.describe(error), privacy: .public)")
        }
      #endif
    }

    /// Legt die erfundene Woche an. Fehler werden nur protokolliert: Fotos mit halben Daten sind besser als keine.
    @MainActor static func seed(_ store: DataStore) {
      if DebugShowcase.isOn {
        do {
          try DebugShowcase.seed(store)
          // Store-Bilder vom iPhone: Korrekturstapel und laufende Erfassung wie in den übrigen iPhone-Fotos.
          if showsPhone { try seedGradingStack(store) }
          if let clock = UserDefaults.standard.string(forKey: "FrontstageClock") {
            try seedClock(store, isPaused: clock == "paused")
          }
        } catch {
          logger.error("Werbedaten unvollständig: \(LogSafeError.describe(error), privacy: .public)")
        }
        videoRequest = DebugShowcase.openRequest
        return
      }
      do {
        try seedTimetable(store)
        try seedMaterials(store)
        if video != nil { try seedVideo(store) }
        if youTube != nil { try seedYouTube(store) }
        try seedCoursePlans(store)
        try seedWorkTime(store)
        if showsPhone { try seedGradingStack(store) }
        if let clock = UserDefaults.standard.string(forKey: "FrontstageClock") {
          try seedClock(store, isPaused: clock == "paused")
        }
      } catch {
        logger.error("Beispieldaten unvollständig: \(LogSafeError.describe(error), privacy: .public)")
      }
      do {
        // Die UI-Rauchtests behalten ihre eigene, kleinere Klassenliste: Sie legen selbst einen Sitzplan an.
        if uiTestSeed {
          try seedClassList(store)
        } else {
          try seedSeatingPlan(store)
        }
      } catch {
        // Nur der Fehler, nie Namen (ADR-0021).
        logger.error("Klassenliste unvollständig: \(LogSafeError.describe(error), privacy: .public)")
      }
    }

    /// Klassenliste 8b mit zwölf erfundenen Anzeigenamen und dem Sitzplan „Sitzplan“ als aktuellem (nur
    /// `-FrontstageDemoData YES`, nicht die UI-Rauchtests): Sonst zeigten die Bildschirmfotos des Bereichs „Sitzpläne“
    /// (UI-31) nur leere Klassen. Die Namen sind offensichtlich erfunden (Datenhygiene, ADR-0021).
    @MainActor private static func seedSeatingPlan(_ store: DataStore) throws {
      let startYear = try store.currentStartYear(today: demoDay)
      let classYear = ClassYear(schoolClass: SchoolClass("8b"), startYear: startYear)
      let names = [
        "Mira K.", "Juri S.", "Tilda B.", "Enno R.", "Nele T.", "Kai W.", "Milo F.", "Ronja H.", "Bela M.",
        "Smilla D.", "Piet L.", "Jorin A.",
      ]
      // Einige ohne Angabe: So zeigen die Fotos der Tabelle alle drei Fälle.
      let genders: [Gender?] = [
        .female, .male, .female, .male, .female, nil, .male, .female, .male, .female, .male, nil,
      ]
      var students: [Student] = []
      for (index, name) in names.enumerated() {
        let student = Student(displayName: name, gender: genders[index], position: index)
        try store.saveStudent(student, classYear: classYear, displayClass: "8b")
        students.append(student)
      }
      // Drei Reihen aus je drei Doppeltischen mit Gängen (18 Plätze); die zwölf Personen von vorne links an.
      guard let layout = SeatingLayout(text: "xx.xx.xx/xx.xx.xx/xx.xx.xx") else { return }
      let seats = Dictionary(uniqueKeysWithValues: zip(layout.seats, students.map(\.id)))
      let now = Date()
      try store.saveSeatingPlan(
        SeatingPlan(
          name: "Sitzplan", layout: layout, arrangement: SeatingArrangement(seats: seats), activatedAt: now,
          updatedAt: now),
        classYear: classYear)
    }

    /// Klassenliste 8b mit drei erfundenen Namen (nur UI-Rauchtests); der Datenschutz-Hinweis gilt als gesehen,
    /// damit kein Blatt den Weg zum Sitzplan versperrt.
    @MainActor private static func seedClassList(_ store: DataStore) throws {
      // Swift-Hinweis: `register(defaults:)` gilt nur für diesen Start und wird nicht gespeichert.
      UserDefaults.standard.register(defaults: [ClassListModel.privacyNoticeKey: true])
      let startYear = try store.currentStartYear(today: demoDay)
      let classYear = ClassYear(schoolClass: SchoolClass("8b"), startYear: startYear)
      for (index, name) in ["Max M.", "Tom B.", "Lea K."].enumerated() {
        try store.saveStudent(
          Student(displayName: name, position: index), classYear: classYear, displayClass: "8b")
      }
    }

    private static func time(_ hour: Int, _ minute: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: minute) }

    @MainActor private static func seedTimetable(_ store: DataStore) throws {
      try store.setBellSchedule(
        BellSchedule(periods: [
          1: time(8, 0)...time(8, 45), 2: time(8, 50)...time(9, 35), 3: time(9, 55)...time(10, 40),
          4: time(10, 45)...time(11, 30), 5: time(11, 45)...time(12, 30), 6: time(12, 35)...time(13, 20),
        ]))
      let lessons: [(period: Int, schoolClass: String, subject: String)] = [
        (1, "8b", "Mathematik"), (2, "8b", "Deutsch"), (3, "9c", "Mathematik"),
        (4, "9c", "Physik"), (5, "8b", "Englisch"), (6, "9c", "Deutsch"),
      ]
      for weekday in Weekday.allCases where weekday.rawValue <= 5 {
        for lesson in lessons where !(showsPhone && lesson.period == 4) {
          try store.addEntry(
            TimetableEntry(
              weekday: weekday, period: lesson.period, schoolClass: SchoolClass(lesson.schoolClass),
              subject: Subject(lesson.subject)))
        }
      }
      // Schuljahr um heute herum (Schuljahrsbeginn 1. August).
      let today = demoDay
      let startYear = today.month >= 8 ? today.year : today.year - 1
      try store.saveSchoolYear(
        SchoolYear(
          firstDay: CalendarDay(year: startYear, month: 8, day: 1),
          secondTermStart: CalendarDay(year: startYear + 1, month: 2, day: 1),
          lastDay: CalendarDay(year: startYear + 1, month: 7, day: 31)))
    }

    @MainActor private static func seedMaterials(_ store: DataStore) throws {
      // Reihenfolge fest (Array statt Wörterbuch), damit die Fotos von Lauf zu Lauf gleich aussehen.
      let plan: [(schoolClass: String, subject: String, files: [String])] = [
        ("8b", "Mathematik", ["AB Bruchrechnen.pdf", "Folien Bruchrechnen.pptx", "Lösung AB Bruchrechnen.pdf"]),
        ("9c", "Mathematik", ["AB Quadratische Funktionen.pdf", "Tafelbild Parabel.png", "Übungen Scheitelform.docx"]),
        ("9c", "Physik", ["Versuchsprotokoll Optik.pdf"]),
        ("8b", "Deutsch", ["Kurzgeschichte Lesetext.pdf"]),
        ("8b", "Englisch", ["Vocabulary Unit 4.pdf"]),
      ]
      let day = demoDay
      for offset in 0..<5 {
        let date = day.adding(days: offset)
        guard date.weekday.rawValue <= 5 else { continue }
        for (index, item) in plan.enumerated() {
          // Heute alles, an den Folgetagen jedes zweite Fach: wirkt wie eine echte Woche.
          guard offset == 0 || (offset + index) % 2 == 0 else { continue }
          let key = LessonKey(
            date: date, schoolClass: SchoolClass(item.schoolClass), subject: Subject(item.subject), ordinal: 1)
          for file in item.files {
            let ext = file.split(separator: ".").last.map(String.init) ?? ""
            try store.assign(
              MaterialReference(
                folderGrantName: "Demo", relativePath: "Demo/\(file)", displayName: file,
                fileKind: MaterialFileKind(fileExtension: ext)),
              to: key)
          }
        }
      }
    }

    /// Zwei Ausschnitte: „Messung“ ist mit drei Sekunden so kurz, dass der UI-Test ihr Ende abwarten kann.
    @MainActor private static func seedVideo(_ store: DataStore) throws {
      let key = LessonKey(date: demoDay, schoolClass: SchoolClass("9c"), subject: Subject("Physik"), ordinal: 1)
      if video == .pdf {
        let link = try store.assign(
          MaterialReference(
            folderGrantName: "Demo", relativePath: "Demo/\(demoDocumentName)", displayName: demoDocumentName,
            fileKind: .pdf), to: key)
        videoRequest = .material(linkID: link.id, key: key)
        return
      }
      let name = "Versuch Lichtbrechung.mp4"
      let link = try store.assign(
        MaterialReference(
          folderGrantName: "Demo", relativePath: "Demo/\(name)", displayName: name, fileKind: .video), to: key)
      try store.setVideoClips(
        [VideoClip(title: "Aufbau", start: 5, end: 12), VideoClip(title: "Messung", start: 20, end: 23)],
        forLinkID: link.id)
      videoRequest = .material(linkID: link.id, key: key)
    }

    /// Link mit erfundener Kennung.
    @MainActor private static func seedYouTube(_ store: DataStore) throws {
      guard let url = URL(string: "https://youtu.be/abcdefghijk") else { return }
      let key = LessonKey(date: demoDay, schoolClass: SchoolClass("9c"), subject: Subject("Physik"), ordinal: 1)
      let link = try store.addWebLink(WebLink(url: url, title: "Versuch Lichtbrechung"), to: key)
      videoRequest = .material(linkID: link.id, key: key)
    }

    @MainActor private static func seedCoursePlans(_ store: DataStore) throws {
      let monday = demoDay.mondayOfWeek
      let startYear = (try store.schoolYears().first?.startYear) ?? monday.year
      let plans: [(grade: Int, subject: String, topics: [String])] = [
        (
          8, "Mathematik",
          [
            "Brüche erweitern und kürzen", "Brüche addieren", "Brüche multiplizieren", "Dezimalbrüche",
            "Prozentrechnung", "Klassenarbeit",
          ]
        ),
        (
          9, "Mathematik",
          [
            "Quadratische Funktionen", "Scheitelform", "Nullstellen", "Quadratische Gleichungen", "Wiederholung",
            "Klassenarbeit",
          ]
        ),
      ]
      for plan in plans {
        guard let grade = GradeLevel(plan.grade) else { continue }
        let planID = try store.createCoursePlan(
          CoursePlanKey(subject: Subject(plan.subject), gradeLevel: grade, startYear: startYear))
        for (index, topic) in plan.topics.enumerated() {
          try store.savePlanWeek(
            PlanWeek(
              id: UUID(), monday: monday.adding(days: 7 * index), position: index, topic: topic, notes: nil,
              updatedAt: Date()),
            planID: planID)
        }
      }
    }

    /// Ein halbfertiger Stapel mit 70 Minuten Korrektur vom Vortag (nur Bildschirmfotos vom iPhone). Stapel liegen in
    /// `UserDefaults`, nicht im flüchtigen Speicher; deshalb zuerst leeren.
    @MainActor private static func seedGradingStack(_ store: DataStore) throws {
      let stacks = GradingStackStore.shared
      for stack in stacks.stacks { stacks.remove(id: stack.id) }
      let start = demoNow.addingTimeInterval(-22 * 3600)
      let entry = WorkTimeEntry(
        start: start, end: start.addingTimeInterval(70 * 60), activity: .grading, schoolClassText: "8b",
        origin: .timer, createdAt: start)
      try store.saveWorkTimeEntry(entry)
      let stack = stacks.add(schoolClassText: "8b", total: 28, at: start)
      stacks.attach(entryID: entry.id, to: stack.id)
      for _ in 0..<7 { stacks.markDone(id: stack.id) }
    }

    /// Korrektur in zwei Teilen: 45 Minuten, 15 Minuten Pause, dann laufend oder wieder pausiert. Die Dauer rechnet die Karte mit
    /// der echten Uhr, ob eine Pause noch gilt mit `demoNow`; daher zwei Bezugszeiten.
    @MainActor private static func seedClock(_ store: DataStore, isPaused: Bool) throws {
      let base = isPaused ? demoNow : Date()
      func at(_ minutes: Double) -> Date { base.addingTimeInterval(-minutes * 60) }
      _ = try store.startWork(.grading, schoolClassText: "8b", subjectText: "Mathematik", at: at(90))
      try store.pauseWork(at: at(45))
      _ = try store.startWork(.grading, schoolClassText: "8b", subjectText: "Mathematik", at: at(30))
      if isPaused { try store.pauseWork(at: at(12)) }
    }

    @MainActor private static func seedWorkTime(_ store: DataStore) throws {
      // Tage zurück, Beginn (Stunde), Dauer in Minuten.
      let items: [(WorkActivity, String?, String?, Int, Int, Int)] = [
        (.preparation, "8b", "Mathematik", 1, 14, 90), (.grading, "9c", "Mathematik", 2, 15, 75),
        (.meetings, nil, nil, 3, 14, 60), (.preparation, "9c", "Physik", 4, 16, 45),
      ]
      let base = demoNow
      for item in items {
        let day = base.addingTimeInterval(-Double(item.3) * 86_400)
        let start = Calendar.current.date(bySettingHour: item.4, minute: 0, second: 0, of: day) ?? day
        try store.saveWorkTimeEntry(
          WorkTimeEntry(
            start: start, end: start.addingTimeInterval(Double(item.5) * 60), activity: item.0,
            schoolClassText: item.1, subjectText: item.2, origin: .manual, createdAt: Date()))
      }
    }
  }
#endif
