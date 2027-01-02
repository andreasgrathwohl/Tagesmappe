import FrontstageCore
import SwiftUI

/// Einhängepunkt in der Smartboard-Leiste für die Knöpfe des Klassenbildschirms (FR-11.2, FR-11.3).
///
/// Timer und Arbeitsform sind bezahlte Funktionen (FR-13) und werden nur am Tablet bzw. am Mac bedient,
/// nie am Zweitbildschirm. Ohne Kauf steht statt der Knöpfe ein kompakter Hinweis, der das Kaufangebot öffnet.
///
/// Swift-Hinweis: `@Bindable` macht aus einem `@Observable`-Objekt Bindings (`$session.timerMinutes`); das
/// Objekt selbst kommt per `@Environment` und ist deshalb noch kein Binding-Träger.
struct ClassroomControls: View {
  @Environment(Unlock.self) private var unlock
  @Environment(LessonSessionState.self) private var session
  @Environment(DataStore.self) private var store: DataStore?
  @State private var showOffer = false

  /// Kompakte Form für schmale Leisten: Symbole statt Überschriften, Menü-Knöpfe mit Symbol (siehe `SmartboardBar`).
  var compact = false

  /// Richtung, in der Timer, Arbeitsform und Hilfe aufeinander folgen: waagerecht in der runden Leiste,
  /// senkrecht in der Spalte der Regieansicht (UI-30.3).
  var axis: Axis = .horizontal

  /// Meldet die laufende Stunde jede Minute selbst, nicht erst über den Klassenbildschirm: Der läuft nur, solange
  /// der Zweitbildschirm ihn zeigt. Sonst hinge die Arbeitsform an einer veralteten Stunde (FR-11.3).
  ///
  /// Swift-Hinweis: `TimelineView(.everyMinute)` zeichnet zu jeder vollen Minute neu; `.onChange(…, initial: true)`
  /// läuft außerhalb des Zeichnens und darf daher Zustand ändern.
  var body: some View {
    TimelineView(.everyMinute) { context in
      stack {
        controls
        HelpButton(topic: .classScreen)
      }
      .onChange(of: runningKey(at: context.date), initial: true) { _, key in
        session.lessonDidChange(to: key)
      }
    }
  }

  /// Stapel in der gewählten Richtung.
  ///
  /// Swift-Hinweis: `AnyLayout` verpackt ein konkretes Layout (`HStackLayout`, `VStackLayout`) in einen gemeinsamen
  /// Typ. Anders als ein `if … { HStack } else { VStack }` behält SwiftUI dabei die Identität der Kinder: Wechselt die
  /// Richtung, ordnet es dieselben Knöpfe nur neu an, statt sie neu anzulegen (laufende Eingaben bleiben erhalten).
  private var stack: AnyLayout {
    axis == .horizontal
      ? AnyLayout(HStackLayout(spacing: 16))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
  }

  private func runningKey(at date: Date) -> LessonKey? {
    store.flatMap { RunningLesson.key(in: $0, at: date) }
  }

  @ViewBuilder private var controls: some View {
    if unlock.isUnlocked {
      stack {
        PaidGate(feature: .timer) { timerControls }
        PaidGate(feature: .workMode) { workModePicker }
      }
    } else {
      Button {
        SecondScreenState.shared.pauseCoveredPlayer()
        showOffer = true
      } label: {
        // Wie die Timer-Knöpfe: am iPad mindestens 44 × 44 pt Trefferfläche (HIG-iPad 3).
        lockedLabel.minimumHitArea()
      }
      #if os(macOS)
        // Der Systemknopf am Mac ist immer einzeilig und schnitt den Hinweis in der Glasspalte ab.
        .buttonStyle(CapsuleActionButtonStyle())
      #endif
      .sheet(isPresented: $showOffer) { PurchaseOfferSheet() }
    }
  }

  /// Hinweis ohne Kauf: in der Leiste einzeilig, in einer schmalen Spalte (Glasspalte am Mac, 242 pt) umbrechend
  /// statt abgeschnitten.
  @ViewBuilder private var lockedLabel: some View {
    if axis == .vertical {
      // Swift-Hinweis: `fixedSize(horizontal: false, vertical: true)` lässt die Breite vom Platz bestimmen und gibt
      // der Höhe so viel, wie die umbrochenen Zeilen brauchen.
      Label("controls.locked", systemImage: "lock")
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    } else {
      // In der Leiste klein und kurz (UI-51.5); VoiceOver liest, was sich freischalten lässt.
      Label("controls.locked.short", systemImage: "lock.fill")
        .font(.footnote)
        .fixedSize()
        .accessibilityLabel(Text("controls.locked"))
    }
  }

  // MARK: Timer

