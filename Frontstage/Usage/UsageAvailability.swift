/// Freischaltung der Nutzungsdaten (ADR-0029). Solange `isReleased` falsch ist, gibt es in der App keine Frage, keinen
/// Schalter, kein Zählen und kein Senden.
///
/// Vor dem Umstellen die Checkliste in `docs/release/nutzungsdaten-texte.md` abarbeiten: Datenschutzseite, Hilfeartikel,
/// `PrivacyInfo.xcprivacy` und App Store Connect müssen vorher stimmen.
enum UsageAvailability {
  static let isReleased = false
}
