import Foundation
import Testing

@testable import FrontstageCore

/// Datenordner-Format des Sitzplans (FR-22, ADR-0021). Teil der Suite „DataFolder Format“ im Sinne des Plans,
/// als eigene Datei, damit `RecordFormatTests` überschaubar bleibt.
@Suite("DataFolder Format Seating")
struct SeatingRecordFormatTests {
  private let created = Date(timeIntervalSince1970: 1_795_000_000)
  private let stamp = Date(timeIntervalSince1970: 1_795_000_000.125)

  private func envelope(_ n: Int, _ payload: RecordPayload) -> RecordEnvelope {
    RecordEnvelope(
      id: studentID(100 + n), model: payload.model, updatedAt: stamp, deviceID: "device-A", deleted: false,
      payload: payload)
  }

  private func payloadKeys(_ payload: RecordPayload) throws -> Set<String> {
    let data = try DataFolderCoding.encode(envelope(0, payload))
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let object = try #require(root["payload"] as? [String: Any])
    return Set(object.keys)
  }

  private var fullStudent: StudentPayload {
    StudentPayload(
      createdAt: created, schoolClassText: "8b", startYear: 2026, displayName: "Max M.", genderRaw: "male",
      position: 3, updatedAt: created)
  }

  private var fullRule: SeatingRulePayload {
    SeatingRulePayload(
      createdAt: created, schoolClassText: "8b", startYear: 2026, kindRaw: "apart", studentID: A, otherStudentID: B,
      seatRow: 1, seatColumn: 2, isEnabled: true, updatedAt: created)
  }

  private var fullPlan: SeatingPlanPayload {
    SeatingPlanPayload(
      createdAt: created, schoolClassText: "8b", startYear: 2026, name: "Raum 104", roomName: "104",
      layoutText: "xx.xx/xx.xx", assignmentsText: "0,0=\(A.uuidString)", seedText: "18446744073709551615",
      activatedAt: created, updatedAt: created)
  }

  @Test("FR-22: drei Sitzplan-Modelle hin und zurück, Pfade unter eigenen Ordnern")
  func seatingPayloadsRoundTrip() throws {
    let payloads: [(RecordPayload, String)] = [
      (.student(fullStudent), "Student/"), (.seatingRule(fullRule), "SeatingRule/"),
      (.seatingPlan(fullPlan), "SeatingPlan/"),
    ]
    for (index, (payload, folder)) in payloads.enumerated() {
      let env = envelope(index, payload)
      let decoded = try DataFolderCoding.decode(try DataFolderCoding.encode(env))
      #expect(decoded == env)
      #expect(decoded.extraPayloadFields == nil)
      #expect(RemoteLayout.recordPath(model: payload.model, id: env.id).hasPrefix(folder))
      #expect(payload.parentID == nil)
      #expect(payload.attachments.isEmpty)
    }
  }

  /// Datenschutz (ADR-0021, Vorgabe vom 2026-12-08): kein Notizfeld, kein Freitext je Person, keine Begründung an
  /// Regeln, keine Leistungsangabe. Wer hier ein Feld ergänzt, legt die Frage zuerst Andreas vor.
  @Test("ADR-0021: Feldlisten ohne Notiz, Freitext oder Leistungsangabe")
  func studentPayloadHasOnlyAllowedFields() throws {
    #expect(
      try payloadKeys(.student(fullStudent)) == [
        "createdAt", "schoolClassText", "startYear", "displayName", "genderRaw", "position", "updatedAt",
      ])
    #expect(
      try payloadKeys(.seatingRule(fullRule)) == [
        "createdAt", "schoolClassText", "startYear", "kindRaw", "studentID", "otherStudentID", "seatRow",
        "seatColumn", "isEnabled", "updatedAt",
      ])
    #expect(
      try payloadKeys(.seatingPlan(fullPlan)) == [
        "createdAt", "schoolClassText", "startYear", "name", "roomName", "layoutText", "assignmentsText",
        "seedText", "activatedAt", "updatedAt",
      ])
  }

  @Test("FR-22.3: jede Regel übersteht setRule und rule; Unbekanntes ergibt nil")
  func rulePayloadConversion() {
    let rules: [SeatingRule] = [
      .fixedSeat(student: A, seat: seat(1, 2)), .front(student: A), .alone(student: B), .apart(A, C),
      .alternateGender, .preferFront(student: D),
    ]
    for rule in rules {
      var payload = fullRule
      payload.setRule(rule)
      #expect(payload.rule == rule)
    }
    var alternate = fullRule
    alternate.setRule(.alternateGender)
    #expect(alternate.studentID == nil && alternate.otherStudentID == nil && alternate.seatRow == nil)

    var unknown = fullRule
    unknown.kindRaw = "nearWindow"
    #expect(unknown.rule == nil)
    var lonely = fullRule
    lonely.otherStudentID = nil
    #expect(lonely.rule == nil)
  }

  @Test("FR-22: Person und Sitzplan aus dem Inhalt")
  func payloadsMakeValues() {
    #expect(fullStudent.student(id: A) == Student(id: A, displayName: "Max M.", gender: .male, position: 3))
    var unknownGender = fullStudent
    unknownGender.genderRaw = "other"
    #expect(unknownGender.student(id: A).gender == nil)

    let plan = fullPlan.plan(id: B)
    #expect(plan?.layout.text == "xx.xx/xx.xx")
    #expect(plan?.arrangement.seats == [seat(0, 0): A])
    #expect(plan?.seed == UInt64.max)
    var broken = fullPlan
    broken.layoutText = "kaputt"
    #expect(broken.plan(id: B) == nil)
  }

  /// Ein Gerät ohne die drei neuen Fälle sieht `Student/`, `SeatingRule/` und `SeatingPlan/` wie jeden
  /// unbekannten Ordner: `RemoteLayout.classify` liefert `nil`, damit nimmt das Bild des Ordners die Dateien nicht
  /// auf, liest sie nicht und entfernt sie nie. Nachgestellt mit einem Ordnernamen, den auch dieses Gerät nicht kennt.
  @Test("ADR-0020: unbekannter Modellordner wird weder gelesen noch gelöscht")
  func olderDeviceKeepsUnknownModelUntouched() {
    let path = "FutureModel/\(A.uuidString).json"
    #expect(RemoteLayout.classify(path: path) == nil)
    #expect(RemoteLayout.classify(path: "FutureModel/\(A.uuidString).drawing.00ff.bin") == nil)

    var book = SyncLedger(deviceID: "dev-A", appFolderID: "01APPROOT")
    _ = book.remote.apply([
      RemoteItem(
        id: "F-future", name: "FutureModel", parentID: "01APPROOT", isFolder: true, isDeleted: false, eTag: nil,
        size: nil, lastModified: nil),
      RemoteItem(
        id: "I-future", name: "\(A.uuidString).json", parentID: "F-future", isFolder: false, isDeleted: false,
        eTag: "e", size: 10, lastModified: created),
    ])
    #expect(book.remote.files.isEmpty)
    #expect(DataFolderPlanner.filesToRead(ledger: book).isEmpty)
    let resolution = IncomingResolver.resolve(read: [], ledger: book, now: created)
    #expect(resolution.removeFiles.isEmpty)
  }
}
