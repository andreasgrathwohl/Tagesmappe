import Foundation

/// Punkte als Text lesen und schreiben, ohne `NumberFormatter` und ohne `Locale`
/// (Ergebnis soll unter Windows und auf Apple-Geräten gleich sein).
public enum PointsText {
  /// "37,5", "37.5", "40", "25,25" → 150, 150, 160, 101. nil bei leer, negativ, Buchstaben
  /// oder anderen Nachkommastellen als 0, 5, 25, 50, 75.
  public static func quarterPoints(from text: String) -> Int? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    // Swift-Hinweis: `split(omittingEmptySubsequences: false)` behält leere Teile, damit "12," und ",5" auffallen.
    let parts = trimmed.split(
      omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "." })
    guard parts.count <= 2, let whole = parts.first, isDigits(whole), whole.count <= 7,
      let wholeValue = Int(whole)
    else { return nil }
    var quarters = wholeValue * 4
    if parts.count == 2 {
      switch String(parts[1]) {
      case "0": break
      case "5", "50": quarters += 2
      case "25": quarters += 1
      case "75": quarters += 3
      default: return nil
      }
    }
    return quarters
  }

  /// 150 → "37,5", 101 → "25,25", 160 → "40".
  public static func text(quarterPoints: Int, decimalSeparator: String = ",") -> String {
    let whole = quarterPoints / 4
    switch quarterPoints % 4 {
    case 1: return "\(whole)\(decimalSeparator)25"
    case 2: return "\(whole)\(decimalSeparator)5"
    case 3: return "\(whole)\(decimalSeparator)75"
    default: return "\(whole)"
    }
  }

  /// 300 → "3,00".
  public static func text(hundredths: Int, decimalSeparator: String = ",") -> String {
    let fraction = hundredths % 100
    return "\(hundredths / 100)\(decimalSeparator)\(fraction < 10 ? "0" : "")\(fraction)"
  }

  /// 125 → "12,5".
  public static func text(tenths: Int, decimalSeparator: String = ",") -> String {
    "\(tenths / 10)\(decimalSeparator)\(tenths % 10)"
  }

  private static func isDigits(_ s: Substring) -> Bool {
    !s.isEmpty && s.allSatisfy { $0.isASCII && $0.isNumber }
  }
}
