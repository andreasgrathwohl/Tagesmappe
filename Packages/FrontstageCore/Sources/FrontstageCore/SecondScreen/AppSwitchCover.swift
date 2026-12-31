/// Abdeckung des Hauptfensters beim Wechsel zwischen Apps (FR-11.10). Reiner Ablauf ohne UI-Bezug, damit er ohne Gerät
/// testbar ist.
///
/// Warum: Einen eigenen Inhalt hat der Zweitbildschirm nur, solange die App im Vordergrund ist. Beim Wechsel zu einer
/// anderen App und zurück spiegelt das System kurz das iPad, und die Klasse sähe die Bedienung samt Vorschaubild –
/// Frontstage doppelt. Die Abdeckung zeigt in dieser Zeit bildfüllend dasselbe wie der Zweitbildschirm.
public struct AppSwitchCover: Hashable, Sendable {
  public enum Phase: Hashable, Sendable {
    /// Keine Abdeckung.
    case hidden
    /// Die App ist nicht mehr aktiv; `leftApp`: Sie war wirklich im Hintergrund.
    case covering(leftApp: Bool)
    /// Zurück in der App; die Abdeckung bleibt, bis der Zweitbildschirm wieder sein eigenes Bild hat.
    case returning
  }

  public private(set) var phase: Phase = .hidden

  public init() {}

  public var isVisible: Bool { phase != .hidden }

  /// Die App verliert den Fokus. Ohne Zweitbildschirm gibt es nichts zu verdecken.
  public mutating func willDeactivate(isSecondScreenConnected: Bool) {
    switch phase {
    case .hidden:
      if isSecondScreenConnected { phase = .covering(leftApp: false) }
    case .returning:
      // Gleich wieder weg, bevor der Bildschirm zurück war.
      phase = .covering(leftApp: false)
    case .covering:
      break
    }
  }

  public mutating func didEnterBackground() {
    if case .covering = phase { phase = .covering(leftApp: true) }
  }

  /// Die App ist wieder aktiv. War sie nur kurz überdeckt (Kontrollzentrum, Mitteilung), verschwindet die Abdeckung
  /// sofort; sonst wartet sie auf `returnFinished()`.
  public mutating func didActivate() {
    guard case .covering(let leftApp) = phase else { return }
    phase = leftApp ? .returning : .hidden
  }

  /// Der Zweitbildschirm hat wieder sein eigenes Bild, oder die Wartezeit ist um.
  public mutating func returnFinished() {
    if phase == .returning { phase = .hidden }
  }
}
