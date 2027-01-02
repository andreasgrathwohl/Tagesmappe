import Foundation
import Testing
@testable import FrontstageCore

@Suite("DataFolder Format")
struct RecordFormatTests {
  private func id(_ n: Int) -> UUID {
    let digits = String(n)
    let padded = String(repeating: "0", count: 12 - digits.count) + digits
    return UUID(uuidString: "00000000-0000-0000-0000-\(padded)")!
  }

  private let created = Date(timeIntervalSince1970: 1_795_000_000)

  private var sampleLink: MaterialLinkPayload {
    MaterialLinkPayload(
      createdAt: created, lessonKeyText: "", dayText: "2026-11-17", position: 0, folderGrantName: "Material",
      relativePath: "8b/Vokabeln.pdf", displayName: "Vokabeln", fileKindRaw: "pdf", oneDriveItemID: nil,
      oneDriveDriveID: nil)
  }

  private func tombstone(_ id: UUID, at seconds: Double) -> RecordEnvelope {
    RecordEnvelope(
      id: id, model: .materialLink, updatedAt: Date(timeIntervalSince1970: seconds), deviceID: "device-A",
      deleted: true, payload: nil)
  }

  private func linkEnvelope() -> RecordEnvelope {
    RecordEnvelope(
      id: id(1), model: .materialLink, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .materialLink(sampleLink))
  }

  @Test("FR-14: Hülle hin und zurück, Zeitstempel mit Millisekunden")
  func envelopeRoundTrip() throws {
    // .125 statt .123: binär exakt darstellbar, sonst kann der Rundlauf über Millisekunden-Text um ein ulp abweichen
    let env = linkEnvelope()
    #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
  }

  @Test("Festes Dateiformat: Schlüssel sortiert, Datum als ISO-Text in UTC, Löschmarke ohne Inhalt")
  func encodesPinnedLayout() throws {
    let text = String(decoding: try DataFolderCoding.encode(tombstone(id(1), at: 1_795_000_000.5)), as: UTF8.self)
    #expect(text.contains(#""updatedAt" : "2026-11-18T11:06:40.500Z""#))
    #expect(text.range(of: "\"deleted\"")!.lowerBound < text.range(of: "\"deviceID\"")!.lowerBound)
    #expect(!text.contains("payload"))
  }

  @Test("FR-6.3: Zuordnung ohne Schlüssel solution (alter Datenordner) liest sich als ohne Lösung")
  func materialLinkPayloadDecodesWithoutSolution() throws {
    let text = String(decoding: try DataFolderCoding.encode(linkEnvelope()), as: UTF8.self)
    #expect(!text.contains("solution"))
    let decoded = try DataFolderCoding.decode(Data(text.utf8))
    guard case .materialLink(let value)? = decoded.payload else {
      Issue.record("kein materialLink")
      return
    }
    #expect(value.solution == nil)
  }

  @Test("FR-6.3: Zuordnung mit Lösung hin und zurück")
  func materialLinkPayloadRoundTripsSolution() throws {
    var payload = sampleLink
    payload.solution = MaterialReference(
      folderGrantName: "Material", relativePath: "8b/Vokabeln – Lösung.pdf", displayName: "Vokabeln – Lösung",
      fileKind: .pdf)
    let env = RecordEnvelope(
      id: id(1), model: .materialLink, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .materialLink(payload))
    #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
  }

  @Test("Nicht gelöschter Datensatz ohne Inhalt wirft payloadMissing")
  func missingPayloadThrows() throws {
    let json = """
      {"deleted":false,"deviceID":"d","formatVersion":1,"id":"\(id(1).uuidString)","model":"MaterialLink",\
      "updatedAt":"2026-11-18T11:06:40.500Z"}
      """
    #expect(throws: DataFolderCodingError.payloadMissing) { try DataFolderCoding.decode(Data(json.utf8)) }
    let env = RecordEnvelope(
      id: id(1), model: .materialLink, updatedAt: created, deviceID: "d", deleted: false, payload: nil)
    #expect(throws: DataFolderCodingError.payloadMissing) { try DataFolderCoding.encode(env) }
  }

