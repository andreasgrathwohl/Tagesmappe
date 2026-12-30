#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Der Tag als Band (UI-33): Unterricht im Akzent, Einträge in der Farbe ihrer Tätigkeit, Lücken als offene Stelle zum
  /// Antippen. Nur Tippen, kein Ziehen im Band (Wischen wechselt den Tag, UI-37); dieselben Zeiten stehen als Text in
  /// `DayTimesList`.
  struct DayBandView: View {
    let model: DayReviewModel
    let page: DayReviewModel.DayPage
    /// Öffnet den Eintrag mit dieser Kennung zum Bearbeiten.
    let onEdit: @MainActor (UUID) -> Void

    static let height: CGFloat = 72
    private static let axisHeight: CGFloat = 20
    private static let spacing: CGFloat = 2

    @Environment(\.themeStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Swift-Hinweis: Explizit, weil die privaten Eigenschaften den erzeugten Initialisierer privat machen.
    init(model: DayReviewModel, page: DayReviewModel.DayPage, onEdit: @escaping @MainActor (UUID) -> Void) {
      self.model = model
      self.page = page
      self.onEdit = onEdit
    }

    var body: some View {
      // Swift-Hinweis: `GeometryReader` gibt die verfügbare Breite; seine Höhe legt `.frame` außen fest.
      GeometryReader { proxy in
        ZStack(alignment: .topLeading) {
          ForEach(page.band.segments) { segment in
            let x = page.band.fraction(of: segment.start) * proxy.size.width
            let width = max(4, page.band.fraction(of: segment.end) * proxy.size.width - x - Self.spacing)
            segmentView(segment, width: width)
              .frame(width: width, height: Self.height)
              .offset(x: x)
              // Lücken liegen oben, damit ihre vergrößerte Trefferfläche vor den Nachbarn gilt.
              .zIndex(isGap(segment) ? 1 : 0)
          }
          axis(width: proxy.size.width)
        }
        .animation(reduceMotion ? nil : .snappy, value: page.band)
        .animation(reduceMotion ? nil : .snappy, value: model.focusedGap(on: page)?.id)
      }
      .frame(height: Self.height + Self.axisHeight)
      // Die Beschriftung im Band hat eine feste Höhe; bei Bedienungshilfe-Größen steht statt des Bandes `DayTimesList`.
      .dynamicTypeSize(...DynamicTypeSize.xxLarge)
      .accessibilityElement(children: .contain)
    }

    private func isGap(_ segment: DayBand.Segment) -> Bool {
      if case .gap = segment.content { return true }
      return false
    }

    private var shape: RoundedRectangle {
      RoundedRectangle(cornerRadius: DayViewLayout.selectionRadius, style: .continuous)
    }

    @ViewBuilder private func segmentView(_ segment: DayBand.Segment, width: CGFloat) -> some View {
      let range = "\(WorkTimeFormat.time(segment.start))–\(WorkTimeFormat.time(segment.end))"
      switch segment.content {
      case .lesson(let schoolClass, let isOver):
        shape.fill(isOver ? style.accent : style.accentTint)
          .overlay(alignment: .topLeading) {
            fitting {
              Text(verbatim: schoolClass)
                .scaledFont(.detailMeta, weight: .semibold)
                .foregroundStyle(isOver ? style.background : style.accent)
            }
            .padding(.top, 8)
            .padding(.leading, 6)
          }
          .accessibilityElement()
          .accessibilityLabel(Text(verbatim: "\(WorkActivity.teaching.shortTitleText) \(schoolClass), \(range)"))
      case .entry(let id, let activity, let isRunning):
        if isRunning {
          // Eine laufende Erfassung bedient die Uhr unten, deshalb hier kein Knopf.
          entryShape(activity)
            .accessibilityElement()
            .accessibilityLabel(
              Text("workTime.clock.runningLabel \(activity.titleText) \(WorkTimeFormat.time(segment.start))"))
        } else {
          Button {
            onEdit(id)
          } label: {
            entryShape(activity)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(verbatim: "\(activity.shortTitleText), \(range)"))
          .accessibilityHint(Text("review.entry.hint"))
        }
      case .free:
        // Kontur statt blasser Fläche: Leer und „Frei“ dürfen nicht gleich aussehen.
        shape.strokeBorder(style.text.opacity(0.55), lineWidth: 1)
          .overlay {
            fitting {
              Image(systemName: "cup.and.saucer")
                .foregroundStyle(style.text)
            }
          }
          .accessibilityElement()
          .accessibilityLabel(Text("review.free.named \(range)"))
      case .gap(let gap):
        gapButton(gap, range: range, width: width)
      }
    }

    private func entryShape(_ activity: WorkActivity) -> some View {
      shape.fill(activity.color(style))
        .overlay {
          fitting {
            Image(systemName: activity.systemImage)
              .font(.body.weight(.semibold))
              .foregroundStyle(style.background)
          }
        }
    }

    private func gapButton(_ gap: DayGap, range: String, width: CGFloat) -> some View {
      let isFocused = model.focusedGap(on: page)?.id == gap.id
      return Button {
        model.focus(gap)
      } label: {
        shape
          .fill(isFocused ? style.accentTint : .clear)
          .overlay {
            shape.strokeBorder(
              style.accent, style: StrokeStyle(lineWidth: 2, dash: isFocused ? [] : [5, 4]))
          }
          .overlay {
            fitting {
              Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(style.accent)
            }
          }
          // Swift-Hinweis: Ein negativer Einzug vergrößert die Trefferfläche über den Rand hinaus, hier auf 44 pt.
          .contentShape(Rectangle().inset(by: min(0, (width - 44) / 2)))
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("review.gap.named \(range)"))
      .accessibilityAddTraits(isFocused ? .isSelected : [])
    }

    /// Zeigt den Inhalt nur, wenn er in die Breite des Stücks passt.
    private func fitting<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
      ViewThatFits(in: .horizontal) {
        content().fixedSize()
        Color.clear.frame(width: 0, height: 0)
      }
    }

    /// Volle Stunden unter dem Band; am Rand bündig statt mittig.
    private func axis(width: CGFloat) -> some View {
      let labelWidth: CGFloat = 64
      return ForEach(page.band.hourMarks(limit: 4, calendar: .current), id: \.self) { mark in
        let fraction = page.band.fraction(of: mark)
        let isLeading = fraction < 0.06
        let isTrailing = fraction > 0.94
        Text(verbatim: WorkTimeFormat.time(mark))
          .scaledFont(.fileType, tabular: true)
          .frame(width: labelWidth, alignment: isLeading ? .leading : isTrailing ? .trailing : .center)
          .offset(
            x: fraction * width - (isLeading ? 0 : isTrailing ? labelWidth : labelWidth / 2), y: Self.height + 4)
      }
      .accessibilityHidden(true)
    }
  }

  /// Alle Zeiten des Tages als Text (UI-33): derselbe Inhalt wie im Band, in voller Schriftgröße und mit Zeilen, die
  /// sich auch bei kurzen Einträgen sicher treffen lassen. Offene Lücken stehen nicht darin; nach ihnen wird gefragt.
  struct DayTimesList: View {
    let band: DayBand
    let onEdit: @MainActor (UUID) -> Void

    @Environment(\.themeStyle) private var style

    // Swift-Hinweis: Explizit, weil die private Eigenschaft den erzeugten Initialisierer privat macht.
    init(band: DayBand, onEdit: @escaping @MainActor (UUID) -> Void) {
      self.band = band
      self.onEdit = onEdit
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        ForEach(band.segments) { segment in
          switch segment.content {
          case .lesson(let schoolClass, _):
            row(
              segment, title: "\(WorkActivity.teaching.shortTitleText) \(schoolClass)",
              systemImage: WorkActivity.teaching.systemImage, color: style.accent)
          case .entry(let id, let activity, let isRunning):
            let content = row(
              segment, title: activity.titleText, systemImage: activity.systemImage, color: activity.color(style))
            if isRunning {
              content
            } else {
              Button {
                onEdit(id)
              } label: {
                content
              }
              .buttonStyle(.plain)
              .accessibilityHint(Text("review.entry.hint"))
            }
          case .free:
            row(
              segment, title: String(localized: "review.free"), systemImage: "cup.and.saucer", color: style.text)
          case .gap:
            EmptyView()
          }
        }
      }
    }

    private func row(_ segment: DayBand.Segment, title: String, systemImage: String, color: Color) -> some View {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Image(systemName: systemImage)
          .foregroundStyle(color)
          .frame(minWidth: 28)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: title)
            .scaledFont(.action)
          Text(verbatim: "\(WorkTimeFormat.time(segment.start))–\(WorkTimeFormat.time(segment.end))")
            .scaledFont(.detailMeta, tabular: true)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
      .contentShape(Rectangle())
      .accessibilityElement(children: .combine)
    }
  }

  /// Heute und die sechs Tage davor (UI-33): ein Ring unter dem Tag heißt „hier fehlt noch etwas“.
  struct DayWeekStrip: View {
    let model: DayReviewModel

    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Swift-Hinweis: Explizit, weil die privaten Eigenschaften den erzeugten Initialisierer privat machen.
    init(model: DayReviewModel) { self.model = model }

    /// Die Seiten darunter fahren mit (UI-37).
    private func select(_ day: CalendarDay) {
      withAnimation(reduceMotion ? nil : .snappy) { model.select(day) }
    }

    var body: some View {
      // Sieben Spalten tragen keine Bedienungshilfe-Größen; dort steht dieselbe Auswahl als Menü.
      if dynamicTypeSize.isAccessibilitySize {
        if !model.openDays.isEmpty || !model.isToday { menu }
      } else {
        HStack(spacing: 0) {
          ForEach(model.week) { item in dayButton(item) }
        }
      }
    }

    private func dayButton(_ item: DayReviewModel.WeekDay) -> some View {
      let isSelected = item.day == model.day
      let date = WorkTimeFormat.date(item.day)
      let title = WorkTimeFormat.longDate(item.day)
      return Button {
        select(item.day)
      } label: {
        VStack(spacing: 4) {
          Text(verbatim: date.formatted(.dateTime.weekday(.abbreviated)))
            .scaledFont(.detailMeta)
            .foregroundStyle(style.text)
          Text(verbatim: "\(item.day.day)")
            .scaledFont(.listTitle, tabular: true)
            .foregroundStyle(isSelected ? style.background : item.day == model.today ? style.accent : style.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 38, height: 38)
            .background(Circle().fill(isSelected ? style.accent : .clear))
          Circle()
            .strokeBorder(item.hasGaps ? style.accent : .clear, lineWidth: 1.5)
            .frame(width: 7, height: 7)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      // Für den UI-Test: 6 ist heute, 5 gestern.
      .accessibilityIdentifier("review.day.\(model.week.firstIndex(of: item) ?? 0)")
      .accessibilityLabel(item.hasGaps ? Text("review.day.open \(title)") : Text(verbatim: title))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var menu: some View {
      Menu {
        if !model.isToday {
          Button("phone.tab.today") { select(model.today) }
        }
        ForEach(model.openDays.filter { $0 != model.day }, id: \.self) { day in
          Button(WorkTimeFormat.longDate(day)) { select(day) }
        }
      } label: {
        WorkTimePopUpLabel(
          text: model.openDays.isEmpty ? Text("review.otherDay") : Text("review.openDays \(model.openDays.count)"))
      }
      .scaledFont(.action)
      .tint(style.accent)
    }
  }
#endif
