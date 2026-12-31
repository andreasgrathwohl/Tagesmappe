/// Aufteilung der Regieansicht (UI-52): oben die Zeile der Stunde, darunter das Bild der Klasse, dann die Tasten zum
/// Umschalten und die Zeile mit Timer oder Stiften.
///
/// Das Bild hängt nur von der Größe des Fensters ab, nie davon, was gerade gezeigt wird. Deshalb bleibt es beim Wechsel
/// zwischen Klasse, Tafel, Material und „Dunkel“ an derselben Stelle. Reine Rechnung ohne UI-Bezug, damit sie ohne Gerät
/// testbar ist.
public struct ControlRoomMetrics: Equatable, Sendable {
  /// Rechteck in Punkten, Ursprung oben links in der Fläche der Regieansicht.
  public struct Slot: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public var maxY: Double { y + height }
  }

  /// Format der Bildfläche; die Tafel hat dasselbe (1600 × 900).
  public static let pictureRatio = 16.0 / 9.0
  /// Rand links und rechts neben Kopf und Tasten.
  public static let sideInset = 20.0

  public let header: Slot
  public let picture: Slot
  public let modes: Slot
  /// Reicht bis zum unteren Rand; ihr Inhalt steht oben.
  public let tools: Slot
  /// Höhe einer Zeile in `tools`.
  public let toolRowHeight: Double
  /// Platz für zwei Zeilen in `tools` (Hochformat).
  public let stacksTools: Bool

  /// - Parameters:
  ///   - height: Höhe von der Unterkante der Statusleiste bis zum Rand des Bildschirms.
  ///   - textScale: Vergrößerung der Systemschrift; die Bedienung wächst mit, höchstens auf das 1,6-Fache.
  public init(width: Double, height: Double, textScale: Double = 1) {
    let scale = min(max(textScale, 1), 1.6)
    let modeHeight = 72 * scale
    let row = 64 * scale
    // Knappste Maße: Kopf 44, Abstände 10, unten 16. Bleibt Platz, wachsen sie zuerst auf 50, 14 und 20.
    let growth = 18.0
    let tightChrome = 44 * scale + 10 + modeHeight + 10 + row + 16
    let widest = width / Self.pictureRatio
    let pictureHeight = min(widest, max(160, height - tightChrome))
    let free = max(0, height - tightChrome - pictureHeight)
    let share = min(1, free / growth)

    let headerHeight = 44 * scale + 6 * share
    let gap = 10 + 4 * share
    let bottom = 16 + 4 * share
    let inner = max(0, width - 2 * Self.sideInset)
    let pictureWidth = min(width, pictureHeight * Self.pictureRatio)

    header = Slot(x: Self.sideInset, y: 0, width: inner, height: headerHeight)
    picture = Slot(x: (width - pictureWidth) / 2, y: headerHeight, width: pictureWidth, height: pictureHeight)
    modes = Slot(x: Self.sideInset, y: picture.maxY + gap, width: inner, height: modeHeight)
    let toolsY = modes.maxY + gap
    let toolsHeight = max(row, height - toolsY - bottom)
    tools = Slot(x: Self.sideInset, y: toolsY, width: inner, height: toolsHeight)
    toolRowHeight = row
    stacksTools = toolsHeight >= 2 * row + 12
  }
}