  @Test("Inhalt passend zum Modell; Abweichung wirft modelMismatch")
  func modelMismatchThrows() {
    let env = RecordEnvelope(
      id: id(1), model: .penNote, updatedAt: created, deviceID: "d", deleted: false,
      payload: .materialLink(sampleLink))
    #expect(throws: DataFolderCodingError.modelMismatch) { try DataFolderCoding.encode(env) }
  }

  @Test("Neuere Formatversion wird abgelehnt")
  func rejectsNewerFormatVersion() {
    let json = """
      {"deleted":true,"deviceID":"d","formatVersion":3,"id":"\(id(1).uuidString)","model":"MaterialLink",\
      "updatedAt":"2026-11-18T11:06:40.500Z"}
      """
    #expect(throws: DataFolderCodingError.unsupportedFormatVersion(3)) {
      try DataFolderCoding.decode(Data(json.utf8))
    }
  }

  @Test("Unbekannte Felder im Inhalt werden ignoriert (additive Schemaänderung)")
  func ignoresUnknownPayloadFields() throws {
    let data = try DataFolderCoding.encode(linkEnvelope())
    var text = String(decoding: data, as: UTF8.self)
    text = text.replacingOccurrences(of: "\"payload\" : {", with: "\"payload\" : {\n    \"futureField\" : 42,")
    #expect(text.contains("futureField"))
    var decoded = try DataFolderCoding.decode(Data(text.utf8))
    #expect(decoded.extraPayloadFields != nil)  // ADR-0020: gemerkt, nicht verworfen
    decoded.extraPayloadFields = nil
    #expect(decoded == linkEnvelope())
  }

  @Test("Prüfsumme: gleicher Inhalt gleich, ein Zeichen anders → anders")
  func payloadHashIsStable() throws {
    var other = sampleLink
    other.displayName = "Vokabeln!"
    let a = try DataFolderCoding.payloadHash(.materialLink(sampleLink))
    #expect(a == (try DataFolderCoding.payloadHash(.materialLink(sampleLink))))
    #expect(a != (try DataFolderCoding.payloadHash(.materialLink(other))))
    #expect(a.count == 16)
  }

  @Test("FNV-1a 64 bekannter Werte")
  func fnvKnownValues() {
    #expect(ContentHash.fnv1a64(Data()) == "cbf29ce484222325")
    #expect(ContentHash.fnv1a64(Data("a".utf8)) == "af63dc4c8601ec8c")
  }

  @Test("Zuletzt geschrieben gilt; Gleichstand nach Geräte-Kennung")
  func newerComparesTimeThenDevice() {
    let env = tombstone(id(1), at: 100)
    #expect(env.isNewer(than: (updatedAt: Date(timeIntervalSince1970: 99), deviceID: "z")))
    #expect(!env.isNewer(than: (updatedAt: Date(timeIntervalSince1970: 101), deviceID: "a")))
    #expect(env.isNewer(than: (updatedAt: Date(timeIntervalSince1970: 100), deviceID: "device-0")))
    #expect(!env.isNewer(than: (updatedAt: Date(timeIntervalSince1970: 100), deviceID: "device-A")))
    #expect(!env.isNewer(than: (updatedAt: Date(timeIntervalSince1970: 100), deviceID: "device-B")))
  }

  @Test("Anhänge und Elternkennung je Modell")
  func attachmentsAndParent() {
    let ref = AttachmentRef(hash: "abc", byteCount: 3)
    let page = RecordPayload.boardPage(
      BoardPagePayload(
        createdAt: created, lessonKeyText: "k", position: 0, backgroundRaw: "blank", backgroundImage: ref,
        drawing: ref, updatedAt: created))
    #expect(Set(page.attachments.keys) == ["drawing", "backgroundImage"])
    let note = RecordPayload.penNote(
      PenNotePayload(
        createdAt: created, materialLinkID: id(7), pageIndex: 0, drawing: nil, pageWidth: 0, pageHeight: 0,
        updatedAt: created))
    #expect(note.parentID == id(7))
    #expect(note.attachments.isEmpty)
    let info = RecordPayload.lessonInfo(
      LessonInfoPayload(
        createdAt: created, lessonKeyText: "k", topic: nil, toPrepare: nil, homework: nil, updatedAt: created,
        topicUpdatedAt: nil, toPrepareUpdatedAt: nil, homeworkUpdatedAt: nil))
    #expect(info.attachments.isEmpty)
    #expect(info.parentID == nil)
  }

  @Test("Anwende-Reihenfolge: Eltern vor Kindern")
  func applyOrderParentsFirst() {
    let order = SyncModel.applyOrder
    #expect(order.firstIndex(of: .timetable)! < order.firstIndex(of: .timetableEntry)!)
    #expect(order.firstIndex(of: .materialLink)! < order.firstIndex(of: .penNote)!)
    #expect(order.count == SyncModel.allCases.count)
  }

  @Test("FR-15: Jahresplan-Modelle hin und zurück")
  func coursePlanPayloadsRoundTrip() throws {
    let payloads: [(SyncModel, RecordPayload)] = [
      (
        .schoolYear,
        .schoolYear(
          SchoolYearPayload(
            createdAt: created, firstDayText: "2026-08-10", secondTermStartText: "2027-02-01",
            lastDayText: "2027-06-25", gradeOverrides: ["ef": 11]))
      ),
      (
        .coursePlan,
        .coursePlan(
          CoursePlanPayload(
            createdAt: created, subjectText: "Mathematik", gradeLevel: 8, startYear: 2026, notes: "Notiz"))
      ),
      (
        .planWeek,
        .planWeek(
          PlanWeekPayload(
            createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", position: 3, topic: "Brüche",
            notes: nil, updatedAt: created))
      ),
      (
        .assessment,
        .assessment(
          AssessmentPayload(
            createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", dayText: "2026-11-18",
            kindRaw: "test", title: "Arbeit 1", updatedAt: created))
      ),
    ]
    for (index, entry) in payloads.enumerated() {
      let env = RecordEnvelope(
        id: id(10 + index), model: entry.0, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
        deviceID: "device-A", deleted: false, payload: entry.1)
      #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
    }
  }

  @Test("FR-16: Erscheinungsbild hin und zurück")
  func themePayloadRoundTrips() throws {
    let payload = ThemePayload(
      createdAt: created, baseToneRaw: "cool", accentHex: "#FFF3A0", appearanceModeRaw: "dark", updatedAt: created)
    let env = RecordEnvelope(
      id: id(30), model: .theme, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .theme(payload))
    #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
    #expect(RecordPayload.theme(payload).attachments.isEmpty)
    #expect(RecordPayload.theme(payload).parentID == nil)
  }

  @Test("Theme hängt hinten an, die zwölf bisherigen behalten ihre Reihenfolge; Sitzplan dahinter (FR-22)")
  func themeAppendedLast() {
    #expect(SyncModel.applyOrder[14] == .workTimeSettings)
    #expect(SyncModel.applyOrder.count == 19)
    #expect(Array(SyncModel.applyOrder.suffix(4)) == [.student, .seatingRule, .seatingPlan, .webLink])
    #expect(SyncModel(rawValue: "Student") == .student)
    #expect(SyncModel.applyOrder[12] == .theme)
    #expect(SyncModel(rawValue: "WorkTimeEntry") == .workTimeEntry)
    #expect(SyncModel(rawValue: "Theme") == .theme)
    #expect(SyncModel.applyOrder[11] == .assessment)
  }

  @Test("FR-20: Arbeitszeit-Eintrag hin und zurück, laufend und beendet")
  func workTimeEntryPayloadRoundTrips() throws {
    for ended in [nil, Date(timeIntervalSince1970: 1_795_003_600.5)] as [Date?] {
      let payload = WorkTimeEntryPayload(
        createdAt: created, startedAt: created, endedAt: ended, activityRaw: "preparation",
        schoolClassText: "8b", subjectText: "Englisch", note: "KA 1", originRaw: "manual", updatedAt: created)
      let env = RecordEnvelope(
        id: id(31), model: .workTimeEntry, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
        deviceID: "device-A", deleted: false, payload: .workTimeEntry(payload))
      #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
      #expect(RecordPayload.workTimeEntry(payload).attachments.isEmpty)
      #expect(RecordPayload.workTimeEntry(payload).parentID == nil)
    }
  }

  @Test("FR-20: Arbeitszeit-Einstellungen hin und zurück")
  func workTimeSettingsPayloadRoundTrips() throws {
    let payload = WorkTimeSettingsPayload(
      createdAt: created, weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: true, updatedAt: created)
    let env = RecordEnvelope(
      id: id(32), model: .workTimeSettings, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .workTimeSettings(payload))
    #expect(try DataFolderCoding.decode(try DataFolderCoding.encode(env)) == env)
    #expect(RecordPayload.workTimeSettings(payload).attachments.isEmpty)
    #expect(RecordPayload.workTimeSettings(payload).parentID == nil)
  }

  @Test("FR-20: Datenordner einer älteren Version ohne optionale Schlüssel")
  func workTimeEntryPayloadDecodesWithoutOptionals() throws {
    let json = """
      {"createdAt": 0, "startedAt": 0, "activityRaw": "preparation", "originRaw": "manual", "updatedAt": 0}
      """
    let payload = try JSONDecoder().decode(WorkTimeEntryPayload.self, from: Data(json.utf8))
    #expect(payload.endedAt == nil)
    #expect(payload.note == nil)
    #expect(payload.schoolClassText == nil)
    #expect(payload.subjectText == nil)
  }

  @Test("Eltern vor Kindern: Jahresplan vor Planwoche und Leistungsnachweis")
  func coursePlanApplyOrder() {
    let order = SyncModel.applyOrder
    #expect(order.firstIndex(of: .coursePlan)! < order.firstIndex(of: .planWeek)!)
    #expect(order.firstIndex(of: .coursePlan)! < order.firstIndex(of: .assessment)!)
    #expect(
      Array(order.prefix(8)) == [
        .timetable, .timetableEntry, .nonTeachingPeriod, .scheduleChange, .materialLink, .penNote, .lessonInfo,
        .boardPage,
      ])
  }

  @Test("parentID der Planwoche und des Leistungsnachweises")
  func coursePlanParentIDs() {
    let week = RecordPayload.planWeek(
      PlanWeekPayload(
        createdAt: created, coursePlanID: id(5), mondayText: nil, position: 0, topic: nil, notes: nil,
        updatedAt: created))
    let assessment = RecordPayload.assessment(
      AssessmentPayload(
        createdAt: created, coursePlanID: id(6), mondayText: nil, dayText: nil, kindRaw: "test", title: "",
        updatedAt: created))
    let year = RecordPayload.schoolYear(
      SchoolYearPayload(
        createdAt: created, firstDayText: "", secondTermStartText: "", lastDayText: "", gradeOverrides: [:]))
    #expect(week.parentID == id(5))
    #expect(assessment.parentID == id(6))
    #expect(year.parentID == nil)
    #expect(week.attachments.isEmpty && assessment.attachments.isEmpty && year.attachments.isEmpty)
  }

  @Test("Datenort-Rohwerte laut Glossar")
  func dataLocationRawValues() {
    #expect(DataLocation.allCases.map(\.rawValue) == ["iCloud", "oneDrive"])
  }

  @Test("FR-14.1: library.json mit Millisekunden wird gelesen, der Rundlauf bleibt exakt")
  func markerWithMillisecondsRoundTrips() throws {
    let json = Data(
      """
      {"createdAt":"2026-11-14T10:00:00.123Z","formatVersion":1,"libraryID":"00000000-0000-0000-0000-000000000001"}
      """.utf8)
    let marker = try DataFolderCoding.decodeMarker(json)
    #expect(marker.libraryID == id(1))
    #expect(abs(marker.createdAt.timeIntervalSince1970.truncatingRemainder(dividingBy: 1) - 0.123) < 0.001)

    let again = try DataFolderCoding.decodeMarker(try DataFolderCoding.encodeMarker(marker))
    #expect(again == marker)
    #expect(String(decoding: try DataFolderCoding.encodeMarker(marker), as: UTF8.self).contains(".123Z"))
  }

  @Test("FR-14.1: library.json ohne Millisekunden (ältere Schreiber) bleibt lesbar")
  func markerWithoutMillisecondsIsAccepted() throws {
    let json = Data(
      """
      {"createdAt":"2026-11-14T10:00:00Z","formatVersion":1,"libraryID":"00000000-0000-0000-0000-000000000001"}
      """.utf8)
    #expect(try DataFolderCoding.decodeMarker(json).libraryID == id(1))
  }

  // MARK: - FR-21.2: Notenschlüssel am Leistungsnachweis

  private func gradingKeyFixture() -> GradingKey {
    // 40 Punkte = 160 Viertelpunkte, IHK, Schritt 0,5, Format decimal.
    GradingKey(
      maxQuarterPoints: 160, scheme: .ihk, thresholds: [9200, 8100, 6700, 5000, 3000], step: .half,
      format: .decimal)
  }

  private func assessmentEnvelope(_ payload: AssessmentPayload) -> RecordEnvelope {
    RecordEnvelope(
      id: id(40), model: .assessment, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .assessment(payload))
  }

  @Test("FR-21.2: Leistungsnachweis mit Notenschlüssel hin und zurück")
  func assessmentPayloadWithKeyRoundTrips() throws {
    let key = gradingKeyFixture()
    var payload = AssessmentPayload(
      createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", dayText: "2026-11-18",
      kindRaw: "test", title: "Arbeit 1", updatedAt: created)
    payload.setGradingKey(key)
    let env = assessmentEnvelope(payload)
    let decoded = try DataFolderCoding.decode(try DataFolderCoding.encode(env))
    #expect(decoded == env)
    #expect(decoded.extraPayloadFields == nil)
    guard case .assessment(let back) = decoded.payload else { Issue.record("falsches Modell"); return }
    #expect(back.gradingKey == key)

    var cleared = back
    cleared.setGradingKey(nil)
    #expect(cleared.gradingKey == nil)
    #expect(cleared.gradingMaxQuarterPoints == nil && cleared.gradingSchemeRaw == nil)
    #expect(cleared.gradingThresholdsText == nil && cleared.gradingStepRaw == nil)
    #expect(cleared.gradingFormatRaw == nil)
  }

  @Test("FR-21.2: Format von heute ohne Notenschlüssel bleibt byte-gleich")
  func assessmentPayloadDecodesWithoutGradingFields() throws {
    let payload = AssessmentPayload(
      createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", dayText: nil,
      kindRaw: "classTest", title: "KA 1", updatedAt: created)
    let data = try DataFolderCoding.encode(assessmentEnvelope(payload))
    #expect(!String(decoding: data, as: UTF8.self).contains("grading"))
    let decoded = try DataFolderCoding.decode(data)
    guard case .assessment(let back) = decoded.payload else { Issue.record("falsches Modell"); return }
    #expect(back.gradingMaxQuarterPoints == nil && back.gradingSchemeRaw == nil)
    #expect(back.gradingThresholdsText == nil && back.gradingStepRaw == nil && back.gradingFormatRaw == nil)
    #expect(back.gradingKey == nil)
    #expect(try DataFolderCoding.encode(decoded) == data)
  }

  /// Wer hier ein Feld ergänzt, prüft zuerst die Vorgabe „keine Leistungsdaten“: Namen, Ergebnisse und
  /// Verteilungen gehören nie in den Leistungsnachweis.
  @Test("FR-21.2: Leistungsnachweis trägt keine Ergebnisfelder")
  func assessmentPayloadHasNoResultFields() throws {
    var payload = AssessmentPayload(
      createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", dayText: "2026-11-18",
      kindRaw: "test", title: "Arbeit 1", updatedAt: created)
    payload.setGradingKey(gradingKeyFixture())
    let object = try payloadObject(try DataFolderCoding.encode(assessmentEnvelope(payload)))
    #expect(
      Set(object.keys) == [
        "createdAt", "coursePlanID", "mondayText", "dayText", "kindRaw", "title", "updatedAt",
        "gradingMaxQuarterPoints", "gradingSchemeRaw", "gradingThresholdsText", "gradingStepRaw",
        "gradingFormatRaw",
      ])
  }

  // MARK: - FR-7.1: Herkunft am unterrichtsfreien Zeitraum

  private func periodEnvelope(_ payload: NonTeachingPeriodPayload) -> RecordEnvelope {
    RecordEnvelope(
      id: id(50), model: .nonTeachingPeriod, updatedAt: Date(timeIntervalSince1970: 1_795_000_000.125),
      deviceID: "device-A", deleted: false, payload: .nonTeachingPeriod(payload))
  }

  @Test("FR-7.1: Zeitraum im Format von heute ohne Herkunft bleibt byte-gleich und gilt als von Hand")
  func payloadWithoutOriginDecodesAsManual() throws {
    let payload = NonTeachingPeriodPayload(
      createdAt: created, fromText: "2026-10-12", toText: "2026-10-23", title: "Herbstferien")
    let data = try DataFolderCoding.encode(periodEnvelope(payload))
    #expect(!String(decoding: data, as: UTF8.self).contains("originRaw"))
    let decoded = try DataFolderCoding.decode(data)
    guard case .nonTeachingPeriod(let back) = decoded.payload else { Issue.record("falsches Modell"); return }
    #expect(back.originRaw == nil)
    #expect(NonTeachingPeriodOrigin(raw: back.originRaw) == .manual)
    #expect(try DataFolderCoding.encode(decoded) == data)
  }

  @Test("FR-7.1: übernommener Zeitraum hin und zurück")
  func payloadWithOriginRoundTrips() throws {
    let payload = NonTeachingPeriodPayload(
      createdAt: created, fromText: "2026-10-12", toText: "2026-10-23", title: "Herbstferien",
      originRaw: "imported")
    let env = periodEnvelope(payload)
    let decoded = try DataFolderCoding.decode(try DataFolderCoding.encode(env))
    #expect(decoded == env)
    #expect(decoded.extraPayloadFields == nil)
    guard case .nonTeachingPeriod(let back) = decoded.payload else { Issue.record("falsches Modell"); return }
    #expect(NonTeachingPeriodOrigin(raw: back.originRaw) == .imported)
  }

  // MARK: - ADR-0020: unbekannte Felder erhalten

  /// Fügt in die kodierte Hülle unter `payload` zusätzliche Zeilen ein (wie ein neuerer Schreiber).
  private func withExtraPayloadLines(_ envelope: RecordEnvelope, _ lines: String) throws -> Data {
    let text = String(decoding: try DataFolderCoding.encode(envelope), as: UTF8.self)
    let patched = text.replacingOccurrences(of: "\"payload\" : {", with: "\"payload\" : {\n" + lines)
    #expect(patched != text)
    return Data(patched.utf8)
  }

  /// `payload` der kodierten Hülle als Wörterbuch (nur zur Prüfung im Test).
  private func payloadObject(_ data: Data) throws -> [String: Any] {
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    return try #require(root["payload"] as? [String: Any])
  }

  @Test("ADR-0020: unbekanntes Feld überlebt Lesen, Ändern und Zurückschreiben")
  func extraFieldsSurviveRoundTrip() throws {
    let raw = try withExtraPayloadLines(linkEnvelope(), "    \"colorHint\" : \"petrol\",")
    var decoded = try DataFolderCoding.decode(raw)
    let extras = try #require(decoded.extraPayloadFields)
    let extraObject = try #require(try JSONSerialization.jsonObject(with: extras) as? [String: Any])
    #expect(extraObject.count == 1)
    #expect(extraObject["colorHint"] as? String == "petrol")

    var link = sampleLink
    link.displayName = "Vokabeln neu"
    decoded.payload = .materialLink(link)
    let written = try DataFolderCoding.encode(decoded)
    let payload = try payloadObject(written)
    #expect(payload["colorHint"] as? String == "petrol")
    #expect(payload["displayName"] as? String == "Vokabeln neu")
    // Wieder gelesen: gleiche Hülle, Zusatzfeld weiter gemerkt.
    #expect(try DataFolderCoding.decode(written) == decoded)
  }

  @Test("ADR-0020: bekannte Felder gewinnen gegen gleichnamige Zusatzfelder")
  func knownFieldsWinOverExtras() throws {
    var env = linkEnvelope()
    env.extraPayloadFields = Data(#"{"colorHint":"petrol","displayName":"Fremd"}"#.utf8)
    let written = try DataFolderCoding.encode(env)
    let payload = try payloadObject(written)
    #expect(payload["displayName"] as? String == "Vokabeln")
    #expect(payload["colorHint"] as? String == "petrol")
    let text = String(decoding: written, as: UTF8.self)
    #expect(text.components(separatedBy: "\"displayName\"").count == 2)  // genau einmal
  }

  @Test("ADR-0020: Zahlen behalten ihre Form, Verschachteltes bleibt erhalten")
  func extraValuesKeepTheirForm() throws {
    let raw = try withExtraPayloadLines(
      linkEnvelope(), #"    "futureCount" : 1, "futureRatio" : 1.5, "futureFlag" : true, "futureList" : [1, "a", null], "futureObject" : { "inner" : 2 },"#)
    let decoded = try DataFolderCoding.decode(raw)
    let text = String(decoding: try DataFolderCoding.encode(decoded), as: UTF8.self)
    #expect(text.contains(#""futureCount" : 1,"#))
    #expect(text.contains(#""futureRatio" : 1.5,"#))
    #expect(text.contains(#""futureFlag" : true,"#))
    let payload = try payloadObject(Data(text.utf8))
    let list = try #require(payload["futureList"] as? [Any])
    #expect(list.count == 3)
    #expect((payload["futureObject"] as? [String: Any])?["inner"] as? Int == 2)
  }

  @Test("ADR-0020: Schlüssel mit null im Rohinhalt gelten nicht als unbekannt")
  func nullValuedKeysAreNotExtras() throws {
    let raw = try withExtraPayloadLines(linkEnvelope(), #"    "oneDriveItemID" : null, "futureGone" : null,"#)
    #expect(try DataFolderCoding.decode(raw).extraPayloadFields == nil)
  }

  @Test("ADR-0020: unveränderte Hülle ohne Zusatzfelder, Rundlauf byte-gleich")
  func noExtrasForCurrentFormat() throws {
    let original = try DataFolderCoding.encode(linkEnvelope())
    let decoded = try DataFolderCoding.decode(original)
    #expect(decoded.extraPayloadFields == nil)
    #expect(try DataFolderCoding.encode(decoded) == original)
  }

  @Test("ADR-0020: Buch-Eintrag ohne Zusatzfelder (älteres Buch) wird gelesen")
  func ledgerWithoutExtrasDecodes() throws {
    let json = #"{"model":"MaterialLink","payloadHash":"h1","updatedAt":0,"deviceID":"dev-A","deleted":false}"#
    let entry = try JSONDecoder().decode(LedgerEntry.self, from: Data(json.utf8))
    #expect(entry.extraPayloadFields == nil)
    #expect(entry.payloadHash == "h1")
  }

  // MARK: - Q-53: Zusatzfelder nach dem Versionswechsel übernehmen

  private func assessmentWithoutKey() -> AssessmentPayload {
    AssessmentPayload(
      createdAt: created, coursePlanID: id(2), mondayText: "2026-11-16", dayText: "2026-11-18",
      kindRaw: "test", title: "Arbeit 1", updatedAt: created)
  }

  @Test("Q-53: bekannte Zusatzfelder wandern in den Inhalt, unbekannte bleiben")
  func absorbMovesKnownExtrasIntoPayload() throws {
    let extras = Data(
      #"{"colorHint":"petrol","gradingMaxQuarterPoints":160,"gradingSchemeRaw":"ihk","gradingThresholdsText":"9200;8100;6700;5000;3000"}"#
        .utf8)
    let result = try DataFolderCoding.absorbExtras(into: .assessment(assessmentWithoutKey()), extras: extras)
    guard case .assessment(let back) = result.payload else { Issue.record("falsches Modell"); return }
    #expect(back.gradingMaxQuarterPoints == 160)
    #expect(back.gradingKey != nil)
    #expect(back.title == "Arbeit 1")
    #expect(result.remaining == Data(#"{"colorHint":"petrol"}"#.utf8))
  }

  @Test("Q-53: lokaler Wert gewinnt gegen gleichnamiges Zusatzfeld")
  func absorbKeepsLocalValue() throws {
    var payload = assessmentWithoutKey()
    payload.gradingMaxQuarterPoints = 80
    let result = try DataFolderCoding.absorbExtras(
      into: .assessment(payload), extras: Data(#"{"gradingMaxQuarterPoints":160}"#.utf8))
    guard case .assessment(let back) = result.payload else { Issue.record("falsches Modell"); return }
    #expect(back.gradingMaxQuarterPoints == 80)
    #expect(result.remaining == nil)
  }

  @Test("Q-53: ohne bekannte Schlüssel ändert sich nichts")
  func absorbWithoutKnownKeysIsIdentity() throws {
    let payload = RecordPayload.assessment(assessmentWithoutKey())
    let extras = Data(#"{"colorHint":"petrol"}"#.utf8)
    let result = try DataFolderCoding.absorbExtras(into: payload, extras: extras)
    #expect(result.payload == payload)
    #expect(result.remaining == extras)
  }

  @Test("ADR-0020: Löschmarke verwirft Zusatzfelder im Buch und beim Schreiben")
  func tombstoneDropsExtras() throws {
    let extras = Data(#"{"colorHint":"petrol"}"#.utf8)
    var book = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    var live = linkEnvelope()
    live.extraPayloadFields = extras
    book.recordApplied(live, payloadHash: "h1")
    #expect(book.entries[id(1)]?.extraPayloadFields == extras)

    var dead = tombstone(id(1), at: 1_795_000_100)
    dead.extraPayloadFields = extras
    book.recordApplied(dead, payloadHash: nil)
    #expect(book.entries[id(1)]?.extraPayloadFields == nil)

    // Ausgehende Löschmarke trägt keine Zusatzfelder, auch wenn das Buch noch welche hätte.
    book.entries[id(1)]?.extraPayloadFields = extras
    book.entries[id(1)]?.dirtySince = Date(timeIntervalSince1970: 1)
    let out = DataFolderPlanner.outgoing(ledger: book, payloads: [:], excluding: [], now: Date(timeIntervalSince1970: 2))
    #expect(out.count == 1)
    #expect(out.first?.deleted == true)
    #expect(out.first?.extraPayloadFields == nil)
  }
}
