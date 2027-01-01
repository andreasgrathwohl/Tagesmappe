#if DEBUG
  import CoreGraphics
  import CoreText
  import Foundation
  import FrontstageCore
  import PencilKit
  import SwiftUI

  /// Beispielschule für Website, App Store und Werbung (`-FrontstageShowcase YES` zusammen mit
  /// `-FrontstageDemoData YES`): eine glaubwürdige Woche einer Lehrkraft für Mathematik und Physik. Klassen, Material
  /// und Namen sind erfunden. Alles Material gilt als auf dem Gerät, Kurz-Tipps bleiben aus.
  ///
  /// Der Tag ist fest, damit Bilder aus verschiedenen Läufen zusammenpassen: Dienstag, 17. November 2026, 10:10 Uhr;
  /// für die Arbeitszeit Freitag derselben Woche, 16:10 Uhr, damit die Auswertung eine volle Woche zeigt.
  @MainActor enum DebugShowcase {
    nonisolated static var isOn: Bool { UserDefaults.standard.bool(forKey: "FrontstageShowcase") }

    nonisolated private static var showsWorkTime: Bool {
      UserDefaults.standard.string(forKey: "FrontstageInitialSection") == "workTime"
    }

    nonisolated static var day: CalendarDay { CalendarDay(year: 2026, month: 11, day: showsWorkTime ? 20 : 17) }
    nonisolated static var hour: Int { showsWorkTime ? 16 : 10 }

    /// Zeitpunkt für Ansichten, die sonst die echte Uhr lesen (Klassenbildschirm, laufende Stunde).
    nonisolated static func clock(_ date: Date) -> Date { isOn ? DebugLaunch.demoNow : date }

    /// Nur das Bild des Zweitbildschirms zeigen (`-FrontstageSmartboard YES`, mit `-FrontstageFakeSecondScreen YES`).
    nonisolated static var showsSmartboard: Bool { UserDefaults.standard.bool(forKey: "FrontstageSmartboard") }

    // MARK: Daten

    private static let lessons: [(day: Int, period: Int, schoolClass: String, subject: String)] = [
      (1, 1, "8b", "Mathematik"), (1, 2, "9c", "Mathematik"), (1, 3, "7a", "Physik"), (1, 5, "6c", "Mathematik"),
      (2, 1, "7a", "Physik"), (2, 2, "8b", "Mathematik"), (2, 3, "9c", "Mathematik"), (2, 5, "6c", "Mathematik"),
      (2, 6, "9c", "Physik"),
      (3, 2, "9c", "Physik"), (3, 3, "8b", "Mathematik"), (3, 4, "6c", "Mathematik"), (3, 5, "9c", "Mathematik"),
      (4, 1, "9c", "Mathematik"), (4, 3, "8b", "Mathematik"), (4, 4, "7a", "Physik"), (4, 6, "6c", "Mathematik"),
      (5, 1, "8b", "Physik"), (5, 2, "9c", "Mathematik"), (5, 3, "6c", "Mathematik"), (5, 4, "8b", "Mathematik"),
    ]

    private struct Topic {
      var title: String
      var prepare: String
      var homework: String
      var files: [String]
    }

    private static let topics: [String: Topic] = [
      "9c Mathematik": Topic(
        title: "Scheitelpunkt ablesen", prepare: "Heft, Geodreieck, Bleistift", homework: "Buch S. 48, Nr. 3 und 4",
        files: ["Arbeitsblatt Scheitelpunkt.pdf", "Parabeln im Alltag.pptx", "Aufgaben Scheitelform.docx"]),
      "8b Mathematik": Topic(
        title: "Lineare Gleichungen lösen", prepare: "Heft, Lineal", homework: "Arbeitsblatt zu Ende rechnen",
        files: ["Arbeitsblatt Gleichungen.pdf", "Einstieg Waage.pptx"]),
      "6c Mathematik": Topic(
        title: "Brüche addieren", prepare: "Heft, Buntstifte", homework: "Buch S. 31, Nr. 5",
        files: ["Bruchstreifen.pdf", "Arbeitsblatt Brüche.pdf"]),
      "7a Physik": Topic(
        title: "Licht wird gebrochen", prepare: "Hefter, Lineal", homework: "Versuchsskizze beschriften",
        files: ["Versuchsblatt Lichtbrechung.pdf", "Aufbau Versuch.png"]),
      "9c Physik": Topic(
        title: "Das ohmsche Gesetz", prepare: "Hefter, Taschenrechner", homework: "Messwerte auswerten",
        files: ["Messprotokoll Widerstand.pdf"]),
      "8b Physik": Topic(
        title: "Dichte bestimmen", prepare: "Hefter, Taschenrechner", homework: "Tabelle ergänzen",
        files: ["Versuchsblatt Dichte.pdf"]),
    ]

    private static func key(_ date: CalendarDay, _ schoolClass: String, _ subject: String) -> LessonKey {
      LessonKey(date: date, schoolClass: SchoolClass(schoolClass), subject: Subject(subject), ordinal: 1)
    }

    /// Die laufende Stunde der Bilder: 9c Mathematik am Dienstag.
    static var currentKey: LessonKey { key(CalendarDay(year: 2026, month: 11, day: 17), "9c", "Mathematik") }

    static func seed(_ store: DataStore) throws {
      try seedTimetable(store)
      try seedLessons(store)
      try seedBoard(store)
      try seedCoursePlans(store)
      try seedWorkTime(store)
      try seedSeatingPlan(store)
    }

    private static func seedTimetable(_ store: DataStore) throws {
      func time(_ hour: Int, _ minute: Int) -> TimeOfDay { TimeOfDay(hour: hour, minute: minute) }
      try store.setBellSchedule(
        BellSchedule(periods: [
          1: time(7, 50)...time(8, 35), 2: time(8, 40)...time(9, 25), 3: time(9, 45)...time(10, 30),
          4: time(10, 35)...time(11, 20), 5: time(11, 35)...time(12, 20), 6: time(12, 25)...time(13, 10),
        ]))
      for lesson in lessons {
        guard let weekday = Weekday(rawValue: lesson.day) else { continue }
        try store.addEntry(
          TimetableEntry(
            weekday: weekday, period: lesson.period, schoolClass: SchoolClass(lesson.schoolClass),
            subject: Subject(lesson.subject)))
      }
      try store.saveSchoolYear(
        SchoolYear(
          firstDay: CalendarDay(year: 2026, month: 9, day: 14),
          secondTermStart: CalendarDay(year: 2027, month: 2, day: 1),
          lastDay: CalendarDay(year: 2027, month: 7, day: 28)))
      let free: [(CalendarDay, CalendarDay, String)] = [
        (CalendarDay(year: 2026, month: 10, day: 26), CalendarDay(year: 2026, month: 10, day: 30), "Herbstferien"),
        (CalendarDay(year: 2026, month: 12, day: 23), CalendarDay(year: 2027, month: 1, day: 8), "Weihnachtsferien"),
        (CalendarDay(year: 2027, month: 2, day: 8), CalendarDay(year: 2027, month: 2, day: 12), "Winterferien"),
      ]
      for (from, to, title) in free {
        try store.addNonTeachingPeriod(NonTeachingPeriod(from: from, to: to, title: title, origin: .manual))
      }
      _ = try store.addSubstituteLesson(
        date: CalendarDay(year: 2026, month: 11, day: 17), period: 4, schoolClass: SchoolClass("7a"),
        subject: Subject("Mathematik"))
    }

    private static func seedLessons(_ store: DataStore) throws {
      let monday = CalendarDay(year: 2026, month: 11, day: 16)
      for lesson in lessons {
        guard let topic = topics["\(lesson.schoolClass) \(lesson.subject)"] else { continue }
        let key = key(monday.adding(days: lesson.day - 1), lesson.schoolClass, lesson.subject)
        try store.setLessonInfo(
          LessonInfo(topic: topic.title, toPrepare: topic.prepare, homework: topic.homework), for: key)
        // Am Freitag fehlt noch Material: So sieht eine Woche am Dienstag wirklich aus.
        guard lesson.day < 5 || lesson.period == 2 else { continue }
        for file in topic.files {
          let ext = file.split(separator: ".").last.map(String.init) ?? ""
          let link = try store.assign(
            MaterialReference(
              folderGrantName: "Demo", relativePath: "Demo/\(file)", displayName: file,
              fileKind: MaterialFileKind(fileExtension: ext)), to: key)
          guard key == currentKey, file == worksheetName else { continue }
          worksheetRequest = .material(linkID: link.id, key: key)
          try store.savePenNote(
            for: link, pageIndex: 0, drawingData: drawing(DebugShowcaseInk.sheet).dataRepresentation(),
            pageWidth: 595, pageHeight: 842)
        }
      }
    }

    private static func seedBoard(_ store: DataStore) throws {
      let page = try store.addBoardPage(for: currentKey, background: .grid)
      try store.saveBoardPageDrawing(page, drawingData: drawing(DebugShowcaseInk.board).dataRepresentation())
    }

    private static func seedCoursePlans(_ store: DataStore) throws {
      let plans: [(grade: Int, subject: String, topics: [String])] = [
        (
          9, "Mathematik",
          [
            "Wiederholung: Terme", "Wurzeln", "Rechnen mit Wurzeln", "Reelle Zahlen", "Wurzelgleichungen",
            "Übung und Klassenarbeit", "Normalparabel", "Parabel verschieben", "Scheitelpunkt ablesen",
            "Scheitelform und Normalform", "Nullstellen", "Quadratische Gleichungen", "Lösungsformel",
            "Übung und Klassenarbeit", "Anwendungen im Alltag", "Ähnlichkeit", "Strahlensätze", "Strahlensätze üben",
            "Satz des Pythagoras", "Pythagoras im Raum", "Übung und Klassenarbeit", "Kreis und Kreisteile", "Zylinder",
          ]
        ),
        (
          8, "Mathematik",
          [
            "Terme vereinfachen", "Klammern auflösen", "Binomische Formeln", "Binomische Formeln üben",
            "Übung und Klassenarbeit", "Gleichungen aufstellen", "Lineare Gleichungen", "Lineare Gleichungen lösen",
            "Lineare Gleichungen lösen", "Textaufgaben", "Lineare Funktionen",
          ]
        ),
        (
          6, "Mathematik",
          ["Teilbarkeit", "Brüche darstellen", "Brüche erweitern", "Brüche kürzen", "Brüche vergleichen",
            "Brüche ordnen", "Gleichnamig machen", "Brüche addieren", "Brüche addieren", "Brüche subtrahieren"]
        ),
        (7, "Physik", ["Lichtquellen", "Lichtstrahlen", "Schatten", "Mondphasen", "Reflexion", "Spiegelbilder", "Farben",
            "Versuch: Licht im Wasser", "Licht wird gebrochen", "Linsen", "Auge und Brille"]),
      ]
      let weeks = try store.teachingWeeks(startYear: 2026)
      for plan in plans {
        guard let grade = GradeLevel(plan.grade) else { continue }
        let planID = try store.createCoursePlan(
          CoursePlanKey(subject: Subject(plan.subject), gradeLevel: grade, startYear: 2026))
        var exams = 0
        for (index, pair) in zip(weeks, plan.topics).enumerated() {
          try store.savePlanWeek(
            PlanWeek(
              id: UUID(), monday: pair.0.monday, position: index, topic: pair.1, notes: nil, updatedAt: Date()),
            planID: planID)
          if pair.1.hasSuffix("Klassenarbeit") {
            exams += 1
            try store.saveAssessment(
              Assessment(
                id: UUID(), monday: pair.0.monday, day: nil, kind: .classTest,
                title: "\(exams). Klassenarbeit", updatedAt: Date()),
              planID: planID)
          }
        }
      }
    }

    private static func seedWorkTime(_ store: DataStore) throws {
      // Wochentag (Mo = 0), Beginn, Dauer in Minuten.
      let week: [(Int, Int, Int, WorkActivity, String?, String?)] = [
        (0, 14, 110, .preparation, "9c", "Mathematik"), (0, 17, 90, .grading, "8b", "Mathematik"),
        (1, 14, 120, .preparation, "7a", "Physik"), (1, 19, 75, .grading, "9c", "Mathematik"),
        (2, 14, 105, .meetings, nil, nil), (2, 17, 80, .preparation, "6c", "Mathematik"),
        (2, 20, 80, .grading, "6c", "Mathematik"),
        (3, 14, 150, .grading, "9c", "Mathematik"), (3, 18, 60, .conversations, "8b", nil),
        (4, 14, 100, .preparation, "8b", "Physik"), (6, 16, 170, .preparation, "9c", "Physik"),
      ]
      let calendar = Calendar.current
      var monday = CalendarDay(year: 2026, month: 9, day: 14)
      var number = 0
      while monday <= day {
        defer {
          monday = monday.adding(days: 7)
          number += 1
        }
        if monday == CalendarDay(year: 2026, month: 10, day: 26) { continue }
        for item in week {
          let date = monday.adding(days: item.0)
          guard
            let start = calendar.date(
              from: DateComponents(
                year: date.year, month: date.month, day: date.day, hour: item.1, minute: (number * 10) % 40))
          else { continue }
          // Jede Woche ein wenig anders, sonst sieht die Auswertung gestempelt aus.
          let minutes = item.2 + (number * 17 + item.0 * 11) % 35
          let end = start.addingTimeInterval(Double(minutes) * 60)
          guard end <= DebugLaunch.demoNow else { continue }
          try store.saveWorkTimeEntry(
            WorkTimeEntry(
              start: start, end: end, activity: item.3, schoolClassText: item.4, subjectText: item.5,
              origin: .timer, createdAt: start))
        }
      }
    }

    private static func seedSeatingPlan(_ store: DataStore) throws {
      let classYear = ClassYear(schoolClass: SchoolClass("8b"), startYear: try store.currentStartYear(today: day))
      let names = [
        "Mira K.", "Juri S.", "Tilda B.", "Enno R.", "Nele T.", "Kai W.", "Milo F.", "Ronja H.", "Bela M.",
        "Smilla D.", "Piet L.", "Jorin A.", "Fenja P.", "Levi G.", "Oda V.", "Tarek N.", "Alva J.", "Ben O.",
        "Carla E.", "Deniz U.", "Ida Z.", "Lasse Q.",
      ]
      var students: [Student] = []
      for (index, name) in names.enumerated() {
        let student = Student(displayName: name, position: index)
        try store.saveStudent(student, classYear: classYear, displayClass: "8b")
        students.append(student)
      }
      guard let layout = SeatingLayout(text: "xx.xx.xx/xx.xx.xx/xx.xx.xx/xx.xx.xx") else { return }
      let seats = Dictionary(uniqueKeysWithValues: zip(layout.seats, students.map(\.id)))
      let now = Date()
      try store.saveSeatingPlan(
        SeatingPlan(
          name: "Raum 204", layout: layout, arrangement: SeatingArrangement(seats: seats), activatedAt: now,
          updatedAt: now),
        classYear: classYear)
    }

    // MARK: Tinte

    /// Striche aus `DebugShowcaseInk` (je Zeile `Farbe;Breite;x,y x,y …`).
    private static func drawing(_ text: String) -> PKDrawing {
      var strokes: [PKStroke] = []
      for row in text.split(separator: "\n") {
        let parts = row.split(separator: ";")
        guard parts.count == 3, let width = Double(parts[1]) else { continue }
        var points: [PKStrokePoint] = []
        for pair in parts[2].split(separator: " ") {
          let values = pair.split(separator: ",").compactMap { Double($0) }
          guard values.count == 2 else { continue }
          points.append(
            PKStrokePoint(
              location: CGPoint(x: values[0], y: values[1]), timeOffset: Double(points.count) * 0.01,
              size: CGSize(width: width, height: width), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2))
        }
        guard !points.isEmpty else { continue }
        strokes.append(
          PKStroke(
            ink: PKInk(.monoline, color: color(parts[0])),
            path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: 0))))
      }
      return PKDrawing(strokes: strokes)
    }

    #if os(iOS)
      private static func color(_ name: Substring) -> UIColor {
        switch name {
        case "r": UIColor(red: 0.78, green: 0.13, blue: 0.13, alpha: 1)
        case "b": UIColor(red: 0.06, green: 0.33, blue: 0.75, alpha: 1)
        case "g": UIColor(red: 0.08, green: 0.47, blue: 0.22, alpha: 1)
        default: UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1)
        }
      }
    #else
      private static func color(_ name: Substring) -> NSColor {
        switch name {
        case "r": NSColor(srgbRed: 0.78, green: 0.13, blue: 0.13, alpha: 1)
        case "b": NSColor(srgbRed: 0.06, green: 0.33, blue: 0.75, alpha: 1)
        case "g": NSColor(srgbRed: 0.08, green: 0.47, blue: 0.22, alpha: 1)
        default: NSColor(srgbRed: 0.07, green: 0.07, blue: 0.07, alpha: 1)
        }
      }
    #endif

    // MARK: Arbeitsblatt

    nonisolated private static let worksheetName = "Arbeitsblatt Scheitelpunkt.pdf"

    /// Wunsch, der das Arbeitsblatt öffnet; gesetzt beim Anlegen der Daten.
    private(set) static var worksheetRequest: QuickAccessRequest?

    /// Arbeitsblatt, das zu den Antworten in `DebugShowcaseInk.sheet` passt (A4, Maße in Punkten von oben).
    nonisolated static func writeWorksheet() throws -> URL {
      let url = FileManager.default.temporaryDirectory.appending(path: "frontstage-blatt-\(UUID().uuidString).pdf")
      var page = CGRect(x: 0, y: 0, width: 595, height: 842)
      guard let context = CGContext(url as CFURL, mediaBox: &page, nil) else { throw CocoaError(.fileWriteUnknown) }
      context.beginPDFPage(nil)
      func write(_ string: String, x: CGFloat, top: CGFloat, size: CGFloat, bold: Bool = false) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let text = NSAttributedString(
          string: string, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        context.textPosition = CGPoint(x: x, y: 842 - top)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
      }
      func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, gray: CGFloat, width: CGFloat) {
        context.setStrokeColor(CGColor(gray: gray, alpha: 1))
        context.setLineWidth(width)
        context.move(to: CGPoint(x: x1, y: 842 - y1))
        context.addLine(to: CGPoint(x: x2, y: 842 - y2))
        context.strokePath()
      }
      write("Scheitelpunkt ablesen", x: 56, top: 76, size: 24, bold: true)
      write("Mathematik, Klasse 9", x: 56, top: 98, size: 12)
      write("1  Lies aus jeder Zeichnung den Scheitelpunkt ab.", x: 56, top: 138, size: 14, bold: true)
      // Drei Koordinatensysteme, 15 Punkte je Einheit, Ursprung in der Mitte.
      let graphs: [(left: CGFloat, name: String, x: CGFloat, y: CGFloat, sign: CGFloat)] = [
        (56, "f", 2, 1, 1), (226, "g", -1, -2, 1), (396, "h", 0, 3, -1),
      ]
      for graph in graphs {
        let unit: CGFloat = 15
        let (centerX, centerY) = (graph.left + 75, CGFloat(235))
        for step in -5...5 {
          let offset = CGFloat(step) * unit
          line(centerX + offset, centerY - 75, centerX + offset, centerY + 75, gray: 0.85, width: 0.5)
          line(centerX - 75, centerY + offset, centerX + 75, centerY + offset, gray: 0.85, width: 0.5)
        }
        line(centerX - 75, centerY, centerX + 75, centerY, gray: 0.25, width: 1)
        line(centerX, centerY - 75, centerX, centerY + 75, gray: 0.25, width: 1)
        context.saveGState()
        context.clip(to: CGRect(x: centerX - 75, y: 842 - centerY - 75, width: 150, height: 150))
        context.setStrokeColor(CGColor(red: 0.05, green: 0.42, blue: 0.48, alpha: 1))
        context.setLineWidth(2)
        for index in 0...80 {
          let x = -5 + CGFloat(index) / 8
          let y = graph.sign * (x - graph.x) * (x - graph.x) + graph.y
          let point = CGPoint(x: centerX + x * unit, y: 842 - centerY + y * unit)
          if index == 0 { context.move(to: point) } else { context.addLine(to: point) }
        }
        context.strokePath()
        context.restoreGState()
        write(graph.name, x: graph.left + 4, top: 174, size: 13, bold: true)
        line(graph.left, 364, graph.left + 150, 364, gray: 0.55, width: 0.7)
      }
      write("2  Gib die Scheitelform an.", x: 56, top: 418, size: 14, bold: true)
      for (index, name) in ["f", "g", "h"].enumerated() {
        let top = CGFloat(464 + index * 44)
        write(name, x: 60, top: top - 6, size: 13, bold: true)
        line(80, top, 539, top, gray: 0.55, width: 0.7)
      }
      write("3  Zeichne die Parabel zu k(x) = (x + 2)² − 1 in dein Heft.", x: 56, top: 612, size: 14, bold: true)
      write("Prüfe mit einer Wertetabelle von −5 bis 1.", x: 74, top: 634, size: 12)
      write("4  Wo begegnen dir Parabeln im Alltag? Nenne zwei Beispiele.", x: 56, top: 680, size: 14, bold: true)
      for index in 0..<2 { line(56, CGFloat(720 + index * 32), 539, CGFloat(720 + index * 32), gray: 0.55, width: 0.7) }
      context.endPDFPage()
      context.closePDF()
      return url
    }

    /// Öffnet auf Wunsch das Arbeitsblatt (`-FrontstageShowcaseOpen worksheet`); die Tafel öffnet `-FrontstageOpenBoard`.
    static var openRequest: QuickAccessRequest? {
      UserDefaults.standard.string(forKey: "FrontstageShowcaseOpen") == "worksheet" ? worksheetRequest : nil
    }

    /// Partnerarbeit und ein laufender Timer: So steht der Klassenbildschirm mitten in der Stunde da.
    /// Ohne Timer bei offener Tafel, er läge über der Tafelschrift.
    static func startLesson() {
      guard isOn, DebugLaunch.fakeSecondScreen else { return }
      let session = ClassroomServices.shared.session
      session.selectWorkMode(.pairs, for: currentKey)
      guard !UserDefaults.standard.bool(forKey: "FrontstageOpenBoard") else { return }
      // Angehalten bei 11:42: Die Bilder von iPad und Smartboard entstehen nacheinander und stehen auf der Website
      // nebeneinander, ein laufender Timer zeigte zwei verschiedene Zeiten.
      let start = Date.now
      session.startTimer(minutes: 12, now: start)
      session.pauseTimer(now: start.addingTimeInterval(18))
    }

    #if os(macOS)
      /// Schreibt das Fenster in doppelter Auflösung in eine Datei (`-FrontstageRenderTo <Pfad>`): Der CI-Rechner hat
      /// keinen Retina-Bildschirm.
      ///
      /// Swift-Hinweis: `cacheDisplay` zeichnet die Ansicht in ein Bild, dessen Pixelzahl hier doppelt so groß ist wie
      /// die Fläche in Punkten.
      static func renderWindowIfRequested() {
        guard isOn, let path = UserDefaults.standard.string(forKey: "FrontstageRenderTo") else { return }
        Task {
          try? await Task.sleep(for: .seconds(9))
          guard let window = NSApplication.shared.windows.first(where: { $0.isVisible && $0.frame.width > 600 }),
            let view = window.contentView?.superview,
            let image = NSBitmapImageRep(
              bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
              bytesPerRow: 0, bitsPerPixel: 0)
          else { return }
          image.size = view.bounds.size
          view.cacheDisplay(in: view.bounds, to: image)
          try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
      }
    #endif

    /// Gehört der Verweis zum Beispielmaterial?
    nonisolated static func isMaterial(_ reference: MaterialReference) -> Bool {
      isOn && reference.relativePath.hasPrefix("Demo/")
    }
  }

  #if os(iOS)
    /// Legt das Bild des Klassenbildschirms in 16:9 über die App – dieselbe Ansicht wie auf dem Smartboard. Die App
    /// läuft darunter weiter, damit Tafel und Material wie sonst aus der Regieansicht kommen.
    private struct DebugSmartboard: ViewModifier {
      func body(content: Content) -> some View {
        content.overlay {
          if DebugShowcase.showsSmartboard {
            SecondScreenPreview(state: .shared, letterbox: .white).ignoresSafeArea()
          }
        }
      }
    }

    extension View {
      func debugSmartboard() -> some View { modifier(DebugSmartboard()) }
    }
  #endif
#endif
