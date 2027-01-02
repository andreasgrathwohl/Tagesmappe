import Foundation
import Testing

@testable import Frontstage

#if os(iOS)
  import AVFoundation
#endif

/// Wo der Ton herauskommt (FR-25.2).
@MainActor @Suite struct AudioOutputTests {
  @Test("FR-25.2: Gewarnt wird nur, wenn die Klasse das Bild sieht und der Ton an diesem Gerät bliebe")
  func missesRoom() {
    let builtIn = AudioOutput(name: "Lautsprecher", isBuiltIn: true)
    let room = AudioOutput(name: "Apple TV", isBuiltIn: false)
    #expect(builtIn.missesRoom(isShownToClass: true, isMuted: false))
    #expect(!builtIn.missesRoom(isShownToClass: true, isMuted: true))
    #expect(!builtIn.missesRoom(isShownToClass: false, isMuted: false))
    #expect(!room.missesRoom(isShownToClass: true, isMuted: false))
  }

  #if os(iOS)
    @Test("FR-25.2: Nur die Lautsprecher des Geräts gelten als eingebaut")
    func ports() {
      #expect(AudioOutput.isBuiltIn(.builtInSpeaker))
      for port in [AVAudioSession.Port.airPlay, .HDMI, .bluetoothA2DP, .headphones, .usbAudio] {
        #expect(!AudioOutput.isBuiltIn(port))
      }
    }
  #endif
}
