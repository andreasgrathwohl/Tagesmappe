import Foundation
import Testing

@testable import FrontstageCore

private func display(
  _ id: UInt32, builtin: Bool = false, mirrored: Bool = false,
  width: Double = 1920, height: Double = 1080
) -> DisplayCandidate {
  DisplayCandidate(
    id: id, isBuiltin: builtin, isMirrored: mirrored, width: width, height: height)
}

@Suite("SecondScreen ExternalDisplayChoice")
struct ExternalDisplayChoiceTests {
  @Test("nur ein Bildschirm: kein Zweitbildschirm")
  func singleDisplay() {
    #expect(ExternalDisplayChoice.pick(from: [display(1, builtin: true)], controlDisplayID: 1) == nil)
  }

  @Test("eingebauter Bedienbildschirm plus externer: der externe")
  func builtinPlusExternal() {
    let result = ExternalDisplayChoice.pick(
      from: [display(1, builtin: true), display(2)], controlDisplayID: 1)
    #expect(result?.id == 2)
  }

  @Test("gespiegelter externer wird nicht gewählt")
  func mirroredExternal() {
    let result = ExternalDisplayChoice.pick(
      from: [display(1, builtin: true), display(2, mirrored: true)], controlDisplayID: 1)
    #expect(result == nil)
  }

  @Test("Hauptfenster auf dem externen: der eingebaute wird Zweitbildschirm")
  func controlOnExternal() {
    let result = ExternalDisplayChoice.pick(
      from: [display(1, builtin: true), display(2)], controlDisplayID: 2)
    #expect(result?.id == 1)
  }

  @Test("externe vor eingebauten, sonst Listenreihenfolge")
  func ordering() {
    let first = ExternalDisplayChoice.pick(
      from: [display(1), display(3, builtin: true), display(4)], controlDisplayID: 1)
    #expect(first?.id == 4)
    let second = ExternalDisplayChoice.pick(
      from: [display(1, builtin: true), display(5), display(6)], controlDisplayID: 1)
    #expect(second?.id == 5)
  }

  @Test("ohne Bedienbildschirm-ID ist der erste Eintrag der Bedienbildschirm")
  func nilControlID() {
    let result = ExternalDisplayChoice.pick(from: [display(1), display(2)], controlDisplayID: nil)
    #expect(result?.id == 2)
  }

  @Test("Seitenverhältnis")
  func aspectRatio() {
    #expect(display(1).aspectRatio == 16.0 / 9.0)
    #expect(display(1, height: 0).aspectRatio == nil)
  }

  @Test("status: gewählter externer")
  func statusExternal() {
    let status = ExternalDisplayChoice.status(
      of: [display(1, builtin: true), display(2)], controlDisplayID: 1)
    #expect(status == .external(display(2)))
  }

  @Test("status: nur der gespiegelte Bedienbildschirm ist Spiegelung")
  func statusMirroring() {
    let status = ExternalDisplayChoice.status(
      of: [display(1, builtin: true, mirrored: true)], controlDisplayID: 1)
    #expect(status == .mirroring)
  }

  @Test("status: der eigene Bildschirm schlägt die Spiegelung")
  func statusExternalBeatsMirroring() {
    let status = ExternalDisplayChoice.status(
      of: [display(1, builtin: true, mirrored: true), display(2)], controlDisplayID: 1)
    #expect(status == .external(display(2)))
  }

  @Test("status: nur ein nicht gespiegelter Bildschirm ist none")
  func statusNone() {
    let status = ExternalDisplayChoice.status(
      of: [display(1, builtin: true)], controlDisplayID: 1)
    #expect(status == .none)
  }
}
