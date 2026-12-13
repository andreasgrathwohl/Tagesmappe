import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// OneDrive-Auswahl (FR-3.5, UI-25).
@MainActor @Suite struct OneDrivePickerModelTests {
  let drive = FakeDirectOneDrive()
  let switches = Switches()

  @MainActor final class Switches {
    var signedIn = true
    var online = true
  }

  private func model(kinds: Set<MaterialFileKind>? = nil) -> OneDrivePickerModel {
    let flags = switches
    return OneDrivePickerModel(
      client: drive, kinds: kinds, isSignedIn: { flags.signedIn }, isOnline: { flags.online },
      searchDelay: .milliseconds(1))
  }

  private func names(_ state: OneDrivePickerState) -> [String] {
    guard case .entries(let entries) = state else { return [] }
    return entries.map(\.name)
  }

  @Test("Wurzel: Ordner zuerst, Notiz-Ordner ausgeblendet")
  func loadsRoot() async {
    drive.addFile("Englisch/Vokabeltest 8b.pdf")
    drive.addFile("Arbeitsplan.docx")
    drive.addFile("Englisch/Vokabeltest 8b.frontstage-notizen/2026-11-17_8b_englisch_1.json")
    let sut = model()
    await sut.load(.root)
    #expect(names(sut.state(of: .root)) == ["Englisch", "Arbeitsplan.docx"])
    let english = OneDriveFolder.root.child("Englisch")
    await sut.load(english)
    #expect(names(sut.state(of: english)) == ["Vokabeltest 8b.pdf"])
  }

  @Test("Bei der Lösung nur PDF und Bild")
  func filtersKinds() async {
    drive.addFile("Englisch/Lösung 8b.pdf")
    drive.addFile("Englisch/Unit 4.pptx")
    drive.addFile("Englisch/Tafelbild.png")
    let sut = model(kinds: [.pdf, .image])
    let english = OneDriveFolder.root.child("Englisch")
    await sut.load(english)
    #expect(names(sut.state(of: english)) == ["Lösung 8b.pdf", "Tafelbild.png"])
  }

  @Test("Start im Ordner des Blatts: Stapel bis dorthin")
  func stackToFolder() {
    #expect(OneDriveFolder.stack(to: "Englisch/Unit 3").map(\.path) == ["Englisch", "Englisch/Unit 3"])
    #expect(OneDriveFolder.stack(to: "").isEmpty)
  }

  @Test("Fehlender Ordner, leerer Ordner")
  func missingAndEmpty() async {
    drive.addFile("Leer/Unterordner/x.pdf")
    let sut = model(kinds: [.image])
    await sut.load(OneDriveFolder(path: "Gibt es nicht"))
    #expect(sut.state(of: OneDriveFolder(path: "Gibt es nicht")) == .notFound)
    await sut.load(OneDriveFolder(path: "Leer/Unterordner"))
    #expect(sut.state(of: OneDriveFolder(path: "Leer/Unterordner")) == .empty)
  }

  @Test("Suche nach der Pause findet nur Dateien")
  func searchFindsFiles() async {
    drive.addFile("Englisch/Vokabeltest 8b.pdf")
    drive.addFile("Vokabeln/Liste 9c.pdf")
    let sut = model()
    sut.query = "vokabel"
    await sut.search()
    #expect(names(sut.searchResult ?? .loading) == ["Vokabeltest 8b.pdf"])
    sut.query = "   "
    await sut.search()
    #expect(sut.searchResult == nil)
  }

  @Test("Abgebrochene Suche geht nicht ans Netz")
  func cancelledSearchDoesNothing() async {
    drive.addFile("Englisch/Vokabeltest 8b.pdf")
    let sut = OneDrivePickerModel(
      client: drive, kinds: nil, isSignedIn: { true }, isOnline: { true }, searchDelay: .seconds(60))
    sut.query = "vokabel"
    let task = Task { await sut.search() }
    task.cancel()
    await task.value
    #expect(sut.searchResult == nil)
  }

  @Test("Ohne Netz, ohne Anmeldung, abgelaufene Anmeldung")
  func offlineAndSignIn() async {
    let sut = model()
    switches.online = false
    await sut.load(.root)
    #expect(sut.state(of: .root) == .offline)
    switches.online = true
    switches.signedIn = false
    await sut.load(.root, force: true)
    #expect(sut.state(of: .root) == .signInRequired)
    switches.signedIn = true
    drive.failure = MicrosoftAccountError.interactionRequired
    await sut.load(.root, force: true)
    #expect(sut.state(of: .root) == .signInRequired)
    drive.failure = URLError(.notConnectedToInternet)
    await sut.load(.root, force: true)
    #expect(sut.state(of: .root) == .offline)
    drive.failure = GraphError.httpStatus(500)
    await sut.load(.root, force: true)
    #expect(sut.state(of: .root) == .failed)
  }

  @Test("Ohne Graph-Zugang: Anmeldung nötig")
  func noClient() async {
    let sut = OneDrivePickerModel(client: nil, kinds: nil, isSignedIn: { true }, isOnline: { true })
    await sut.load(.root)
    #expect(sut.state(of: .root) == .signInRequired)
  }
}
