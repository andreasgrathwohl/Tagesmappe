import Foundation
import FrontstageCore

// Deutsche Namen der Bundesländer und Feiertage (FR-7.1). Der Kern kennt nur Schlüssel; die Texte stehen in
// `Localizable.xcstrings`.
//
// Swift-Hinweis: Jeder Fall nennt seinen Schlüssel als Literal. Nur so findet Xcode die Schlüssel beim Erzeugen des
// String-Katalogs; ein zusammengesetzter Schlüssel („holiday.\(rawValue)“) bliebe unentdeckt.

extension GermanState {
  /// Anzeigename, z. B. „Sachsen“.
  var nameResource: LocalizedStringResource {
    switch self {
    case .badenWurttemberg: "holidays.state.BW"
    case .bavaria: "holidays.state.BY"
    case .berlin: "holidays.state.BE"
    case .brandenburg: "holidays.state.BB"
    case .bremen: "holidays.state.HB"
    case .hamburg: "holidays.state.HH"
    case .hesse: "holidays.state.HE"
    case .mecklenburgWesternPomerania: "holidays.state.MV"
    case .lowerSaxony: "holidays.state.NI"
    case .northRhineWestphalia: "holidays.state.NW"
    case .rhinelandPalatinate: "holidays.state.RP"
    case .saarland: "holidays.state.SL"
    case .saxony: "holidays.state.SN"
    case .saxonyAnhalt: "holidays.state.ST"
    case .schleswigHolstein: "holidays.state.SH"
    case .thuringia: "holidays.state.TH"
    }
  }

  var name: String { String(localized: nameResource) }

  /// Alle Länder nach deutschem Namen sortiert (Reihenfolge im Menü).
  static var sortedByName: [GermanState] {
    allCases.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

extension PublicHolidayKey {
  /// Titel des übernommenen Zeitraums, z. B. „Buß- und Bettag“.
  var titleResource: LocalizedStringResource {
    switch self {
    case .newYear: "holiday.newYear"
    case .epiphany: "holiday.epiphany"
    case .womensDay: "holiday.womensDay"
    case .goodFriday: "holiday.goodFriday"
    case .easterSunday: "holiday.easterSunday"
    case .easterMonday: "holiday.easterMonday"
    case .labourDay: "holiday.labourDay"
    case .liberationDay: "holiday.liberationDay"
    case .ascensionDay: "holiday.ascensionDay"
    case .pentecostSunday: "holiday.pentecostSunday"
    case .pentecostMonday: "holiday.pentecostMonday"
    case .corpusChristi: "holiday.corpusChristi"
    case .assumptionDay: "holiday.assumptionDay"
    case .worldChildrensDay: "holiday.worldChildrensDay"
    case .germanUnityDay: "holiday.germanUnityDay"
    case .reformationDay: "holiday.reformationDay"
    case .allSaintsDay: "holiday.allSaintsDay"
    case .repentanceDay: "holiday.repentanceDay"
    case .christmasDay: "holiday.christmasDay"
    case .boxingDay: "holiday.boxingDay"
    }
  }

  var title: String { String(localized: titleResource) }
}
