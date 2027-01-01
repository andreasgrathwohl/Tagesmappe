import Foundation

/// Die drei Wege, die bezahlten Funktionen freizuschalten (FR-13). Alle schalten dasselbe frei.
///
/// Der Rohwert ist die Produktkennung im App Store. Sie lässt sich dort nie ändern und nie neu vergeben.
public enum UnlockPlan: String, CaseIterable, Sendable {
  case yearly = "frontstage.plus.yearly"
  case monthly = "frontstage.plus.monthly"
  /// Einmalig, ohne Ablauf. Die Kennung stammt aus der Zeit, als es nur den Einmalkauf gab.
  case lifetime = "frontstage.classroom"

  public var isSubscription: Bool { self != .lifetime }
}

/// Regeln der Freischaltung (FR-13). Reine Logik ohne StoreKit, damit sie ohne Mac testbar bleibt.
public enum UnlockRules {
  /// So lange bleibt eine abgelaufene Freischaltung höchstens an, weil gerade etwas gezeigt wird. Ohne Grenze liefe sie
  /// an einem Mac mit fest angeschlossenem zweitem Bildschirm nie ab.
  public static let maximumDeferral: TimeInterval = 12 * 60 * 60

  /// Welchen Weg belegt diese Transaktion? Nur eine **verifizierte**, **nicht widerrufene** Transaktion eines der drei
  /// Produkte zählt; alles andere (unverifiziert, erstattet, fremdes Produkt) nie.
  ///
  /// Das Ablaufdatum wird hier bewusst nicht geprüft: StoreKit meldet unter `currentEntitlements` nur laufende Abos, auch
  /// die in Apples Nachfrist bei Zahlungsproblemen, deren Ablaufdatum schon vorbei ist.
  public static func plan(productID: String, isVerified: Bool, revocationDate: Date?) -> UnlockPlan? {
    guard isVerified, revocationDate == nil else { return nil }
    return UnlockPlan(rawValue: productID)
  }

  /// Gilt die Freischaltung nach einer neuen Abfrage noch? Ablauf und Widerruf sperren nie, während etwas gezeigt wird:
  /// Der Unterricht geht vor. Gesperrt wird bei der nächsten Abfrage danach, spätestens nach `maximumDeferral`.
  ///
  /// Gilt für jede Quelle der Freischaltung, auch für eine Schullizenz.
  public static func staysUnlocked(
    wasUnlocked: Bool, isGranted: Bool, isInUse: Bool, deferredSince: Date?, now: Date
  ) -> Bool {
    if isGranted { return true }
    guard wasUnlocked, isInUse else { return false }
    return now.timeIntervalSince(deferredSince ?? now) < maximumDeferral
  }

  /// Ersparnis des Jahresabos gegenüber zwölf Einzelmonaten in vollen Prozent, abgerundet; `nil`, wenn es keine gibt.
  public static func savingsPercent(yearly: Decimal, monthly: Decimal) -> Int? {
    guard yearly > 0, monthly > 0 else { return nil }
    let share = (1 - yearly / (monthly * 12)) * 100
    let percent = Int(NSDecimalNumber(decimal: share).doubleValue.rounded(.down))
    return percent > 0 ? percent : nil
  }
}
