import Foundation
import Observation

#if os(iOS)
  import AVFoundation
#else
  import CoreAudio
#endif

/// Wo der Ton gerade herauskommt (FR-25.2).
struct AudioOutput: Equatable {
  /// Name vom System, etwa „Apple TV“.
  let name: String
  /// Eingebaute Lautsprecher dieses Geräts.
  let isBuiltIn: Bool

  /// Die Klasse sieht das Video, der Ton bliebe aber an diesem Gerät. Stumm geschaltet fehlt im Raum nichts.
  func missesRoom(isShownToClass: Bool, isMuted: Bool) -> Bool { isShownToClass && isBuiltIn && !isMuted }

  /// Aktueller Ausgang; `nil`, wenn das System keinen nennt.
  @MainActor static func current() -> AudioOutput? {
    #if os(iOS)
      let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
      guard let first = outputs.first else { return nil }
      // Bei mehreren Ausgängen zugleich hört die Klasse mit, sobald einer davon nicht eingebaut ist.
      let external = outputs.first { !isBuiltIn($0.portType) }
      return AudioOutput(name: (external ?? first).portName, isBuiltIn: external == nil)
    #else
      return systemOutput()
    #endif
  }

  #if os(iOS)
    static func isBuiltIn(_ port: AVAudioSession.Port) -> Bool { port == .builtInSpeaker || port == .builtInReceiver }
  #else
    private static func systemOutput() -> AudioOutput? {
      var device = AudioObjectID(kAudioObjectUnknown)
      guard
        read(
          kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal,
          of: AudioObjectID(kAudioObjectSystemObject), into: &device), device != kAudioObjectUnknown
      else { return nil }
      // Swift-Hinweis: Core Audio übergibt den Namen mit eigenem Zähler; `takeRetainedValue()` übernimmt ihn, damit er
      // wieder freigegeben wird.
      var name: Unmanaged<CFString>?
      guard read(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal, of: device, into: &name),
        let name
      else { return nil }
      // Die Kopfhörerbuchse zählt auch als eingebaut; oft hängt dort die Anlage des Raums. Nur die Lautsprecher melden
      // sich als „internal speaker“ (Kennung „ispk“).
      var source: UInt32 = 0
      let isSpeaker =
        read(kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput, of: device, into: &source)
        && source == 0x6973_706B
      return AudioOutput(name: name.takeRetainedValue() as String, isBuiltIn: isSpeaker)
    }

    private static func read<Value>(
      _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope, of object: AudioObjectID,
      into value: inout Value
    ) -> Bool {
      var address = AudioObjectPropertyAddress(
        mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
      var size = UInt32(MemoryLayout<Value>.size)
      return withUnsafeMutablePointer(to: &value) {
        AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) == noErr
      }
    }
  #endif
}
