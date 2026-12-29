import Foundation
import FrontstageCore

extension FeedbackContext {
  /// Kontext der Rückmeldung für die laufende App (iPad, Mac und iPhone). Die Geräteangaben werden erst beim Start einer
  /// Rückmeldung gelesen, also mit dem dann gültigen Datenort, Erscheinungsbild und Kaufstand. Aufnahme und Mail-Prüfung
  /// bleiben die der Vorgabe.
  @MainActor static func app(dataLocation: DataLocationController) -> FeedbackContext {
    let base = FeedbackContext.standard
    let appKey = FeedbackConfiguration.appKey()
    return FeedbackContext(
      store: .shared,
      service: appKey == nil ? nil : FeedbackConfiguration.service(),
      appKey: appKey,
      uploader: FeedbackUploader(),
      consentDefaults: .standard,
      recipient: FeedbackConfiguration.recipient(),
      canSendMail: base.canSendMail,
      deviceInfo: {
        DeviceInfoCollector.collect(
          dataLocation: dataLocation.location,
          theme: (try? dataLocation.store.theme()) ?? .standard,
          isUnlocked: ClassroomServices.shared.unlock.isUnlocked)
      },
      // Kein Fensterfoto, solange Namen von Schülerinnen und Schülern sichtbar sind (FR-22.7, ADR-0021) – auch
      // nicht, solange der Sitzplan am Smartboard steht: Das Vorschaubild der Smartboard-Leiste zeigt ihn im Fenster.
      capture: PersonalDataVisibility.shared.guarding {
        SecondScreenState.shared.content == .seatingPlan ? nil : base.capture()
      })
  }
}
