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

        if !model.band.segments.isEmpty { DayBandView(model: model, onEdit: onEdit) }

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
          DayGapQuestion(model: model, gap: gap)
        } else {
          nothingOpen
        }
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
  private struct DayGapQuestion: View {
    let model: DayReviewModel
    let gap: DayGap

    @Environment(\.themeStyle) private var style

    // Swift-Hinweis: Explizit, weil die private Eigenschaft den erzeugten Initialisierer privat macht.
    init(model: DayReviewModel, gap: DayGap) {
      self.model = model
      self.gap = gap
    }

    var body: some View {
      let choices = model.activities(for: gap)
      let end = model.end(for: gap)
      let range = "\(WorkTimeFormat.time(gap.start))–\(WorkTimeFormat.time(end))"
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 0) {
          Text(verbatim: range)
            .scaledFont(.materialName, tabular: true)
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
            freeButton(range: range)
          }
          VStack(alignment: .leading, spacing: 0) {
            otherMenu(choices.others, range: range)
            freeButton(range: range)
          }
        }
        .scaledFont(.action)
        .tint(style.accent)
      }
      // Die Lücke als Behälter, damit VoiceOver ihre Antworten zusammenhält.
      .accessibilityElement(children: .contain)
    }

    /// Zwischen zwei Stunden steht die Dauer fest. Nach der letzten kennt die App das Ende nicht: Sie ist wählbar.
    @ViewBuilder private func durationLine(end: Date) -> some View {
      let text = WorkTimeFormat.duration(minutes: Int((end.timeIntervalSince(gap.start) / 60).rounded()))
      let durations = model.durations(for: gap)
      if durations.count > 1 {
        Menu {
          ForEach(durations, id: \.self) { minutes in
            Button(WorkTimeFormat.duration(minutes: minutes)) { model.setMinutes(minutes, for: gap) }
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

    private func freeButton(range: String) -> some View {
      Button {
        model.dismiss(gap)
      } label: {
        Text("review.free")
          .foregroundStyle(style.accent)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("review.free.named \(range)"))
      .accessibilityInputLabels([Text("review.free")])
      .accessibilityHint(Text("review.free.hint"))
    }
  }
#endif
