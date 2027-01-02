import FrontstageCore
import SwiftUI

/// Restzeit des Phasen-Timers über dem Zweitbildschirm (FR-11.2, UI-50).
///
/// Auf dem Klassenbildschirm (`isProminent`) steht sie sehr groß unten rechts, lesbar aus der letzten Reihe. Über
/// Material, Tafel und Sitzplan bleibt sie eine kleinere Karte oben rechts, damit sie den Inhalt nicht verdeckt.
///
/// Bei `idle` erscheint nichts. Läuft der Timer ab, steht neben `0:00` ein Text „Zeit ist um“ –
/// der Ablauf darf nicht nur an Bewegung oder Farbe erkennbar sein (DESIGN.md „Wiederkehrende Fallen“).
struct PhaseTimerOverlay: View {
  /// `true` = Klassenbildschirm darunter, `false` = Material, Tafel oder Sitzplan.
  let isProminent: Bool

  @Environment(LessonSessionState.self) private var session

  init(isProminent: Bool) {
    self.isProminent = isProminent
  }

  var body: some View {
    if session.timer.state != .idle {
      GeometryReader { proxy in
        let unit = CGFloat(ClassScreenMetrics.unit(width: proxy.size.width, height: proxy.size.height))
        // Eigene Sekundentaktung; die Restzeit rechnet aus dem Endzeitpunkt, nicht aus Ticks.
        TimelineView(.periodic(from: .now, by: 1)) { context in
          if isProminent {
            digits(at: context.date, size: 150 * unit, expiredSize: 44 * unit)
              .padding(40 * unit)
          } else {
            digits(at: context.date, size: 60 * unit, expiredSize: 24 * unit)
              .padding(.horizontal, 18 * unit)
              .padding(.vertical, 8 * unit)
              .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14 * unit))
              .padding(20 * unit)
          }
        }
        // Swift-Hinweis: Kinder eines `GeometryReader` liegen oben links; der Rahmen in voller Größe setzt sie in die Ecke.
        .frame(
          width: proxy.size.width, height: proxy.size.height, alignment: isProminent ? .bottomTrailing : .topTrailing)
      }
    }
  }

  private func digits(at date: Date, size: CGFloat, expiredSize: CGFloat) -> some View {
    VStack(alignment: .trailing, spacing: 0) {
      PhaseTimerTexts(timer: session.timer, date: date, size: size, expiredSize: expiredSize)
    }
    .lineLimit(1)
    .fixedSize()
  }
}

/// Restzeit in einem eigenen Streifen unter einem YouTube-Video, rechtsbündig (FR-26): Über dem Player darf nichts
/// liegen. Größe der Ziffern wie auf der Karte über Material.
struct PhaseTimerStrip: View {
  /// Maßstab des ganzen Bildschirms (`ClassScreenMetrics`).
  let unit: CGFloat

  @Environment(LessonSessionState.self) private var session

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      // „Zeit ist um“ steht neben den Ziffern: So bleibt die Höhe gleich, und das Video springt beim Ablauf nicht.
      HStack(alignment: .firstTextBaseline, spacing: 16 * unit) {
        PhaseTimerTexts(timer: session.timer, date: context.date, size: 60 * unit, expiredSize: 24 * unit)
      }
      .lineLimit(1)
      .fixedSize()
      .foregroundStyle(.white)
      .padding(.horizontal, 38 * unit)
      .frame(maxWidth: .infinity, alignment: .trailing)
      .frame(height: 84 * unit)
    }
    .background(Color.black)
  }
}

/// „Zeit ist um“ (nur nach dem Ablauf) und die Ziffern; die Anordnung bestimmt der Stapel darum.
private struct PhaseTimerTexts: View {
  let timer: PhaseTimer
  let date: Date
  let size: CGFloat
  let expiredSize: CGFloat

  var body: some View {
    if timer.isExpired(at: date) {
      Text("timer.expired")
        .font(.system(size: expiredSize, weight: .semibold, design: .rounded))
    }
    Text(verbatim: PhaseTimer.format(timer.remaining(at: date) ?? 0))
      .font(.system(size: size, weight: .bold, design: .rounded))
      .monospacedDigit()
      .contentTransition(.identity)
  }
}
