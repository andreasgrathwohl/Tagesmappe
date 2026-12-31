#if os(iOS)
  import PencilKit
  import SwiftUI
  import UIKit

  /// Stifte der Regieansicht (UI-52.3): feste Farben, Marker, Radierer und „Zurück“ für die Fläche, auf der gerade
  /// geschrieben wird. Alles Weitere (Lineal, Lasso, eigene Farben) bleibt über die Palette des Systems erreichbar.
  ///
  /// Swift-Hinweis: `PKCanvasView` ist die Zeichenfläche von PencilKit; ihr Werkzeug steht in `tool`. Ohne sichtbare
  /// Systempalette nimmt sie mit der Vorgabe nur den Apple Pencil an, deshalb setzt `activate(_:)` die Eingabeart nach
  /// der Einstellung des iPads („Nur mit Apple Pencil zeichnen“).
  @MainActor @Observable final class PenTools {
    enum PenColor: CaseIterable, Hashable {
      case blue, black, red, green

      /// Feste Tinten für weißes Papier, unabhängig von Akzent und Erscheinungsbild.
      var uiColor: UIColor {
        switch self {
        case .blue: UIColor(red: 0x0F / 255, green: 0x4F / 255, blue: 0xA8 / 255, alpha: 1)
        case .black: UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255, alpha: 1)
        case .red: UIColor(red: 0xC6 / 255, green: 0x28 / 255, blue: 0x28 / 255, alpha: 1)
        case .green: UIColor(red: 0x2E / 255, green: 0x7D / 255, blue: 0x32 / 255, alpha: 1)
        }
      }

      var titleKey: LocalizedStringKey {
        switch self {
        case .blue: "pen.blue"
        case .black: "pen.black"
        case .red: "pen.red"
        case .green: "pen.green"
        }
      }
    }

    enum Tool: Hashable {
      case pen(PenColor)
      case marker
      case eraser
    }

    private(set) var tool: Tool = .pen(.blue)
    @ObservationIgnored private var previousTool: Tool = .eraser
    /// Swift-Hinweis: `weak`, weil die Fläche der Ansicht gehört und mit ihr verschwinden soll.
    @ObservationIgnored private weak var canvas: PKCanvasView?
    @ObservationIgnored private let palette = PKToolPicker()
    @ObservationIgnored private let pencilHandler = PencilHandler()
    @ObservationIgnored private var pencilInteraction: UIPencilInteraction?

    init() { pencilHandler.tools = self }

    /// Hängt die Stifte an die Fläche, auf der jetzt geschrieben wird (Tafelseite oder Seite des Dokuments).
    func activate(_ canvas: PKCanvasView) {
      guard self.canvas !== canvas else { return }
      let showsPalette = palette.isVisible
      if let old = self.canvas { release(old) }
      self.canvas = canvas
      canvas.drawingPolicy = UIPencilInteraction.prefersPencilOnlyDrawing ? .pencilOnly : .anyInput
      canvas.tool = pencilKitTool
      let interaction = UIPencilInteraction(delegate: pencilHandler)
      canvas.addInteraction(interaction)
      pencilInteraction = interaction
      if showsPalette { showPalette() }
    }

    func select(_ new: Tool) {
      if new != tool { previousTool = tool }
      tool = new
      hidePalette()
      canvas?.tool = pencilKitTool
    }

    /// Nimmt den letzten Strich oder das letzte Radieren zurück.
    func undo() { canvas?.undoManager?.undo() }

    /// Palette des Systems zeigen oder ausblenden. Solange sie offen ist, bestimmt sie das Werkzeug.
    func togglePalette() {
      if palette.isVisible {
        hidePalette()
        canvas?.tool = pencilKitTool
      } else {
        showPalette()
      }
    }

    private func showPalette() {
      guard let canvas else { return }
      palette.addObserver(canvas)
      palette.setVisible(true, forFirstResponder: canvas)
      // Beim Blättern steht die neue Fläche womöglich noch nicht im Fenster; erst dann kann sie erster Responder werden.
      Task { @MainActor in _ = canvas.becomeFirstResponder() }
    }

    private func hidePalette() {
      guard let canvas else { return }
      palette.setVisible(false, forFirstResponder: canvas)
      palette.removeObserver(canvas)
    }

    private func release(_ canvas: PKCanvasView) {
      palette.setVisible(false, forFirstResponder: canvas)
      palette.removeObserver(canvas)
      if let pencilInteraction { canvas.removeInteraction(pencilInteraction) }
      pencilInteraction = nil
    }

    private var pencilKitTool: any PKTool {
      switch tool {
      case .pen(let color): PKInkingTool(.pen, color: color.uiColor)
      case .marker: PKInkingTool(.marker, color: .systemYellow)
      case .eraser: PKEraserTool(.vector)
      }
    }

    /// Doppeltippen und Drücken am Apple Pencil, so wie es in den Einstellungen des iPads steht. Mit offener Palette
    /// übernimmt das System das selbst.
    fileprivate func perform(_ action: UIPencilPreferredAction) {
      guard !palette.isVisible else { return }
      switch action {
      case .switchEraser: select(tool == .eraser ? previousTool : .eraser)
      case .switchPrevious: select(previousTool)
      case .showColorPalette, .showInkAttributes, .showContextualPalette: togglePalette()
      default: break
      }
    }
  }

  /// Swift-Hinweis: Delegates von UIKit müssen `NSObject` sein; ein eigenes kleines Objekt hält das von `PenTools` fern.
  @MainActor private final class PencilHandler: NSObject, UIPencilInteractionDelegate {
    weak var tools: PenTools?

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
      tools?.perform(UIPencilInteraction.preferredTapAction)
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
      guard squeeze.phase == .ended else { return }
      tools?.perform(UIPencilInteraction.preferredSqueezeAction)
    }
  }

  /// Leiste mit den Stiften: vier Farben, Marker, Radierer, „Zurück“ und die Palette des Systems. Die Fläche ist in beiden
  /// Erscheinungsbildern hell wie das Papier, damit die Farben aussehen wie beim Schreiben.
  struct PenToolsBar: View {
    @Environment(PenTools.self) private var pens: PenTools?

    init() {}

    private static let paper = Color(red: 1, green: 254 / 255, blue: 250 / 255)

    var body: some View {
      if let pens {
        HStack(spacing: 8) {
          ForEach(PenTools.PenColor.allCases, id: \.self) { color in
            let isSelected = pens.tool == .pen(color)
            Button { pens.select(.pen(color)) } label: {
              Circle()
                .fill(Color(uiColor: color.uiColor))
                .padding(8)
                .overlay(Circle().strokeBorder(SignalCapsule.word, lineWidth: isSelected ? 3 : 0).padding(2))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(color.titleKey))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
          symbolButton("pen.marker", systemImage: "highlighter", isSelected: pens.tool == .marker) { pens.select(.marker) }
          symbolButton("pen.eraser", systemImage: "eraser", isSelected: pens.tool == .eraser) { pens.select(.eraser) }
          Button { pens.undo() } label: {
            Text("pen.undo")
              .scaledFont(.materialName)
              .fixedSize()
              .padding(.horizontal, 8)
              .frame(minHeight: 48)
              .contentShape(Rectangle())
          }
          symbolButton("pen.all", systemImage: "ellipsis", isSelected: false) { pens.togglePalette() }
        }
        .buttonStyle(.plain)
        .foregroundStyle(SignalCapsule.word)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
          Capsule().fill(Self.paper)
            .overlay(Capsule().strokeBorder(.black.opacity(0.12)))
        )
      }
    }

    private func symbolButton(
      _ title: LocalizedStringKey, systemImage: String, isSelected: Bool, action: @escaping () -> Void
    ) -> some View {
      Button(action: action) {
        Image(systemName: systemImage)
          .font(.title3.weight(.semibold))
          .frame(width: 48, height: 48)
          .background(Circle().fill(SignalCapsule.word.opacity(isSelected ? 0.14 : 0)))
          .overlay(Circle().strokeBorder(SignalCapsule.word, lineWidth: isSelected ? 2 : 0))
          .contentShape(Rectangle())
      }
      .accessibilityLabel(Text(title))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
  }
#endif
