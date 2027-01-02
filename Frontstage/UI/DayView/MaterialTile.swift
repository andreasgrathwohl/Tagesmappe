import FrontstageCore
import SwiftUI

/// Material-Ziel der Tagesansicht (UI-4, UI-9, UI-10, UI-11, UI-28.6): eine Kachel je Material. Liegt die Datei
/// aktuell auf dem Gerät, zeigt die obere Hälfte ein Vorschaubild der ersten Seite oder Folie (darauf ggf. die Kapsel
/// „Am Smartboard“); darunter der Name im Akzentton (zwei Zeilen, Mitte gekürzt) und unten der Dateityp – oder bei
/// nicht verfügbarem Material die Aussage, beim Laden Fortschritt und „Wird geladen …“. Ohne lokale Datei oder ohne
/// Bild von Quick Look bleibt die Kachel ohne Bild wie bisher.
///
/// Swift-Hinweis: Der Zustand der Datei kommt live aus `environment.storage.availability` (`@Observable`);
/// die übergebene Zeile ist nur der Stand des letzten Lesens.
struct MaterialTile: View {
  /// Die übergebene Zeile ist nur der Stand des letzten Lesens; der Zustand kommt live aus der Ablage.
  let passedRow: MaterialRow
  let isOpening: Bool
  let isShown: Bool
  /// `true`: Teil einer Stunde (Menüpunkt „In die nächste Stunde“); `false`: Material ohne Stunde.
  let inLesson: Bool
  let actions: DayRowActions
  /// Zoom in die Anzeige (UI-14): Er startet am Vorschaubild, ohne Bild an der ganzen Kachel (UI-28.6).
  let zoomNamespace: Namespace.ID?

  /// Ort des „Öffnen in …“-Menüs: die Kachel selbst (liefert `HandOffAnchorReader`).
  @State private var anchor = HandOffAnchor()
  @Environment(AppEnvironment.self) private var environment
  /// Nur die echte Ablage liefert Dateien für Vorschaubilder; in Tests fehlt sie, dann bleibt die Kachel ohne Bild.
  @Environment(StorageService.self) private var storageService: StorageService?
  @Environment(\.themeStyle) private var style
  @Environment(\.displayScale) private var displayScale
  @ScaledMetric(relativeTo: .title3) private var height = DayViewLayout.tileHeight
  @ScaledMetric(relativeTo: .title3) private var standardPreviewHeight = DayViewLayout.previewHeight
  @ScaledMetric(relativeTo: .title3) private var stagePreviewHeight = DayViewLayout.stagePreviewHeight
  /// Auf der Stundenbühne (UI-30.1) ist das Vorschaubild höher; setzt `DayLessonDetail` in der Form `.stage`.
  @Environment(\.isStageTile) private var isStageTile
  /// In der Materialliste der Regieansicht: eine Zeile ohne Vorschaubild; Tippen und Menü bleiben gleich.
  @Environment(\.isMaterialListRow) private var isListRow
  private var previewHeight: CGFloat { isStageTile ? stagePreviewHeight : standardPreviewHeight }
  /// Vorschaubild (UI-28.6); anfangs aus dem Speicher, damit die Kachel beim Blättern nicht flackert.
  @State private var thumbnail: CGImage?
  /// Quick Look hat kein Bild geliefert: Die Kachel fällt auf die Form ohne Bild zurück.
  @State private var thumbnailFailed = false

  init(
    row: MaterialRow, isOpening: Bool, isShown: Bool, inLesson: Bool, actions: DayRowActions,
    zoomNamespace: Namespace.ID? = nil
  ) {
    self.passedRow = row
    self.isOpening = isOpening
    self.isShown = isShown
    self.inLesson = inLesson
    self.actions = actions
    self.zoomNamespace = zoomNamespace
    _thumbnail = State(initialValue: MaterialThumbnails.shared.cachedImage(for: row.item.reference))
  }

  /// Zeile mit dem Zustand zur Renderzeit.
  private var row: MaterialRow {
    MaterialRow(
      item: passedRow.item,
      availability: environment.storage.availability[passedRow.item.reference.locationKey]
        ?? passedRow.availability)
  }

  var body: some View {
    Button {
      actions.open(row, anchor)
    } label: {
      if isListRow { listRow } else { tile }
    }
    .buttonStyle(TileButtonStyle())
    .task(id: thumbnailTaskID) { await loadThumbnail() }
    .background(HandOffAnchorReader { resolved, _ in anchor = resolved })
    .contextMenu { menuEntries }
    .accessibilityLabel(Text(verbatim: row.item.reference.displayName))
    .accessibilityValue(Text(verbatim: accessibilityValue))
  }

