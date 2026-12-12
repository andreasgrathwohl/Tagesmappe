import Foundation

@testable import FrontstageCore

// Testdaten für den Sitzplan. Nur erfundene Namen (Datenhygiene, ADR-0021).

/// Feste Kennung `00000000-0000-0000-0000-0000000000NN` für Person `n`.
func studentID(_ n: Int) -> UUID {
  UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
}

/// Person `n`: 1 bis 4 heißen „Max M.“, „Lena K.“, „Tom B.“, „Mia S.“, alle weiteren „Person N“.
func student(_ n: Int, gender: Gender? = nil) -> Student {
  let names = ["Max M.", "Lena K.", "Tom B.", "Mia S."]
  let name = n >= 1 && n <= names.count ? names[n - 1] : "Person \(n)"
  return Student(id: studentID(n), displayName: name, gender: gender, position: n)
}

/// Personen 1 bis `count`.
func students(_ count: Int) -> [Student] {
  count > 0 ? (1...count).map { student($0) } : []
}

/// Platz in Reihe `row`, Spalte `column` (beide ab 0).
func seat(_ row: Int, _ column: Int) -> SeatPosition {
  SeatPosition(row: row, column: column)
}

/// Raumaufbau aus dem Textformat; bricht den Test ab, wenn der Text ungültig ist.
func layout(_ text: String) -> SeatingLayout {
  guard let layout = SeatingLayout(text: text) else { fatalError("ungültiger Aufbau \(text)") }
  return layout
}

/// Kennungen der Personen 1 bis 4.
let A = studentID(1)
let B = studentID(2)
let C = studentID(3)
let D = studentID(4)
