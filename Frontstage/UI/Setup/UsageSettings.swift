import FrontstageCore
import SwiftUI

/// Schalter für Nutzungsdaten unter „Einrichten“ (FR-24): so leicht aus wie an. Leer, solange die Funktion nicht
/// freigeschaltet ist.
struct UsageSettingsSection: View {
  @State private var recorder = UsageRecorder.shared

  var body: some View {
    if recorder.isAvailable {
      Section {
        Toggle(
          "usage.toggle",
          isOn: Binding(get: { recorder.isCounting }, set: { recorder.answer(isGranted: $0) }))
        NavigationLink("usage.preview.title") { UsagePreviewView() }
        if let url = FeedbackConfiguration.service()?.privacyURL {
          Link("usage.privacy", destination: url)
        }
      } header: {
        Text("usage.title")
      } footer: {
        // Wer hier einschaltet, hat die Frage womöglich nie gesehen: Der Text muss für sich genügen.
        Text("usage.footer")
      }
    }
  }
}

/// „Das wird gesendet“: alles, was eine Sendung enthält, mit dem Stand dieser Woche.
struct UsagePreviewView: View {
  @State private var recorder = UsageRecorder.shared

  var body: some View {
    let bands = recorder.bandsThisWeek
    Form {
      Section {
        LabeledContent("usage.preview.week") { Text(verbatim: recorder.currentWeek.description) }
        LabeledContent("usage.preview.device") { Text(verbatim: recorder.platform.displayName) }
        LabeledContent("usage.preview.version") { Text(verbatim: recorder.appVersion) }
        LabeledContent("usage.preview.batch") { Text("usage.preview.batch.value") }
      } footer: {
        Text("usage.preview.batch.footer")
      }
      // Noch nicht gesendete Wochen gehen als Nächstes hinaus, also stehen sie zuerst.
      ForEach(recorder.waitingWeeks, id: \.self) { week in
        Section {
          let waiting = recorder.bands(in: week)
          ForEach(UsageMetric.allCases.filter { waiting[$0] != nil }, id: \.self) { metric in
            LabeledContent {
              Text(Self.countKey(metric, waiting[metric]))
            } label: {
              Text(metric.title)
            }
          }
        } header: {
          Text("usage.preview.waiting \(week.description)")
        }
      }
      Section {
        ForEach(UsageMetric.allCases.filter { $0.platforms.contains(recorder.platform) }, id: \.self) { metric in
          LabeledContent {
            if recorder.isCounting {
              Text(Self.countKey(metric, bands[metric]))
            }
          } label: {
            Text(metric.title)
          }
        }
      } header: {
        Text(recorder.isCounting ? "usage.preview.counts" : "usage.preview.list")
      } footer: {
        Text("usage.preview.never")
      }
    }
    .formStyle(.grouped)
    .themedBackground()
    .navigationTitle(Text("usage.preview.title"))
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
  }

  private static func countKey(_ metric: UsageMetric, _ band: UsageBand?) -> LocalizedStringKey {
    guard let band else { return "usage.band.none" }
    return metric.isOncePerWeek ? "usage.band.yes" : band.titleKey
  }
}

extension UsageMetric {
  /// Swift-Hinweis: `String.LocalizationValue` nimmt den zur Laufzeit gebildeten Schlüssel; die Schlüssel heißen wie die
  /// Rohwerte.
  var title: String {
    let key = "usage.metric." + rawValue
    return String(localized: String.LocalizationValue(key))
  }
}

extension UsageBand {
  var titleKey: LocalizedStringKey {
    switch self {
    case .few: "usage.band.few"
    case .some: "usage.band.some"
    case .many: "usage.band.many"
    }
  }
}

extension UsagePlatform {
  var displayName: String {
    switch self {
    case .iPad: "iPad"
    case .mac: "Mac"
    case .iPhone: "iPhone"
    }
  }
}
