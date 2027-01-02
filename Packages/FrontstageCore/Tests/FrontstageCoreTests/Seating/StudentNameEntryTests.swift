import Foundation
import Testing
@testable import FrontstageCore

// Erfundene Namen (Datenhygiene).
@Suite("Student Name Entry") struct StudentNameEntryTests {
  // MARK: - Ein Name in der Zeile

  @Test("FR-22.1: Ein geänderter Name wird getrimmt gesichert")
  func changedNameIsSaved() {
    var draft = StudentNameDraft(stored: "Max M.")
    #expect(!draft.isEdited)
    draft.text = " Max Mu. "
    #expect(draft.isEdited)
    #expect(draft.finish() == .save("Max Mu."))
    #expect(draft.text == "Max Mu.")
    draft.storedNameChanged(to: "Max Mu.")
    #expect(!draft.isEdited)
    #expect(draft.finish() == .unchanged)
  }

  @Test("FR-22.1: Nur Leerraum am Rand ist keine Änderung")
  func whitespaceOnlyIsUnchanged() {
    var draft = StudentNameDraft(stored: "Max M.")
    draft.text = "Max M.  "
    #expect(draft.finish() == .unchanged)
    #expect(draft.text == "Max M.")
  }

  @Test("FR-22.1: Ein geleertes Feld zeigt wieder den bisherigen Namen", arguments: ["", "   ", "\n"])
  func emptyNameRestoresStored(_ text: String) {
    var draft = StudentNameDraft(stored: "Lena K.")
    draft.text = text
    #expect(draft.finish() == .empty)
    #expect(draft.text == "Lena K.")
    #expect(!draft.isEdited)
  }

  @Test("FR-22.1: Ein zu langer Name bleibt stehen, damit er sich kürzen lässt")
  func tooLongNameStays() {
    let long = String(repeating: "x", count: Student.nameLimit + 1)
    var draft = StudentNameDraft(stored: "Lena K.")
    draft.text = long
    #expect(draft.isTooLong)
    #expect(draft.finish() == .tooLong)
    #expect(draft.text == long)
    draft.text = String(repeating: "x", count: Student.nameLimit) + " "
    #expect(!draft.isTooLong)
  }

  @Test("FR-22.1: Änderung vom anderen Gerät, ohne eigene Eingabe: Das Feld zeigt den neuen Namen")
  func remoteChangeWithoutOwnInput() {
    var draft = StudentNameDraft(stored: "Tom B.")
    draft.storedNameChanged(to: "Tom Be.")
    #expect(draft.text == "Tom Be.")
    #expect(draft.finish() == .unchanged)
  }

  @Test("FR-22.1: Änderung vom anderen Gerät während der Eingabe: Das Getippte gewinnt")
  func remoteChangeKeepsOwnInput() {
    var draft = StudentNameDraft(stored: "Tom B.")
    draft.text = "Tom Bau."
    draft.storedNameChanged(to: "Tom Be.")
    #expect(draft.text == "Tom Bau.")
    #expect(draft.finish() == .save("Tom Bau."))
  }

  @Test("FR-22.1: Beide Geräte geben denselben Namen ein: nichts zu sichern")
  func remoteChangeToSameName() {
    var draft = StudentNameDraft(stored: "Tom B.")
    draft.text = "Tom Be."
    draft.storedNameChanged(to: "Tom Be.")
    #expect(!draft.isEdited)
    #expect(draft.finish() == .unchanged)
  }

  @Test("FR-22.1: Verwerfen stellt den gesicherten Namen wieder her")
  func discardRestoresStored() {
    var draft = StudentNameDraft(stored: "Tom B.")
    draft.text = "To"
    draft.discard()
    #expect(draft.text == "Tom B.")
  }

  // MARK: - Neue Namen

  @Test("FR-22.1: Eine Zeile je Name; leere und doppelte entfallen")
  func batchReadsLines() {
    let batch = StudentNameBatch(text: "Max M.\n\n Lena K. \r\nMax M.\n", listed: [])
    #expect(batch.names == ["Max M.", "Lena K."])
    #expect(!batch.hasTooLong)
    #expect(!batch.hasListed)
  }

  @Test("FR-22.1: Zu lange und schon gelistete Namen entfallen und werden gemeldet")
  func batchReportsSkipped() {
    let long = String(repeating: "x", count: Student.nameLimit + 1)
    let batch = StudentNameBatch(text: "Max M.\n\(long)\nTom B.", listed: [" Max M. "])
    #expect(batch.names == ["Tom B."])
    #expect(batch.hasTooLong)
    #expect(batch.hasListed)
  }

  // MARK: - Gleiche Namen

  @Test("FR-22.1, Q-77: Gleiche Anzeigenamen nennen alle betroffenen Personen")
  func sharedNames() {
    let first = Student(displayName: "Max M.", position: 0)
    let second = Student(displayName: "Lena K.", position: 1)
    let third = Student(displayName: "Max M. ", position: 2)
    #expect(Student.idsSharingName(in: [first, second, third]) == [first.id, third.id])
    #expect(Student.idsSharingName(in: [first, second]).isEmpty)
    #expect(Student.idsSharingName(in: []).isEmpty)
  }
}
