import FrontstageCore

#if os(iOS)
  import UIKit
#endif

extension SyncScope {
  /// Umfang dieses Geräts: Das iPhone zeigt nur die Arbeitszeit und lädt deshalb weder Material noch Schülernamen aus
  /// OneDrive (ADR-0025); iPad und Mac gleichen alles ab.
  @MainActor static var current: SyncScope {
    #if os(iOS)
      UIDevice.current.userInterfaceIdiom == .phone ? .workTime : .full
    #else
      .full
    #endif
  }
}