  /// Symbol, Name und Zustand in einer Zeile.
  private var listRow: some View {
    HStack(spacing: 12) {
      Image(systemName: row.item.symbolName)
        .foregroundStyle(style.accent)
        .frame(minWidth: 28)
        .accessibilityHidden(true)
      Text(verbatim: row.item.reference.displayName)
        .foregroundStyle(style.accent)
        .lineLimit(2)
        .truncationMode(.middle)
        .multilineTextAlignment(.leading)
      Spacer(minLength: 8)
      if isShown { SignalCapsule(.onSmartboard) }
      footer
    }
    .scaledFont(.materialName)
    .padding(.horizontal, DayViewLayout.tilePadding)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
    .contentShape(Rectangle())
    .modifier(ZoomSource(id: passedRow.id, namespace: zoomNamespace))
  }

  private var tile: some View {
    VStack(alignment: .leading, spacing: 0) {
      if showsPreview {
        previewArea
      }
      VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
        if isShown && !showsPreview {
          SignalCapsule(.onSmartboard).transition(.opacity)
        }
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          // Ohne Vorschaubild sagt das Symbol, was für eine Datei es ist (UI-43); wie bei der Tafel-Kachel.
          if !showsPreview {
            Image(systemName: row.item.symbolName)
              .accessibilityHidden(true)
          }
          Text(verbatim: row.item.reference.displayName)
            .lineLimit(2)
            .truncationMode(.middle)
            .multilineTextAlignment(.leading)
        }
        .scaledFont(.materialName)
        .foregroundStyle(style.accent)
        Spacer(minLength: 0)
        footer
      }
      .padding(DayViewLayout.tilePadding)
      // Mindesthöhe statt fester Höhe: bei großer Dynamic-Type-Stufe wird nichts abgeschnitten.
      .frame(maxWidth: .infinity, minHeight: showsPreview ? nil : height, alignment: .topLeading)
    }
    .clipShape(RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous))
    .animation(.snappy(duration: 0.15), value: isShown)
    .modifier(ZoomSource(id: passedRow.id, namespace: showsPreview ? nil : zoomNamespace))
  }

  @ViewBuilder private var menuEntries: some View {
    if inLesson {
      Button("dayView.moveToNext", systemImage: "arrow.right") { actions.moveToNext(row) }
    } else {
      Button("dayView.assign", systemImage: "calendar.badge.plus") { actions.assign(row.item) }
    }
    if row.availability.isUnavailable {
      Button("dayView.relink", systemImage: "link") { actions.relink(row) }
    }
    // Die Präsentation öffnet per Tipp in der Anzeige; PowerPoint bleibt im Menü erreichbar (FR-6.4, UI-20).
    if opensInApp {
      Button("dayView.openInPowerPoint", systemImage: "arrow.up.forward.app") { actions.openInPowerPoint(row, anchor) }
    }
    if row.item.webLink != nil {
      Button("webLink.edit", systemImage: "pencil") { actions.editLink(row) }
    }
    if row.item.reference.fileKind == .video {
      Button("video.clips.edit", systemImage: "scissors") { actions.editClips(row) }
    }
    solutionMenu
  }

  // MARK: Vorschaubild (UI-28.6)

  /// Nur Dateien, die aktuell auf dem Gerät liegen; ein älterer Stand wird nie still gezeigt.
  private var wantsPreview: Bool {
    !isListRow && storageService != nil && row.availability == .onDevice(isCurrent: true)
  }

  private var showsPreview: Bool { wantsPreview && !thumbnailFailed }

  /// Neu laden, wenn sich Ort oder Zustand der Datei ändert.
  private var thumbnailTaskID: String {
    "\(row.item.reference.locationKey)|\(wantsPreview)"
  }

  /// Obere Hälfte der Kachel: das Bild oben bündig (Kopf der ersten Seite), darauf ggf. „Am Smartboard“. Solange
  /// das Bild entsteht, eine ruhige Fläche in der Auswahlfarbe.
  private var previewArea: some View {
    ZStack(alignment: .topLeading) {
      Rectangle().fill(style.selection)
      if let thumbnail {
        Image(decorative: thumbnail, scale: displayScale)
          .resizable()
          .scaledToFill()
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .transition(.opacity)
      }
      if isShown {
        SignalCapsule(.onSmartboard)
          .padding(DayViewLayout.tileSpacing)
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: previewHeight)
    .clipped()
    .accessibilityHidden(true)
    .modifier(ZoomSource(id: passedRow.id, namespace: zoomNamespace))
  }

  private func loadThumbnail() async {
    guard wantsPreview, let storageService else { return }
    // Rahmen, in den Quick Look das Bild einpasst: breit genug für eine breite Kachel, hoch genug, dass eine
    // Hochformat-Seite die Breite füllt. Gezeigt wird der obere Teil (Kopf der Seite).
    let size = CGSize(width: 400, height: 560)
    let image = await MaterialThumbnails.shared.image(
      for: row.item.reference, storage: storageService, size: size, scale: displayScale)
    guard !Task.isCancelled else { return }
    if let image {
      withAnimation(.smooth(duration: 0.2)) { thumbnail = image }
      thumbnailFailed = false
    } else if thumbnail == nil {
      thumbnailFailed = true
    }
  }

  // MARK: Lösung (FR-6.3)

  /// Menüpunkte zur Lösung; nur für Material, das die eigene Anzeige öffnet (PDF, Bild).
  @ViewBuilder private var solutionMenu: some View {
    if row.item.reference.fileKind.opensInViewer {
      Divider()
      if row.item.solution == nil {
        Button("solution.add", systemImage: "doc.badge.plus") { actions.editSolution(row) }
      } else {
        Button("solution.replace", systemImage: "arrow.triangle.2.circlepath") { actions.editSolution(row) }
        Button("solution.remove", systemImage: "trash", role: .destructive) { actions.removeSolution(row) }
      }
    }
  }

  // MARK: Fuß

  @ViewBuilder private var footer: some View {
    if isLoading {
      HStack(spacing: DayViewLayout.tileSpacing) {
        progress
        Text("dayView.loading")
          .scaledFont(.fileType)
          .foregroundStyle(style.text)
      }
    } else if row.availability.isUnavailable {
      StatementView(.materialUnavailable, scale: .fileType)
    } else {
      Text(verbatim: footerLabel)
        .scaledFont(.fileType)
        .foregroundStyle(isWaitingForSave ? style.text : style.accent)
    }
  }

  /// Neue Striche stehen noch nicht in der Präsentation (ADR-0026).
  private var isWaitingForSave: Bool { environment.inkAutoSaver?.isWaiting(passedRow.id) == true }

  /// Präsentation, die ein Tipp in der Anzeige zeigt (FR-6.4).
  private var opensInApp: Bool {
    environment.storage.presentationOpensInApp(row.item.reference)
  }

  /// Dateityp, mit Lösung „PDF · mit Lösung“ (FR-6.3), Video „MP4 · mit Ausschnitten“ (FR-25.1); Präsentation in der Anzeige „Präsentation · in der App“ (UI-20).
  private var footerLabel: String {
    if isWaitingForSave { return String(localized: "inkSave.tile.waiting") }
    if opensInApp { return String(localized: "dayView.fileType.presentationInApp") }
    let type = row.item.typeLabel
    if !row.item.videoClips.isEmpty { return "\(type) · \(String(localized: "video.withClips"))" }
    guard row.item.solution != nil else { return type }
    return "\(type) · \(String(localized: "solution.withSolution"))"
  }

  private var isLoading: Bool {
    if isOpening { return true }
    if case .downloading? = row.availability { return true }
    return false
  }

  /// Fortschritt, wenn das System ihn liefert, sonst unbestimmt.
  @ViewBuilder private var progress: some View {
    if case .downloading(let value?)? = row.availability {
      ProgressView(value: value).progressViewStyle(.circular).controlSize(.small)
    } else {
      ProgressView().controlSize(.small)
    }
  }

  private var accessibilityValue: String {
    var parts: [String] = []
    if isShown { parts.append(String(localized: "dayView.onSmartboard.accessibility")) }
    if isLoading || row.availability.isUnavailable {
      if row.item.solution != nil { parts.append(String(localized: "solution.withSolution")) }
      if isLoading {
        parts.append(String(localized: "dayView.loading"))
      } else {
        parts.append(String(localized: "dayView.statement.materialUnavailable"))
      }
    } else {
      // Der Fuß der Kachel, wie er sichtbar ist (Dateityp, „mit Lösung“, „Präsentation · in der App“; HIG-Review M-8).
      parts.append(footerLabel)
    }
    return parts.joined(separator: ", ")
  }

  /// Dateityp: die Endung des Pfads in Großbuchstaben, ohne Endung „Datei“.
  static func fileTypeLabel(_ reference: MaterialReference) -> String {
    let fileExtension = (reference.relativePath as NSString).pathExtension
    return fileExtension.isEmpty
      ? String(localized: "dayView.fileType.unknown") : fileExtension.uppercased()
  }
}

