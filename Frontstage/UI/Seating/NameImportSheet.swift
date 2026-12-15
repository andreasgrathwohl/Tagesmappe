import FrontstageCore
import SwiftUI
import UniformTypeIdentifiers

/// Eine gelesene Datei für das Blatt „Namen aus Datei“ (FR-22.9).
struct ImportedNameTable: Identifiable {
  let id = UUID()
  let table: FrontstageCore.NameTable
}

/// Liest eine gewählte Datei abseits des Haupt-Threads zu einer Tabelle (FR-22.9). Die Datei wird nur gelesen,
/// nichts davon gespeichert.
enum NameFileReader {
  /// Excel-Arbeitsmappe, CSV, Tabulator-getrennter Text und reiner Text.
  static var contentTypes: [UTType] {
    var types: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText]
    if let xlsx = UTType("org.openxmlformats.spreadsheetml.sheet") { types.insert(xlsx, at: 0) }
    return types
  }

  /// Swift-Hinweis: Eine über den Dateidialog gewählte Datei liegt außerhalb der Sandbox der App; nur zwischen
  /// `startAccessingSecurityScopedResource()` und `stop…` darf die App sie lesen.
  static func read(_ url: URL) async throws -> FrontstageCore.NameTable {
    try await Task.detached(priority: .userInitiated) {
      let didAccess = url.startAccessingSecurityScopedResource()
      defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      guard size <= NameImport.maxFileBytes else { throw NameImportError.tooLarge }
      return try NameImport.table(from: Data(contentsOf: url))
    }.value
  }
}

/// Spalten wählen und Vorschau (FR-22.9): welche Spalte der Vorname ist, welche der Nachname (oder keine), ob die
/// erste Zeile eine Überschrift ist und wie der Anzeigename entsteht. „Übernehmen“ gibt die Namen an das Eingabefeld
/// von „Namen hinzufügen“ – erst dort werden sie hinzugefügt, und die Lehrkraft kann vorher noch ändern.
struct NameImportSheet: View {
  let table: FrontstageCore.NameTable
  let apply: ([String]) -> Void

  @State private var firstName: Int
  @State private var lastName: Int?
  @State private var hasHeader: Bool
  @State private var format: NameImportFormat = .firstNameInitial
  @Environment(\.dismiss) private var dismiss

  /// So viele Namen zeigt die Vorschau; die Zahl darüber nennt alle.
  private static let previewLimit = 12

  init(table: FrontstageCore.NameTable, apply: @escaping ([String]) -> Void) {
    self.table = table
    self.apply = apply
    let suggested = NameImport.suggestedColumns(for: table)
    _firstName = State(initialValue: suggested.firstName)
    _lastName = State(initialValue: suggested.lastName)
    _hasHeader = State(initialValue: suggested.hasHeader)
  }

  private var columns: NameColumns {
    NameColumns(firstName: firstName, lastName: lastName, hasHeader: hasHeader)
  }

  private var names: [String] {
    NameImport.displayNames(from: table, columns: columns, format: format)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker("seating.import.firstName", selection: $firstName) {
            ForEach(0..<max(table.columnCount, 1), id: \.self) { column in
              Text(verbatim: columnTitle(column)).tag(column)
            }
          }
          Picker("seating.import.lastName", selection: $lastName) {
            Text("seating.import.lastName.none").tag(Int?.none)
            ForEach(0..<table.columnCount, id: \.self) { column in
              Text(verbatim: columnTitle(column)).tag(Int?.some(column))
            }
          }
          Toggle("seating.import.header", isOn: $hasHeader)
        } footer: {
          if lastName == nil {
            Text("seating.import.lastName.footer")
          }
        }

        Section {
          Picker("seating.import.format", selection: $format) {
            Text("seating.import.format.initial").tag(NameImportFormat.firstNameInitial)
            Text("seating.import.format.full").tag(NameImportFormat.fullName)
            Text("seating.import.format.first").tag(NameImportFormat.firstNameOnly)
          }
        }

        Section {
          let all = names
          if all.isEmpty {
            Text("seating.import.empty")
          } else {
            ForEach(Array(all.prefix(Self.previewLimit).enumerated()), id: \.offset) { _, name in
              Text(verbatim: name)
            }
            if all.count > Self.previewLimit {
              Text("seating.import.more \(all.count - Self.previewLimit)")
                .foregroundStyle(.secondary)
            }
          }
        } header: {
          Text("seating.import.preview \(names.count)")
        } footer: {
          VStack(alignment: .leading, spacing: 4) {
            if names.count > SeatingGenerator.studentLimit {
              Text("seating.import.overLimit \(SeatingGenerator.studentLimit)")
            }
            Text("seating.import.footer")
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(Text("seating.import.title"))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("seating.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("seating.import.apply") {
            apply(names)
            dismiss()
          }
          .disabled(names.isEmpty)
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 420, minHeight: 480)
    #endif
    .containsPersonalData()
  }

  /// „A · Vorname“: Spaltenbuchstabe und der erste Eintrag der Spalte (die Überschrift oder ein Beispiel).
  private func columnTitle(_ column: Int) -> String {
    let letter = Self.letter(column)
    let sample = table.cell(0, column)
    return sample.isEmpty ? letter : "\(letter) · \(sample)"
  }

  /// 0 → „A“, 25 → „Z“, 26 → „AA“.
  static func letter(_ column: Int) -> String {
    var result = ""
    var value = column + 1
    while value > 0 {
      let remainder = (value - 1) % 26
      result = String(UnicodeScalar(UInt8(65 + remainder))) + result
      value = (value - 1) / 26
    }
    return result
  }
}
