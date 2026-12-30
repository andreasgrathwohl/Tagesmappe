import Foundation
import Testing

@testable import FrontstageCore

@Suite struct VideoMaterialTests {
  private func reference(_ path: String, kind: MaterialFileKind) -> MaterialReference {
    MaterialReference(folderGrantName: "Unterricht", relativePath: path, displayName: "Film", fileKind: kind)
  }

  @Test("FR-25: Videoendungen ergeben die Dateiart Video", arguments: ["mp4", "MOV", "m4v", "webm"])
  func kindFromExtension(ext: String) {
    #expect(MaterialFileKind(fileExtension: ext) == .video)
  }

  @Test("Video öffnet in der App, aber ohne Stift und Lösung")
  func opening() {
    #expect(MaterialFileKind.video.opensInApp)
    #expect(!MaterialFileKind.video.opensInViewer)
    #expect(MaterialFileKind.pdf.opensInApp)
    #expect(!MaterialFileKind.presentation.opensInApp)
  }

  @Test("Q-75: Video wird als „other“ gespeichert und über die Endung wieder erkannt")
  func storedKind() {
    #expect(MaterialFileKind.video.storedRaw == "other")
    #expect(MaterialFileKind.pdf.storedRaw == "pdf")
    #expect(MaterialFileKind(storedRaw: "other", fileExtension: "mp4") == .video)
    #expect(MaterialFileKind(storedRaw: "other", fileExtension: "zip") == .other)
    #expect(MaterialFileKind(storedRaw: "hologram", fileExtension: "pdf") == .other)
    #expect(MaterialFileKind(storedRaw: "image", fileExtension: "mp4") == .image)
  }

  @Test("Q-75: Verweis auf ein Video bleibt für ältere Versionen lesbar")
  func referenceRoundTrip() throws {
    let video = reference("Bio/Zelle.mp4", kind: .video)
    let data = try JSONEncoder().encode(video)
    let text = try #require(String(data: data, encoding: .utf8))
    #expect(text.contains("\"fileKind\":\"other\""))
    #expect(try JSONDecoder().decode(MaterialReference.self, from: data) == video)
  }

  @Test("Q-75: Eine unbekannte Dateiart macht den Verweis nicht unlesbar")
  func unknownKind() throws {
    let json = #"{"folderGrantName":"Unterricht","relativePath":"a.xyz","displayName":"a","fileKind":"hologram"}"#
    let decoded = try JSONDecoder().decode(MaterialReference.self, from: Data(json.utf8))
    #expect(decoded.fileKind == .other)
    #expect(decoded.oneDriveItemID == nil)
  }

  @Test("FR-25: Ein Video am Gerät öffnet in der eigenen Anzeige")
  func route() {
    func context(_ availability: MaterialAvailability) -> OpenContext {
      OpenContext(
        fileKind: .video, officeApp: nil, availability: availability, isOnline: true, isMicrosoftSignedIn: false,
        isOfficeAppInstalled: false, oneDriveDocumentURL: nil)
    }
    #expect(OpenRouter.route(context(.onDevice(isCurrent: true))) == .viewer)
    #expect(OpenRouter.route(context(.downloading(progress: nil))) == .waitForDownload(then: .viewer))
  }
}
