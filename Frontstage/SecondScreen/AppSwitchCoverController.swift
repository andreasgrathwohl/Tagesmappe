#if os(iOS)
  import FrontstageCore
  import SwiftUI
  import UIKit

  /// Verdeckt das Hauptfenster beim Wechsel zwischen Apps mit dem Bild des Zweitbildschirms (FR-11.10). Solange das
  /// System dabei das iPad spiegelt, sieht die Klasse so weiter ihr Bild statt der Bedienung. Wann verdeckt wird,
  /// entscheidet `AppSwitchCover` im Kern.
  ///
  /// Ein eigenes Fenster statt einer Schicht in der Wurzelansicht: Es liegt auch über Vollbild und Blättern.
  ///
  /// Swift-Hinweis: UIKit meldet den Lebenszyklus jeder Szene über `NotificationCenter`. Der Weg mit `selector` ruft die
  /// Methode sofort auf dem Hauptthread auf; ein `Task` dazwischen käme zu spät für das Bild, das das System aufnimmt.
  /// `selector` braucht Methoden mit `@objc` und eine Klasse, die von `NSObject` erbt.
  @MainActor final class AppSwitchCoverController: NSObject {
    static let shared = AppSwitchCoverController()

    /// Abdeckung eines Hauptfensters; mehrere sind möglich (geteilte Ansicht), jede Szene hat ihre eigene.
    private struct Entry {
      var cover = AppSwitchCover()
      var window: UIWindow?
      /// Wartet nach der Rückkehr auf den Zweitbildschirm.
      var waiting: Task<Void, Never>?
    }

    /// So lange bleibt die Abdeckung nach der Rückkehr höchstens, falls kein Zweitbildschirm mehr kommt.
    private static let longestWait: Duration = .milliseconds(1500)
    /// Der Zweitbildschirm hat schon wieder sein Bild: nur noch das Umschalten des Systems abwarten.
    private static let settleWait: Duration = .milliseconds(300)

    private var entries: [String: Entry] = [:]
    private var isStarted = false

    /// Einmal beim Start der App.
    func start() {
      guard !isStarted else { return }
      isStarted = true
      let center = NotificationCenter.default
      center.addObserver(
        self, selector: #selector(sceneWillDeactivate(_:)), name: UIScene.willDeactivateNotification, object: nil)
      center.addObserver(
        self, selector: #selector(sceneDidEnterBackground(_:)), name: UIScene.didEnterBackgroundNotification,
        object: nil)
      center.addObserver(
        self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
      center.addObserver(
        self, selector: #selector(sceneDidDisconnect(_:)), name: UIScene.didDisconnectNotification, object: nil)
    }

    /// Der Zweitbildschirm zeigt wieder sein eigenes Bild (`ExternalDisplaySceneDelegate`).
    func displayDidConnect() {
      for id in Array(entries.keys) where entries[id]?.cover.phase == .returning {
        finishReturn(of: id, after: Self.settleWait)
      }
    }

    // MARK: Lebenszyklus der Hauptfenster

    @objc private func sceneWillDeactivate(_ notification: Notification) {
      guard let scene = mainScene(notification) else { return }
      let id = scene.session.persistentIdentifier
      var entry = entries[id] ?? Entry()
      entry.waiting?.cancel()
      entry.waiting = nil
      entry.cover.willDeactivate(isSecondScreenConnected: SecondScreenState.shared.isConnected)
      if entry.cover.isVisible, entry.window == nil { entry.window = makeWindow(in: scene) }
      entries[id] = entry
    }

    @objc private func sceneDidEnterBackground(_ notification: Notification) {
      guard let scene = mainScene(notification) else { return }
      entries[scene.session.persistentIdentifier]?.cover.didEnterBackground()
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
      guard let scene = mainScene(notification) else { return }
      let id = scene.session.persistentIdentifier
      guard entries[id] != nil else { return }
      entries[id]?.cover.didActivate()
      if entries[id]?.cover.phase == .returning {
        finishReturn(of: id, after: SecondScreenState.shared.isConnected ? Self.settleWait : Self.longestWait)
      } else {
        removeIfHidden(id)
      }
    }

    @objc private func sceneDidDisconnect(_ notification: Notification) {
      guard let scene = mainScene(notification) else { return }
      let entry = entries.removeValue(forKey: scene.session.persistentIdentifier)
      entry?.waiting?.cancel()
      entry?.window?.isHidden = true
    }

    /// Nur die bedienbaren Fenster, nie die Szene des Zweitbildschirms.
    private func mainScene(_ notification: Notification) -> UIWindowScene? {
      guard let scene = notification.object as? UIWindowScene, scene.session.role == .windowApplication else {
        return nil
      }
      return scene
    }

    // MARK: Fenster

    private func finishReturn(of id: String, after delay: Duration) {
      entries[id]?.waiting?.cancel()
      entries[id]?.waiting = Task { [weak self] in
        try? await Task.sleep(for: delay)
        guard !Task.isCancelled, let self else { return }
        self.entries[id]?.cover.returnFinished()
        self.removeIfHidden(id)
      }
    }

    private func removeIfHidden(_ id: String) {
      guard let entry = entries[id], !entry.cover.isVisible else { return }
      entry.window?.isHidden = true
      entries[id] = nil
    }

    /// Dieselbe Ansicht wie auf dem Zweitbildschirm, eingepasst, mit schwarzem Rand: Das iPad hat ein anderes Format,
    /// und auf dem Beamer verschwindet ein schwarzer Rand.
    ///
    /// Swift-Hinweis: `isHidden = false` zeigt das Fenster, ohne ihm die Tastatur zu geben (das täte
    /// `makeKeyAndVisible()`); eine laufende Eingabe darunter bleibt bestehen.
    private func makeWindow(in scene: UIWindowScene) -> UIWindow {
      let window = UIWindow(windowScene: scene)
      window.windowLevel = .alert + 1
      let content = SecondScreenPreview(state: .shared, letterbox: .black)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .secondScreenEnvironment()
      let controller = UIHostingController(rootView: content)
      controller.view.backgroundColor = .black
      window.rootViewController = controller
      window.isHidden = false
      // Sofort zeichnen: Gleich danach nimmt das System das Bild für den Wechsel auf.
      window.layoutIfNeeded()
      return window
    }
  }
#endif
