#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Tagesrückblick (FR-20.10, UI-32): Den Unterricht kennt die App aus dem Stundenplan; gefragt wird nur nach den
  /// Lücken. Jede Lücke hat drei Vorschläge, alle übrigen Tätigkeiten und „Frei“ – ein Tipp genügt.
  struct DayReviewCard: View {
    let model: DayReviewModel

    @Environment(\.themeStyle) private var style

    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          Text("review.title")
            .scaledFont(.materialName)
            .accessibilityAddTraits(.isHeader)
          Text(verbatim: WorkTimeFormat.longDate(model.day))
            .scaledFont(.detailMeta)
          if model.teachingCount > 0 {
            Text(
              "review.teaching \(model.teachingCount) \(WorkTimeFormat.duration(minutes: model.teachingMinutes))"
            )
            .scaledFont(.detailMeta)
            .monospacedDigit()
          }
        }

        if !model.hasTimetable {
          Text("review.noTimetable")
            .scaledFont(.detailMeta)
            .fixedSize(horizontal: false, vertical: true)
        } else if model.gaps.isEmpty {
          Label {
            Text(model.hasTeaching ? "review.complete" : "review.noTeaching")
              .fixedSize(horizontal: false, vertical: true)
          } icon: {
            Image(systemName: model.hasTeaching ? "checkmark.circle" : "sun.max")
              .foregroundStyle(style.accent)
          }
          .scaledFont(.detailMeta)
        } else {
          ForEach(model.gaps) { gap in
            DayGapRow(model: model, gap: gap)
          }
        }

        if !model.openDays.isEmpty || !model.isToday { dayMenu }
      }
      .modifier(PhoneCard())
    }

    /// Wechsel zu einem früheren Tag mit Lücken und zurück zu heute.
    private var dayMenu: some View {
      Menu {
        if !model.isToday {
          Button("phone.tab.today") { model.select(model.today) }
        }
        ForEach(model.openDays.filter { $0 != model.day }, id: \.self) { day in
          Button(WorkTimeFormat.longDate(day)) { model.select(day) }
        }
      } label: {
        WorkTimePopUpLabel(
          text: model.openDays.isEmpty ? Text("review.otherDay") : Text("review.openDays \(model.openDays.count)"))
      }
      .scaledFont(.action)
      .tint(style.accent)
    }
  }

  /// Eine Lücke mit ihren Antworten.
  private struct DayGapRow: View {
    let model: DayReviewModel
    let gap: DayGap

    @Environment(\.themeStyle) private var style
    /// Wächst mit der Schrift, damit aus zwei Spalten eine wird, statt Wörter zu kürzen.
    @ScaledMetric(relativeTo: .body) private var columnWidth: CGFloat = 130

    // Swift-Hinweis: Explizit, weil ein `private var` mit Anfangswert den erzeugten Initialisierer privat macht.
    init(model: DayReviewModel, gap: DayGap) {
      self.model = model
      self.gap = gap
    }

    var body: some View {
      let choices = model.activities(for: gap)
      let end = model.end(for: gap)
      let range = "\(WorkTimeFormat.time(gap.start))–\(WorkTimeFormat.time(end))"
      VStack(alignment: .leading, spacing: 8) {
        Text("review.gap \(range) \(duration(until: end))")
          .scaledFont(.listTitle)
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)

        if gap.kind == .afterTeaching { durationMenu(end: end) }

        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: columnWidth), spacing: 8, alignment: .leading)],
          alignment: .leading, spacing: 8
        ) {
          ForEach(choices.suggested, id: \.self) { activity in
            Button {
              model.fill(gap, with: activity)
            } label: {
              Text(activity.shortTitle).frame(maxWidth: .infinity)
            }
            .buttonStyle(CapsuleActionButtonStyle())
            .accessibilityLabel(Text("review.fill \(activity.titleText) \(range)"))
          }
          Button {
            model.dismiss(gap)
          } label: {
            Text("review.free").frame(maxWidth: .infinity)
          }
          .buttonStyle(CapsuleActionButtonStyle())
          .accessibilityLabel(Text("review.free.named \(range)"))
          .accessibilityHint(Text("review.free.hint"))
        }

        Menu {
          ForEach(choices.others, id: \.self) { activity in
            Button(activity.title) { model.fill(gap, with: activity) }
          }
        } label: {
          WorkTimePopUpLabel(text: Text("phone.otherActivity"))
        }
        .scaledFont(.action)
        .tint(style.accent)
        .accessibilityLabel(Text("review.other.named \(range)"))
      }
      // Die Lücke als Behälter, damit VoiceOver ihre Antworten zusammenhält.
      .accessibilityElement(children: .contain)
    }

    /// Nach der letzten Stunde weiß die App das Ende nicht: Die Dauer ist wählbar.
    @ViewBuilder private func durationMenu(end: Date) -> some View {
      let durations = model.durations(for: gap)
      if durations.count > 1 {
        Menu {
          ForEach(durations, id: \.self) { minutes in
            Button(WorkTimeFormat.duration(minutes: minutes)) { model.setMinutes(minutes, for: gap) }
          }
        } label: {
          WorkTimePopUpLabel(text: Text("review.duration \(duration(until: end))"))
        }
        .scaledFont(.action)
        .tint(style.accent)
      }
    }

    private func duration(until end: Date) -> String {
      WorkTimeFormat.duration(minutes: Int((end.timeIntervalSince(gap.start) / 60).rounded()))
    }
  }
#endif
