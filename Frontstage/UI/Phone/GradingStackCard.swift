#if os(iOS)
  import FrontstageCore
  import SwiftUI

  /// Korrekturstapel (FR-20.11, UI-32): Hefte zählen, während die Uhr läuft; aus Zeit je Heft wird die Restzeit.
  /// Nur Klasse und Anzahl, keine Namen und keine Noten (ADR-0021).
  struct GradingStackCard: View {
    let model: WorkTimeModel
    let stacks: GradingStackStore
    let onAdd: @MainActor () -> Void

    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        Text("stack.title")
          .scaledFont(.materialName)
          .accessibilityAddTraits(.isHeader)
        if stacks.stacks.isEmpty {
          Text("stack.empty")
            .scaledFont(.detailMeta)
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(stacks.stacks) { stack in
          GradingStackRow(model: model, stacks: stacks, stack: stack)
        }
        Button {
          onAdd()
        } label: {
          Label("stack.add", systemImage: "plus")
        }
        .buttonStyle(CapsuleActionButtonStyle())
      }
      .modifier(PhoneCard())
    }
  }

  private struct GradingStackRow: View {
    let model: WorkTimeModel
    let stacks: GradingStackStore
    let stack: GradingStack

    @Environment(\.themeStyle) private var style
    @State private var confirmsRemoval = false

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init(model: WorkTimeModel, stacks: GradingStackStore, stack: GradingStack) {
      self.model = model
      self.stacks = stacks
      self.stack = stack
    }

    /// Ob die laufende Erfassung zu diesem Stapel gehört.
    private var isActive: Bool {
      guard let running = model.running else { return false }
      return stack.entryIDs.contains(running.id)
    }

    private var name: String { stack.schoolClassText ?? String(localized: "stack.noClass") }

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: name)
            .scaledFont(.listTitle)
          ProgressView(value: Double(stack.done), total: Double(stack.total))
            .tint(style.accent)
            .accessibilityHidden(true)
          Text("stack.progress \(stack.done) \(stack.total)")
            .scaledFont(.detailMeta)
            .monospacedDigit()
          // Die Restzeit wandert mit der laufenden Erfassung; einmal je Minute reicht.
          TimelineView(.periodic(from: .now, by: 60)) { context in
            if stack.isFinished {
              Text("stack.finished")
            } else if let seconds = stack.remainingTime(entries: model.entries, now: context.date) {
              Text("stack.remaining \(WorkTimeFormat.duration(minutes: max(1, Int((seconds / 60).rounded()))))")
            }
          }
          .scaledFont(.detailMeta)
        }
        .accessibilityElement(children: .combine)

        // Swift-Hinweis: `ViewThatFits` nimmt die erste Variante, die in die Breite passt.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) { actions }
          VStack(alignment: .leading, spacing: 8) { actions }
        }
      }
      .accessibilityElement(children: .contain)
      // Mit Rückfrage: Der gezählte Stand lässt sich nicht zurückholen. Die erfassten Zeiten bleiben.
      .confirmationDialog(
        Text("stack.remove.confirm \(name)"), isPresented: $confirmsRemoval, titleVisibility: .visible
      ) {
        Button("stack.remove", role: .destructive) { change { stacks.remove(id: stack.id) } }
        Button("workTime.cancel", role: .cancel) {}
      } message: {
        Text("stack.remove.message")
      }
    }

    @ViewBuilder private var actions: some View {
      if isActive, !stack.isFinished {
        Button {
          change { stacks.markDone(id: stack.id) }
        } label: {
          Label("stack.markDone", systemImage: "checkmark")
        }
        .buttonStyle(FilledCapsuleButtonStyle())
        .accessibilityLabel(Text("stack.markDone.named \(name)"))
        .sensoryFeedback(.increase, trigger: stack.done) { old, new in new > old }
      } else if !isActive, !stack.isFinished {
        Button {
          start()
        } label: {
          Label("stack.start", systemImage: "play.fill")
        }
        .buttonStyle(CapsuleActionButtonStyle())
        .accessibilityLabel(Text("stack.start.named \(name)"))
      }
      Menu {
        if !isActive, !stack.isFinished {
          Button("stack.markDone", systemImage: "checkmark") { change { stacks.markDone(id: stack.id) } }
        }
        if stack.done > 0 {
          Button("stack.undoDone", systemImage: "arrow.uturn.backward") {
            change { stacks.undoDone(id: stack.id) }
          }
        }
        Button("stack.remove", systemImage: "trash", role: .destructive) { confirmsRemoval = true }
      } label: {
        Label("stack.more", systemImage: "ellipsis.circle")
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .tint(style.accent)
      .accessibilityLabel(Text("stack.more.named \(name)"))
    }

    private func start() {
      guard let id = model.start(.grading, schoolClassText: stack.schoolClassText, subjectText: nil) else { return }
      change { stacks.attach(entryID: id, to: stack.id) }
    }

    /// Nach jeder Änderung am Stapel zeigt auch die Live-Aktivität den neuen Stand. Der Stapel liegt nicht im
    /// Datenspeicher, deshalb bemerkt `WorkTimeSurfaces` ihn nicht von selbst.
    private func change(_ action: () -> Void) {
      action()
      WorkTimeSurfaces.shared.refresh()
    }
  }

  /// „Neuer Stapel“: Klasse (freiwillig) und Anzahl.
  struct GradingStackSheet: View {
    let model: WorkTimeModel
    let stacks: GradingStackStore

    @Environment(\.dismiss) private var dismiss
    @State private var schoolClassText = ""
    /// Als Text statt als Zahl: Ein Feld mit `format: .number` übernimmt den Wert erst beim Verlassen, und der
    /// Ziffernblock hat keine Eingabetaste – „Anlegen“ nähme sonst die alte Zahl.
    @State private var totalText = "28"
    @FocusState private var totalFocused: Bool

    /// `nil`, solange keine erlaubte Zahl dasteht.
    private var total: Int? {
      Int(totalText).flatMap { GradingStack.totalRange.contains($0) ? $0 : nil }
    }

    private var stepperValue: Binding<Int> {
      Binding(get: { total ?? GradingStack.totalRange.lowerBound }, set: { totalText = String($0) })
    }

    // Swift-Hinweis: Explizit, weil ein `@State private var` den automatisch erzeugten Initialisierer privat macht.
    init(model: WorkTimeModel, stacks: GradingStackStore) {
      self.model = model
      self.stacks = stacks
    }

    var body: some View {
      NavigationStack {
        Form {
          Section {
            HStack {
              TextField("workTime.entry.class", text: $schoolClassText)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
              if !model.classSuggestions.isEmpty {
                Menu {
                  ForEach(model.classSuggestions, id: \.normalized) { item in
                    Button(item.normalized) { schoolClassText = item.normalized }
                  }
                } label: {
                  Label("workTime.entry.suggestions", systemImage: "chevron.up.chevron.down")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
              }
            }
            // Feld und Stepper als Geschwister, damit VoiceOver beide einzeln erreicht.
            HStack {
              LabeledContent("stack.total") {
                TextField("stack.total", text: $totalText)
                  .keyboardType(.numberPad)
                  .focused($totalFocused)
                  .multilineTextAlignment(.trailing)
                  .monospacedDigit()
              }
              Stepper("stack.total", value: stepperValue, in: GradingStack.totalRange)
                .labelsHidden()
            }
          } footer: {
            Text("stack.footer")
          }
        }
        .navigationTitle(Text("stack.add"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("workTime.cancel") { dismiss() }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("stack.create") {
              guard let total else { return }
              stacks.add(schoolClassText: schoolClassText, total: total, at: Date())
              dismiss()
            }
            .disabled(total == nil)
          }
          // Der Ziffernblock hat keine Eingabetaste.
          ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("workTime.done") { totalFocused = false }
          }
        }
      }
      .presentationDetents([.medium, .large])
    }
  }
#endif
