import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

@MainActor @Suite struct DirectMaterialServiceTests {
  let drive = FakeDirectOneDrive()
  let cache: DirectMaterialCache
  let switches = Switches()

  init() {
    cache = DirectMaterialCache(
      directory: FileManager.default.temporaryDirectory.appending(
        path: "direct-cache-\(UUID().uuidString)", directoryHint: .isDirectory))
  }

  /// Schalter für Anmeldung und Netz; eine Klasse, damit die Abschlüsse den aktuellen Wert lesen.
  @MainActor final class Switches {
    var signedIn = true
    var online = true
  }

  private func service() -> DirectMaterialService {
    let flags = self.switches
    return DirectMaterialService(
      client: drive, cache: cache, isSignedIn: { flags.signedIn }, isOnline: { flags.online })
  }

  private func reference(_ id: String, _ path: String) -> MaterialReference {
    let name = String(path.split(separator: "/").last!)
    return DirectOneDrive.reference(
      driveID: FakeDirectOneDrive.driveID, itemID: id, name: name,
      parentPath: "/drive/root:/" + path.split(separator: "/").dropLast().joined(separator: "/"))!
  }

  @Test("Bereithalten lädt ein PDF einmal; gleicher eTag lädt nicht erneut (FR-3.5, NFR-1)")
  func prefetchLoadsOnce() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf", data: Data("v1".utf8))
    let pdf = reference(id, "Englisch/Vokabeltest 8b.pdf")
    let sut = service()
    #expect(sut.availability(of: pdf) == .downloading(progress: nil))
    _ = await sut.prefetch([pdf])
    #expect(sut.availability(of: pdf) == .onDevice(isCurrent: true))
    _ = await sut.prefetch([pdf])
    #expect(drive.contentCalls == 1)
    let fetched = try #require(await sut.localFile(for: pdf))
    #expect(try Data(contentsOf: fetched.url) == Data("v1".utf8))
  }

  @Test("Neuer eTag in OneDrive lädt neu")
  func changedETagReloads() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf", data: Data("v1".utf8))
    let pdf = reference(id, "Englisch/Vokabeltest 8b.pdf")
    let sut = service()
    _ = await sut.localFile(for: pdf)
    drive.setData(Data("v2".utf8), itemID: id)
    let fetched = try #require(await sut.localFile(for: pdf))
    #expect(try Data(contentsOf: fetched.url) == Data("v2".utf8))
    #expect(drive.contentCalls == 2)
  }

  @Test("Offline mit bekannt neuerem Stand: älterer Stand, keine Datei (nie still)")
  func offlineStaleIsNotShown() async throws {
    let id = drive.addFile("Vokabeltest 8b.pdf", data: Data("v1".utf8))
    let pdf = reference(id, "Vokabeltest 8b.pdf")
    let sut = service()
    _ = await sut.localFile(for: pdf)
    drive.setData(Data("v2".utf8), itemID: id)
    // Den neuen eTag sieht das Gerät noch, das Laden des Inhalts scheitert.
    drive.contentFailure = URLError(.networkConnectionLost)
    #expect(await sut.localFile(for: pdf) == nil)
    #expect(sut.cacheState(of: pdf) == .stale)
    switches.online = false
    #expect(sut.availability(of: pdf) == .onDevice(isCurrent: false))
    #expect(await sut.localFile(for: pdf) == nil)
  }

  @Test("Umbenennen und Verschieben in OneDrive ergeben einen nachgezogenen Verweis (AK-104)")
  func renameYieldsUpdatedReference() async throws {
    let id = drive.addFile("Englisch/Vokabeltest 8b.pdf")
    let pdf = reference(id, "Englisch/Vokabeltest 8b.pdf")
    drive.move(itemID: id, toFolderPath: "Archiv", name: "Vokabeltest 9c.pdf")
    let updates = await service().prefetch([pdf])
    #expect(updates.count == 1)
    #expect(updates.first?.new.relativePath == "Archiv/Vokabeltest 9c.pdf")
    #expect(updates.first?.new.oneDriveItemID == id)
  }

  @Test("Abgemeldet: nicht verfügbar; nach signedOut ist der Zwischenspeicher leer (AK-103)")
  func signedOutClearsCache() async throws {
    let id = drive.addFile("Vokabeltest 8b.pdf")
    let pdf = reference(id, "Vokabeltest 8b.pdf")
    let sut = service()
    _ = await sut.localFile(for: pdf)
    #expect(cache.entry(for: OneDriveIdentifiers(pdf)!) != nil)
    switches.signedIn = false
    sut.signedOut()
    #expect(sut.availability(of: pdf) == .unavailable(.grantMissing))
    #expect(cache.entry(for: OneDriveIdentifiers(pdf)!) == nil)
    #expect(await sut.localFile(for: pdf) == nil)
  }

  @Test("Office-Dateien werden nicht geladen; gelöschte Datei ist nicht verfügbar mit fileMissing")
  func officeNotLoadedMissingFile() async throws {
    let pptx = drive.addFile("Unit 3.pptx")
    let gone = drive.addFile("Weg.pdf")
    let sut = service()
    _ = await sut.prefetch([reference(pptx, "Unit 3.pptx")])
    #expect(drive.contentCalls == 0)
    #expect(sut.availability(of: reference(pptx, "Unit 3.pptx")) == .onDevice(isCurrent: true))
    drive.remove(itemID: gone)
    #expect(await sut.localFile(for: reference(gone, "Weg.pdf")) == nil)
    #expect(sut.availability(of: reference(gone, "Weg.pdf")) == .unavailable(.fileMissing))
  }

  @Test("Video kommt als Datei in den Zwischenspeicher, nach den Arbeitsblättern (FR-25)")
  func videoIsCachedAfterSheets() async throws {
    let clip = drive.addFile("Physik/Experiment.mp4", data: Data("film".utf8))
    let sheet = drive.addFile("Physik/Blatt.pdf")
    let video = reference(clip, "Physik/Experiment.mp4")
    let sut = service()
    #expect(sut.availability(of: video) == .downloading(progress: nil))
    _ = await sut.prefetch([video, reference(sheet, "Physik/Blatt.pdf")])
    #expect(drive.contentIDs == [sheet, clip])
    #expect(sut.availability(of: video) == .onDevice(isCurrent: true))
    let fetched = try #require(await sut.localFile(for: video))
    #expect(fetched.url.pathExtension == "mp4")
    #expect(try Data(contentsOf: fetched.url) == Data("film".utf8))
    #expect(drive.contentCalls == 2)
  }

  @Test("Alte Videos fallen aus dem Zwischenspeicher, Arbeitsblätter bleiben")
  func oldVideosAreRemoved() async throws {
    let clip = drive.addFile("Experiment.mp4")
    let sheet = drive.addFile("Blatt.pdf")
    let video = reference(clip, "Experiment.mp4")
    let pdf = reference(sheet, "Blatt.pdf")
    let sut = service()
    let file = try #require(await sut.localFile(for: video)).url
    _ = await sut.localFile(for: pdf)
    cache.removeVideos(fetchedBefore: Date(timeIntervalSinceNow: -60))
    #expect(cache.entry(for: OneDriveIdentifiers(video)!) != nil)
    cache.removeVideos(fetchedBefore: Date(timeIntervalSinceNow: 60))
    #expect(cache.entry(for: OneDriveIdentifiers(video)!) == nil)
    #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    #expect(cache.entry(for: OneDriveIdentifiers(pdf)!) != nil)
  }

  @Test("Webadresse nur angemeldet und online")
  func webAddress() async throws {
    let id = drive.addFile("Notizen.txt")
    let sut = service()
    #expect(await sut.webAddress(for: reference(id, "Notizen.txt"))?.absoluteString == "https://onedrive.example.com/\(id)")
    switches.online = false
    #expect(await sut.webAddress(for: reference(id, "Notizen.txt")) == nil)
  }
}