  /// Waagerecht (Leiste): Überschrift und Steuerung in einer Zeile. Senkrecht (Spalte der Regieansicht, 360 pt):
  /// erst eine Zeile; passt sie nicht, steht die Überschrift über Stepper und Steuerung.
  ///
  /// Swift-Hinweis: `ViewThatFits(in: .horizontal)` zeigt die erste Variante, die in der angebotenen Breite ihre
  /// natürliche Größe behält – die Knöpfe haben `fixedSize()` und würden sonst über den Rand laufen.
  @ViewBuilder private var timerControls: some View {
    if axis == .vertical {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          timerHeading
          timerSteering
        }
        VStack(alignment: .leading, spacing: 8) {
          timerHeading
          HStack(spacing: 8) { timerSteering }
        }
      }
    } else {
      HStack(spacing: 8) {
        timerHeading
        timerSteering
      }
    }
  }

  private var timerHeading: some View {
    heading("timer.title", systemImage: "timer")
  }

  /// Stepper und Start bzw. Pause und Stopp, je nach Zustand des Timers.
  @ViewBuilder private var timerSteering: some View {
    @Bindable var session = session
    switch session.timer.state {
    case .idle:
      Stepper("timer.minutes \(session.timerMinutes)", value: $session.timerMinutes, in: 1...60)
        .fixedSize()
      Button { session.startTimer(minutes: session.timerMinutes, now: .now) } label: {
        buttonTitle("timer.start", systemImage: "play.fill")
      }
      .buttonStyle(.borderedProminent)
    case .running:
      Button { session.pauseTimer(now: .now) } label: { buttonTitle("timer.pause", systemImage: "pause.fill") }
      Button { session.stopTimer() } label: { buttonTitle("timer.stop", systemImage: "stop.fill") }
    case .paused:
      Button { session.resumeTimer(now: .now) } label: { buttonTitle("timer.resume", systemImage: "play.fill") }
      Button { session.stopTimer() } label: { buttonTitle("timer.stop", systemImage: "stop.fill") }
    }
  }

  // MARK: Arbeitsform

  /// Waagerecht: Überschrift und Menü in einer Zeile. Senkrecht wie beim Timer: erst eine Zeile; passt sie nicht
  /// (Glasspalte am Mac), steht die Überschrift über dem Menü.
  @ViewBuilder private var workModePicker: some View {
    if axis == .vertical {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          workModeHeading
          workModeMenu
        }
        VStack(alignment: .leading, spacing: 8) {
          workModeHeading
          workModeMenu
        }
      }
    } else {
      HStack(spacing: 8) {
        workModeHeading
        workModeMenu
      }
    }
  }

  private var workModeHeading: some View {
    heading("workMode.title", systemImage: "person.2")
  }

  private var workModeMenu: some View {
    Picker("workMode.title", selection: workModeBinding) {
      Text("workMode.none").tag(WorkMode?.none)
      ForEach(WorkMode.allCases, id: \.self) { mode in
        Text(mode.titleKey).tag(WorkMode?.some(mode))
      }
    }
    .labelsHidden()
    // Ohne `fixedSize()` gibt ein gequetschtes Menü seine Breite her, und „Keine“ bricht je Buchstabe um.
    .fixedSize()
  }

  // MARK: Beschriftung

  /// Überschrift einer Gruppe: breit als Text, kompakt nur das Symbol (VoiceOver liest weiter den Text).
  @ViewBuilder private func heading(_ title: LocalizedStringKey, systemImage: String) -> some View {
    if compact {
      Label(title, systemImage: systemImage)
        .labelStyle(.iconOnly)
        .foregroundStyle(.secondary)
    } else {
      Text(title).font(.headline).fixedSize()
    }
  }

  /// Knopfbeschriftung: breit als Text, kompakt nur das Symbol. Am iPad mindestens 44 × 44 pt Trefferfläche (HIG
  /// „Mobility“, UI-30.2): Die Tippfläche eines Buttons ist sein Label, deshalb stehen Rahmen und `contentShape` hier.
  @ViewBuilder private func buttonTitle(_ title: LocalizedStringKey, systemImage: String) -> some View {
    if compact {
      Label(title, systemImage: systemImage).labelStyle(.iconOnly)
        .minimumHitArea()
    } else {
      Text(title).fixedSize()
        .minimumHitArea()
    }
  }

  /// Schreibt die Wahl an die Stunde, die **jetzt** läuft – auch wenn der Minutentakt sie noch nicht gemeldet hat.
  private var workModeBinding: Binding<WorkMode?> {
    Binding(
      get: { session.workMode },
      set: { session.selectWorkMode($0, for: runningKey(at: .now)) })
  }
}

extension View {
  /// Am iPad mindestens 44 × 44 pt Trefferfläche; am Mac unverändert (dort gelten kleinere Steuerelemente).
  ///
  /// Swift-Hinweis: `contentShape(Rectangle())` macht die ganze Rahmenfläche tippbar, nicht nur die gezeichneten
  /// Pixel von Text oder Symbol.
  @ViewBuilder fileprivate func minimumHitArea() -> some View {
    #if os(iOS)
      self.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    #else
      self
    #endif
  }
}
