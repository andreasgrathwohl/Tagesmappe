import Foundation
import Testing
@testable import FrontstageCore

// Erwartungswerte: Ostersonntag nach der Regel des Konzils von Nicäa (Daten laut
// https://de.wikipedia.org/wiki/Osterdatum); Länderzuordnung und Jahre der Einführung laut
// https://de.wikipedia.org/wiki/Gesetzliche_Feiertage_in_Deutschland; die ausgeschriebenen Listen je Land und Jahr
// sind gegen https://www.kalenderpedia.de/feiertage/ geprüft (Sachsen 2026, Saarland 2027, Berlin 2025,
// Thüringen 2026). Gesetze: siehe Kommentar in `PublicHolidays.swift`.

@Suite("PublicHolidays")
struct PublicHolidaysTests {
  private func keys(_ year: Int, _ state: GermanState) -> [PublicHolidayKey] {
    PublicHolidays.holidays(year: year, state: state).map(\.key)
  }

  private func days(_ year: Int, _ state: GermanState) -> [String] {
    PublicHolidays.holidays(year: year, state: state).map { "\($0.day.storageText) \($0.key.rawValue)" }
  }

  private func day(_ key: PublicHolidayKey, _ year: Int, _ state: GermanState) -> CalendarDay? {
    PublicHolidays.holidays(year: year, state: state).first { $0.key == key }?.day
  }

