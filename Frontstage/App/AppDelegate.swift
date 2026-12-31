#if os(iOS)
  import UIKit

  /// UIKit-App-Delegate für die Szene des Zweitbildschirms und stille Mitteilungen.
  final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Für stille Mitteilungen aus iCloud (ADR-0027). Sie zeigen nichts an und brauchen deshalb keine Erlaubnis.
    func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
      application.registerForRemoteNotifications()
      AppSwitchCoverController.shared.start()
      return true
    }

    /// iOS weckt die App dafür bis zu 30 Sekunden im Hintergrund und wartet auf `completionHandler`.
    func application(
      _ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
      fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
      Task {
        let changed = await DeviceSignalReceiver.shared.received()
        completionHandler(changed ? .newData : .noData)
      }
    }

    func application(
      _ application: UIApplication,
      configurationForConnecting connectingSceneSession: UISceneSession,
      options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
      Self.sceneConfiguration(for: connectingSceneSession.role)
    }

    /// Konfiguration je Szenenrolle; eigene Funktion, damit ein Test sie ohne `UISceneSession` prüfen kann
    /// (`UISceneSession` hat keinen öffentlichen Initialisierer).
    static func sceneConfiguration(for role: UISceneSession.Role) -> UISceneConfiguration {
      let configuration = UISceneConfiguration(name: nil, sessionRole: role)
      // Die Rolle des Zweitbildschirms wird immer angenommen – auch ab iOS 27, ohne `#unavailable`-Sperre.
      // Bis iOS 26 verbindet das System die Szene von selbst. Ab iOS 27 kommt sie regulär über das
      // Szenen-Zubehör (`SceneAccessoryRegistrar`); dieser Weg steckt aber in `#if compiler(>=6.4)` und
      // fehlt in einem mit Xcode 26 gebauten Stand (CI, TestFlight). Fiele die Annahme hier weg, bekäme die
      // Szene dort die SwiftUI-Hauptkonfiguration, und die Tagesansicht erschiene auf dem Bildschirm im
      // Klassenraum – das verbietet FR-6.2. Lieber unsere Szene des Zweitbildschirms als die Hauptansicht.
      if role == .windowExternalDisplayNonInteractive {
        configuration.delegateClass = ExternalDisplaySceneDelegate.self
      }
      // Hauptszene: frische Konfiguration ohne `delegateClass`, SwiftUI setzt dann seinen eigenen
      // Szenen-Delegate ein. Nie `connectingSceneSession.configuration` zurückgeben: deren `delegateClass`
      // ist bereits SwiftUIs `AppSceneDelegate`; SwiftUI behandelt sie als fremden Delegate, verschachtelt
      // `AppSceneDelegate` in sich selbst und läuft in endlose Rekursion (Stapelüberlauf, SIGSEGV beim Start,
      // CI-Lauf 43586699822).
      return configuration
    }
  }
#else
  import AppKit

  /// AppKit-App-Delegate für stille Mitteilungen aus iCloud (ADR-0027).
  final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
      NSApplication.shared.registerForRemoteNotifications()
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
      Task { _ = await DeviceSignalReceiver.shared.received() }
    }
  }
#endif
