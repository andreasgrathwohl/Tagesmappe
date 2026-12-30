import Foundation
import FrontstageCore

/// Schickt eine Woche Nutzungsdaten an den eigenen Dienst. Ein Versuch; der nächste kommt beim nächsten Öffnen der App.
struct UsageUploader: Sendable {
  enum Outcome: Equatable, Sendable {
    /// Gezählt (oder schon gezählt).
    case accepted
    /// Der Dienst nimmt diese Woche nie an; noch einmal senden hilft nicht.
    case rejected
    /// Netz, Last oder ein Dienst, der die Adresse noch nicht kennt: behalten, bis die Woche verfällt.
    case later
  }

  let session: URLSession

  /// Swift-Hinweis: `ephemeral` schreibt weder Cookies noch Zwischenspeicher auf das Gerät.
  init(session: URLSession = URLSession(configuration: .ephemeral)) { self.session = session }

  func send(_ payload: UsagePayload, to endpoint: FeedbackServiceEndpoint, appKey: String) async -> Outcome {
    guard let body = try? payload.jsonData() else { return .rejected }
    var request = URLRequest(url: endpoint.usageURL)
    request.httpMethod = "POST"
    request.timeoutInterval = 30
    request.setValue(appKey, forHTTPHeaderField: "X-Frontstage-App-Key")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    // Sonst nennt das System hier von sich aus Betriebssystem-Version und Sprachen; „Das wird gesendet“ stimmte nicht.
    request.setValue("Frontstage", forHTTPHeaderField: "User-Agent")
    request.setValue("de", forHTTPHeaderField: "Accept-Language")
    guard let (_, response) = try? await session.upload(for: request, from: body),
      let status = (response as? HTTPURLResponse)?.statusCode
    else { return .later }
    switch status {
    case 200..<300: return .accepted
    case 400, 413, 422: return .rejected
    default: return .later
    }
  }
}