/// Tafel als Kachel derselben Form (FR-12): Symbol und „Tafel“; steht sie auf dem Zweitbildschirm, trägt sie
/// wie Material die Kapsel „Am Smartboard“. Steht schon etwas auf der Tafel, zeigt sie die erste Seite und die Zahl der
/// Seiten (UI-49) – so ist zu sehen, dass das Tafelbild von selbst gesichert ist.
struct BoardTile: View {
  let key: LessonKey
  let isShown: Bool
  let actions: DayRowActions

  @Environment(DataStore.self) private var store: DataStore?
  @Environment(\.themeStyle) private var style
  @Environment(\.isStageTile) private var isStageTile
  @ScaledMetric(relativeTo: .title3) private var height = DayViewLayout.tileHeight
  @ScaledMetric(relativeTo: .title3) private var standardPreviewHeight = DayViewLayout.previewHeight
  @ScaledMetric(relativeTo: .title3) private var stagePreviewHeight = DayViewLayout.stagePreviewHeight
  @Environment(\.isBoardOpen) private var isBoardOpen
  @State private var thumbnail: BoardThumbnail?

  init(key: LessonKey, isShown: Bool, actions: DayRowActions) {
    self.key = key
    self.isShown = isShown
    self.actions = actions
  }

  var body: some View {
    Button {
      actions.openBoard(key)
    } label: {
      VStack(alignment: .leading, spacing: 0) {
        if let thumbnail { previewArea(thumbnail) }
        VStack(alignment: .leading, spacing: DayViewLayout.tileSpacing) {
          if isShown, thumbnail == nil {
            SignalCapsule(.onSmartboard).transition(.opacity)
          }
          HStack(spacing: DayViewLayout.tileSpacing) {
            Image(systemName: "pencil.and.scribble").accessibilityHidden(true)
            Text("board.title")
          }
          .scaledFont(.materialName)
          .foregroundStyle(style.accent)
          Spacer(minLength: 0)
          if let thumbnail {
            Text("board.pageCount \(thumbnail.pageCount)")
              .scaledFont(.fileType)
              .foregroundStyle(style.accent)
          }
        }
        .padding(DayViewLayout.tilePadding)
        .frame(maxWidth: .infinity, minHeight: thumbnail == nil ? height : nil, alignment: .topLeading)
      }
      .clipShape(RoundedRectangle(cornerRadius: DayViewLayout.tileRadius, style: .continuous))
      .animation(.snappy(duration: 0.15), value: isShown)
    }
    .buttonStyle(TileButtonStyle())
    // Swift-Hinweis: `.task(id:)` bricht ab und startet neu, sobald sich die Kennung ändert – hier mit jedem neuen Stand
    // der Daten, also auch nach dem Schließen der Tafel. Solange die Tafel darüber offen ist, ruht das Laden: Sonst läse
    // und zeichnete die verdeckte Kachel bei jedem Speichern während des Schreibens neu.
    .task(id: "\(key.storageText)|\(store?.revision ?? 0)|\(isBoardOpen)") {
      guard let store, !isBoardOpen else { return }
      let loaded = await BoardThumbnails.shared.thumbnail(for: key, store: store)
      if !Task.isCancelled { thumbnail = loaded }
    }
    .accessibilityLabel(Text("board.title"))
    .accessibilityValue(isShown ? Text("dayView.onSmartboard.accessibility") : Text(verbatim: ""))
  }

