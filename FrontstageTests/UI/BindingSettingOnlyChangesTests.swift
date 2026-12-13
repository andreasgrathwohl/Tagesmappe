import SwiftUI
import Testing

@testable import Frontstage

/// Zähler hinter einer berechneten Bindung: merkt sich den Wert und wie oft geschrieben wurde.
@MainActor private final class WriteCounter {
  var value = true
  var writes = 0
}

@MainActor @Suite("Bindung schreibt nur Änderungen (Hänger der Menüleisten-Uhr am Mac)")
struct BindingSettingOnlyChangesTests {
  private func makeBinding(_ counter: WriteCounter) -> Binding<Bool> {
    Binding(
      get: { counter.value },
      set: {
        counter.value = $0
        counter.writes += 1
      })
  }

  @Test("Gleicher Wert schreibt nicht in die zugrunde liegende Bindung")
  func equalValueIsNotWritten() {
    let counter = WriteCounter()
    let binding = makeBinding(counter).settingOnlyChanges()

    binding.wrappedValue = true
    binding.wrappedValue = true

    #expect(counter.writes == 0)
    #expect(counter.value == true)
  }

  @Test("Geänderter Wert wird genau einmal geschrieben")
  func changedValueIsWrittenOnce() {
    let counter = WriteCounter()
    let binding = makeBinding(counter).settingOnlyChanges()

    binding.wrappedValue = false
    binding.wrappedValue = false

    #expect(counter.writes == 1)
    #expect(counter.value == false)
    #expect(binding.wrappedValue == false)
  }
}
