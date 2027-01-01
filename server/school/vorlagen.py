"""Baut die Word-Vorlagen für Schulen (landing/schule/frontstage-vorlagen.docx).

Aufruf im Ordner server/: uv run --no-project --with python-docx python school/vorlagen.py
"""

# Fließtext der Vorlagen: lange Zeilen bleiben lesbarer als zerstückelte Sätze
# ruff: noqa: E501

import datetime
import pathlib

from docx import Document
from docx.enum.text import WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

INK, PETROL = RGBColor(0x0D, 0x23, 0x27), RGBColor(0x0B, 0x3F, 0x49)
doc = Document()
page = doc.sections[0]
page.page_width, page.page_height = Cm(21), Cm(29.7)
page.left_margin = page.right_margin = Cm(2.3)
page.top_margin = page.bottom_margin = Cm(2)
for name, size, before, after in (
    ("Normal", 11, 0, 6),
    ("Title", 24, 0, 8),
    ("Heading 1", 18, 0, 8),
    ("Heading 2", 13, 12, 4),
):
    style = doc.styles[name]
    style.font.name = "Calibri"
    rpr = style.element.get_or_add_rPr()
    fonts = rpr.find(qn("w:rFonts"))
    for key in list(fonts.attrib):
        if "Theme" in key or "theme" in key:
            del fonts.attrib[key]
    for key in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
        fonts.set(qn(key), "Calibri")
    style.font.size, style.font.bold = Pt(size), name != "Normal"
    style.font.color.rgb = INK if name == "Normal" else PETROL
    style.paragraph_format.space_before, style.paragraph_format.space_after = Pt(before), Pt(after)
    style.paragraph_format.keep_with_next = name != "Normal"
border = doc.styles["Title"].element.pPr.find(qn("w:pBdr"))
if border is not None:
    doc.styles["Title"].element.pPr.remove(border)
lang = OxmlElement("w:lang")
lang.set(qn("w:val"), "de-DE")
doc.styles["Normal"].element.get_or_add_rPr().append(lang)
props = doc.core_properties
props.title, props.author, props.language = (
    "Frontstage – Vorlagen für die Freigabe an der Schule",
    "Frontstage",
    "de-DE",
)
props.created = props.modified = datetime.datetime(2027, 1, 1)


def para(text, style=None):
    """Absatz; [eckige Klammern] sind auszufüllen und werden gelb hinterlegt."""
    p = doc.add_paragraph(style=style)
    rest = text
    while "[" in rest:
        before, rest = rest.split("[", 1)
        gap, rest = rest.split("]", 1)
        p.add_run(before)
        p.add_run(f"[{gap}]").font.highlight_color = 7
    p.add_run(rest)
    return p


def table(rows, widths):
    t = doc.add_table(rows=0, cols=len(widths))
    t.style, t.autofit = "Table Grid", False
    for row in rows:
        cells = t.add_row().cells
        for i, (cell, text) in enumerate(zip(cells, row, strict=True)):
            cell.width = Cm(widths[i])
            p = cell.paragraphs[0]
            p.paragraph_format.space_after = Pt(3)
            p.paragraph_format.space_before = Pt(3)
            rest = text
            while "[" in rest:
                before, rest = rest.split("[", 1)
                gap, rest = rest.split("]", 1)
                p.add_run(before)
                p.add_run(f"[{gap}]").font.highlight_color = 7
            p.add_run(rest)
            if i == 0:
                for run in p.runs:
                    run.font.bold = True
        trpr = t.rows[-1]._tr.get_or_add_trPr()
        trpr.append(OxmlElement("w:cantSplit"))
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def new_page():
    doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)


doc.add_paragraph("Frontstage an der Schule freigeben lassen", style="Title")
para(
    "Drei Vorlagen zum Anpassen: ein Anschreiben an die Schulleitung, ein Entwurf für das Verzeichnis der "
    "Verarbeitungstätigkeiten und eine Checkliste. Gelbe Stellen füllst du aus. Dein Bundesland oder deine Schule kann eigene "
    "Formulare vorschreiben, dann gelten diese. Die Vorlagen ersetzen keine rechtliche Prüfung."
)
doc.add_heading("Anschreiben an die Schulleitung", 1)
para("An die Schulleitung der [Name der Schule]")
para("[Ort, Datum]")
para("Nutzung der App „Frontstage“ für meinen Unterricht").runs[0].bold = True
para("Sehr geehrte Schulleitung,")
para(
    "ich möchte die App „Frontstage“ auf [meinem privaten iPad / meinem dienstlichen iPad / meinem Mac] für meinen Unterricht "
    "nutzen und bitte um Ihre Genehmigung. Die App ordnet mein Unterrichtsmaterial meinem Stundenplan zu und zeigt es am Smartboard. "
    "Schülerinnen und Schüler benutzen sie nicht und haben dort kein Konto."
)
para("Ich beantrage:")
para("☐  die Nutzung ohne Klassenliste. Namen von Schülerinnen und Schülern gebe ich nicht ein.")
para(
    "☐  die Nutzung mit Klassenliste für den Sitzplan in den Klassen [Klassen]. Gespeichert werden Anzeigenamen (Vorname und "
    "Anfangsbuchstabe) und der Sitzplatz, keine Noten und keine Bemerkungen. Datenort: [iCloud / OneDrive der Schule / mein OneDrive]."
)
para("Für beide Fälle sage ich zu:")
for text in (
    "Mein Gerät ist durch einen Code geschützt, den nur ich kenne, und wird aktuell gehalten.",
    "Die Verschlüsselung der App ist eingeschaltet.",
    "Klassenlisten lösche ich spätestens [Frist, zum Beispiel am Ende des Schuljahrs].",
    "Einen Verlust des Geräts melde ich der Schule sofort.",
):
    para(text, "List Bullet")