  /// Die Seite ganz im Bild, auf Weiß wie die Tafel selbst.
  private func previewArea(_ thumbnail: BoardThumbnail) -> some View {
    ZStack(alignment: .topLeading) {
      Color.white
      Image(decorative: thumbnail.image, scale: 1)
        .resizable()
        .scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      if isShown {
        SignalCapsule(.onSmartboard)
          .padding(DayViewLayout.tileSpacing)
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: isStageTile ? stagePreviewHeight : standardPreviewHeight)
    .clipped()
    .accessibilityHidden(true)
  }
}

/// Quelle des Zoom-Übergangs in die Anzeige (UI-14), nur am iPad; ohne Namespace wirkungslos.
///
/// Swift-Hinweis: `matchedTransitionSource(id:in:)` markiert die Ansicht, aus der `navigationTransition(.zoom)` die
/// Anzeige herauswachsen lässt. Sitzt sie am Bild, startet der Zoom dort statt an der ganzen Kachel (UI-28.6).
private struct ZoomSource: ViewModifier {
  let id: UUID
  let namespace: Namespace.ID?

  @ViewBuilder
  func body(content: Content) -> some View {
    #if os(iOS)
      if let namespace {
        content.matchedTransitionSource(id: id, in: namespace)
      } else {
        content
      }
    #else
      content
    #endif
  }
}
