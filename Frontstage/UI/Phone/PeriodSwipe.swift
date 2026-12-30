#if os(iOS)
  import SwiftUI
  import UIKit

  extension View {
    /// Seitlich wischen blättert (UI-37): nach rechts zurück (`-1`), nach links weiter (`+1`). Senkrechtes Scrollen bleibt
    /// unberührt.
    @ViewBuilder func pageSwipe(isEnabled: Bool, onSwipe: @escaping @MainActor (Int) -> Void) -> some View {
      if isEnabled { gesture(PageSwipeGesture(onSwipe: onSwipe)) } else { self }
    }
  }

  /// Waagerechtes Wischen innerhalb einer senkrecht scrollenden Seite.
  ///
  /// Swift-Hinweis: Eine `DragGesture` von SwiftUI kennt ihre Richtung erst, wenn sie schon begonnen hat, und kann damit
  /// dem Scrollen in die Quere kommen. `UIGestureRecognizerRepresentable` bindet stattdessen eine Geste aus UIKit ein;
  /// deren Delegate lehnt sie vor dem Beginn ab, wenn der Finger eher senkrecht läuft.
  struct PageSwipeGesture: UIGestureRecognizerRepresentable {
    let onSwipe: @MainActor (Int) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
      let recognizer = UIPanGestureRecognizer()
      recognizer.maximumNumberOfTouches = 1
      recognizer.delegate = context.coordinator
      return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
      guard recognizer.state == .ended else { return }
      let distance = recognizer.translation(in: recognizer.view).x
      let speed = recognizer.velocity(in: recognizer.view).x
      if let step = Self.step(distance: distance, speed: speed) { onSwipe(step) }
    }

    /// Weit genug gezogen oder kurz und schnell gewischt; wer am Ende wieder zurückzieht, meint es nicht so.
    static func step(distance: CGFloat, speed: CGFloat) -> Int? {
      guard abs(distance) > 80 || (abs(distance) > 20 && abs(speed) > 400) else { return nil }
      guard abs(speed) < 100 || (speed > 0) == (distance > 0) else { return nil }
      return distance > 0 ? -1 : 1
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
      func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: pan.view)
        return abs(velocity.x) > abs(velocity.y) * 1.5
      }
    }
  }
#endif
