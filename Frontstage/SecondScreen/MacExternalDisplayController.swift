#if os(macOS)
  import AppKit
  import CoreGraphics
  import FrontstageCore
  import OSLog
  import SwiftUI

  /// Zweitbildschirm am Mac: ein randloses, nicht bedienbares Fenster füllt den externen Bildschirm und zeigt
  /// dieselbe Oberfläche wie die Szene des Zweitbildschirms am iPad (`ExternalDisplaySceneDelegate`).
  ///
  /// Ob das Fenster gerade zu sehen ist oder der Bildschirm frei bleibt, entscheidet `ClassScreenPresence` (FR-11.11).
  ///
  /// Swift-Hinweis: Am Mac gibt es keine eigene Szene für einen externen Bildschirm. Das Fenster wird deshalb in
  /// AppKit angelegt; `NSHostingView` bettet die SwiftUI-Ansicht ein (Gegenstück zu `UIHostingController`).
  @MainActor final class MacExternalDisplayController {
    /// App-weite Instanz; das Fenster gibt es höchstens einmal.
    static let shared = MacExternalDisplayController()

    private static let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "SecondScreen")

    /// Fenster auf dem Zweitbildschirm; `nil`, solange keiner gewählt ist.
    private var window: NSWindow?
    /// Zuletzt gemeldetes Bildformat, damit `updateAspectRatio` nur bei echter Änderung läuft.
    private var lastAspectRatio: Double?
    /// Beobachter der Benachrichtigungen; zugleich Merkmal für „schon gestartet“.
    private var observers: [NSObjectProtocol] = []
    /// Läuft gerade `update()`? Schutz vor Wiedereintritt: Legt `update()` das Fenster an, könnte AppKit dabei selbst
    /// eine Bildschirm-Benachrichtigung senden, und ein zweites Fenster entstünde (Abschluss-Review).
    private var isUpdating = false
    /// Zuletzt bekannter Bedienbildschirm; gilt weiter, solange kein Hauptfenster da ist (App im Hintergrund), damit
    /// das Fenster nicht auf den Bildschirm der Lehrkraft springt.
    private var lastControlID: UInt32?
    /// Zeigen oder frei lassen: Einstellung, Wahl von Hand und Unterrichtszeit.
    private var presence = ClassScreenPresence(timing: MacExternalDisplayController.storedTiming)
    /// Prüft die Unterrichtszeit, solange ein zweiter Bildschirm da ist.
    private var ticker: Timer?

    /// Schlüssel der Einstellung „Klassenbildschirm zeigen“; gilt für diesen Mac.
    static let timingKey = "secondScreen.classScreenTiming"
    static let defaultTiming = ClassScreenTiming.duringLessons

    private static var storedTiming: ClassScreenTiming {
      UserDefaults.standard.string(forKey: timingKey).flatMap(ClassScreenTiming.init(rawValue:)) ?? defaultTiming
    }

    private init() {}

    /// Beginnt die Beobachtung der Bildschirme und wertet sofort einmal aus. Ein weiterer Aufruf wirkt nicht.
    func start() {
      guard observers.isEmpty else { return }
      let center = NotificationCenter.default
      // Bildschirm an- oder abgesteckt, Auflösung oder Anordnung geändert; oder das Hauptfenster wandert auf einen
      // anderen Bildschirm (dann wechselt der Bedienbildschirm).
      let names = [NSApplication.didChangeScreenParametersNotification, NSWindow.didChangeScreenNotification]
      for name in names {
        // Swift-Hinweis: Mit `queue: .main` läuft der Block auf dem Haupt-Thread; `MainActor.assumeIsolated` teilt
        // das dem Compiler mit (Swift 6), damit der Aufruf der `@MainActor`-Methode erlaubt ist.
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { self?.update() }
        }
        observers.append(token)
      }
      update()
    }

    /// Wertet neu aus, etwa nach geänderter Einstellung oder mit neuem Datenspeicher. Vor `start()` wirkungslos.
    func refresh() {
      guard !observers.isEmpty else { return }
      update()
    }

    /// „Klassenbildschirm zeigen“ und „ausblenden“ (FR-11.11). Vor `start()` wirkungslos.
    func setShown(_ shown: Bool) {
      guard !observers.isEmpty else { return }
      presence.choose(shown: shown)
      update()
    }

    /// Ermittelt die Bildschirme, wählt den für die Bühne und legt das Fenster an, verschiebt oder schließt es.
    private func update() {
      guard !isUpdating else { return }
      isUpdating = true
      defer { isUpdating = false }
      let screens = NSScreen.screens
      var candidates: [DisplayCandidate] = []
      var screenByID: [UInt32: NSScreen] = [:]
      for screen in screens {
        guard let id = Self.displayID(of: screen) else { continue }
        let frame = screen.frame
        candidates.append(
          DisplayCandidate(
            id: id, isBuiltin: CGDisplayIsBuiltin(id) != 0, isMirrored: CGDisplayIsInMirrorSet(id) != 0,
            width: Double(frame.width), height: Double(frame.height)))
        screenByID[id] = screen
      }
      let controlID: UInt32?
      if let mainScreen = NSApp.mainWindow?.screen, let id = Self.displayID(of: mainScreen) {
        controlID = id
        lastControlID = id
      } else {
        controlID = lastControlID ?? NSScreen.main.flatMap { Self.displayID(of: $0) }
      }
      let status = ExternalDisplayChoice.status(of: candidates, controlDisplayID: controlID)
      // Swift-Hinweis: `case .external(let chosen)` bindet den mitgelieferten Wert des Enum-Falls an `chosen`.
      switch status {
      case .external(let chosen):
        SecondScreenState.shared.setMirroring(false)
        startTicker()
        presence.timing = Self.storedTiming
        presence.update(isTeachingTime: isTeachingTime(), hasOpenContent: hasOpenContent)
        if presence.isShown, let screen = screenByID[chosen.id] {
          SecondScreenState.shared.setStandby(false)
          show(on: screen, candidate: chosen)
        } else {
          hide()
          SecondScreenState.shared.setStandby(true)
        }
      case .mirroring:
        // Kein Fenster: Auf einem gespiegelten Bildschirm sähe die Klasse sonst die Bedienung (FR-11.9).
        displayRemoved()
        SecondScreenState.shared.setMirroring(true)
      case .none:
        displayRemoved()
        SecondScreenState.shared.setMirroring(false)
      }
    }

    /// Kein eigener Bildschirm mehr: Fenster, Wahl von Hand und Zeitprüfung enden.
    private func displayRemoved() {
      hide()
      ticker?.invalidate()
      ticker = nil
      presence.displayRemoved()
      SecondScreenState.shared.setStandby(false)
    }

    /// Alle 30 Sekunden; so wirken auch ein geänderter Stundenplan und ein eingetragener Ausfall ohne weiteren Anstoß.
    private func startTicker() {
      guard ticker == nil else { return }
      let timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
        // Wie bei den Beobachtern: Der Timer läuft auf dem Haupt-Thread, hier erfährt es der Compiler.
        MainActor.assumeIsolated { self?.update() }
      }
      // Spielraum, damit das System mehrere Timer zusammenlegen kann (spart Strom).
      timer.tolerance = 5
      ticker = timer
    }

    /// Den Stundenplan nur lesen, wenn die Einstellung ihn braucht.
    private func isTeachingTime() -> Bool {
      guard presence.timing == .duringLessons, let store = ClassroomServices.shared.store else { return false }
      return RunningLesson.isTeachingTime(in: store, at: .now)
    }

    /// Die Klasse sieht gerade etwas, das die Lehrkraft geöffnet hat.
    private var hasOpenContent: Bool {
      switch SecondScreenState.shared.content {
      case .material, .board, .seatingPlan: true
      case .classScreen, .dark: false
      }
    }

    /// Zeigt das Fenster auf `screen`; meldet die Verbindung beim ersten Mal, danach nur geänderte Formate.
    private func show(on screen: NSScreen, candidate: DisplayCandidate) {
      let frame = screen.frame
      if let window {
        if window.frame != frame { window.setFrame(frame, display: true) }
      } else {
        window = Self.makeWindow(frame: frame)
        let ratio = candidate.aspectRatio ?? 16.0 / 9.0
        lastAspectRatio = ratio
        SecondScreenState.shared.displayConnected(aspectRatio: ratio)
        Self.logger.info("Zweitbildschirm verbunden, Format \(ratio, privacy: .public)")
        return
      }
      // Nur das Bildformat nachziehen: „Dunkel“ (FR-11.4) darf dadurch nicht aufgehoben werden (AK-35).
      guard let ratio = candidate.aspectRatio, ratio != lastAspectRatio else { return }
      lastAspectRatio = ratio
      SecondScreenState.shared.updateAspectRatio(ratio)
    }

    /// Schließt das Fenster und meldet die Trennung, nur wenn vorher eines offen war.
    private func hide() {
      guard let window else { return }
      window.orderOut(nil)
      window.close()
      self.window = nil
      lastAspectRatio = nil
      SecondScreenState.shared.displayDisconnected()
      Self.logger.info("Zweitbildschirm getrennt")
    }

    /// Randloses Fenster über der Menüleiste, ohne Maus, in allen Spaces und neben Vollbild-Fenstern.
    private static func makeWindow(frame: CGRect) -> NSWindow {
      let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
      window.contentView = NSHostingView(
        rootView: SecondScreenRootView(state: .shared).secondScreenOutput())
      // Swift-Hinweis: `CGWindowLevelForKey` liefert die Ebene als `Int32`; `NSWindow.Level` erwartet `Int`.
      window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
      window.ignoresMouseEvents = true
      window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
      window.isExcludedFromWindowsMenu = true
      window.hidesOnDeactivate = false
      // Ohne das gibt AppKit das Fenster beim Schließen selbst frei, obwohl hier noch ein Verweis bestehen kann.
      window.isReleasedWhenClosed = false
      window.backgroundColor = .black
      window.setFrame(frame, display: true)
      window.orderFrontRegardless()
      return window
    }

    /// `CGDirectDisplayID` eines Bildschirms aus seiner Gerätebeschreibung (Schlüssel „NSScreenNumber“, laut Apple
    /// eine `NSNumber`).
    private static func displayID(of screen: NSScreen) -> UInt32? {
      let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      return number.map { CGDirectDisplayID($0.uint32Value) }
    }
  }
#endif
