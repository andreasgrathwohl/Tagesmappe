# Prüfnotiz — PowerPoint anzeigen (Graph-PDF) und Stiftnotizen als PowerPoint-Freihand zurückschreiben

Stand 2026-12-01, Recherche in Microsoft-Dokumentation, ECMA-376, [MS-PPTX]/[MS-ODRAWXML] und öffentlichen Beispieldateien.
Befunde mit Quelle, keine Entscheidung. Hintergrund: Die App soll eine `.pptx` über eine PDF-Umwandlung von Microsoft Graph
anzeigen, Stiftnotizen (PencilKit) je Folie über die Folien-ID verankern und sie auf Wunsch als PowerPoint-Freihand in die
`.pptx` schreiben (nur Freihand-Teile ergänzen) und mit eTag-Prüfung nach OneDrive zurückladen.

## 1 — PDF-Umwandlung über Graph (`/content?format=pdf`)

Referenz: <https://learn.microsoft.com/en-us/graph/api/driveitem-get-content-format?view=graph-rest-1.0>

- **Routen:** `GET /me/drive/items/{item-id}/content?format=pdf`, `GET /drive/items/{item-id}/content?format=pdf`, dazu
  die Pfadvarianten (`/root:/{pfad}:/content?format=pdf`). Die Route mit `/drives/{drive-id}/…` ist auf der Seite nicht
  aufgeführt, nur im C#-/Go-Beispiel benutzt.
- **Quellformate für `pdf`:** u. a. `ppt`, `pptx`, `pps`, `ppsx`, `odp`, `doc(x)`, `xls(x)`. `pptm`/`potx` fehlen in der
  PDF-Liste (nur bei `jpg`).
- **Berechtigungen:** delegiert `Files.Read` als geringste, `Files.ReadWrite` genügt ebenso — **für Schul-/Arbeitskonten
  und persönliche Microsoft-Konten gleich** ausgewiesen. Ob die Umwandlung im persönlichen OneDrive tatsächlich gleich
  funktioniert, ist durch Microsoft nicht weiter beschrieben; ein Q&A-Beitrag meldet sie für DOCX im persönlichen OneDrive
  als funktionierend: <https://learn.microsoft.com/en-us/answers/questions/2104195/challenges-during-converting-docx-file-to-pdf-on-a>
- **Antwort:** `302 Found` mit `Location` auf eine vorab authentifizierte Download-URL; „nur kurze Zeit gültig (einige
  Minuten)“ und ohne `Authorization`-Header abzurufen. Der Client muss der Umleitung folgen.
- **`If-None-Match`** mit eTag/cTag liefert `304 Not Modified`, wenn sich die Datei nicht geändert hat — passt zum Plan
  „nur neu holen, wenn geändert“.
