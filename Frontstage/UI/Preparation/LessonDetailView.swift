import FrontstageCore
import SwiftUI
import UniformTypeIdentifiers

/// Einzelheiten einer Stunde (FR-3, FR-7, FR-8, FR-13): Material ordnen, übernehmen, weiterreichen,
/// Ausfall, Stundenangaben. Teilplan 07 ergänzt „Tafel“: die Tafelbilder der Stunde ansehen und als PDF sichern
/// (FR-12.1, FR-12.4; bezahlt, daher hinter `PaidGate(.board)` wie in der Tagesansicht).
///
/// Das Material steht in einem `List`; `onMove` ordnet am Mac durch Ziehen, am iPad im Bearbeiten-Modus.
/// Systemstandard ohne eigene Palette oder Schrift; Gestaltung ist offen (DESIGN.md).
struct LessonDetailView: View {
  let key: LessonKey
  let model: PreparationViewModel

  @Environment(AppEnvironment.self) private var environment
  // Liegt außerhalb des datengebundenen Teilbaums (`RootView`) und kennt daher immer den aktuellen Store.
  @Environment(DataLocationController.self) private var dataLocation
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.themeStyle) private var style

  // Swift-Hinweis: `@State` an einer `@Observable`-Klasse hält die Instanz über Neuzeichnen hinweg;
  // `$editor.topic` liefert dann eine Bindung auf ihr Feld.
  @State private var editor: LessonInfoEditor
  @State private var isImporting = false
  /// OneDrive-Auswahl (FR-3.5, UI-25).
  @State private var isPickingOneDrive = false
  #if os(iOS)
    /// Eigener Bearbeitungszustand der Liste (nur Material ordnen). Swift-Hinweis: `EditButton` schaltet den
    /// Zustand, den der umgebende Navigationsbereich bereitstellt; im Detail der geteilten Ansicht erreichte das
    /// die Liste nicht, der Knopf wirkte am iPad tot (TestFlight 0.1.0 (11)). `EditMode` gibt es nur unter iOS.
    @State private var materialEditMode: EditMode = .inactive
  #endif
  #if os(macOS)
    /// Gewähltes Material der Liste, Ziel von ⌫ (UI-26).
    @State private var selectedMaterial: UUID?
  #endif
  @State private var showCopyPicker = false
  @State private var notice: PreparationNotice?
  /// Ablauf „Lösung hinzufügen“ (FR-6.3).
  @State private var solutionTarget: SolutionTarget?
  /// Video, dessen Ausschnitte bearbeitet werden (FR-25.1).
  @State private var clipsTarget: VideoClipsTarget?
  /// Link, der angelegt oder geändert wird (FR-26).
  @State private var linkTarget: MaterialAddingTarget?
  /// Stunde, deren Tafel gerade offen ist (Teilplan 07).
  @State private var boardTarget: BoardTarget?
  /// Material, dessen Entfernen gerade bestätigt werden soll. Entfernen löscht die Zuordnung samt Lösung und
  /// Reihenfolge, und es gibt kein Rückgängig – deshalb erst nach Rückfrage.
  @State private var removalTarget: MaterialLinkItem?

  init(key: LessonKey, model: PreparationViewModel) {
    self.key = key
    self.model = model
    _editor = State(initialValue: LessonInfoEditor(key: key, store: model.actions.store))
  }

  private var actions: LessonActions { model.actions }

  /// Die Stunde aus der Woche; `nil`, wenn es sie nicht mehr gibt (z. B. nach einem Stundenplan-Abruf).
  private var lessonRow: LessonRow? {
    for day in model.days where day.date == key.date {
      if case .rows(let rows) = day.content {
        for case .lesson(let lesson) in rows where lesson.lesson.key == key { return lesson }
      }
    }
    return nil
  }

  /// Liest bei jedem Zeichnen neu; `store.revision` ist beobachtbar und löst das Neuzeichnen aus.
  private var materials: [MaterialLinkItem] {
    (try? actions.store.materialLinkItems(for: key)) ?? []
  }

  var body: some View {
    Group {
      if let row = lessonRow {
        content(row)
          // An der inneren Ansicht, nicht neben dem Sheet „Kopieren nach“: zwei Präsentationen am selben Knoten
          // stören sich (wie in der Tagesansicht).
          .boardPresentation($boardTarget)
          .materialAdding(target: $linkTarget, actions: actions) { model.reload() }
      } else {
        ContentUnavailableView("preparation.lessonMissing", systemImage: "questionmark.folder")
      }
    }
    .modifier(
      MaterialDropTarget(key: key, actions: actions, onError: { notice = PreparationNotice($0) })
    )
    .preparationNotice($notice)
    .solutionPicking(target: $solutionTarget)
    .videoClipsEditing(target: $clipsTarget)
    .fileImporter(
      isPresented: $isImporting, allowedContentTypes: [.item], allowsMultipleSelection: true
    ) { result in
      guard case .success(let urls) = result else { return }
      Task {
        do throws(AssignError) {
          try await actions.assign(fileURLs: urls, to: key)
        } catch {
          notice = PreparationNotice(error)
        }
      }
    }
    .sheet(isPresented: $showCopyPicker) {
      CopyTargetPicker(source: key, actions: actions) { count in
        notice = .copied(count)
      }
    }
    // Eigener Knoten für das zweite Blatt (zwei Präsentationen am selben Knoten stören sich).
    .background {
      Color.clear.sheet(isPresented: $isPickingOneDrive) {
        OneDrivePickerSheet(kinds: nil) { reference in
          Task {
            do throws(AssignError) {
              try await actions.assign(references: [reference], to: key)
            } catch {
              notice = PreparationNotice(error)
            }
          }
        }
      }
    }
    // Speichern beim Verlassen der Stunde und beim Verlassen der App (nur bei echter Änderung und
    // nur, solange die Stunde noch existiert).
    .onAppear { model.moves.editorOpened(for: key) { [editor] in editor.save() } }
    .onDisappear {
      model.moves.editorClosed(for: key)
      saveIfPresent()
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background { saveIfPresent() }
    }
    // Änderungen eines anderen Geräts übernehmen, solange hier nichts bearbeitet wurde.
    .onChange(of: actions.store.revision) { editor.reloadIfUnedited() }
  }

  /// Speichert, solange die Stunde im aktuellen Datenort noch existiert.
  ///
  /// Geprüft wird über den Store, nicht über `lessonRow`: Beim Wochenwechsel lädt `PreparationViewModel`
  /// die neue Woche, **bevor** die Auswahl zurückgesetzt wird und dieses Detail verschwindet – `model.days`
  /// enthält die Stunde dann nicht mehr, und ungesicherter Text (am Mac ohne Return) ginge verloren.
  ///
  /// Nach einem Wechsel des Datenorts hält der Editor noch den alten Store; dorthin wird nicht mehr
  /// geschrieben (der Text gehörte zum alten Ort). Swift-Hinweis: `===` vergleicht Objektidentität und
  /// nimmt auch ein klassengebundenes Existential wie `any PreparationStore`.
  private func saveIfPresent() {
    guard actions.store === dataLocation.store else { return }
    guard let lessons = try? actions.store.lessons(on: key.date),
      lessons.contains(where: { $0.key == key })
    else { return }
    editor.save()
  }

  // MARK: Inhalt

  private func content(_ row: LessonRow) -> some View {
    let items = materials
    return materialList {
      infoSection
      materialSection(items)
      actionSection(row, hasMaterial: !items.isEmpty)
    }
    #if os(macOS)
      // Swift-Hinweis: Nur am Mac verfügbar: reagiert auf ⌫/⌦ und „Bearbeiten › Löschen“, solange die Liste den
      // Fokus hat; entfernt das gewählte Material (UI-26).
      .onDeleteCommand {
        if let id = selectedMaterial, let item = items.first(where: { $0.id == id }) {
          removalTarget = item
        }
      }
    #endif
    .confirmationDialog(
      Text("lesson.remove.confirm \(removalTarget?.reference.displayName ?? "")"),
      isPresented: Binding(get: { removalTarget != nil }, set: { if !$0 { removalTarget = nil } }),
      titleVisibility: .visible, presenting: removalTarget
    ) { item in
      Button("lesson.remove", role: .destructive) { remove(item) }
    } message: { item in
      // Swift-Hinweis: Ausdrücklich `LocalizedStringKey`, sonst nähme `Text` den Ausdruck als wörtlichen `String`.
      Text(removalMessage(item))
    }
    // Detailspalte: Grund läuft unter die Glasspalte (UI-28.3).
    .themedBackground(extendsUnderSidebar: true)
    .navigationTitle(
      Text(verbatim: "\(row.lesson.key.schoolClass.normalized) · \(row.lesson.key.subject.display)")
    )
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      .environment(\.editMode, $materialEditMode)
      // Die Felder sind immer bearbeitbar, Löschen geht über Wischen und das Menü je Zeile. Der Knopf dient nur
      // dem Umordnen und erscheint deshalb erst ab zwei Materialien.
      .toolbar {
        if items.count > 1 {
          Button {
            withAnimation { materialEditMode = materialEditMode.isEditing ? .inactive : .active }
          } label: {
            if materialEditMode.isEditing { Text("lesson.material.reorderDone") } else {
              Text("lesson.material.reorder")
            }
          }
        }
      }
      .onChange(of: items.count > 1) { _, canReorder in
        if !canReorder { materialEditMode = .inactive }
      }
    #endif
  }

  /// Am Mac mit Auswahl, damit ⌫ ein Material entfernen kann; am iPad bleibt die Liste ohne Auswahl wie bisher.
  @ViewBuilder private func materialList<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    #if os(macOS)
      List(selection: $selectedMaterial) { content() }
    #else
      List { content() }
    #endif
  }

  private var infoSection: some View {
    Section("lesson.info") {
      TextField("lesson.topic", text: $editor.topic)
        .onSubmit { editor.save() }
      TextField("lesson.toPrepare", text: $editor.toPrepare)
        .onSubmit { editor.save() }
      TextField("lesson.homework", text: $editor.homework)
        .onSubmit { editor.save() }
      // Vorschlag aus dem Jahresplan (FR-15.5): wird nie automatisch übernommen.
      if let planned = lessonRow?.planHint?.plannedTopic, planned != editor.topic {
        HStack {
          // Kein Grau als Rangmittel (UI-28.7): Vorschlag in Textfarbe, die Größe stuft ihn ab.
          Text("planHint.suggestion \(planned)")
            .scaledFont(.detailMeta)
            .foregroundStyle(style.text)
          Spacer(minLength: 8)
          Button("planHint.useTopic") {
            editor.topic = planned
            editor.save()
          }
          .frame(minHeight: DayViewLayout.rowHeight)
        }
      }
    }
  }

  private func materialSection(_ items: [MaterialLinkItem]) -> some View {
    Section("lesson.material") {
      if items.isEmpty {
        // Aussage „Ohne Material“ wie in der Tagesansicht (UI-11, UI-28.7).
        StatementView(.lessonWithoutMaterial, scale: .detailMeta)
      }
      ForEach(items) { item in
        // Zeilengrammatik der Tagesansicht (UI-28.7): Materialname mittel im Akzent wie auf der Kachel; Aussagen mit
        // Signalfarbe nur im Symbol (UI-11).
        HStack {
          Text(verbatim: item.reference.displayName)
            .scaledFont(.listTitle)
            .foregroundStyle(style.accent)
            .lineLimit(1)
            .truncationMode(.middle)
          if environment.storage.availability[item.reference.locationKey].isUnavailable {
            Image(systemName: DayStatement.materialUnavailable.symbolName)
              .foregroundStyle(style.unavailableSymbol)
              .accessibilityLabel(Text(LocalizedStringKey(DayStatement.materialUnavailable.labelKey)))
          }
          if item.solution != nil {
            Image(systemName: "checkmark.seal")
              .foregroundStyle(style.text)
              .accessibilityLabel(Text("solution.withSolution"))
          }
          if item.webLink != nil {
            Image(systemName: item.symbolName)
              .foregroundStyle(style.text)
              .accessibilityLabel(Text(verbatim: item.typeLabel))
          }
          if !item.videoClips.isEmpty {
            Image(systemName: "scissors")
              .foregroundStyle(style.text)
              .accessibilityLabel(Text("video.withClips"))
          }
          Spacer(minLength: 8)
          Menu {
            Button("lesson.moveToNext", systemImage: "arrow.right") { moveToNext(item) }
            if item.webLink != nil {
              Button("webLink.edit", systemImage: "pencil") {
                linkTarget = MaterialAddingTarget(key: key, source: .editLink(item))
              }
            }
            if item.reference.fileKind == .video {
              Button("video.clips.edit", systemImage: "scissors") {
                clipsTarget = VideoClipsTarget(item)
              }
            }
            if item.reference.fileKind.opensInViewer {
              if item.solution == nil {
                Button("solution.add", systemImage: "doc.badge.plus") {
                  solutionTarget = SolutionTarget(linkID: item.id, sheet: item.reference)
                }
              } else {
                Button("solution.replace", systemImage: "arrow.triangle.2.circlepath") {
                  solutionTarget = SolutionTarget(linkID: item.id, sheet: item.reference)
                }
                Button("solution.remove", systemImage: "trash", role: .destructive) {
                  if (try? actions.store.setSolution(nil, forLinkID: item.id)) == nil { notice = .saveFailed }
                }
              }
            }
            Button("lesson.remove", systemImage: "trash", role: .destructive) {
              removalTarget = item
            }
          } label: {
            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
          }
          .accessibilityLabel(Text("lesson.moreActions"))
          .help("lesson.moreActions")
        }
        .frame(minHeight: DayViewLayout.rowHeight)
        #if os(macOS)
          .tag(item.id)
        #endif
      }
      .onMove { offsets, destination in
        actions.reorder(key, fromOffsets: offsets, toOffset: destination)
      }
      // Wischen fragt nach wie das Menü; es wird immer nur eine Zeile gewischt.
      .onDelete { offsets in
        if let index = offsets.first, items.indices.contains(index) {
          removalTarget = items[index]
        }
      }
      Menu {
        MaterialSourceButtons { source in
          switch source {
          case .oneDrive: isPickingOneDrive = true
          case .files: isImporting = true
          case .link, .editLink: linkTarget = MaterialAddingTarget(key: key, source: source)
          }
        }
      } label: {
        Label("preparation.addMaterial", systemImage: "plus")
      }
      .frame(minHeight: DayViewLayout.rowHeight)
    }
  }

  private func actionSection(_ row: LessonRow, hasMaterial: Bool) -> some View {
    Section {
      Button("lesson.copyTo", systemImage: "doc.on.doc") { showCopyPicker = true }
        .disabled(!hasMaterial)
        .frame(minHeight: DayViewLayout.rowHeight)
      Button("lesson.passOn", systemImage: "arrow.right.circle") {
        if actions.passOnAll(from: key) == nil { notice = .noNextLesson }
        model.reload()
      }
      .disabled(!hasMaterial)
      .frame(minHeight: DayViewLayout.rowHeight)
      Button("preparation.move", systemImage: "calendar") {
        // Gerade getippter Text zählt mit, auch wenn sonst nichts vorbereitet ist.
        editor.save()
        model.moves.request = PreparationMoveModel.Request(source: key)
      }
      .frame(minHeight: DayViewLayout.rowHeight)
      Toggle("lesson.cancel", isOn: cancelBinding(row))
        .frame(minHeight: DayViewLayout.rowHeight)
      // Tafelbilder der Stunde ansehen und als PDF sichern; der Export sitzt in `BoardScreen` (Aufgabe 10).
      Button("board.title", systemImage: "pencil.and.scribble") { boardTarget = BoardTarget(key: key, mirror: false) }
        .frame(minHeight: DayViewLayout.rowHeight)
      // Nur mit Klassenliste (FR-22.5).
      SeatingPlanButton(schoolClass: key.schoolClass, day: key.date, capsule: false)
    }
  }

  // MARK: Aktionen

  private func removalMessage(_ item: MaterialLinkItem) -> LocalizedStringKey {
    if item.webLink != nil { return "webLink.remove.message" }
    return item.solution == nil ? "lesson.remove.message" : "lesson.remove.messageWithSolution"
  }

  /// Entfernt die Zuordnung nach der Rückfrage; die Datei bleibt in der Ablage.
  private func remove(_ item: MaterialLinkItem) {
    if !actions.remove(linkID: item.id) { notice = .saveFailed }
    #if os(macOS)
      if selectedMaterial == item.id { selectedMaterial = nil }
    #endif
  }

  private func moveToNext(_ item: MaterialLinkItem) {
    if actions.moveToNextLesson(linkID: item.id) == nil { notice = .noNextLesson }
    model.reload()
  }

  /// Umschalter „Ausfall“. Ein Ausfall aus der Stundenplan-Quelle lässt sich nicht aufheben: Der
  /// Schalter springt zurück (Neuzeichnen) und ein Hinweis sagt warum.
  private func cancelBinding(_ row: LessonRow) -> Binding<Bool> {
    Binding(
      get: {
        if case .cancelled = row.status { return true }
        return false
      },
      set: { cancelled in
        let result = actions.setCancelled(cancelled, key: key)
        if result == .blockedBySource { notice = .blockedBySource }
        model.reload()
      })
  }
}
