import Foundation
import Testing

@testable import Frontstage

/// ADR-0021, FR-22.7: Ins öffentliche Protokoll kommt nichts aus dem Inhalt eines Fehlers.
@Suite struct LogSafeErrorTests {
  @Test("NSError: nur Domain und Code, nichts aus userInfo")
  func nsErrorOmitsUserInfo() {
    let error = NSError(
      domain: "TestDomain", code: 42,
      userInfo: [
        NSLocalizedDescriptionKey: "Datensatz von Max Mustermann nicht gespeichert",
        "displayName": "Max Mustermann",
      ])
    let text = LogSafeError.describe(error)
    #expect(text == "TestDomain 42")
    #expect(!text.contains("Mustermann"))
  }

  @Test("Eigener Fehler mit Werten: nur Typ und Fallname")
  func enumCaseOmitsValues() {
    let text = LogSafeError.describe(RemoteDataFolderError.preconditionFailed(path: "MaterialLink/geheim.json"))
    #expect(text == "RemoteDataFolderError.preconditionFailed")
    #expect(!text.contains("geheim"))
  }

  @Test("Eigener Fehler ohne Werte: Typname, höchstens mit Fallname")
  func enumCaseWithoutValues() {
    #expect(LogSafeError.describe(RemoteDataFolderError.offline).hasPrefix("RemoteDataFolderError"))
  }

  @Test("Eigene Beschreibung eines Fehlers erscheint nicht")
  func customDescriptionIsNotUsed() {
    struct Described: Error, CustomStringConvertible {
      var description: String { "Max Mustermann" }
    }
    #expect(!LogSafeError.describe(Described()).contains("Mustermann"))
  }
}