  @Test("Kennungen nach ISO 3166-2 ohne Präfix, 16 Länder")
  func stateRawValues() {
    #expect(
      GermanState.allCases.map(\.rawValue)
        == ["BW", "BY", "BE", "BB", "HB", "HH", "HE", "MV", "NI", "NW", "RP", "SL", "SN", "ST", "SH", "TH"])
  }

  @Test(
    "Ostersonntag bekannter Jahre",
    arguments: [
      (1818, 3, 22), (1943, 4, 25), (1954, 4, 18), (1961, 4, 2), (2000, 4, 23), (2008, 3, 23), (2018, 4, 1),
      (2019, 4, 21), (2024, 3, 31), (2025, 4, 20), (2026, 4, 5), (2027, 3, 28), (2028, 4, 16), (2038, 4, 25),
    ])
  func easterSunday(y: Int, m: Int, dayOfMonth: Int) {
    #expect(PublicHolidays.easterSunday(year: y) == d(y, m, dayOfMonth))
  }

  @Test("Sachsen 2026 vollständig")
  func saxony2026() {
    #expect(
      days(2026, .saxony) == [
        "2026-01-01 newYear", "2026-04-03 goodFriday", "2026-04-06 easterMonday", "2026-05-01 labourDay",
        "2026-05-14 ascensionDay", "2026-05-25 pentecostMonday", "2026-10-03 germanUnityDay",
        "2026-10-31 reformationDay", "2026-11-18 repentanceDay", "2026-12-25 christmasDay",
        "2026-12-26 boxingDay",
      ])
  }

  @Test("Saarland 2027 vollständig")
  func saarland2027() {
    #expect(
      days(2027, .saarland) == [
        "2027-01-01 newYear", "2027-03-26 goodFriday", "2027-03-29 easterMonday", "2027-05-01 labourDay",
        "2027-05-06 ascensionDay", "2027-05-17 pentecostMonday", "2027-05-27 corpusChristi",
        "2027-08-15 assumptionDay", "2027-10-03 germanUnityDay", "2027-11-01 allSaintsDay",
        "2027-12-25 christmasDay", "2027-12-26 boxingDay",
      ])
  }

  @Test("Berlin 2025 vollständig, mit einmaligem 8. Mai")
  func berlin2025() {
    #expect(
      days(2025, .berlin) == [
        "2025-01-01 newYear", "2025-03-08 womensDay", "2025-04-18 goodFriday", "2025-04-21 easterMonday",
        "2025-05-01 labourDay", "2025-05-08 liberationDay", "2025-05-29 ascensionDay",
        "2025-06-09 pentecostMonday", "2025-10-03 germanUnityDay", "2025-12-25 christmasDay",
        "2025-12-26 boxingDay",
      ])
  }

  @Test("Thüringen 2026 vollständig, mit Weltkindertag")
  func thuringia2026() {
    #expect(
      days(2026, .thuringia) == [
        "2026-01-01 newYear", "2026-04-03 goodFriday", "2026-04-06 easterMonday", "2026-05-01 labourDay",
        "2026-05-14 ascensionDay", "2026-05-25 pentecostMonday", "2026-09-20 worldChildrensDay",
        "2026-10-03 germanUnityDay", "2026-10-31 reformationDay", "2026-12-25 christmasDay",
        "2026-12-26 boxingDay",
      ])
  }

  @Test("Bayern 2025 bis 2027: Dreikönig, Fronleichnam, Allerheiligen, kein Mariä Himmelfahrt")
  func bavaria() {
    #expect(
      days(2025, .bavaria) == [
        "2025-01-01 newYear", "2025-01-06 epiphany", "2025-04-18 goodFriday", "2025-04-21 easterMonday",
        "2025-05-01 labourDay", "2025-05-29 ascensionDay", "2025-06-09 pentecostMonday",
        "2025-06-19 corpusChristi", "2025-10-03 germanUnityDay", "2025-11-01 allSaintsDay",
        "2025-12-25 christmasDay", "2025-12-26 boxingDay",
      ])
    #expect(day(.corpusChristi, 2026, .bavaria) == d(2026, 6, 4))
    #expect(day(.corpusChristi, 2027, .bavaria) == d(2027, 5, 27))
    for y in [2025, 2026, 2027] { #expect(!keys(y, .bavaria).contains(.assumptionDay)) }
  }

  @Test("Brandenburg: Oster- und Pfingstsonntag sind gesetzliche Feiertage")
  func brandenburgSundays() {
    #expect(
      days(2026, .brandenburg) == [
        "2026-01-01 newYear", "2026-04-03 goodFriday", "2026-04-05 easterSunday", "2026-04-06 easterMonday",
        "2026-05-01 labourDay", "2026-05-14 ascensionDay", "2026-05-24 pentecostSunday",
        "2026-05-25 pentecostMonday", "2026-10-03 germanUnityDay", "2026-10-31 reformationDay",
        "2026-12-25 christmasDay", "2026-12-26 boxingDay",
      ])
    #expect(!keys(2026, .berlin).contains(.easterSunday))
  }

  @Test("Reformationstag: Nordländer seit 2018, davor nicht; 2017 einmalig überall")
  func reformationDay() {
    for s in [GermanState.bremen, .hamburg, .lowerSaxony, .schleswigHolstein] {
      #expect(keys(2018, s).contains(.reformationDay))
      #expect(keys(2026, s).contains(.reformationDay))
      #expect(!keys(2016, s).contains(.reformationDay))
      #expect(keys(2017, s).contains(.reformationDay))  // 500. Jubiläum
    }
    #expect(keys(2017, .bavaria).contains(.reformationDay))
    #expect(!keys(2018, .bavaria).contains(.reformationDay))
    #expect(!keys(2026, .northRhineWestphalia).contains(.reformationDay))
    for s in [GermanState.brandenburg, .mecklenburgWesternPomerania, .saxony, .saxonyAnhalt, .thuringia] {
      #expect(keys(2016, s).contains(.reformationDay))
    }
  }

  @Test("Frauentag: Berlin seit 2019, Mecklenburg-Vorpommern seit 2023")
  func womensDay() {
    #expect(!keys(2018, .berlin).contains(.womensDay))
    #expect(keys(2019, .berlin).contains(.womensDay))
    #expect(!keys(2022, .mecklenburgWesternPomerania).contains(.womensDay))
    #expect(keys(2023, .mecklenburgWesternPomerania).contains(.womensDay))
    #expect(!keys(2026, .brandenburg).contains(.womensDay))
  }

  @Test("Weltkindertag: nur Thüringen, seit 2019")
  func worldChildrensDay() {
    #expect(!keys(2018, .thuringia).contains(.worldChildrensDay))
    #expect(keys(2019, .thuringia).contains(.worldChildrensDay))
    #expect(!keys(2026, .saxony).contains(.worldChildrensDay))
  }

  @Test("Buß- und Bettag: nur Sachsen, Mittwoch vor dem 23. November")
  func repentanceDay() {
    #expect(day(.repentanceDay, 2025, .saxony) == d(2025, 11, 19))
    #expect(day(.repentanceDay, 2027, .saxony) == d(2027, 11, 17))
    // 23.11.2022 war selbst ein Mittwoch: der Feiertag liegt davor, am 16.
    #expect(day(.repentanceDay, 2022, .saxony) == d(2022, 11, 16))
    #expect(!keys(2026, .bavaria).contains(.repentanceDay))
  }

  @Test("Fronleichnam und Allerheiligen je Land")
  func corpusChristiAndAllSaints() {
    let corpus: Set<GermanState> = [
      .badenWurttemberg, .bavaria, .hesse, .northRhineWestphalia, .rhinelandPalatinate, .saarland,
    ]
    let saints: Set<GermanState> = [
      .badenWurttemberg, .bavaria, .northRhineWestphalia, .rhinelandPalatinate, .saarland,
    ]
    for s in GermanState.allCases {
      #expect(keys(2026, s).contains(.corpusChristi) == corpus.contains(s), "\(s)")
      #expect(keys(2026, s).contains(.allSaintsDay) == saints.contains(s), "\(s)")
    }
  }

  @Test("Mariä Himmelfahrt: landesweit nur im Saarland")
  func assumption() {
    for s in GermanState.allCases {
      #expect(keys(2026, s).contains(.assumptionDay) == (s == .saarland), "\(s)")
    }
  }

  @Test("Dreikönig: Baden-Württemberg, Bayern, Sachsen-Anhalt")
  func epiphany() {
    let expected: Set<GermanState> = [.badenWurttemberg, .bavaria, .saxonyAnhalt]
    for s in GermanState.allCases {
      #expect(keys(2026, s).contains(.epiphany) == expected.contains(s), "\(s)")
    }
  }

  @Test("Einmaliger 8. Mai in Berlin 2020 und 2025, sonst nicht")
  func liberationDay() {
    #expect(keys(2020, .berlin).contains(.liberationDay))
    #expect(keys(2025, .berlin).contains(.liberationDay))
    #expect(!keys(2026, .berlin).contains(.liberationDay))
    #expect(!keys(2025, .brandenburg).contains(.liberationDay))
  }

  @Test("Bundesweite Feiertage in jedem Land, Ergebnis aufsteigend sortiert")
  func nationwideAndSorted() {
    let nationwide: [PublicHolidayKey] = [
      .newYear, .goodFriday, .easterMonday, .labourDay, .ascensionDay, .pentecostMonday, .germanUnityDay,
      .christmasDay, .boxingDay,
    ]
    for y in [2025, 2026, 2027] {
      for s in GermanState.allCases {
        let list = PublicHolidays.holidays(year: y, state: s)
        #expect(Set(nationwide).isSubset(of: Set(list.map(\.key))), "\(s) \(y)")
        #expect(list.map(\.day) == list.map(\.day).sorted(), "\(s) \(y)")
      }
    }
  }

  @Test("Anzahl je Land 2026, ohne Einmaliges")
  func counts2026() {
    // 9 bundesweite plus ländereigene; Zählung wie auf
    // https://de.wikipedia.org/wiki/Gesetzliche_Feiertage_in_Deutschland (Brandenburg mit Oster- und Pfingstsonntag).
    let expected: [GermanState: Int] = [
      .badenWurttemberg: 12, .bavaria: 12, .berlin: 10, .brandenburg: 12, .bremen: 10, .hamburg: 10,
      .hesse: 10, .mecklenburgWesternPomerania: 11, .lowerSaxony: 10, .northRhineWestphalia: 11,
      .rhinelandPalatinate: 11, .saarland: 12, .saxony: 11, .saxonyAnhalt: 11, .schleswigHolstein: 10,
      .thuringia: 11,
    ]
    for (s, n) in expected { #expect(PublicHolidays.holidays(year: 2026, state: s).count == n, "\(s)") }
  }
}