- **Größengrenze — widersprüchlich:** Die v1.0-Seite (Stand Okt. 2026) sagt wörtlich „The maximum size limit for files to
  use format conversion is 2 MB.“ Die Beta-Seite hat diesen Satz nicht. In Microsoft-Q&A wurde eine 37,8-MB-PPTX von
  einem Microsoft-Moderator erfolgreich umgewandelt
  (<https://learn.microsoft.com/en-us/answers/questions/1818304/timeout-error-converting-pptx-to-pdf-using-graph-a>),
  ein Community-Beitrag führt die 2-MB-Zahl auf HTML→PDF zurück
  (<https://learn.microsoft.com/en-us/answers/questions/1634108/download-a-file-in-another-format-size-limit>). Ob die
  2 MB für PPTX durchgesetzt werden: **nicht belegt**.
- **Latenz und Abbrüche (Erfahrungsberichte, keine Zusagen):** 30-MB-PPTX mit 50 Folien → `General_Timeout` nach ca. 45 s
  (Link oben); 170 Folien / 19,4 MB → HTTP 500 `OfficeConversion_Fatal`, `X-ErrorCode: Service_Timeout`,
  `X-IsRetriable: False` nach ca. 28 s, ab etwa 100 Seiten
  (<https://learn.microsoft.com/en-us/answers/questions/2029392/officeconversion-fatal-error-trying-to-convert-ppt>);
  > 100 MB → `Service_InvalidInput_FileTooBigToConvert`. Eine dokumentierte serverseitige Zeitgrenze gibt es nicht.
- **Leere Zusatzseite:** 2022 gemeldet, PPTX→PDF hängt eine weiße Seite ans Ende; ohne Lösung
  (<https://learn.microsoft.com/en-gb/answers/questions/783711/microsoft-graph-rest-api-converts-pptx-to-jpg-just>).
  Ob das heute noch auftritt: **nicht belegt**.
- **Weitere Ausschlüsse (Q&A, nicht offiziell):** Vertraulichkeitsbezeichnungen mit Exportsperre bzw. verschlüsselte
  Dateien lassen sich nicht umwandeln: <https://learn.microsoft.com/en-us/answers/a/12185492>
- **Ausgeblendete Folien im PDF:** **nicht belegt** — keine Microsoft-Aussage gefunden.
- **Sprechernotizen im PDF:** **nicht belegt** (keine Option dokumentiert; Graph kennt für `pdf` keine weiteren Parameter).
- **Eine Seite je Folie, Seitengröße = Foliengröße:** **nicht belegt**; ein Q&A-Beitrag bestätigt nur „alle Folien
  enthalten“.

## 2 — Wie PowerPoint Freihand in der `.pptx` speichert

### Teil, Inhaltstyp, Beziehung

[MS-ODRAWXML] 2.1.4 „Ink Content Part“: <https://learn.microsoft.com/en-us/openspecs/office_standards/ms-odrawxml/096dacae-0d2c-4861-bc4d-c8e4c6405ad3>

- Inhaltstyp `application/inkml+xml`.
- **Beziehungstyp `http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml`** — es gibt keinen
  eigenen „ink“-Beziehungstyp. Ziel einer expliziten Beziehung von einem Folien-Teil, der ein `contentPart` enthält.
- Teilname: Konvention `/ppt/ink/inkN.xml` (in echten Dateien und bei docx4j:
  <https://github.com/plutext/docx4j/blob/master/docx4j-core/src/main/java/org/docx4j/openpackaging/parts/InkmlPart.java>);
  die Spezifikation schreibt keinen Namen vor.
- `[Content_Types].xml`: In echten Dateien `<Override PartName="/ppt/ink/ink1.xml" ContentType="application/inkml+xml"/>`.
  Da `xml` per `Default` bereits auf `application/xml` steht, ist ein **Override je Teil nötig**. Die Reihenfolge von
  `Default`/`Override` ist laut ECMA-376 Teil 2 §7.2.3 nicht von Belang.
- Rückfallbild (Fallback): ein PNG unter `/ppt/media/`, angebunden mit dem normalen Bild-Beziehungstyp
  (`…/relationships/image`); `png` steht meist schon als `Default`.

Beispiel aus einer öffentlichen, von PowerPoint erzeugten (später neu serialisierten) Datei,
<https://github.com/kylermatheson/byui-product-management/tree/main/pptx-test-unpacked>:

```xml
<!-- ppt/slides/_rels/slide13.xml.rels -->
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml"
              Target="../ink/ink1.xml"/>
```

### Folien-Markup

[MS-PPTX] 2.2.3 „Content Part Extensions“: <https://learn.microsoft.com/en-us/openspecs/office_standards/ms-pptx/a05ae034-990f-4474-8c97-5c70bb0a9862>

- `grpSp` (und damit `spTree`, beide `CT_GroupShape`) wird um ein `mc:AlternateContent` erweitert:
  **Choice `http://schemas.microsoft.com/office/powerpoint/2010/main` → `contentPart`; Fallback → `sp`.**
  PowerPoint selbst schreibt im Fallback jedoch ein `p:pic` (Spezifikationsbeispiel und echte Datei unten).
- `p:contentPart` (ISO/IEC 29500-1 §19.3.1.14, Namespace `p` = `http://schemas.openxmlformats.org/presentationml/2006/main`,
  Attribut `r:id`) erhält die Kinder `p14:nvContentPartPr`, `p14:xfrm`, `p14:extLst` und das Attribut `p14:bwMode`.
- `p14:nvContentPartPr` = `CT_ContentPartNonVisual`: `p14:cNvPr` (Pflicht, `a:CT_NonVisualDrawingProps`, also `id` und
  `name`), `p14:cNvContentPartPr` (optional, Typ `a14:CT_NonVisualInkContentPartProperties`), `p14:nvPr` (Pflicht):
  <https://learn.microsoft.com/en-us/openspecs/office_standards/ms-pptx/bda997a4-aa41-42aa-9c09-512c7e4fc5bc>
- `p14:xfrm` = `a:CT_Transform2D` (`a:off`, `a:ext` in EMU):
  <https://learn.microsoft.com/en-us/openspecs/office_standards/ms-pptx/5ec5c216-2cbb-417a-b7b7-b367b1ec06c2>
- `a14:cNvContentPartPr` hat das Attribut `isComment` mit **Vorgabe `true`** („If true, the ink is a comment; otherwise,
  it is an annotation“): <https://learn.microsoft.com/en-us/openspecs/office_standards/ms-odrawxml/02405edf-8c80-4824-8cee-8b3618dbda13>.
  PowerPoint schreibt das Element in beiden Beispielen leer (`<p14:cNvContentPartPr/>`). Ob das sichtbare Folgen hat:
  **nicht belegt**.

Spezifikationsbeispiel ([MS-ODRAWXML] 3.x „Content Parts and Ink“,
<https://learn.microsoft.com/en-us/openspecs/office_standards/ms-odrawxml/a1a880a0-1d58-4a39-80c8-6f87161671fb>):

```xml
<mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">
  <mc:Choice xmlns:p14="http://schemas.microsoft.com/office/powerpoint/2010/main" Requires="p14">
    <p:contentPart p14:bwMode="auto" r:id="rId2">
      <p14:nvContentPartPr>
        <p14:cNvPr id="8" name="Ink 7"/>
        <p14:cNvContentPartPr/>
        <p14:nvPr/>
      </p14:nvContentPartPr>
      <p14:xfrm>
        <a:off x="1561526" y="971040"/>
        <a:ext cx="3210480" cy="1010160"/>
      </p14:xfrm>
    </p:contentPart>
  </mc:Choice>
  <mc:Fallback>
    <p:pic>
      <p:nvPicPr><p:cNvPr id="8" name="Ink 7"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>
      <p:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>
      <p:spPr>
        <a:xfrm><a:off x="1561526" y="971040"/><a:ext cx="3210480" cy="1010160"/></a:xfrm>
        <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
      </p:spPr>
    </p:pic>
  </mc:Fallback>
</mc:AlternateContent>
```

Beobachtungen aus Spezifikationsbeispiel und echter Datei (Muster, keine Regel):

- `cNvPr id` und `name` sind in Choice und Fallback **gleich** („Ink 7“, „Ink 5“). Die `id` muss sich von allen anderen
  Formen der Folie unterscheiden (ECMA-376: „unique identifier … within the current document“; PowerPoint vergibt sie
  je Folie). Sicherer Weg: höchste vorhandene `id` im `spTree` + 1.
- Die Namespaces `mc` und `p14` werden **lokal** am `mc:AlternateContent` bzw. `mc:Choice` deklariert. Ein
  `mc:Ignorable` auf `p:sld` ist für diesen Block nach MCE nicht nötig (`Requires` steuert die Auswahl); ob PowerPoint es
  trotzdem erwartet: **nicht belegt**.
- Platz im Baum: als Kind von `p:spTree` nach `p:nvGrpSpPr`/`p:grpSpPr`, zwischen den übrigen Formen; Reihenfolge =
  Zeichenreihenfolge. Ans Ende gestellt liegt die Freihand oben.
- In der echten Datei ist das Fallback-Bild um die halbe Strichbreite größer als `p14:xfrm`
  (`off` −8640 EMU, `ext` +17280 EMU bei 0,05 cm Pinsel).
- **Ob PowerPoint (Windows, Mac, iPad, Web) eine Datei ohne `mc:Fallback` ohne Reparaturdialog öffnet: nicht belegt.**
  Nach ISO/IEC 29500-3 §7.5 ist Fallback optional; [MS-PPTX] nennt ihn als Bestandteil, PowerPoint schreibt ihn immer.
  Programme ohne `p14` (z. B. ältere LibreOffice-Versionen) zeigen nur das Fallback-Bild; LibreOffice kann InkML bis heute
  nicht darstellen (<https://bugs.documentfoundation.org/show_bug.cgi?id=148268>,
  <https://bugs.documentfoundation.org/show_bug.cgi?id=148152>).

### Inhalt des Freihand-Teils (InkML-Teilmenge)

[MS-ODRAWXML] 2.1.4 legt fest, was Office aus [W3C InkML](https://www.w3.org/TR/InkML/) liest:

- Wurzel `inkml:ink` im Namespace `http://www.w3.org/2003/InkML`.
- `context` nur als Kind von `definitions`; `inkSource` braucht `xml:id`; `traceFormat` nur unter `inkSource` gilt.
- `channel`: ausgewertete Namen `X`, `Y`, `F` (Druck), `T`, … ; ausgewertete `units`: `dev, in, cm, deg, rad, s, lb, g`
  — **`himetric` und `mm` gehören nicht dazu**.
- `channelProperty`: nur `name="resolution"` wird gelesen.
- `trace`: `contextRef` und `brushRef` sind **Pflicht**; Inhalt nach InkML §3.2.1 (absolute Werte oder die
  Differenzschreibweise mit `'` und `"`, die PowerPoint selbst schreibt).
- **`canvas`, `canvasTransform`, `mapping`, `timestamp`, `traceView` werden ignoriert und nicht gespeichert** — die
  Abbildung auf die Folie läuft also nicht über InkML-Transformationen, sondern über `p14:xfrm`.
- `brushProperty`: `width`/`height` (Dezimalzahl + Längeneinheit, Vorgabe 0,053 cm), `color` (`#RRGGBB`, Vorgabe
  `#000000`), `transparency` (0–255), `tip` (`ellipse`/`rectangle`), `rasterOp` (z. B. `maskPen` für Textmarker),
  `antiAliased`, `fitToCurve`, `ignorePressure`.

Echte PowerPoint-Datei (Kopf von `ppt/ink/ink1.xml`, Quelle wie oben):

```xml
<inkml:ink xmlns:inkml="http://www.w3.org/2003/InkML">
  <inkml:definitions>
    <inkml:context xml:id="ctx0">
      <inkml:inkSource xml:id="inkSrc0">
        <inkml:traceFormat>
          <inkml:channel name="X" type="integer" min="-2.14748E9" max="2.14748E9" units="cm"/>
          <inkml:channel name="Y" type="integer" min="-2.14748E9" max="2.14748E9" units="cm"/>
          <inkml:channel name="F" type="integer" max="32767" units="dev"/>
        </inkml:traceFormat>
        <inkml:channelProperties>
          <inkml:channelProperty channel="X" name="resolution" value="1000" units="1/cm"/>
          <inkml:channelProperty channel="Y" name="resolution" value="1000" units="1/cm"/>
          <inkml:channelProperty channel="F" name="resolution" value="0" units="1/dev"/>
        </inkml:channelProperties>
      </inkml:inkSource>
      <inkml:timestamp xml:id="ts0" timeString="2025-01-16T13:44:22.068"/>
    </inkml:context>
    <inkml:brush xml:id="br0">
      <inkml:brushProperty name="width" value="0.05" units="cm"/>
      <inkml:brushProperty name="height" value="0.05" units="cm"/>
    </inkml:brush>
  </inkml:definitions>
  <inkml:trace contextRef="#ctx0" brushRef="#br0">1 1 24575,'0'0'0</inkml:trace>
</inkml:ink>
```

**Koordinaten — nicht belegt, nur Indizien.** Keine Quelle beschreibt, wie Trace-Werte auf die Folie abgebildet werden.
Die Indizien: (a) Auflösung 1000/cm heißt 1 Einheit = 0,01 mm = 360 EMU; (b) im Spezifikationsbeispiel entspricht die
Begrenzungsbox der Spuren (X 4334…13262, Y 2575…5462 Einheiten) bei 1000 Einheiten/cm ziemlich genau `p14:xfrm/ext`
(8,93 × 2,89 cm gegen 8,92 × 2,81 cm), obwohl dort eine andere `resolution` steht; (c) in der echten Datei hat ein
einzelner Punkt `ext` = 360 EMU = 1 Einheit. Naheliegende Lesart: PowerPoint legt die Begrenzungsbox der Spuren in das
Rechteck `p14:xfrm` (Lage über `off`, Maßstab über `ext`). Eine eigene Schreibweise sollte deshalb Spuren in Einheiten
von 0,01 mm mit `resolution="1000" units="1/cm"` schreiben und `off`/`ext` exakt aus der Begrenzungsbox in EMU
(× 360) setzen, damit Maßstab 1:1 gilt — am Gerät zu prüfen.

## 3 — ZIP/OPC beim Umschreiben der `.pptx`

Quelle: ECMA-376 Teil 2, 5. Ausgabe (Dez. 2021), §7.3 und Anhang B (normativ):
<https://ecma-international.org/publications-and-standards/standards/ecma-376/>

- **Kompression:** „ZIP-based packages shall not use compression algorithms except DEFLATE“ (§7.3.6). Tabelle B.4:
  Methode **0 (stored)** und **8 (deflated)** sind beim Lesen und Schreiben zulässig, alles andere nicht.
  Unveränderte Einträge mit ihren komprimierten Bytes unverändert zu übernehmen und neue/geänderte Einträge
  unkomprimiert (0) oder deflate zu schreiben, verletzt keine Regel; die Spezifikation verbietet das Übernehmen nicht.
- **Konsistenz (B.2):** Local File Header, Data Descriptor und Central-Directory-Eintrag müssen gleiche Werte tragen
  (Ausnahme: Bit 3, dann stehen CRC und Größen im Data Descriptor). Beim Kopieren müssen also Offsets im Central
  Directory neu berechnet, CRC/Größen aber unverändert übernommen werden.
- **Data Descriptor:** erlaubt (B.1, Tabelle B.5 Bit 3); die Signatur `0x08074b50` davor ist optional (B.3).
- **ZIP64:** „used only when needed“ (Tabelle B.1). Erfahrungsbericht (nicht offiziell): Excel verlangt bei ZIP64
  „version needed“ 4.5 im Local Header und repariert sonst (<https://github.com/rzymek/opczip>). Für Unterrichtsdateien
  unter 4 GB ist ZIP64 nicht nötig.
- **Verschlüsselung** und andere Verfahren: verboten. Eintragsnamen: nur ASCII, eindeutig (§7.3.3).
- **`[Content_Types].xml` als erster Eintrag:** In Teil 2 steht **keine** Reihenfolgepflicht (nur der Name, §7.3.7).
  Office schreibt ihn gewöhnlich zuerst; ob ein PowerPoint-Client eine andere Lage beanstandet: **nicht belegt**. Die
  Originalreihenfolge beizubehalten ist der risikoärmste Weg.

## 4 — Folien-ID statt Seitennummer

- `p:sldId/@id` (ECMA-376 Teil 1 §19.2.1.33): „Specifies the slide identifier that is to contain a value that is unique
  throughout the presentation“, Typ `ST_SlideId` (256 … 2147483647). Quelle (Zitat aus ISO/IEC 29500 im Open-XML-SDK):
  <https://learn.microsoft.com/en-us/dotnet/api/documentformat.openxml.presentation.slideid>
- Stabilität: Die VBA-Eigenschaft `Slide.SlideID` „won't change when you add slides to the presentation or rearrange the
  slides“: <https://learn.microsoft.com/en-us/office/vba/api/powerpoint.slide.slideid>. Dass `SlideID` gleich
  `p:sldId/@id` ist, sagt Microsoft nirgends ausdrücklich — **nicht belegt**, aber gängige Beobachtung.
- **Nicht belegt:** Verhalten von PowerPoint für Mac, iPad und Web beim Umsortieren; ob Kopieren/Duplizieren, Einfügen aus
  einer anderen Präsentation oder Co-Authoring IDs neu vergeben (zu erwarten: Duplikat = neue ID). Office.js nennt
  `Slide.id` nur „unique ID of the slide“, ohne Format- oder Stabilitätszusage:
  <https://learn.microsoft.com/en-us/javascript/api/powerpoint/powerpoint.slide>
- Zuordnung PDF-Seite → Folie: Reihenfolge der Folien = Reihenfolge in `p:sldIdLst`. Ausgeblendete Folien tragen
  `p:sld/@show="0"` (Vorgabe `true`, ECMA-376 §19.3.1.38). Ob Graph sie in das PDF aufnimmt, ist **nicht belegt** (s. 1);
  ohne Klärung lässt sich die Zuordnung nur absichern, indem Seitenzahl des PDF mit Anzahl aller bzw. aller sichtbaren
  Folien verglichen wird.

## 5 — Rückladen mit eTag

- Einfacher Upload `PUT …/items/{id}/content` bis 250 MB; ein `If-Match`-Header ist dort **nicht dokumentiert**:
  <https://learn.microsoft.com/en-us/graph/api/driveitem-put-content?view=graph-rest-1.0>
- `createUploadSession` dokumentiert `if-match: {etag}` → `412 Precondition Failed`, wenn die Datei sich geändert hat;
  Fragmente in Vielfachen von 320 KiB, < 60 MiB je Anfrage:
  <https://learn.microsoft.com/en-us/graph/api/driveitem-createuploadsession?view=graph-rest-1.0>

## Folgen für den Bau — am Gerät zu prüfen

1. **Graph-Umwandlung mit echten Unterrichtsdateien** (> 2 MB, 30–80 Folien, Videos/Schriften) in einem Schul-Testkonto
   und einem persönlichen Konto: Erfolg, Dauer, Fehlerbilder (`General_Timeout`, `OfficeConversion_Fatal`). Rückfall
   festlegen, wenn die Umwandlung scheitert.
2. **Ausgeblendete Folien, Sprechernotizen, Zusatzseite, Seitengröße:** eine Testdatei mit einer ausgeblendeten Folie und
   Notizen umwandeln; Seitenzahl und Seitenmaß gegen `sldIdLst` und `p:sldSz` vergleichen.
3. **Geschriebene Freihand öffnen** in PowerPoint für Mac, iPad, Windows und Web: kein Reparaturdialog, Freihand
   sichtbar, auswählbar, mit dem Radierer löschbar, an der richtigen Stelle und in richtiger Größe/Farbe/Breite.
   Jeweils einmal **mit** und **ohne** Fallback-Bild, mit und ohne `mc:Ignorable`.
4. **Koordinatenabbildung** (Begrenzungsbox → `p14:xfrm`) mit einem Testmuster bestätigen: Rechteck an bekannter Stelle,
   diagonale Linie, Punkt; zusätzlich bei 4:3- und 16:9-Foliengröße.
5. **Runde Fahrt:** Datei nach dem Öffnen in PowerPoint speichern lassen und prüfen, dass PowerPoint die Freihand
   übernimmt (nicht verwirft) und alle übrigen Teile unverändert bleiben; ebenso eine von der App zweimal beschriebene
   Folie (zweiter `inkN.xml`, nächste freie `rId`, nächste freie Form-`id`).
6. **Folien-ID-Stabilität** auf Mac, iPad und Web: umsortieren, Folie einfügen, duplizieren, aus anderer Datei einfügen,
   gleichzeitige Bearbeitung — jeweils `sldIdLst` vor und nach vergleichen.
7. **ZIP-Ausgabe:** unveränderte Einträge byte-genau übernommen, neue Einträge stored oder deflate, Reihenfolge der
   Einträge wie im Original, `[Content_Types].xml` an alter Stelle; Gegenprobe mit einer Datei, die PowerPoint mit
   Data Descriptors geschrieben hat.
8. **Konflikt beim Zurückladen:** `412` über `createUploadSession` mit `if-match` provozieren (Datei parallel in
   PowerPoint ändern) und klären, ob der einfache `PUT` ein `If-Match` ebenfalls beachtet (nicht dokumentiert).