para(
    "Das Datenblatt zur App und einen Entwurf für das Verzeichnis der Verarbeitungstätigkeiten lege ich bei. Bitte beziehen Sie "
    "bei Bedarf die oder den Datenschutzbeauftragten ein."
)
para("Mit freundlichen Grüßen")
para("[Name]")
para("Entscheidung der Schulleitung").runs[0].bold = True
para("☐ genehmigt    ☐ genehmigt ohne Klassenliste    ☐ nicht genehmigt    Auflagen: [Auflagen]")
para("[Datum, Unterschrift]")
new_page()

doc.add_heading("Verzeichnis der Verarbeitungstätigkeiten", 1)
para(
    "Entwurf nach Art. 30 Abs. 1 DSGVO für die Nutzung mit Klassenliste. Verantwortlich ist die Schule; sie prüft und ergänzt ihn."
)
table(
    [
        ("Bezeichnung", "Unterrichtsorganisation und Sitzplan mit der App „Frontstage“"),
        ("Verantwortlich", "[Name und Anschrift der Schule], vertreten durch die Schulleitung"),
        ("Datenschutzbeauftragte Person", "[Name und Kontakt]"),
        ("Zweck", "Planung und Durchführung des eigenen Unterrichts; Sitzplan der unterrichteten Klassen"),
        ("Rechtsgrundlage", "[Rechtsgrundlage nach dem Schulrecht des Landes, von der Schule einzutragen]"),
        ("Betroffene", "Schülerinnen und Schüler der Klassen [Klassen]; die Lehrkraft selbst"),
        (
            "Daten",
            "Schülerinnen und Schüler: Anzeigename (Vorname und Anfangsbuchstabe), Klasse, Sitzplatz, Sitzregeln, wahlweise "
            "Geschlecht. Lehrkraft: Stundenplan, Unterrichtsthemen, wahlweise Arbeitszeit. Keine Noten, keine Angaben zu Verhalten "
            "oder Gesundheit.",
        ),
        (
            "Empfänger",
            "Betreiber des gewählten Datenorts: [Apple iCloud / Microsoft OneDrive]. Der Anbieter der App erhält die Daten "
            "nicht. In der Stunde sieht die Klasse den Sitzplan, wenn die Lehrkraft ihn zeigt.",
        ),
        (
            "Übermittlung in Drittländer",
            "[Nach dem Vertrag mit dem Betreiber des Datenorts eintragen, samt Garantien]",
        ),
        (
            "Vertrag nach Art. 28 DSGVO",
            "[Vertrag der Schule mit dem Betreiber des Datenorts: vorhanden / nicht vorhanden]",
        ),
        (
            "Löschfrist",
            "[Frist der Schule], spätestens nach den Vorgaben des Landes; gelöscht wird mit „Klassenliste löschen“",
        ),
        (
            "Technische und organisatorische Maßnahmen",
            "Gerätecode und automatische Sperre; Verschlüsselung in der App mit AES-256-GCM, Schlüssel nur bei der Lehrkraft; "
            "Wiederherstellungscode getrennt vom Gerät aufbewahrt; Sitzplan am Smartboard erst nach Rückfrage; keine Weitergabe des Geräts "
            "ohne Aufsicht; aktuelle Systemversion; [weitere Maßnahmen der Schule]",
        ),
    ],
    [4.6, 11.8],
)
new_page()

doc.add_heading("Checkliste für die Lehrkraft", 1)
doc.add_heading("Vor dem Antrag", 2)
for text in (
    "Regelung der Schule und des Landes zu privaten Geräten und Apps gelesen",
    "Entschieden: mit oder ohne Klassenliste",
    "Datenblatt und Verzeichnis-Entwurf ausgedruckt oder beigelegt",
):
    para("☐  " + text)
doc.add_heading("Nach der Genehmigung", 2)
for text in (
    "Genehmigten Datenort unter „Einrichten“ gewählt, auf allen Geräten denselben",
    "Frontstage auf allen Geräten aktualisiert",
    "„Einrichten“ › „Daten verschlüsseln …“ ausgeführt, bevor der erste Name eingetragen ist",
    "Wiederherstellungscode gedruckt und getrennt vom Gerät aufbewahrt",
    "Gerätecode und automatische Sperre aktiv, am Mac FileVault eingeschaltet",
    "Auf gemeinsam genutzten Geräten: eigenes Benutzerkonto",
):
    para("☐  " + text)
doc.add_heading("Im Schuljahr", 2)
for text in (
    "Nur Anzeigenamen eintragen, keine Nachnamen",
    "Keine Namen in Themen, Tafelbilder und Notizen schreiben",
    "Smartboard als zweiten Bildschirm verbinden, nicht den ganzen Bildschirm spiegeln",
    "Bilder in Rückmeldungen vor dem Senden auf Namen prüfen",
):
    para("☐  " + text)
doc.add_heading("Am Ende des Schuljahrs", 2)
for text in (
    "Klassenlisten in der App gelöscht, gedruckte Sitzpläne vernichtet",
    "Exportierte Dateien (CSV, PDF) gelöscht",
    "Bei Gerätewechsel: altes Gerät zurückgesetzt",
):
    para("☐  " + text)
para("Stand: Januar 2027, Frontstage 0.1.14. Aktuelle Fassung: frontstage.grathwohl.dev/schule/")
doc.save(pathlib.Path(__file__).parent.parent / "landing" / "schule" / "frontstage-vorlagen.docx")
