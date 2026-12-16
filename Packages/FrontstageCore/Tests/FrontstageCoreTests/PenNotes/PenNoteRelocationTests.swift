import Testing

@testable import FrontstageCore

struct PenNoteRelocationTests {
  let doc = "Arbeitsblatt Vokabeln.pdf"
  let folder = "Arbeitsblatt Vokabeln.frontstage-notizen"
  let tue = LessonKey(date: CalendarDay(year: 2026, month: 11, day: 17), schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 1)
  let thu = LessonKey(date: CalendarDay(year: 2026, month: 11, day: 19), schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 1)

  @Test("AK-22: Schieben benennt Stunden-Datei und Notiz-PDF auf die neue Stunde um")
  func moveRenamesBoth() {
    let plan = PenNoteRelocation.planMove(documentFileName: doc, from: tue, to: thu,
      existing: ["\(folder)/2026-11-17_8b_englisch_1.json", "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf"])
    #expect(plan.transfers == [
      PenNoteTransfer(kind: .move, from: "\(folder)/2026-11-17_8b_englisch_1.json", to: "\(folder)/2026-11-19_8b_englisch_1.json"),
      PenNoteTransfer(kind: .move, from: "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf", to: "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-19.pdf"),
    ])
    #expect(plan.regeneratePDFFor.isEmpty)
  }
  @Test("Ohne Notizen: nichts zu tun")
  func moveWithoutNotesIsEmpty() {
    #expect(PenNoteRelocation.planMove(documentFileName: doc, from: tue, to: thu, existing: []).transfers.isEmpty)
  }
  @Test("Ziel hat schon Notizen: zusammenführen, altes PDF weg, Ziel-PDF neu (Entscheidung 8)")
  func moveIntoLessonWithNotesMerges() {
    let plan = PenNoteRelocation.planMove(documentFileName: doc, from: tue, to: thu, existing: [
      "\(folder)/2026-11-17_8b_englisch_1.json", "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf",
      "\(folder)/2026-11-19_8b_englisch_1.json", "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-19.pdf"])
    #expect(plan.transfers.map(\.kind) == [.mergeNotes, .dropDerived])
    #expect(plan.regeneratePDFFor == [thu.storageText])
  }
  @Test("Ausweichname (gleichnamiges Bild) wandert mit seinem Namen")
  func alternateNameMoves() {
    let plan = PenNoteRelocation.planMove(documentFileName: "Tafelbild.png", from: tue, to: thu,
      existing: ["Tafelbild.frontstage-notizen/2026-11-17_8b_englisch_1.png.json"])
    #expect(plan.transfers == [PenNoteTransfer(kind: .move, from: "Tafelbild.frontstage-notizen/2026-11-17_8b_englisch_1.png.json", to: "Tafelbild.frontstage-notizen/2026-11-19_8b_englisch_1.png.json")])
  }
  @Test("Neu verknüpfen: alle Stunden-Dateien und PDFs neben die neue Datei, PDFs mit neuem Namen")
  func relinkMovesAllNotes() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: doc, existingAtOld: [
        "\(folder)/2026-11-17_8b_englisch_1.json", "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf", "\(folder)/.DS_Store"],
      newDocumentFileName: "Vokabeln neu.pdf", existingAtNew: [])
    #expect(Set(plan.transfers) == [
      PenNoteTransfer(kind: .move, from: "\(folder)/2026-11-17_8b_englisch_1.json", to: "Vokabeln neu.frontstage-notizen/2026-11-17_8b_englisch_1.json"),
      PenNoteTransfer(kind: .move, from: "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf", to: "Vokabeln neu – Notizen 8b 2026-11-17.pdf"),
    ])
    #expect(plan.updatesDocumentName == "Vokabeln neu.pdf")
  }
  @Test("Neu verknüpfen in einen Ordner mit Notizen derselben Stunde: zusammenführen, nie überschreiben")
  func relinkMergesExisting() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: doc, existingAtOld: ["\(folder)/2026-11-17_8b_englisch_1.json"],
      newDocumentFileName: "Vokabeln neu.pdf", existingAtNew: ["Vokabeln neu.frontstage-notizen/2026-11-17_8b_englisch_1.json"])
    #expect(plan.transfers.map(\.kind) == [.mergeNotes])
    #expect(plan.regeneratePDFFor == [tue.storageText])
  }
  @Test("Neu verknüpfen auf gleichen Stamm (pdf zu png): keine Übertragung von Datei auf sich selbst")
  func relinkSameStemDoesNotSelfMerge() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Arbeitsblatt.pdf",
      existingAtOld: ["Arbeitsblatt.frontstage-notizen/2026-11-17_8b_englisch_1.json", "Arbeitsblatt – Notizen 8b 2026-11-17.pdf"],
      newDocumentFileName: "Arbeitsblatt.png",
      existingAtNew: ["Arbeitsblatt.frontstage-notizen/2026-11-17_8b_englisch_1.json", "Arbeitsblatt – Notizen 8b 2026-11-17.pdf"])
    #expect(plan.transfers.allSatisfy { $0.from != $0.to })
    #expect(plan.transfers.isEmpty)
  }
  @Test("Schieben auf dieselbe Stunde: keine Selbst-Übertragung")
  func moveToSameLessonIsEmpty() {
    let plan = PenNoteRelocation.planMove(documentFileName: doc, from: tue, to: tue,
      existing: ["\(folder)/2026-11-17_8b_englisch_1.json", "Arbeitsblatt Vokabeln – Notizen 8b 2026-11-17.pdf"])
    #expect(plan.transfers.isEmpty)
  }
  @Test("Neu verknüpfen: Ausweichname bekommt die Endung des neuen Dokuments")
  func relinkAlternateNameFollowsNewExtension() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Tafelbild.png",
      existingAtOld: ["Tafelbild.frontstage-notizen/2026-11-17_8b_englisch_1.png.json"],
      newDocumentFileName: "Tafel.jpg", existingAtNew: [])
    #expect(plan.transfers == [PenNoteTransfer(kind: .move,
      from: "Tafelbild.frontstage-notizen/2026-11-17_8b_englisch_1.png.json",
      to: "Tafel.frontstage-notizen/2026-11-17_8b_englisch_1.jpg.json")])
  }

  // MARK: - Nachbardokument gleichen Namens (K3) und anderer Ordner (K4)

  let blattFolder = "Blatt.frontstage-notizen"
  let blattStandard = "Blatt.frontstage-notizen/2026-11-17_8b_englisch_1.json"
  let blattPNG = "Blatt.frontstage-notizen/2026-11-17_8b_englisch_1.png.json"

  @Test("Neu verknüpfen: Ausweichdatei des gleichnamigen Bilds bleibt liegen")
  func relinkLeavesNeighbourAlternate() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Blatt.pdf",
      existingAtOld: [blattStandard, blattPNG], newDocumentFileName: "Blatt neu.pdf", existingAtNew: [])
    #expect(plan.transfers == [PenNoteTransfer(kind: .move, from: blattStandard,
      to: "Blatt neu.frontstage-notizen/2026-11-17_8b_englisch_1.json")])
  }

  @Test("Neu verknüpfen: Standarddatei des Nachbardokuments bleibt liegen, samt Notiz-PDF")
  func relinkLeavesNeighbourStandard() {
    // `Blatt.png` hat die Standarddatei zuerst belegt; `Blatt.pdf` schreibt unter dem Ausweichnamen.
    let pdfAlternate = "Blatt.frontstage-notizen/2026-11-17_8b_englisch_1.pdf.json"
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Blatt.png",
      existingAtOld: [blattStandard, pdfAlternate, "Blatt – Notizen 8b 2026-11-17.pdf"],
      newDocumentFileName: "Tafel.png", existingAtNew: [], ownedLessonFiles: [])
    #expect(plan.transfers.isEmpty)
  }

  @Test("Neu verknüpfen mit Zugehörigkeit: nur die eigene Standarddatei wandert")
  func relinkMovesOnlyOwnedStandard() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Blatt.pdf",
      existingAtOld: [blattStandard, "Blatt – Notizen 8b 2026-11-17.pdf"],
      newDocumentFileName: "Blatt neu.pdf", existingAtNew: [], ownedLessonFiles: [blattStandard])
    #expect(Set(plan.transfers) == [
      PenNoteTransfer(kind: .move, from: blattStandard, to: "Blatt neu.frontstage-notizen/2026-11-17_8b_englisch_1.json"),
      PenNoteTransfer(kind: .move, from: "Blatt – Notizen 8b 2026-11-17.pdf", to: "Blatt neu – Notizen 8b 2026-11-17.pdf"),
    ])
  }

  @Test("Schieben: Standarddatei des Nachbardokuments bleibt, eigene Ausweichdatei wandert")
  func moveLeavesNeighbourStandard() {
    let pdfAlternate = "Blatt.frontstage-notizen/2026-11-17_8b_englisch_1.pdf.json"
    let plan = PenNoteRelocation.planMove(documentFileName: "Blatt.pdf", from: tue, to: thu,
      existing: [blattStandard, pdfAlternate], ownedLessonFiles: [])
    #expect(plan.transfers == [PenNoteTransfer(kind: .move, from: pdfAlternate,
      to: "Blatt.frontstage-notizen/2026-11-19_8b_englisch_1.pdf.json")])
  }

  @Test("Schieben: Standardname der Zielstunde gehört dem Nachbarn → eigener Ausweichname, kein Mischen")
  func moveAvoidsNeighbourTarget() {
    let neighbourAtTarget = "Blatt.frontstage-notizen/2026-11-19_8b_englisch_1.json"
    let plan = PenNoteRelocation.planMove(documentFileName: "Blatt.pdf", from: tue, to: thu,
      existing: [blattStandard, neighbourAtTarget], ownedLessonFiles: [blattStandard])
    #expect(plan.transfers == [PenNoteTransfer(kind: .move, from: blattStandard,
      to: "Blatt.frontstage-notizen/2026-11-19_8b_englisch_1.pdf.json")])
  }

  @Test("Neu verknüpfen auf gleichnamige Datei in anderem Ordner: alles wird übertragen")
  func relinkSameNameOtherFolderTransfers() {
    let pdf = "Blatt – Notizen 8b 2026-11-17.pdf"
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Blatt.pdf",
      existingAtOld: [blattStandard, pdf], newDocumentFileName: "Blatt.pdf", existingAtNew: [],
      sameDocumentFolder: false)
    #expect(Set(plan.transfers) == [
      PenNoteTransfer(kind: .move, from: blattStandard, to: blattStandard),
      PenNoteTransfer(kind: .move, from: pdf, to: pdf),
    ])
  }

  @Test("Neu verknüpfen auf gleichnamige Datei in anderem Ordner mit Notizen: zusammenführen")
  func relinkSameNameOtherFolderMerges() {
    let plan = PenNoteRelocation.planRelink(oldDocumentFileName: "Blatt.pdf",
      existingAtOld: [blattStandard], newDocumentFileName: "Blatt.pdf", existingAtNew: [blattStandard],
      sameDocumentFolder: false)
    #expect(plan.transfers == [PenNoteTransfer(kind: .mergeNotes, from: blattStandard, to: blattStandard)])
    #expect(plan.regeneratePDFFor == [tue.storageText])
  }
}
