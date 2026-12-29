#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Tagesrückblick (FR-20.10, UI-33): Wochenleiste, Arbeitszeit des Tages, das Band und genau eine Frage – nach der
  /// Lücke, die gerade dran ist. Den Unterricht kennt die App aus dem Stundenplan; ein Tipp füllt die Lücke.
  struct DayReviewSection: View {
    let model: DayReviewModel
    let onEdit: @MainActor (UUID) -> Void

    @Environment(\.themeStyle) private var style
    @Environment(\.showSetup) private var showSetup
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsTimes = false
    /// Swift-Hinweis: `@AccessibilityFocusState` liest und setzt, wo VoiceOver gerade steht.
    @AccessibilityFocusState private var focus: FocusTarget?

    private enum FocusTarget: Hashable { case question, nothingOpen }

    // Swift-Hinweis: Explizit, weil die privaten Eigenschaften den erzeugten Initialisierer privat machen.
    init(model: DayReviewModel, onEdit: @escaping @MainActor (UUID) -> Void) {
      self.model = model
      self.onEdit = onEdit
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        if model.hasTimetable { DayWeekStrip(model: model) }

        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: WorkTimeFormat.duration(minutes: model.workedMinutes))
            .scaledFont(.detailTitle)
            .monospacedDigit()
            // Zahlenübergang wie bei der Uhr (UI-28.11): Die Summe wächst sichtbar um das Eingetragene.
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .snappy, value: model.workedMinutes)
          Text("review.worked \(WorkTimeFormat.longDate(model.day))")
            .scaledFont(.detailMeta)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)

        // Bei Bedienungshilfe-Größen trägt das Band seine Beschriftung nicht mehr; dort stehen die Zeiten als Text, und
        // zwar unter der Frage: Darüber schöbe die Liste sie mehrere Bildschirme nach unten.
        if !dynamicTypeSize.isAccessibilitySize, !model.band.segments.isEmpty {
          DayBandView(model: model, onEdit: onEdit)
        }

        if !model.hasTimetable {
          Text("review.noTimetable")
            .scaledFont(.detailMeta)
            .fixedSize(horizontal: false, vertical: true)
          Button("review.noTimetable.action") { showSetup() }
            .buttonStyle(CapsuleActionButtonStyle())
        } else if model.missesTimes {
          Text("review.noTimes")
            .scaledFont(.detailMeta)
            .fixedSize(horizontal: false, vertical: true)
        } else if let gap = model.focusedGap {
          // Swift-Hinweis: `.id` macht aus jeder Lücke eine neue Ansicht. So gilt kein Knopf still für die nächste.
          DayGapQuestion(model: model, gap: gap) {
            Text(verbatim: $0)
              .scaledFont(.materialName, tabular: true)
              .accessibilityAddTraits(.isHeader)
              .accessibilityFocused($focus, equals: .question)
          }
          .id(gap.id)
        } else {
          nothingOpen
            .accessibilityFocused($focus, equals: .nothingOpen)
        }

        if !model.band.segments.isEmpty {
          if dynamicTypeSize.isAccessibilitySize {
            DayTimesList(band: model.band, onEdit: onEdit)
          } else {
            DisclosureGroup("review.times", isExpanded: $showsTimes) {
              DayTimesList(band: model.band, onEdit: onEdit)
                .padding(.top, 4)
            }
            .scaledFont(.action)
            .tint(style.accent)
          }
        }
      }
      // Nach einer Antwort steht VoiceOver auf der nächsten Frage, nach der letzten auf der Aussage.
      .onChange(of: model.lastAction?.id) { _, new in
        guard new != nil else { return }
        // Erst im nächsten Durchlauf steht die neue Frage da.
        Task { @MainActor in focus = model.focusedGap == nil ? .nothingOpen : .question }
      }
      .foregroundStyle(style.text)
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Alles erklärt oder kein Unterricht: eine ruhige Aussage statt einer leeren Fläche (UI-13).
    private var nothingOpen: some View {
      Label {
        VStack(alignment: .leading, spacing: 2) {
          Text(model.hasTeaching ? "review.complete" : "review.noTeaching")
            .scaledFont(.materialName)
          if model.hasTeaching {
            Text("review.complete.detail")
              .scaledFont(.detailMeta)
          }
        }
        .fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: model.hasTeaching ? "checkmark.circle.fill" : "sun.max")
          .font(.title)
          .foregroundStyle(style.accent)
      }
      .accessibilityElement(children: .combine)
    }
  }

  /// Die Frage nach einer Lücke mit ihren Antworten.
  private struct DayGapQuestion<Title: View>: View {
    let model: DayReviewModel
    let gap: DayGap
    /// Überschrift aus der Zeitspanne; von außen, weil dort der Fokus von VoiceOver liegt.
    let title: (String) -> Title

    @Environment(\.themeStyle) private var style
    /// Die nächste Frage steht an derselben Stelle. Ohne kurze Sperre beantwortete ein Doppeltipp gleich zwei Lücken.
    @State private var isReady = false

    // Swift-Hinweis: Explizit, weil die privaten Eigenschaften den erzeugten Initialisierer privat machen.
    init(model: DayReviewModel, gap: DayGap, @ViewBuilder title: @escaping (String) -> Title) {
      self.model = model
      self.gap = gap
      self.title = title
    }

    var body: some View {
      let choices = model.activities(for: gap)
      let end = model.end(for: gap)
      let range = "\(WorkTimeFormat.time(gap.start))–\(WorkTimeFormat.time(end))"
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 0) {
          title(range)
          durationLine(end: end)
        }

        ActivityTileGrid(
          activities: choices.suggested, fill: style.selection,
          accessibilityLabel: { Text("review.fill \($0.titleText) \(range)") },
          action: { model.fill(gap, with: $0) })

        // „Frei“ trägt nichts ein und steht deshalb nicht als Kachel zwischen den Tätigkeiten.
        // Swift-Hinweis: `ViewThatFits` nimmt die erste Variante, die in die Breite passt.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 24) {
            otherMenu(choices.others, range: range)
            Spacer(minLength: 0)
            freeButton(range: range, alignment: .trailing)
          }
          VStack(alignment: .leading, spacing: 0) {
            otherMenu(choices.others, range: range)
            freeButton(range: range, alignment: .leading)
          }
        }
        .scaledFont(.action)
        .tint(style.accent)
      }
      .allowsHitTesting(isReady)
      .task {
        try? await Task.sleep(for: .milliseconds(350))
        isReady = true
      }
      // Die Lücke als Behälter, damit VoiceOver ihre Antworten zusammenhält.
      .accessibilityElement(children: .contain)
    }

    /// Zwischen zwei Stunden steht die Dauer fest. Nach der letzten kennt die App das Ende nicht: Sie ist wählbar.
    @ViewBuilder private func durationLine(end: Date) -> some View {
      let current = Int((end.timeIntervalSince(gap.start) / 60).rounded())
      let text = WorkTimeFormat.duration(minutes: current)
      let durations = model.durations(for: gap)
      if durations.count > 1 {
        Menu {
          // Als Auswahl, damit das Menü die geltende Dauer mit einem Haken zeigt.
          Picker(
            "review.duration.label",
            selection: Binding(get: { current }, set: { model.setMinutes($0, for: gap) })
          ) {
            ForEach(Set(durations).union([current]).sorted(), id: \.self) { minutes in
              Text(verbatim: WorkTimeFormat.duration(minutes: minutes)).tag(minutes)
            }
          }
        } label: {
          WorkTimePopUpLabel(text: Text("review.duration \(text)"))
        }
        .scaledFont(.action)
        .tint(style.accent)
      } else {
        Text(verbatim: text).scaledFont(.detailMeta)
      }
    }

    private func otherMenu(_ others: [WorkActivity], range: String) -> some View {
      Menu {
        ForEach(others, id: \.self) { activity in
          Button(activity.title, systemImage: activity.systemImage) { model.fill(gap, with: activity) }
        }
      } label: {
        WorkTimePopUpLabel(text: Text("phone.otherActivity"))
      }
      .accessibilityLabel(Text("review.other.named \(range)"))
    }

    /// Der Text schließt mit dem Rand der Kacheln ab, an dem er steht.
    private func freeButton(range: String, alignment: Alignment) -> some View {
      Button {
        model.dismiss(gap)
      } label: {
        Text("review.free")
          .foregroundStyle(style.accent)
          .frame(minWidth: 44, minHeight: 44, alignment: alignment)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("review.free.named \(range)"))
      .accessibilityInputLabels([Text("review.free")])
      .accessibilityHint(Text("review.free.hint"))
    }
  }
#endif
