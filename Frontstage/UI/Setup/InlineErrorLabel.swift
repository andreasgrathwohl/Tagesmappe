import SwiftUI

/// Fehlermeldung in einem Formular oder einer Liste nach UI-11: Das Wort steht in Textfarbe, die Signalfarbe trägt
/// nur das Warnsymbol (wie `StudentListView`). Ersetzt rot gefärbten Text, der auf hellem Grund unter 4,5:1 fällt.
struct InlineErrorLabel: View {
  let text: Text
  @Environment(\.themeStyle) private var theme

  init(_ text: Text) {
    self.text = text
  }

  var body: some View {
    Label {
      text
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.unavailableSymbol)
    }
  }
}
