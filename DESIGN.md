---
status: draft
date: 2026-11-20
---

# Frontstage — Gestaltung

**Besitzt:** wie sich das Produkt zeigt und verhält. Farbbedeutungen, Dichte, Zustände,
Interaktionsgrammatik, Wortlaut in der Oberfläche.

**Besitzt nicht:** was das Produkt kann. Steht hier eine Fähigkeit, gehört sie ins PRD.

**Status:** `/design:design-runde` ist der Träger der Beschlüsse. `ready` heißt hier „alle gewollten
Kategorien sind entschieden“ — kein Phasen-Tor, das den Bau aufhält.

## Wie ein Beschluss hier entsteht

Diese Ebene ist beim Anlegen **leer**, und das ist richtig so. Sie füllt sich dadurch, dass jemand
zwischen gerenderten Varianten wählt — an der echten Oberfläche, mit dem Ist-Zustand als Nullpunkt.
Runde 0 (Rahmen: welche Oberfläche ist Referenz) kann vorab laufen; die Runden 1–10 laufen erst, wenn
der erste lauffähige Bildschirm existiert.

- **Solange für eine Kategorie kein Beschluss existiert, wird sie nicht stillschweigend
  mitentschieden.** Eine Aufgabe, die daran stößt, wird nicht angehalten — aber die Lücke wird in einer
  Zeile benannt, statt sie durch eine Einzelentscheidung zu schließen.
- **Alle Kategorien sind offen.** Das ist der ehrliche Ausgangszustand.
- Skizzen im Wiki (`wiki/Ueberblick.md`) sind Veranschaulichung, kein Beschluss.

Rahmen aus den Architekturentscheidungen, der jede Gestaltung bindet (kein Beschluss dieser Ebene):
native Apple-App für iPad und Mac (ADR-0001) — Apples Gestaltungsrichtlinien sind der Bezugsrahmen;
Prüfungen dagegen laufen mit dem projektlokalen Skill `apple-design`.

**Änderungen** laufen per `## Changes`, nicht per Ablösung.

---

### UI-1 — Das App-Icon zeigt die heutige Stunde, die zur großen Fläche wird

- 2027-01-02: UI-46 changed — Zeile für die Tonausgabe, eigene Reihenfolge der Ausschnitte (FR-25.1, FR-25.2, delegiert)
- 2027-01-02: UI-56 new — Links an der Stunde (FR-26.1, delegiert); UI-49: „Material hinzufügen“ ist immer ein Menü
- 2027-01-01: Q-39 ergänzt — Kaufangebot mit drei Angeboten (ADR-0035)
- category: app-icon
- Constrained by: ADR-0001

**Entscheidung:** Das App-Icon ist der Entwurf „Heute“: auf Petrol eine Spalte aus Stundenblöcken;
die aktuelle Stunde leuchtet gelb und geht als ein Balken in eine große gelbe Fläche über – das
Smartboard. Quelle: `design/icon/frontstage-app-icon.svg`, für den eingefärbten Darstellungsmodus
`design/icon/frontstage-app-icon-mono.svg`. Farben: Grund Petrol `#0E4B57`, übrige Stunden Blassgrünblau
`#8FC3C9`, aktive Stunde und Fläche Signalgelb `#FFC94A`. Gewählt von Andreas am 2026-11-13.

**Kontext:** Auswahl zwischen sechs gerenderten Entwürfen aus drei Blickwinkeln (Apples
Icon-Richtlinien, Markenidentität, Formsprache), je groß, auf hellem und dunklem Home-Bildschirm, in
29 pt und eingefärbt (`mockup/logo/index.html`). Das Icon erzählt den Kernablauf des Produkts – die
heutige Stunde antippen, die Klasse sieht das Material groß – statt den Gegenstand Pult abzubilden.
Eine Farbe trägt genau eine Bedeutung: Gelb heißt „jetzt, gezeigt“.

**Verworfen, jeweils mit Vorzug:**
- „Stehpult“ (Pult im Profil, Material in Safran) — erzählt am wörtlichsten „alles liegt bereit“.
- „Übertragung“ (Lichtkegel vom Pult auf eine Fläche) — zeigt das Steuern des Smartboards am direktesten.
- „Pult“ (schräge Pultfläche mit einem Blatt) — warm, ruhig, gegenständlich.
- „Lichtpult“ (P-Form mit leuchtendem Bildschirm) — trug Anfangsbuchstabe und Bedeutung zugleich und war
  in 29 pt am klarsten; Empfehlung im Gespräch.
- „Pultkante“ (Stehpult auf Ocker) — stärkste Silhouette, fällt auf dem Home-Bildschirm am meisten auf.

**Konsequenzen mit Kosten:**
- Kein Bezug zum Wort „Pult“ im Zeichen; Name und Icon müssen sich gegenseitig erklären.
- Abstrakt: ohne Erklärung auch als Flussdiagramm oder Stecker lesbar.
- In 29–40 pt verschmelzen die schmalen Stundenblöcke fast zu Strichen; erkennbar bleibt das Muster
  „Spalte plus großes gelbes Feld“.
- Die Icon-Farben sind **keine** Palette der Oberfläche. Sie binden die Oberfläche nicht; die Kategorie
  Farbe bleibt offen. Übernimmt die Oberfläche später Gelb, dann nur mit derselben Bedeutung
  („jetzt, gezeigt“).
- Für den Bau ist das Icon in Apples Icon-Werkzeug als Ebenen anzulegen (Hintergrund, Stundenblöcke,
  gelbe Form), damit das System Glas-Effekte und den dunklen und eingefärbten Modus erzeugen kann –
  beim ersten Bau zu belegen.

**Revisit if:** Testerinnen erkennen das Icon auf dem Home-Bildschirm nicht als „Pult“ wieder, oder
die Markenprüfung (Q-29) erzwingt einen anderen Namen, zu dem ein gegenständliches Zeichen besser passt.

*Ergänzt 2026-11-13:* Das Produkt heißt jetzt „Frontstage“ (PRD, Q-1). Das Icon bleibt: Die Stunde, die
nach vorn auf die große Fläche tritt, ist genau „front stage“. Der erste Kostenpunkt (kein Bezug zum
Namen) entfällt damit. Revisit if gilt jetzt sinngemäß: Testerinnen erkennen das Icon nicht als
„Frontstage“ wieder.

---

### UI-2 — Referenz ist die Tagesansicht am iPad quer, im Stehen bedient

- category: 0
- Constrained by: ADR-0001

**Entscheidung:** Alle Gestaltungsrunden werden an der Tagesansicht („Heute“) auf einem iPad im Querformat
gerendert, Fenstergröße etwa 1180 × 820 pt (iPad Air 11"). Modus: **Operate** – ein Werkzeug, das bedient wird,
nicht überzeugt. Nutzungsszene: Die Lehrkraft steht vor der Klasse, schaut kurz auf das iPad auf dem Pult oder in
der Hand, tippt einmal und ist wieder bei der Klasse; das Smartboard ist die zweite Fläche. Bestätigt von Andreas
am 2026-11-14.

**Kontext:** Feststellung, keine Auswahl. Heute baut die App auf Reitern auf (Heute, Vorbereiten, Jahresplan,
Einrichten), am iPad als Leiste oder Seitenleiste wählbar (`Frontstage/App/RootView.swift:41`, `.sidebarAdaptable`);
die Tagesansicht ist eine Liste von Stundenzeilen mit Stunde, Klasse · Fach, Aussage, Materialknöpfen und
„Tafel“ (`Frontstage/UI/DayView/DayRowView.swift`), Zeilenhöhe füllt den Schirm, solange alles passt
(`DayViewLayout`). Gerendert wird per **HTML-Nachbau** der echten Oberfläche mit Beispieldaten, weil die App
unter Windows nicht läuft und jeder Simulator-Lauf macOS-Minuten kostet.

**Verworfen, jeweils mit Vorzug:**
- Vorbereiten am Mac als Referenz — dort verbringt man die meiste Zeit, und die Oberfläche ist am dichtesten.
- Klassenbildschirm als Referenz — wirkt nach außen; wird aber kaum bedient, Operate-Entscheidungen ließen sich
  dort nicht prüfen.
- Rendern im Simulator per CI — originalgetreu, aber ein macOS-Lauf je Runde.
- Rendern am eigenen Mac — originalgetreu und ohne CI, aber derzeit nicht verfügbar.

**Konsequenzen mit Kosten:**
- Vorbereiten und Jahresplan erben Beschlüsse, die an der Tagesansicht getroffen wurden; wo der Mac mit Maus und
  hoher Dichte etwas anderes braucht, kann eine spätere Runde das ausdrücklich wieder aufmachen.
- Der HTML-Nachbau zeigt Abstände, Schrift, Farbe und Formen verlässlich (Kategorien 2–7). Bedienkonzept,
  Zustände und Bewegung (1, 8, 9) zeigt er nur angenähert; diese Beschlüsse sind beim ersten Bau am Gerät zu
  bestätigen.

**Revisit if:** Ein Mac steht zum Rendern bereit, oder die Prüfung am Gerät widerspricht einem Beschluss, der am
Nachbau gefallen ist.

---

### UI-3 — Die Tagesansicht ist Liste und Detail: links der Tag, rechts die gewählte Stunde

- category: 1
- Constrained by: UI-2

**Entscheidung:** Die Tagesansicht teilt sich in eine schmale Liste der Stunden des Tages (Stunde, Uhrzeit,
Klasse · Fach, eine Aussagezeile) und einen Detailbereich mit der gewählten Unterrichtsstunde: Thema,
Hinweise, das Material in Reihenfolge als große Ziele, die Tafel und die Aktionen der Stunde. Gewählt von
Andreas am 2026-11-14 an vier gerenderten Varianten (HTML-Nachbau, UI-2).

**Kontext:** Ist-Zustand war eine Liste über die ganze Breite mit Materialknöpfen in jeder Zeile
(`Frontstage/UI/DayView/DayView.swift`, `DayRowView.swift`); Aktionen wie „Entfällt“ und „Weiterreichen“
stecken im Kontextmenü. Vorbereiten und Jahresplan nutzen bereits Liste und Detail (`NavigationSplitView` in
`PreparationView.swift`, `CoursePlanView.swift`) – die Tagesansicht schließt sich dieser Form an.

**Verworfen, jeweils mit Vorzug:**
- A, Ist-Zustand (Liste über die ganze Breite, Material in der Zeile) — der ganze Tag und jedes Material mit
  einem Tipp erreichbar, ohne Auswahlschritt.
- C, Fokus auf „Jetzt“ (laufende Stunde füllt den Schirm, Tag als Leiste) — größte Ziele, kürzester Blick im
  Stehen.
- D, Seitenpanel über der Liste — volle Liste bleibt sichtbar, Detail nur bei Bedarf.

**Konsequenzen mit Kosten:**
- Ein Material einer **anderen** als der gewählten Stunde braucht zwei Tipps (Stunde wählen, Material). Damit der
  Unterricht beim einen Tipp bleibt (FR-5), muss beim Öffnen der Tagesansicht und beim Stundenwechsel die
  laufende oder nächste Unterrichtsstunde automatisch gewählt sein; eine von Hand gewählte Stunde bleibt, bis
  die Lehrkraft wechselt. Das ist Verhalten, im Bau festzulegen und am Gerät zu prüfen.
- Die Liste zeigt je Stunde nur eine Aussagezeile; alle vier Aussagen (keine Stunde, ohne Material, nicht
  verfügbar, Ausfall) müssen dort unterscheidbar bleiben (siehe „Wiederkehrende Fallen“).
- Im Hochformat und in Split View wird die Liste schmal; dort darf sie als einklappbare Seitenleiste
  erscheinen (Systemverhalten von `NavigationSplitView`).
- Größe, Form und Farbe der Ziele im Detailbereich sind **nicht** mitentschieden (Runden 2–8); die Kacheln im
  Nachbau waren nur Platzhalter.
- Beschluss am HTML-Nachbau; beim ersten Bau am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät zeigt sich, dass im Unterricht häufig Material außerhalb der gewählten Stunde geöffnet
wird, oder die automatische Wahl der laufenden Stunde stört beim Vorausschauen.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Die Aussage einer Stunde in der Liste folgt der Rangfolge Ausfall, „Material nicht verfügbar“,
Vertretung, „ohne Material“, Thema. Uhrzeit und Datum prüft die Ansicht sofort beim Erscheinen; ein neuer Kalendertag
führt auch ohne Szenenwechsel zurück auf heute.

---

### UI-4 — Die Tagesansicht ist kompakt: Systemdichte mit festen Zeilen

- category: 2
- Constrained by: UI-2, UI-3

**Entscheidung:** Die Liste der Tagesansicht hat feste Zeilen von 44 pt mit 4 pt Abstand; Abstandsskala 4/8 pt.
Je Zeile oben Klasse · Fach mit Stunde und Uhrzeit rechtsbündig daneben, darunter eine Aussage- oder Themenzeile.
Der Detailbereich (UI-3): 16 pt Rand, 16 pt zwischen Abschnitten, 8 pt zwischen Material-Zielen, Material-Ziele
etwa 120 pt hoch. Auch ein Tag mit 8 Stunden belegt nur etwa die halbe Höhe; die Liste scrollt erst bei sehr
vielen Einträgen oder großer Dynamic-Type-Stufe. Gewählt von Andreas am 2026-11-15 (zunächst A, dann geändert
auf B).

**Kontext:** Drei Varianten derselben Liste-und-Detail-Ansicht, je mit 6 und 8 Stunden gerendert (HTML-Nachbau).
Ist-Zustand im Code: Zeilen teilen sich die Höhe, 44–96 pt, 8 pt Abstand (`Frontstage/UI/DayView/DayViewLayout.swift`).

**Verworfen, jeweils mit Vorzug:**
- Ist-Zustand (Zeilen füllen die Höhe, 96 pt bei 6 und etwa 78 pt bei 8 Stunden, Material-Ziele 200 pt) — der Tag
  füllt immer den Schirm, große Zeilen ohne Scrollen.
- Großzügig (Zeilen 112 pt fest, Skala 16/24/32, Material-Ziele 280 pt) — größte Ziele für die Bedienung im
  Stehen; dafür scrollt die Liste schon bei 6 Stunden.

**Konsequenzen mit Kosten:**
- 44 pt ist Apples Mindestgröße für Tippziele; im Stehen auf Armlänge knapp. Die Stundenwahl in der Liste ist
  dadurch das kleinste Ziel; das Material selbst liegt groß im Detailbereich.
- Unter der Liste bleibt an kurzen Tagen viel freie Fläche; was dort steht (nichts, „Material ohne Stunde“ o. a.),
  ist eine Frage der Zustände (Runde 8).
- `DayViewLayout` (Zeilen füllen die Höhe) wird beim Bau ersetzt: feste Zeilenhöhe, Scrollen als Normalfall.
- Die Schriftskala (Runde 4) muss zwei Zeilen in 44 pt tragen (im Nachbau 15/13 pt); der Zeilenaufbau aus dem
  Nachbau ist dafür nur Platzhalter.
- Beschluss am HTML-Nachbau; beim ersten Bau am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät wird im Stehen die falsche Stunde getroffen, oder zwei Textzeilen passen bei üblicher
Dynamic-Type-Stufe nicht in 44 pt.

*Überholter Wortlaut (2026-11-15, erste Wahl A, am selben Tag geändert):*

> ### UI-4 — Die Zeilen füllen die Höhe: der ganze Tag ohne Scrollen
>
> - category: 2
> - Constrained by: UI-2, UI-3
>
> **Entscheidung:** Die Liste der Tagesansicht bleibt bei der heutigen Dichte: Die Zeilen teilen sich die verfügbare
> Höhe, höchstens 96 pt, mindestens 44 pt, 8 pt Abstand (`Frontstage/UI/DayView/DayViewLayout.swift`); bei 6 Stunden
> 96 pt, bei 8 Stunden etwa 78 pt. Erst wenn selbst 44 pt nicht mehr passen, scrollt die Liste. Für den neuen
> Detailbereich (UI-3) gilt die Skala, die mit dieser Dichte gerendert wurde: 32 pt Rand, 24 pt zwischen
> Abschnitten, 16 pt zwischen Material-Zielen, Material-Ziele etwa 200 pt hoch. Gewählt von Andreas am 2026-11-15.
>
> **Kontext:** Drei Varianten derselben Liste-und-Detail-Ansicht, je mit 6 und 8 Stunden gerendert (HTML-Nachbau).
> Der Nachbau aus Runde 1 hatte 6 statt 8 pt Zeilenabstand; maßgeblich ist der Wert im Code. Die Werte des
> Detailbereichs stammen aus dem Nachbau, weil es ihn im Code noch nicht gibt.
>
> **Verworfen, jeweils mit Vorzug:**
> - Kompakt (Zeilen 44 pt fest, Skala 4/8, Material-Ziele 120 pt) — Systemdichte von iPadOS, auch lange Tage
>   belegen nur die halbe Höhe.
> - Großzügig (Zeilen 112 pt fest, Skala 16/24/32, Material-Ziele 280 pt) — größte Ziele für die Bedienung im
>   Stehen auf Armlänge; dafür scrollt die Liste schon bei 6 Stunden.
>
> **Konsequenzen mit Kosten:**
> - Die Zeilenhöhe ändert sich mit der Zahl der Stunden; ein langer Tag sieht dichter aus als ein kurzer. Die
>   Schriftskala (Runde 4) muss in die kleinste übliche Höhe (etwa 78 pt bei 8 Stunden) passen.
> - Bei großer Dynamic-Type-Stufe oder vielen Stunden fällt die Liste auf Scrollen zurück; der Detailbereich
>   scrollt eigenständig.
> - Beschluss am HTML-Nachbau; beim ersten Bau am Gerät bestätigen (UI-2).
>
> **Revisit if:** Am Gerät sind die Ziele bei 8 Stunden im Stehen zu klein, oder Runde 4 findet keine
> Schriftskala, die in 78 pt drei Zeilen trägt.

---

### UI-5 — Ebenen trennen sich mit Systemmitteln: eine Spaltenlinie, Systemauswahl, getönte Material-Ziele

- category: 3
- Constrained by: UI-2, UI-3, UI-4

**Entscheidung:** Liste und Detailbereich trennt eine Haarlinie (Systemtrenner von `NavigationSplitView`). Die
gewählte Stunde hebt sich durch die Auswahlfläche des Systems ab (`List(selection:)`), Zeilen untereinander und
Abschnitte im Detail nur durch Abstand. Material-Ziele und Aktionen sind getönte Flächen – die Tönung ist eine
System- oder semantische Farbe, nie ein fester Farbwert, damit dunkler Modus und „Kontrast erhöhen“ von selbst
greifen. Keine Schatten auf der Inhaltsebene, kein Liquid Glass auf Zeilen oder Kacheln (Glas nur auf der
Funktionsebene: Tab-Leiste, Werkzeugleiste, Sheets). Gewählt von Andreas am 2026-11-15, nachdem er nach der
Empfehlung der Apple-Richtlinien gefragt hatte.

**Kontext:** Fünf Varianten im kompakten Rahmen (UI-4), je hell und dunkel gerendert (HTML-Nachbau). Gutachten
mit dem Skill `apple-design` (HIG-Seiten liquid-glass, materials, sidebars, split-views, lists-and-tables, color,
dark-mode, layout, accessibility): Glas gehört auf die Funktionsebene, Inhalt nutzt Standard-Materialien und
Systemhintergründe; im dunklen Modus trennt das System über Grund- und erhöhte Farben, nicht über Schatten; die
Auswahl in geteilten Ansichten bleibt in jedem Bereich sichtbar. A entspricht dem, was SwiftUI ohne eigenen Code
liefert.

**Verworfen, jeweils mit Vorzug:**
- Linien überall, umrandete Ziele, Auswahl als Akzentbalken — klarste Struktur, wirkt wie ein Werkzeug; der
  Balken ist aber eine eigene Auswahlform statt der des Systems.
- Flächen (gruppierter Grund, Zeilen als Zellen, Detail als Karte) — ruhig und deutlich in beiden Modi; die
  gruppierten Farben sind für gruppierte Listen gedacht, nicht für Liste und Detail.
- Schatten auf Weiß — plastisch und hell; im dunklen Modus verschwinden die Schatten mitsamt der Auswahl, und
  es entsteht eine zweite Tiefensprache neben Liquid Glass.
- Nur Weißraum — am ruhigsten; die Trefferfläche großer Ziele ist nicht zu sehen, „Kontrast erhöhen“ hat nichts
  zu verstärken.

**Konsequenzen mit Kosten:**
- Kaum eigener Code: Trennung, Auswahl und dunkler Modus kommen vom System. Die Auswahlfarbe folgt dem
  System (grau oder Akzent je nach Fokus) und ist damit nicht frei wählbar.
- Welche System- oder semantische Farbe die Ziele tönt und wie stark, bleibt offen (Runden 5 und 6); Form und
  Radius ebenso (Runde 7).
- Beschluss am HTML-Nachbau; beim ersten Bau am Gerät bestätigen (UI-2), auch mit „Kontrast erhöhen“ und
  „Transparenz reduzieren“.

**Revisit if:** Am Gerät hebt sich im dunklen Modus oder bei „Kontrast erhöhen“ der Detailbereich nicht genug
von der Liste ab, oder die Systemauswahl ist im Stehen nicht auf einen Blick zu sehen.

---

### UI-6 — Hierarchie im Text entsteht nur über die Größe

- category: 4
- Constrained by: UI-2, UI-4, UI-5

**Entscheidung:** Rangfolge im Text zeigt allein die Schriftgröße; alles in normalem Gewicht und in der
Textfarbe, kein Fett, kein Grau als Rangmittel. Gerenderte Skala: Detailtitel 34 pt, Material-Namen 20 pt, Thema
20 pt, Titel in der Liste (Klasse · Fach) 18 pt, Aktionen 15 pt, Stunde, Uhrzeit, Hinweis und Aussagezeilen
13 pt im Detail und 11 pt in der Liste, Dateityp 11 pt. Ausgenommen sind Seitentitel, Tab-Leiste und Werkzeugleiste
(Systemstil). Gewählt von Andreas am 2026-11-15 (Runde 4a; die Schriftfamilie ist offen, Runde 4b).

**Kontext:** Fünf Varianten im kompakten Rahmen (UI-4, UI-5), gesetzt in Inter als Ersatz für SF Pro. Ist-Zustand
im Nachbau: Größe, Gewicht und Grau gemischt (Liste 15/13 pt halbfett/regulär, Detailtitel 28 pt fett); im Code
Systemstile (`.headline`, `.subheadline`, `.title3` in `Frontstage/UI/DayView/DayRowView.swift`).

**Verworfen, jeweils mit Vorzug:**
- Ist-Zustand (gemischt) — vertraut, jede Ebene doppelt markiert.
- Nur Gewicht (fast eine Größe, Titel fett) — ruhige, gleichmäßige Zeilenhöhen, gut für 44 pt.
- Nur Farbe (eine Größe, Abstufung über Grau) — am ruhigsten; im dunklen Modus treten Uhrzeit und Dateityp fast
  ganz zurück.
- Apples Systemtextstile unverändert — wachsen ohne Zutun mit Dynamic Type; füllen die 44-pt-Zeilen aber ohne
  Innenabstand (Widerspruch zu UI-4).

**Konsequenzen mit Kosten:**
- 11 pt ist Apples kleinster Textstil (Caption 2); Uhrzeit und Aussagen in der Liste sind im Stehen auf Armlänge
  knapp lesbar. Die Aussagen (keine Stunde, ohne Material, nicht verfügbar, Ausfall) bleiben über Symbol und Wort
  unterscheidbar, nicht über die Größe.
- Dynamic Type: Jede Größe wird beim Bau an einen Systemstil gekoppelt (`Font.system(size:relativeTo:)` bzw.
  `@ScaledMetric`), damit sie mit „Größerer Text“ mitwächst; bei großen Stufen fällt die Liste auf Scrollen zurück
  (UI-4).
- Ohne Grau und Fett tragen allein die Größensprünge; Material-Namen und Thema (beide 20 pt) stehen gleichrangig.
- Beschluss am Nachbau in Inter; Laufweite und Umbrüche in SF Pro weichen ab – am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät sind die 11-pt-Angaben im Stehen nicht lesbar, oder bei „Größerer Text“ passen die
Listenzeilen nicht mehr.

---

### UI-7 — Die Schrift ist SF Rounded

- category: 4
- Constrained by: UI-6

**Entscheidung:** Die App setzt ihren Inhalt in SF Rounded, der abgerundeten Variante der Systemschrift
(SwiftUI: `.fontDesign(.rounded)` an der Wurzel der Inhaltsansichten). Größen und Hierarchie folgen UI-6. Uhrzeiten
mit Tabellenziffern (`.monospacedDigit()`). Gewählt von Andreas am 2026-11-15 ohne gerenderten Vergleich (Runde 4b).

**Kontext:** Zur Wahl standen SF Pro (Systemstandard), SF Rounded und New York (Serife) für Überschriften. SF
Rounded lässt sich unter Windows nicht rendern; Andreas hat ohne Vergleichsbild entschieden.

**Verworfen, jeweils mit Vorzug:**
- SF Pro — Apples Standard für Werkzeug-Apps, am neutralsten, keine Abweichung vom System.
- New York für Überschriften — eigene, ruhige Stimme in Titeln, Inhalt bleibt in SF Pro.

**Konsequenzen mit Kosten:**
- Freundlicher, weicher Ton; die App hebt sich von reinen Systemlisten ab. Das passt zur Zielgruppe Schule, kann
  aber verspielt wirken.
- Tab-Leiste, Werkzeugleiste, Menüs und Systemdialoge bleiben in SF Pro (Systembestandteile); zwei Schriftformen
  stehen also nebeneinander.
- Bei 11 pt (UI-6) sind die abgerundeten Formen etwas weniger scharf als SF Pro – am Gerät mitprüfen.
- Kein gerenderter Vergleich: Eindruck am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät wirkt die Schrift im Unterricht zu verspielt oder die 11-pt-Angaben werden unscharf.

---

### UI-8 — Die Grundtöne sind warm: Elfenbein hell, Braunschwarz dunkel

- category: 5
- Constrained by: UI-5, UI-6

**Entscheidung:** Alle neutralen Töne sind warm gestimmt.

| Rolle | hell | dunkel |
|---|---|---|
| Hintergrund | `#FBF8F2` (Elfenbein) | `#17130E` (Braunschwarz) |
| Auswahlfläche / zweite Fläche | `#ECE5D8` | `#2F2921` |
| Text | `#1F1A14` | `#F5EFE5` |
| Haarlinie | `rgba(92,72,48,.22)` | `rgba(125,108,86,.55)` |

Gewählt von Andreas am 2026-11-15 aus vier Varianten, je hell und dunkel gerendert (HTML-Nachbau, Schrift M PLUS
Rounded als Ersatz für SF Rounded).

**Kontext:** Ist-Zustand sind die Systemfarben von iOS (Weiß/`#F2F2F7`/`#E5E5EA`, dunkel Schwarz/`#1C1C1E`/`#2C2C2E`).
Gemessene Kontraste: Text auf Hintergrund 16,3:1 hell und 16,2:1 dunkel, Text auf Auswahlfläche 13,8:1 und 12,6:1
(Ziel ≥ 7:1, kleine Angaben ≥ 4,5:1).

**Verworfen, jeweils mit Vorzug:**
- Systemgrau (Ist-Zustand) — passt sich ohne Zutun an hell, dunkel und „Kontrast erhöhen“ an; höchster Kontrast.
- Kühles Blaugrau — sachlich, technisch klar.
- Petrol-getönt — leiser Bezug zum App-Icon (UI-1).

**Konsequenzen mit Kosten:**
- Eigene Farben statt Systemfarben: Beim Bau entsteht je Rolle eine Farbe im Asset-Katalog mit Fassungen für hell,
  dunkel und hohen Kontrast; was das System sonst liefert (Hintergrund, Auswahlfläche, Trenner), wird darauf
  umgestellt. UI-5 gilt in der Struktur weiter (eine Spaltenlinie, Auswahlfläche, keine Schatten), aber in diesen
  Farben statt in Systemgrau. Die Auswahlfläche von `List(selection:)` lässt sich nur über eigene Zeilenhintergründe
  färben; die Systemhervorhebung bei Tastaturfokus am Mac bleibt Akzentfarbe.
- Glas-Leisten (Tab-Leiste, Werkzeugleiste) bleiben Systemmaterial und nehmen den warmen Grund durch ihre
  Transparenz auf; sie werden nicht eingefärbt.
- Halbtransparente Tönungen (Material-Ziele) nehmen den warmen Grund an und wirken leicht grünlich-blau; die
  Tönung wird in Runde 6 mit dem Akzent festgelegt.
- Beschluss am Nachbau; Farbwirkung auf dem iPad-Display (True Tone) am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät wirkt der Grund mit True Tone vergilbt, oder „Kontrast erhöhen“ reicht mit den eigenen
Farben nicht.

*Geändert 2026-11-15:* Mit FR-16 ist der Grundton einstellbar. UI-8 beschreibt den **Standard-Grundton**. Die
verworfenen Varianten werden zu wählbaren Grundtönen mit denselben Rollen:

| Grundton | Hintergrund hell / dunkel | Auswahlfläche hell / dunkel | Text hell / dunkel | Haarlinie hell / dunkel |
|---|---|---|---|---|
| System | Systemfarben (`systemBackground` u. a.) | Systemfarben | Systemfarben | Systemtrenner |
| kühl | `#F7F9FC` / `#0B1120` | `#E2E8F0` / `#1E293B` | `#0F172A` / `#EEF2F7` | `rgba(51,65,85,.20)` / `rgba(71,85,105,.60)` |
| Petrol | `#F6F9F9` / `#061416` | `#DFE9EA` / `#15292C` | `#0C1F23` / `#ECF4F4` | `rgba(14,75,87,.18)` / `rgba(60,100,106,.55)` |

Kosten: vier Farbsätze statt einem, je mit hoher Kontrastfassung; jede Gestaltungsprüfung läuft gegen alle vier.

---

### UI-9 — Standard-Akzent ist Petrol; Kacheln sind deckend getönt

- category: 6
- Constrained by: UI-1, UI-5, UI-8, FR-16.1

**Entscheidung:** Die Standard-Akzentfarbe auf dem warmen Grund ist Petrol: `#0E6B7A` hell, `#5FC2CF` dunkel. Sie gilt
für Material-Ziele (Text, Symbol), Aktionen, gewählten Reiter und Werkzeugleiste. Die Tönung der Material-Ziele
und Aktionen ist **deckend** berechnet, nicht halbtransparent: Akzent zu 14 % (hell) bzw. 22 % (dunkel) über dem
Grund – beim Standard `#DAE4E1` hell und `#273A38` dunkel. Text auf der Tönung erreicht 4,76:1 hell und 5,81:1
dunkel, der Akzent auf dem Grund 5,82:1 und 8,90:1; der Kontrastschutz (FR-16.1) muss den Standard in keinem Modus
korrigieren. Gewählt von Andreas am 2026-11-15 aus vier Varianten, hell und dunkel, mit Signalblatt.

**Signalfarben (fest, nicht wählbar, FR-16.1):** Entfällt Rot `#FF3B30` / `#FF453A`; Material nicht verfügbar
Orange `#FF9500` / `#FF9F0A`; Vertretung ohne eigene Farbe (Textfarbe mit Symbol); „jetzt, gezeigt“ Gelb
`#FFC94A` aus dem Icon (UI-1). Rot und Orange erreichen als kleiner Text auf hellem warmem Grund nur 3,35:1 bzw.
2,07:1 – offen als Q-41. Wo und wie „jetzt, gezeigt“ erscheint, ist nicht entschieden (Runde 8).

**Kontext:** Ist-Zustand war Systemblau `#0088FF`. Gerendert im Rahmen UI-3 bis UI-8 (HTML-Nachbau, M PLUS Rounded
als Ersatz für SF Rounded).

**Verworfen, jeweils mit Vorzug:**
- Systemblau (Ist-Zustand) — vertraut aus allen Apple-Apps; braucht auf warmem Grund in beiden Modi eine Korrektur,
  „Heute“ in der Werkzeugleiste ist hell zu schwach (3,32:1).
- Terrakotta — am wärmsten, passt zum Grund; liegt nah an Rot und Orange, „Ausfall markieren“ stand neben dem roten
  „Entfällt“.
- Waldgrün — deutlich von allen Signalen abgesetzt; hell leicht abzudunkeln.

**Konsequenzen mit Kosten:**
- Icon und Oberfläche teilen jetzt die Farbfamilie Petrol. Das Gelb bleibt der Bedeutung „jetzt, gezeigt“
  vorbehalten.
- Mit FR-16.1 rechnet die App für jeden gewählten Akzent Tönung und Schriftton nach derselben Regel (deckende
  Tönung 14 %/22 %, Helligkeit verschieben bis 4,5:1). Ein Akzent kann damit in einem Modus zwei Töne haben.
- Die Systemhervorhebung bei Tastaturfokus am Mac und Systemsteuerelemente übernehmen den Akzent nur, wenn er als
  `tint` bzw. `AccentColor` gesetzt wird; das ist beim Bau zu prüfen.
- Beschluss am Nachbau; Farbwirkung am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät wirkt Petrol auf dem warmen Grund trüb, oder Lehrkräfte verwechseln getönte Material-Ziele
mit nicht bedienbaren Flächen.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Der Auswahlrahmen im Stundenplan-Raster steht im Akzent des Erscheinungsbilds.

---

### UI-10 — Formen bleiben beim Ist-Zustand: Kacheln 16, Auswahl 10, Knöpfe als Kapsel

- category: 7
- Constrained by: UI-5, UI-9

**Entscheidung:** Material-Ziele haben 16 pt Eckenradius, die Auswahlfläche in der Liste 10 pt, Aktionsknöpfe sind
Kapseln. Keine Rahmen (Linienstärke 0), keine Schatten (UI-5). Ecken sind kontinuierlich (SwiftUI-Standard von
`RoundedRectangle`, `style: .continuous`). Tab-Leiste und Werkzeugleiste bleiben Systemform. Gewählt von Andreas am
2026-11-15 aus vier Varianten, hell und dunkel.

**Kontext:** Der Nachbau seit Runde 1 nutzte diese Radien; im Code gibt es noch keine Material-Kacheln (heute
`.bordered`-Knöpfe in `DayRowView.swift`). Der Nachbau zeigte A mit gewöhnlich runden Ecken, die anderen mit
kontinuierlichen – in der App sind sie kontinuierlich.

**Verworfen, jeweils mit Vorzug:**
- Eckig (Kacheln 6, Auswahl 4, Knöpfe fast rechteckig) — sachlich, werkzeughaft, größte nutzbare Fläche; steht
  gegen die runden Systemleisten und SF Rounded.
- Konzentrisch (Kacheln 24, Auswahl 12) — Apples Ansatz in iOS 26, Radien aus der umgebenden Form; ohne sichtbare
  Container (UI-5) bleibt die Bezugsform gedacht.
- Kapsel (Kacheln 32, alles kapselförmig) — am weichsten, passt am stärksten zu SF Rounded.

**Konsequenzen mit Kosten:**
- Drei Radien für drei Rollen; neue Elemente wählen einen davon statt eines eigenen Werts.
- Beschluss am Nachbau; am Gerät bestätigen (UI-2).

**Revisit if:** Neben den runden Glas-Leisten von iOS 26 wirken die 16-pt-Kacheln am Gerät zu kantig.

---

### UI-11 — Aussagen tragen ihre Signalfarbe nur im Symbol; das Wort steht in Textfarbe

- category: 8
- Constrained by: UI-6, UI-8, UI-9

**Entscheidung:** Jede Aussage einer Unterrichtsstunde ist Symbol plus Wort. Das Wort steht immer in Textfarbe; die
Signalfarbe trägt allein das Symbol, verschoben auf mindestens 3:1 gegen die ungünstigste Fläche (Grund,
Auswahlfläche, Kachel-Tönung):

| Aussage | Symbol hell | Symbol dunkel | Wort |
|---|---|---|---|
| Entfällt (zusätzlich durchgestrichen) | Rot `#ED372D` | Rot `#FF453A` | Textfarbe |
| Material nicht verfügbar | Orange `#B86B00` | Orange `#FF9F0A` | Textfarbe |
| Vertretung | Textfarbe | Textfarbe | Textfarbe |
| Ohne Material | Textfarbe | Textfarbe | Textfarbe |
| Keine Stunde | ohne Symbol, als Titel | ohne Symbol | Textfarbe |

Gemessen: Wort 16,3/13,8/13,3:1 hell und 16,2/12,6/10,5:1 dunkel (Grund/Auswahl/Kachel); Symbole hell ≥ 3,12:1,
dunkel ≥ 3,53:1. Material, das nicht verfügbar ist, bleibt eine antippbare Kachel in Akzent-Tönung; statt des
Dateityps steht darin die Aussage mit orangem Symbol. Im Detail steht unter dem Titel eine Aussagezeile.

Andreas hat die Wahl am 2026-11-15 delegiert („mache es nach best practice!“); entschieden nach Apples Richtlinie,
Information nie allein über Farbe zu tragen, nach WCAG (Text 4,5:1, Grafik 3:1) und nach der Lesbarkeit der
11-pt-Aussagen (UI-6).

**Kontext:** Ist-Zustand war Symbol und Wort in Systemrot/-orange (UI-9); hell 3,35:1 bzw. 2,07:1, dunkel Rot auf
Auswahl und Kachel unter 4,5:1 (Q-41). Vier Varianten an zwei Bildschirmen (2. und 6. Stunde gewählt), hell und
dunkel.

**Verworfen, jeweils mit Vorzug:**
- Systemrot/-orange für Symbol und Wort (Ist-Zustand) — stärkstes Signal, vertraut; als kleiner Text nicht lesbar.
- Symbol und Wort in abgedunkelten Signaltönen (Rot `#BA2B23`, Orange `#915500`, dunkel aufgehellt) — Signal im
  ganzen Ausdruck, überall ≥ 4,5:1; Wort aber nur etwa 4,7:1 statt 13:1, und mehr Farbe in der dichten Liste.
  Nächstbeste Wahl.
- Getönte Plakette — deutlich abgegrenzt; die Pille verschwindet auf der Auswahlfläche (Vertretung 1,01:1) und
  dunkel auf der Kachel.

**Konsequenzen mit Kosten:**
- Das Signal ist leiser: Auf einen Blick fällt nur das farbige Symbol auf. „Entfällt“ trägt zusätzlich die
  Durchstreichung.
- Signalsymbole brauchen je Grundton (FR-16) eine eigene Verschiebung auf 3:1; dieselbe Regel wie beim Akzent.
- SF-Symbole werden einfarbig in der Signalfarbe gesetzt (`foregroundStyle`), der Text getrennt in Textfarbe – nicht
  als ein `Label` mit einer gemeinsamen Farbe.
- Beschluss am Nachbau; am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät wird ein Ausfall oder fehlendes Material im Unterricht übersehen.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Fehler in allen Formularen und „Nicht gesichert“ an der Tafel stehen als Symbol in der Signalfarbe mit
dem Wort in Textfarbe (`InlineErrorLabel`); ebenso „Text zu lang“ mit Warnsymbol.

---

### UI-12 — „Jetzt“ und „Am Smartboard“: zwei gelbe Kapseln auf zwei Objekten

- category: 8
- Constrained by: UI-1, UI-3, UI-6, UI-11

**Entscheidung:** Die laufende Unterrichtsstunde trägt in ihrer Listenzeile eine kleine gelbe Kapsel „Jetzt“ (am
Ende der zweiten Zeile); das Material, das gerade auf dem Zweitbildschirm steht, trägt auf seiner Kachel oben eine
gelbe Kapsel „Am Smartboard“. Kapselfläche Gelb `#FFC94A` (UI-1, Bedeutung „jetzt, gezeigt“), Wort und Symbol in
fester dunkler Farbe `#1F1A14` in **beiden** Modi (etwa 11:1); Gelb nie als große Fläche. VoiceOver: die Zeile
liest „läuft jetzt“ mit, die Kachel meldet „am Smartboard“ als Wert; ein Wechsel des gezeigten Materials wird
angesagt. Andreas hat am 2026-11-15 alle weiteren Gestaltungsentscheidungen delegiert („ich will keine fragen mehr beantworten. mach es wie du es für richtig hälst“); entschieden nach Apples Richtlinien (Gutachten mit dem Skill `apple-design`), ohne gerenderte Vergleichsrunde.

**Kontext:** Die laufende Stunde ist meist automatisch gewählt (UI-3) und kann gerade Material, die Tafel oder
nichts zeigen (FR-6.2, FR-11, FR-11.5) – „jetzt“ (Stunde) und „gezeigt“ (Material) sind zwei Aussagen über zwei
Dinge. Ausnahme zu UI-11 (Wort in Textfarbe, keine Plakette): Gelb ist keine Signalfarbe für einen Mangel, sondern
eine Markierung mit eigenem, festem Wortfarbenpaar.

**Verworfen, jeweils mit Vorzug:**
- Ein gemeinsamer Marker an der Zeile — weniger Elemente; verschweigt, welches Material die Klasse sieht.
- Zeile gelb tönen — am auffälligsten; kollidiert mit der Auswahlfläche der meist gewählten laufenden Stunde.
- Nur ein gelbes Symbol — leise; 1,4:1 gegen den warmen Grund.
- Farbiger Balken am Zeilenanfang — knapp; Farbe als alleiniger Träger.

**Konsequenzen mit Kosten:**
- Neues Wort „Am Smartboard“ in `Localizable.xcstrings`; „Jetzt“ ebenso.
- Gelb erscheint auch bei frei gewähltem Akzent (FR-16.1) unverändert; ein gelber Akzent kollidiert damit (Q-40).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät übersieht die Lehrkraft, welches Material gerade gezeigt wird, oder die Kapsel stört in
der 44-pt-Zeile.

---

### UI-13 — Freie Fläche bleibt leer; Tageszustände als ruhige Aussage im Detailbereich

- category: 8
- Constrained by: UI-3, UI-4, UI-11

**Entscheidung:**
- Unter der kompakten Liste steht nichts, außer es gibt „Material ohne Stunde“ (FR-7) – dann steht dieser Abschnitt
  direkt unter der Liste.
- Tag ohne Unterrichtsstunde, unterrichtsfreier Tag (mit Namen, z. B. „Herbstferien“) und Fehler ohne jeden Stand:
  `ContentUnavailableView` im Detailbereich, je mit eigenem Symbol und Titel; der Fehler mit der Taste „Erneut
  abfragen“.
- Laden und Aktualisieren: Der letzte Stand bleibt sichtbar; ein kleiner Fortschrittsanzeiger in der Statusleiste
  der Quelle (`SourceStatusBar`), nie ein Vollbild-Ladezustand.
- Fehler der Quelle bei vorhandenem Stand: Symbol und Wort in der Statusleiste, kein Dialog.

Andreas hat am 2026-11-15 alle weiteren Gestaltungsentscheidungen delegiert („ich will keine fragen mehr beantworten. mach es wie du es für richtig hälst“); entschieden nach Apples Richtlinien (Gutachten mit dem Skill `apple-design`), ohne gerenderte Vergleichsrunde.

**Kontext:** Die kompakte Dichte (UI-4) lässt an kurzen Tagen viel Fläche frei. Apples Richtlinien: so früh wie
möglich etwas zeigen, Status in die Oberfläche integrieren statt Dialoge, leere Bildschirme mit klarem nächstem
Schritt.

**Verworfen, jeweils mit Vorzug:**
- Tageszusammenfassung in der freien Fläche (Zahl der Stunden, Leistungsnachweise) — nutzt den Platz; ist eine
  daneben gepflegte Zahl und Lärm beim kurzen Blick.
- Nächster Tag als Vorschau darunter — vorausschauend; vermischt zwei Tage in einer Liste.
- Ladezustand als Vollbild — eindeutig; versteckt den letzten gültigen Stand.

**Konsequenzen mit Kosten:**
- An kurzen Tagen wirkt die Liste unten leer; das ist gewollt.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte vermissen am Gerät einen Überblick über den Tag.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* An leeren Tagen (Ferien, keine Stunden, Fehler) stehen am iPad Stand der Quelle und die Zeile
„Material ohne Stunde“ über der Aussage. Ein Ladefehler ohne Daten bietet „Erneut abfragen“.

---

### UI-14 — Bewegung nur, wo sie erklärt: Systemauswahl, kurze Überblendung, nichts blinkt

- category: 9
- Constrained by: UI-3, UI-11, UI-12

**Entscheidung:**
- Auswahlwechsel in der Liste: Systemverhalten, keine eigene Animation.
- Wechsel des Detailbereichs: Überblendung, höchstens etwa 0,2 s (`.smooth`).
- Druck auf Kacheln und Knöpfe: Hervorhebung des Systemstils, kein eigenes Skalieren.
- Material öffnen: System-Vollbilddarstellung; Zoom-Übergang erlaubt, bei „Bewegung reduzieren“ Überblendung.
- Wechsel der gelben Kapseln (UI-12): Überblendung etwa 0,15 s (`.snappy`), am iPad mit leichtem haptischem Tick.
- Nie bewegt: Pulsieren oder Blinken (auch nicht „Jetzt“), Änderung von Zeilenhöhen, automatisches Scrollen,
  während die Lehrkraft die Liste hält, Sekunden- oder Minutentakt der Uhrzeit.
- „Bewegung reduzieren“: Zoom und Skalieren entfallen, Überblendungen bleiben. Keine Bedeutung hängt an Bewegung.

Andreas hat am 2026-11-15 alle weiteren Gestaltungsentscheidungen delegiert („ich will keine fragen mehr beantworten. mach es wie du es für richtig hälst“); entschieden nach Apples Richtlinien (Gutachten mit dem Skill `apple-design`), ohne gerenderte Vergleichsrunde.

**Kontext:** Apples Richtlinien nennen keine Dauern; sie verlangen sparsame Bewegung bei häufigen Handlungen,
Ergänzung durch Haptik und Rücksicht auf „Bewegung reduzieren“. Die Tagesansicht wird im Unterricht oft und
schnell bedient.

**Verworfen, jeweils mit Vorzug:**
- Federnde Übergänge beim Stundenwechsel — lebendig; lenkt beim kurzen Blick ab.
- Pulsierender „Jetzt“-Marker — fällt sofort auf; Blinken verbietet die Barrierefreiheit, und es lenkt die Klasse
  bei Bildschirmspiegelung ab.

**Konsequenzen mit Kosten:**
- Die App wirkt ruhig, fast statisch.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät fühlen sich Wechsel abrupt an.

---

### UI-15 — Sprache: du, Verb zuerst, Systemformate, Dateinamen in der Mitte gekürzt

- category: 10
- Constrained by: UI-6, UI-11

**Entscheidung:**
- Anrede „du“ im Imperativ, wie die vorhandenen Texte („Gib ihn unter Einrichten frei“). Kein „wir“, kein „Ups“,
  keine Schuldzuweisung.
- Fehlertexte: Ursache, Folge, nächster Schritt („Keine Verbindung. Der letzte Stand bleibt erhalten.“).
- Tasten: Verb zuerst, kurz („Erneut abfragen“, „Zuordnen“, „Ausfall markieren“).
- Aussagen an der Stunde als Zustand: „Entfällt“, „Vertretung“, „Ohne Material“, „Material nicht verfügbar“,
  „Keine Stunde“. Im PRD und Glossar bleibt der Begriff „Ausfall“.
- Uhrzeiten und Daten nur über die Systemformate (`Date.FormatStyle`, Intervallstil), damit 12/24 Stunden und
  Sprache des Geräts gelten; Uhrzeiten mit Tabellenziffern. Kein handformatiertes `"%d:%02d"`.
- Lange Dateinamen werden in der Mitte gekürzt (`.truncationMode(.middle)`), Endung bleibt sichtbar; im Detail
  bis zu zwei Zeilen.

Andreas hat am 2026-11-15 alle weiteren Gestaltungsentscheidungen delegiert („ich will keine fragen mehr beantworten. mach es wie du es für richtig hälst“); entschieden nach Apples Richtlinien (Gutachten mit dem Skill `apple-design`), ohne gerenderte Vergleichsrunde.

**Kontext:** Die vorhandenen Texte in `Frontstage/Resources/Localizable.xcstrings` duzen bereits. Die Tagesansicht
formatiert Uhrzeiten heute von Hand (`PeriodHeader` in `Frontstage/UI/DayView/DayRowView.swift`).

**Verworfen, jeweils mit Vorzug:**
- „Sie“ — förmlich, in Schulverwaltung üblich; bricht mit allen vorhandenen Texten.
- Feste Schreibweise „8:45“ von Hand — kompakt; ignoriert die Einstellungen des Geräts.
- Kürzen am Ende — Anfang bleibt lesbar; die Endung (pdf, pptx) geht verloren.

**Konsequenzen mit Kosten:**
- `PeriodHeader` und andere handformatierte Zeiten werden beim Bau umgestellt; die Darstellung kann „08:45“
  lauten (deutsches Systemformat).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Testerinnen empfinden „du“ als unpassend.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Ein Tag ohne Unterricht heißt „Keine Stunden an diesem Tag“ (vorher „Kein Unterricht“). Die
Mac-Texte fordern mit „du“ und Verb auf („Wähle …“) statt im Infinitiv.

---

### UI-16 — Stundenplan-Editor: Raster links, fester Bearbeitungsbereich rechts, kein Blatt

- category: 1
- Constrained by: UI-2, UI-3, FR-1.3

**Entscheidung:** „Einrichten › Stundenplan“ zeigt links das Raster Wochentag × Stunde und rechts dauerhaft einen
Bearbeitungsbereich für das gewählte Feld: Überschrift „Montag, 4. Stunde“ mit Uhrzeit, Klasse und Fach mit
Vorschlägen, Wochentag, Stunde, bei A/B „gilt für“, „Sichern und nächste“, beim Ändern „Auf andere Tage übernehmen“
und „Stunde löschen“. Ein Tipp ins Raster wählt das Feld; „Sichern und nächste“ bewegt die Auswahl sichtbar zum
nächsten freien Feld. Gewählt von Andreas am 2026-11-20 aus vier Varianten (HTML-Nachbau in iPad-Querformatbreite,
gleicher Moment in allen: Mo 4. Stunde wird 9c Deutsch, im Rahmen UI-7 bis UI-10).

**Kontext:** Ist-Zustand war das Raster mit `.bordered`-Knöpfen in einer `List` und ein Blatt je Stunde
(`Frontstage/UI/Setup/TimetableEditorView.swift`, `TimetableEntrySheet.swift`); das Blatt verdeckt das Raster, so dass
man beim Eintragen am Stück nicht sieht, wo man steht. Seit ADR-0016 ist der Editor der einzige Weg zum Stundenplan.

**Verworfen, jeweils mit Vorzug:**
- A, Ist-Zustand (Raster, Eingabe im Blatt) — volle Breite fürs Raster, vertraute Systemform, schon gebaut.
- B, Liste je Tag mit Blatt — Uhrzeit an jeder Stunde, funktioniert auch schmal ohne Umbau.
- C, Raster mit Stundenpalette (Paar wählen, Felder antippen) — am schnellsten bei vielen gleichen Stunden, kaum
  Formular.

**Konsequenzen mit Kosten:**
- Das Raster verliert rund 360 pt Breite; Zellen werden schmaler, lange Fächer werden gekürzt.
- Bei schmaler Breite (iPad hochkant, Split View) ist kein Platz für zwei Spalten. Umsetzung mit dem
  System-Inspector (`.inspector`, iPadOS 17+/macOS 14+): Er zeigt den Bereich bei voller Breite als Spalte und bei
  schmaler Breite von selbst als Blatt – ein Weg, kein zweiter Entwurf.
- `TimetableEntrySheet` wird zum Bereichsinhalt; die Logik (`TimetableEditorViewModel`, FR-1.3) bleibt.
- Ohne Auswahl braucht der Bereich einen ruhigen Zustand (UI-13), etwa „Tippe ein Feld an“; Wortlaut nach UI-15.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät zeigt sich, dass das Raster mit Bereich zu eng wird, oder die Eingabe am Stück trotzdem
langsam bleibt (dann C als Ergänzung prüfen).

### UI-17 — Lösung als zweite Spalte der Anzeige, nur am Tablet

- category: 1
- Constrained by: UI-2, UI-5, UI-13, FR-6.3

**Entscheidung:** Hat das Material eine Lösung, teilt sich die Anzeige: links das Blatt mit Stift, rechts die Lösung nur
lesend, je halbe Breite, getrennt durch die Spaltenlinie des Systems (UI-5); bei schmaler Breite übereinander, Blatt
oben. Die Lösungsspalte trägt eine schlichte Kopfzeile: „Lösung“, „Seite 2 von 3“ mit eigenen Pfeilen, Schalter
„Seiten koppeln“ (`link`) und „Ausblenden“. Ein Knopf „Lösung“ (`sidebar.right`) in der Leiste blendet die Spalte ein und
aus. Die Kachel nennt im Fuß „· mit Lösung“. Bei erkannter Spiegelung zeigt die Spalte statt der Lösung eine ruhige
Aussage (UI-13) mit „Trotzdem zeigen“. Nach best practice entschieden, von Andreas delegiert (2026-11-22).

**Kontext:** Ist-Zustand: Die Anzeige (`Frontstage/Viewer/ViewerView.swift`) zeigt ein Dokument über die volle Breite,
darunter die Smartboard-Leiste. Apples HIG zu Split Views: Nebeneinander, wenn beide Inhalte gleichzeitig gebraucht
werden; die Lehrkraft vergleicht Blatt und Lösung Zeile für Zeile, daher gleiche Breite statt schmaler Seitenleiste.

**Verworfen, jeweils mit Vorzug:**
- Lösung als Inspector (schmale Spalte rechts, `.inspector`) — Systembaustein, bei schmaler Breite von selbst ein Blatt;
  aber zu schmal, um eine A4-Seite lesbar zu zeigen, und als Blatt verdeckt er das Blatt.
- Lösung als schwebendes Bild-im-Bild über dem Blatt — spart Platz; verdeckt aber Teile des Blatts, auf die man schreibt.
- Umschalten zwischen Blatt und Lösung (Segment) — volle Größe für beide; aber nie gleichzeitig, und genau das ist der Wunsch.

**Konsequenzen mit Kosten:**
- Das Blatt hat am Tablet nur halbe Breite, solange die Lösung offen ist; Schreiben wird kleiner. Abhilfe: ausblenden.
- Hochkant werden beide Seiten klein; übereinander ist dort trotzdem besser lesbar als nebeneinander.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Am Gerät zeigt sich, dass halbe Breite zum Schreiben nicht reicht (dann verschiebbare Trennlinie oder
schmalere Lösung prüfen).

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Die Erkennung der Spiegelung und „Trotzdem zeigen“ gibt es auch am Mac, für Lösung und
Sprechernotizen. Ob die Anforderung das Einblenden vorsieht, ist offen (Q-73 im PRD).

---

### UI-18 — Arbeitszeit: Uhr oben, Auswertung darunter, ein Zeitraum für alles

- category: 1
- Constrained by: UI-4, UI-5, UI-6, UI-11, UI-13, UI-15, FR-20

**Entscheidung:** Der Bereich „Arbeitszeit“ ist eine einzige, scrollende Seite. Oben die **Uhr-Karte** (deckend getönt
wie eine Kachel, UI-9/UI-10): ohne laufende Erfassung die Tätigkeiten als Kapselknöpfe „<Tätigkeit>“ mit
Startsymbol (`play.fill`); mit laufender Erfassung Tätigkeit, Klasse, „seit 14:05“ und die Dauer groß in
Monospace-Ziffern (`.monospacedDigit()`), daneben „Stoppen“ (`stop.fill`, gefüllte Kapsel) und darunter „Wechseln
zu …“ als Menü. Darunter ein **Zeitraum-Umschalter** (Segment Woche · Monat · Schuljahr) mit Vor/Zurück und dem
Zeitraum als Text („KW 48 · 23.–29.11.“); alle Abschnitte darunter folgen ihm. **Kennzahlen** als vier gleich breite
Kacheln (am iPad quer in einer Reihe, schmal 2 × 2), Zahl groß, Bezeichnung klein (UI-6). Dann Abschnitte mit
Überschrift: **Verlauf**, **Wofür**, **Wann**, **Für wen**, **Auffällig**. Leiste: „Nachtragen“ (`plus`), „Einträge“
(`list.bullet`), „Teilen“ (`square.and.arrow.up`), Einstellungen (`gearshape`), Hilfe. Tätigkeiten tragen je eine
feste Farbe aus einer kategorialen Palette (ermittelt nach `dataviz`), immer zusammen mit dem Wort; Unterricht aus
dem Stundenplan trägt den Akzent. Leere Abschnitte sagen, warum sie leer sind (UI-13: „Diese Woche noch nichts
erfasst“). Nach best practice entschieden, von Andreas delegiert (2026-11-30).

**Kontext:** Neue Oberfläche, Modus Operate wie die Referenz (UI-2). Apples HIG zu Charts: wenige, klar betitelte
Diagramme mit Achsenbeschriftung und Audio-Graph/VoiceOver-Beschreibung; Swift Charts liefert das. Die Uhr gehört
nach oben, weil sie die häufigste Handlung ist (mehrmals täglich), die Auswertung die seltenere.

**Verworfen, jeweils mit Vorzug:**
- Zwei Seiten „Erfassen“ und „Auswertung“ (Segment oben) — jede Seite ruhiger; aber die Uhr verschwindet beim Lesen
  der Auswertung, und die laufende Dauer ist genau das, was man dabei sehen will.
- Liste und Detail wie die Tagesansicht (UI-3) — vertraut; aber eine Auswertung hat keine Einzelobjekte zum Auswählen.
- Uhr als schwebende Leiste über allen Bereichen — immer sichtbar; aber neue Bedienform in jeder Ansicht und am
  Zweitbildschirm-Kontext heikel (FR-6.2). Als Widget/Live-Aktivität [Later] (FR-20.7) besser aufgehoben.

**Konsequenzen mit Kosten:**
- Lange Seite; am Mac und iPad quer stehen Verlauf und Wofür nebeneinander, um die Höhe zu halbieren.
- Zehn Tätigkeitsfarben sind an der Grenze dessen, was sich unterscheiden lässt; deshalb stets mit Wort und in fester
  Reihenfolge, nie Farbe allein (Wiederkehrende Fallen).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Die Uhr wird vor allem aus anderen Bereichen heraus gebraucht (dann FR-20.7 vorziehen) oder die
Seite wird am iPad hochkant unübersichtlich.

*Geändert 2026-12-30 (ADR-0027, delegiert):* Neben „Wechseln zu“ steht „Ändern …“, randlos in derselben Schrift; reicht die
Breite nicht, untereinander. Es öffnet das Blatt zum Ändern eines Eintrags, ohne Ende. Verworfen: Beginn direkt in der Karte
verstellen (schneller, aber ein versehentlicher Tipp verfälscht die Zeit); nur über „Einträge“ (nichts Neues, aber zwei
Schritte weiter weg und dort nicht erwartet).

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Die Ansicht lädt bei Tageswechsel und Rückkehr neu; wer die laufende Periode sah, sieht die neue.
In der Liste sind die Tagessummen über Mitternacht aufgeteilt wie in der Auswertung; die Zeile bleibt am Starttag, der
Folgetag kann eine Summe ohne Zeile haben. Die Soll-Linie rechnet wie die Kacheln. „Wann“ beginnt früher, wenn vor
6 Uhr gearbeitet wurde.

*Geändert 2026-12-29 (nach den ersten echten Bildern vom iPhone, delegiert):* „Verlauf“ zeigt in der Woche immer sieben
Tage mit dem Wochentag unter der Säule; vorher füllten zwei erfasste Tage die Breite, beschriftet mit „00 Uhr“ und „12
Uhr“. „Wann“ füllt seine Zellen wieder, statt haarfeine Striche zu zeigen, und beschriftet jede zweite Stunde. Kacheln
nebeneinander sind gleich hoch. Am iPhone stehen die Zahlen der Kacheln eine Stufe kleiner und einzeilig (20 statt
34 pt), die Pfeile des Zeitraums fest am Rand. Kosten: Die Zahlen sind am iPhone weniger plakativ als am iPad.

---

### UI-19 — Arbeitszeit außerhalb der App: Widget, Live-Aktivität, Menüleiste

- category: 1
- Constrained by: UI-6, UI-11, UI-15, UI-18, FR-20.7, FR-20.8, FR-20.9

**Entscheidung:** Widget und Live-Aktivität folgen dem Systemaussehen von WidgetKit (Hintergrund `containerBackground`
in der Grundfläche, Akzent für Knöpfe), nicht der Kachel aus UI-9. Die laufende Dauer steht groß in Monospace-Ziffern,
darüber die Tätigkeit mit ihrem Symbol, darunter „seit 14:05“ bzw. die Klasse; der Knopf „Stoppen“ (`stop.fill`) ist eine
gefüllte Kapsel im Akzent. Ohne laufende Erfassung zeigt das Widget „Heute“ mit Dauer und Schnellstart-Knöpfe mit Symbol
und kurzem Namen. Die Menüleisten-Uhr am Mac zeigt `clock` und bei laufender Erfassung die Dauer daneben, ihr Menü ist
ein Systemmenü. Löschen zeigt unten einen schmalen Hinweis „Eintrag gelöscht“ mit „Rückgängig“ (6 s), wie im System
üblich. Nach best practice entschieden, von Andreas delegiert (2026-11-30).

**Kontext:** HIG zu Widgets: auf einen Blick erfassbar, wenige Knöpfe, keine Mini-App; Live-Aktivitäten: nur das, was
sich gerade ändert. Systemaussehen, weil Widgets neben fremden Widgets stehen und eingefärbt (getönt, klar) dargestellt
werden können.

**Verworfen, jeweils mit Vorzug:**
- Kachel-Aussehen aus der App (warmer Grund, getönte Fläche) — wiedererkennbar; aber bricht im getönten und klaren
  Darstellungsstil des Systems.
- Diagramme im Widget — viel Information; aber auf einen Blick nicht lesbar.
- Rückfrage vor dem Löschen (Teilplan 15) — sicher; aber HIG bevorzugt Rückgängig für umkehrbare Aktionen.

**Konsequenzen mit Kosten:**
- Widget sieht nicht wie die App aus; Wiedererkennung über Symbol und Akzent.
- Am Gerät bestätigen (Widget-Größen, Sperrbildschirm des iPads).
- Akzent der Widgets ist der Systemakzent: Die Erweiterung hat keinen Asset-Katalog und keine Akzentfarbe, Petrol
  erscheint dort nicht. Bewusst, nicht Drift.
- Im getönten und klaren Stil ist die Stoppen-Kapsel eine durchscheinende Akzentfläche mit Schrift in der
  Primärfarbe; nur im vollen Farbstil gefüllt mit weißer Schrift (sonst ginge die Beschriftung in der Fläche unter).
- Kapseln etwa 36 pt hoch; im mittleren Widget bis zu vier Schnellstarts in zwei Reihen, die Woche nur ohne laufende
  Erfassung; Dauer im Widget in `.title2`. Knöpfe zeigen Kurznamen der Tätigkeiten („Konferenz“, „Gespräche“), die
  Bedienungshilfen sagen das Verb („Korrektur starten“, „Stoppen: Korrektur“).
- Am Mac hat das kleine Widget keine Knöpfe: Läuft eine Erfassung, stoppt ein Tipp auf die ganze Fläche, sonst öffnet
  er den Bereich (ADR-0018). Kosten: ein versehentlicher Tipp stoppt; Rückgängig gibt es dafür nicht.
- Hat die Lehrkraft die Live-Aktivität weggewischt, kommt sie für diese Erfassung nicht wieder; erst die nächste
  Erfassung zeigt wieder eine.

**Ergänzt 2026-12-30 (delegiert, FR-20.14):** Startet ein anderes Gerät, kann die Live-Aktivität hier nicht von selbst beginnen. Dafür
gibt es eine Mitteilung ohne Ton, ohne Klasse und ohne Tätigkeit, einzuschalten in den Einstellungen der Arbeitszeit. Vorgabe aus, weil
sie eine Erlaubnis des Systems braucht und die Lehrkraft den Start meist gerade selbst ausgelöst hat. Kosten: Wer den Schalter nicht
kennt, vermisst die Anzeige weiter; die Hilfe nennt ihn.

**Revisit if:** Die Schnellstart-Knöpfe sind auf dem kleinen Widget zu eng.

---

### UI-20 — Präsentation in der Anzeige: wie ein PDF, dazu „Notizen“ und ein ruhiger Stand-Hinweis

- category: 1
- Constrained by: UI-13, UI-15, UI-17, FR-6.4 bis FR-6.7

**Entscheidung:** Eine Präsentation sieht in der Anzeige aus wie ein PDF (gleiche Leiste, Stift, Smartboard-Leiste).
Neu in der Leiste: ein Menü „Notizen“ (`pencil.and.scribble`) mit „Diese Folie in die Präsentation übernehmen“, „Alle
Folien übernehmen“ und „Sprechernotizen zeigen“; ein Knopf „Sprechernotizen“ (`note.text`) blendet die Spalte ein, die
wie die Lösungsspalte (UI-17) neben der Folie steht. Ist die gezeigte Fassung nicht die neueste, steht oben eine
schmale, ruhige Zeile „Stand von 14:05 – neuere Fassung nicht geladen“ (UI-13), keine Warnfarbe. Lädt eine Fassung,
zeigt die Fläche einen Fortschritt mit „In PowerPoint öffnen“. Übernehmen fragt einmal mit einem Satz nach
(dauerhaft, jede Klasse sieht es) und meldet danach „Übernommen“. Die Kachel nennt im Fuß „Präsentation · in der App“.
Nach best practice entschieden, von Andreas delegiert (2026-12-01).

**Kontext:** HIG: dauerhafte, für andere sichtbare Änderungen kurz bestätigen lassen (anders als umkehrbares Löschen,
UI-19); Zustand nicht allein über Farbe. Die Lösungsspalte hat sich als Muster für „nur für die Lehrkraft“ bewährt.

**Verworfen, jeweils mit Vorzug:**
- Eigene Präsentationsansicht mit Folienleiste links (wie PowerPoint) — vertraut; aber zweites Bedienmuster neben der
  Anzeige, und am Smartboard gleicht sie ohnehin der Anzeige.
- Sprechernotizen unter der Folie — mehr Platz für die Folie in der Breite; aber verdeckt am iPad quer Inhalt und weicht
  von der Lösungsspalte ab.
- Übernehmen ohne Rückfrage — schneller; aber dauerhaft und für alle Klassen sichtbar, also keine umkehrbare Handlung.

**Konsequenzen mit Kosten:**
- Mit eingeblendeten Sprechernotizen ist die Folie am Tablet kleiner (wie bei der Lösung).
- Am Gerät bestätigen (UI-2).
- Geändert 2026-12-12: Die Bestätigung des Übernehmens hat einen zweiten Absatz „Ist die Präsentation am Mac oder an
  einem anderen Gerät in PowerPoint geöffnet, schließe sie dort zuerst. Sonst legt PowerPoint womöglich eine Kopie
  an.“ Er steht jedes Mal da, weil die App eine offene Sitzung nicht erkennen kann (FR-6.6, RISK-14). Kosten: Ein Satz,
  der immer dasteht, wird mit der Zeit überlesen. Verworfen: eine schärfere Warnung nur bei jungem Änderungszeitpunkt
  mit „Trotzdem übernehmen“ (gezielter, aber eine Vermutung als Warnstufe) und eine Sperre nach Änderungszeitpunkt.
  Entscheidung von Andreas.
- Geändert 2026-12-29 (ADR-0026): Beim ersten „Fertig“ nach neuen Strichen fragt eine Meldung einmal „Striche immer
  direkt speichern?“ mit „Direkt speichern“ und „Nur in der Stunde lassen“. Danach speichert die App ohne Rückfrage;
  auch „Übernehmen“ fragt dann nicht mehr. Der Schalter steht im Menü „Notizen“ und unter Einrichten › Ablage. „Heute“
  zeigt unten eine ruhige Zeile: „Speichere …“, „gespeichert“ (verschwindet nach vier Sekunden) oder warum es wartet; fehlt
  die Erlaubnis, steht „Erlauben“ daneben und die Zeile bleibt. Solange Striche warten, sagt die Kachel „Striche noch
  nicht in PowerPoint“. Kosten: Die Warnung vor der am Mac offenen Datei steht nur noch in der einen Frage. Delegiert.

**Revisit if:** Lehrkräfte wollen Folien in der App umsortieren oder bearbeiten (dann PowerPoint für das Web prüfen).

---

### UI-21 — Notenschlüssel als Blatt: Eingaben oben, Tabelle darunter, Notenspiegel eingeklappt

- category: 1
- Constrained by: UI-4, UI-6, UI-13, UI-15, FR-21

**Entscheidung:** Der Notenschlüssel öffnet als Blatt vom Leistungsnachweis aus, im Aufbau des vorhandenen
Planwochen-Blatts (`PlanWeekSheet`: `Form`, Systemelemente, „Fertig“ oben rechts, gespeichert beim Schließen).
Oben die Eingaben: Höchstpunktzahl, Punkteschritt (Segment 1 · 0,5 · 0,25), Schema (Menü), bei „Bestehensgrenze“ die
Grenze in Prozent, bei „Eigene Grenzen“ fünf Felder, und das Notenformat (Menü: ganze Noten, Tendenzen,
Zwischennoten, Kommanoten). Darunter die **Schlüsseltabelle**: eine Zeile je Notenstufe, links die Note, rechts der
Punktbereich („ab 37 Punkten“), Größe nach UI-6, Ziffern in Monospace. Dann das Feld „Punkte → Note“ (ein Zahlenfeld,
ein Ergebnis) und zuletzt der **Notenspiegel** als eingeklappter Abschnitt „Notenspiegel (wird nicht gespeichert)“:
je Note eine Zeile mit Schrittgeber, darunter Anzahl, Durchschnitt und Anteil der Noten 5 und 6. „Teilen“
(`square.and.arrow.up`) gibt nur die Schlüsseltabelle als Text weiter. Wortlaut nach UI-15, Texte mit Präfix
`grading.`. Ein leerer Schlüssel sagt, was fehlt („Trage die Höchstpunktzahl ein“, UI-13). Nach best practice
entschieden, von Andreas delegiert (2026-12-08); am Gerät bestätigen.

**Kontext:** Ist-Zustand ist das Planwochen-Blatt (`PlanWeekSheet`) mit Systemmitteln; Gestaltung dort offen. Ein
Schlüssel wird einmal je Leistungsnachweis angelegt und selten angesehen, ein Notenspiegel nach jeder Arbeit kurz
gebraucht, aber nie aufbewahrt: Das spricht für ein Blatt, nicht für eine eigene Seite. Der Hinweis „wird nicht
gespeichert“ steht an der Überschrift, damit niemand Ergebnisse dort erwartet (FR-21.4).

**Verworfen, jeweils mit Vorzug:**
- Eigene Seite im Jahresplan — mehr Platz für die Tabelle; aber ein zusätzlicher Bereich in der Navigation für eine
  Einstellung, die zu einem Leistungsnachweis gehört, und ein Weg mehr zurück zur Planwoche.
- Inspector neben dem Jahresplan (rechte Spalte) — Plan und Schlüssel gleichzeitig sichtbar; aber neues Bedienmuster
  neben den Blättern des Jahresplans, am iPad hochkant ohne Platz.
- Notenspiegel dauerhaft ausgeklappt — schneller erreichbar; aber die Eingabe von Zahlen je Note zieht den Blick von
  der Tabelle weg, die der eigentliche Zweck des Blatts ist.

**Konsequenzen mit Kosten:**
- Das Blatt wird lang; die Tabelle steht deshalb vor dem Notenspiegel und das Feld „Punkte → Note“ dazwischen.
- Der Notenspiegel ist beim Schließen weg und beim Öffnen leer; wer ihn später braucht, tippt ihn neu ein
  (FR-21.4).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte öffnen das Blatt fast nur für den Notenspiegel (dann ein eigener Einstieg) oder die Tabelle
mit Kommanoten wird am iPad hochkant zu lang.

**Umsetzung (2026-12-12, nach Abschlussprüfung und HIG-Gutachten `apple-design`; der Wortlaut oben bleibt stehen):**
- Die Tabelle zeigt rechts den **Punktbereich** („32,5 – 36,5“, eine Stufe aus einem Punktwert nur „36,5“, eine leere
  Stufe „–“) statt „ab 37 Punkten“: Bei Tendenzen und Kommanoten ist erst mit beiden Grenzen eindeutig, welche Punkte
  wohin gehören. Der geteilte Text bleibt bei „ab …“ („2: ab 32,5 Punkten“, Einzahl „ab 1 Punkt“); die schlechteste
  Note steht dort als „ab 0 Punkten“ – wahr und gleich gebaut wie die übrigen Zeilen, deshalb belassen.
- Der Hinweis „Wird nicht gespeichert.“ steht als **Fußzeile** unter dem eingeklappten Notenspiegel statt in dessen
  Überschrift; er ist auch eingeklappt sichtbar.
- Am Leistungsnachweis gibt es links **„Abbrechen“** (verwirft die Eingaben), rechts „Fertig“ (bei ungültiger Eingabe
  deaktiviert). Wegwischen speichert wie bisher einen geänderten, gültigen Schlüssel; bei geänderter, ungültiger
  Eingabe ist es gesperrt, damit nichts still verloren geht.
- **„Schlüssel entfernen“** steht nicht in der Leiste, sondern als eigener Abschnitt am Formularende (destruktiv) und
  fragt nach („Notenschlüssel entfernen?“, mit der Folge).
- Als Rechner aus dem Jahresplan heißt das Blatt **„Notenschlüssel-Rechner“** wie der Leistenknopf, und der Knopf heißt
  „Schließen“ statt „Fertig“, weil nichts gespeichert wird.
- Punkteschritt als Segment, bei Bedienungshilfen-Schriftgrößen als Menü; am Mac öffnet das Blatt in 480 × 640 pt.
- VoiceOver liest je Tabellenzeile einen Satz („Note 2, 32,5 bis 36,5 Punkte“), Felder mit Einheit, im Notenspiegel
  „Note 2“ mit dem Wert „5 Arbeiten“.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Einen Leistungsnachweis zu entfernen fragt nach; solange das Blatt offen ist, behalten die Zeilen
ihre Plätze.

### UI-22 — Zeitraster: Beginn verschiebt die Stunde, Ende ändert die Dauer, Nachbarn weichen aus

- category: bedienverhalten
- Constrained by: FR-1.2

**Entscheidung:** Im Zeitraster (Einrichten) verschiebt ein neuer **Beginn** die ganze Stunde, die Dauer bleibt.
Ein neues **Ende** macht die Stunde länger oder kürzer. Liegt das neue Ende nicht nach dem Beginn, verschiebt es die
Stunde ebenfalls, wieder mit gleicher Dauer. Überschneidet sich die Stunde danach mit einer Nachbarin, rückt die
Nachbarin so weit wie nötig, und dahinter alle weiteren, soweit sie dann ebenfalls überlappen. Eine Pause schrumpft
dabei zuerst. Abgelehnt wird nur, was über den Tag hinausginge (vor 0:00 oder nach 24:00); dann bleibt alles, wie es
war, mit einem Hinweis. Wunsch von Andreas (2026-12-12: „muss ich immer erst das Ende vorspulen und dann Beginn
setzen“), die Umsetzung ist delegiert.

**Kontext:** Ist-Zustand: Beginn und Ende sind zwei unabhängige Zeitwähler. Ein Beginn hinter dem Ende oder eine
Überschneidung wurde mit einem Hinweis abgelehnt. Wer eine Stunde nach hinten legen wollte, musste deshalb erst das
Ende verschieben und dann den Beginn, und bei der Nachbarstunde von vorn anfangen.

**Verworfen, jeweils mit Vorzug:**
- Beginn und Dauer statt Beginn und Ende: entspricht der Logik „45 Minuten“, aber Stundenpläne und Schulen nennen
  Uhrzeiten. Das Ende müsste man ausrechnen.
- Weiter ablehnen, aber die Grenzen des Zeitwählers einschränken (Beginn nur bis zum Ende): Es entsteht kein
  ungültiger Zustand, das Vorspulen bleibt aber nötig, nur ohne Hinweis.
- Alle folgenden Stunden immer mitverschieben (Pausen bleiben gleich): passt, wenn der ganze Tag später beginnt,
  verschiebt aber bei einer einzelnen Korrektur unerwartet den Nachmittag.

**Konsequenzen mit Kosten:**
- Eine Änderung kann mehrere Stunden auf einmal ändern. Ein Rückgängig gibt es nicht; man stellt die Zeit
  zurück, nur die Nachbarinnen bleiben dann verschoben.
- Die Reihenfolge folgt der Stundennummer. Eine 3. Stunde vor der 2. lässt sich so nicht mehr anlegen.

**Revisit if:** Lehrkräfte verschieben oft den ganzen Tag (dann ein „ab hier alles verschieben“) oder wundern sich
über mitgerückte Nachbarstunden.

### UI-23 — iPad startet mit der Leiste oben; die Seitenleiste ist aufklappbar

- category: navigation
- Constrained by: UI-2

**Entscheidung:** Am iPad beginnt Frontstage mit der schmalen Leiste oben (`defaultAdaptableTabBarPlacement(.tabBar)`).
Die Seitenleiste lässt sich über den Knopf oben links aufklappen, und das iPad merkt sich die Wahl. „Einrichten“ bleibt
der letzte Eintrag, in der Leiste wie in der Seitenleiste. Entschieden von Andreas am 2026-12-12 (TestFlight 0.1.0 (11):
„die Seitenleiste ist zu groß und das Einrichten kann auch unten angeheftet sein“). Am Mac ändert sich nichts.

**Kontext:** Ist-Zustand: Seitenleiste von Anfang an. Ihre Breite legt iPadOS fest, und SwiftUI bietet für die
Seitenleiste eines `TabView` keine Breiteneinstellung. In Vorbereiten und im Jahresplan stehen daneben noch eigene
Spalten. Für die Stunde bleibt dann wenig Platz.

**Verworfen, jeweils mit Vorzug:**
- Seitenleiste behalten, nur „Einrichten“ unten anheften: entspricht dem Wunsch wörtlich. Aber ein Tab, der in der
  Seitenleiste ausgeblendet ist, verschwindet laut Apple auch aus der Leiste oben. „Einrichten“ unten in der Seitenleiste
  hieße also: ohne „Einrichten“ in der Leiste, oder zweimal sichtbar.
- Eigene Seitenleiste mit fester, schmaler Breite (`NavigationSplitView`): volle Kontrolle über die Breite. Aber
  Vorbereiten und Jahresplan haben selbst geteilte Ansichten, und ineinander geschachtelte geteilte Ansichten sind
  nicht vorgesehen. Das wäre ein großer Umbau.

**Konsequenzen mit Kosten:**
- „Einrichten“ ist in der Seitenleiste nicht unten angeheftet, sondern steht wie bisher am Ende der Liste.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Apple bietet eine Breite für die Seitenleiste oder ein Anheften einzelner Tabs. Oder beim
Mac-Feinschliff, wo „Einrichten“ ohnehin in die Einstellungen (⌘,) gehört.

### UI-25 — OneDrive-Auswahl als Blatt: Ordner blättern, Suche oben, Quelle im Menü „Material hinzufügen“

- category: navigation
- Constrained by: ADR-0022, UI-2

**Entscheidung:** Ist die Lehrkraft bei Microsoft angemeldet, wird „Material hinzufügen“ zu einem Menü mit „Aus
OneDrive“ (oben) und „Aus Dateien“. „Aus OneDrive“ öffnet ein Blatt mit eigenem Navigationsstapel: oben das Suchfeld
(sucht im ganzen OneDrive), darunter die Liste des Ordners, Ordner zuerst (mit Pfeil), dann Dateien mit Symbol der
Dateiart, je alphabetisch. Ein Tipp auf einen Ordner öffnet ihn, ein Tipp auf eine Datei wählt sie und schließt das
Blatt. Links oben „Abbrechen“. Leerer Ordner, keine Treffer, ohne Netz und „Anmeldung nötig“ zeigen je einen
`ContentUnavailableView` mit einem Satz und, wo es einen gibt, dem Ausweg („Erneut versuchen“). Fehlt die Zustimmung
zum Schreiben, steht unter der Liste ein Satz mit „Erlauben“ („Damit Stiftnotizen neben dem Dokument landen …“). Bei
der Lösung (FR-6.3) öffnet das Blatt im Ordner des Blatts und zeigt nur PDFs und Bilder. Entscheidung delegiert
(Auftrag der Hauptsitzung 2026-12-12), am Gerät bestätigen (UI-2) und mit `apple-design` prüfen.

**Kontext:** Ist-Zustand: nur die Dateiauswahl des Systems (`fileImporter`), die direkt gewählte OneDrive-Dateien nicht
liefern kann (sie kennt keine OneDrive-Kennung und verlangt eine Freigabe). Graph bietet keine Liste „zuletzt
verwendet“ mehr (abgekündigt, seit November 2026 leer).

**Verworfen, jeweils mit Vorzug:**
- Eigener Tab oder eigene Seite „OneDrive“: immer sichtbar. Aber Material wird immer *für eine Stunde* gewählt; ein
  Ort ohne Stunde bräuchte einen zweiten Schritt.
- Mehrfachauswahl mit „Hinzufügen“-Knopf: mehrere Dateien auf einmal. Aber ein Tipp mehr im häufigen Fall einer Datei.
- Liste „zuletzt verwendet“: schnellster Weg zu aktuellen Dateien. Graph liefert sie nicht mehr.
- Nur „Aus OneDrive“ ohne Menü, wenn angemeldet: ein Tipp weniger. Aber iCloud-Drive-Material wäre dann für
  angemeldete Lehrkräfte nicht mehr erreichbar.

**Konsequenzen mit Kosten:**
- Ein Tipp mehr (Menü) für Lehrkräfte, die angemeldet sind und trotzdem aus Dateien wählen.
- Das Blatt zeigt nur das eigene OneDrive (Q-60).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte wählen oft mehrere Dateien auf einmal, oder Q-60 wird mit Ja beantwortet.

---

### UI-26 — Mac-Feinschliff: Menüleiste, Tastatur, Kontextmenüs, Hilfefenster, Fenstergröße, Maus

- category: navigation
- Constrained by: UI-2, UI-23, UI-14

**Entscheidung:** Der Mac hat die Gestaltung des iPads geerbt (UI-2). Eine Prüfung am Code gegen die macOS-HIG ergab
die folgenden Beschlüsse, alle nur am Mac (`#if os(macOS)`), wo sie das iPad sonst verändern würden. Nach Apples
Richtlinien entschieden, von Andreas delegiert (2026-12-12). Am Mac gebaut ohne Bildschirmfotos; alles am Gerät zu
bestätigen (Q-64).

- **UI-26.1 Menüleiste.** Das System-Menü „Darstellung“ bekommt die fünf Bereiche mit ⌘1 bis ⌘5 (Reihenfolge der
  Seitenleiste, ein Haken am gewählten), darunter „Heute“ (⌘T; in Vorbereiten „Diese Woche“) und Blättern (⌘← und ⌘→;
  „Vorheriger/Nächster Tag“ bzw. „Vorherige/Nächste Woche“). Die Einträge stehen in diesem Menü und nicht in einem
  eigenen, wie Kalender es mit „Gehe zu Heute“ in „Darstellung“ hält. Befehle, die gerade nicht greifen (Bereich ohne
  Zeitachse, kein Fenster), sind ausgegraut, nicht versteckt. Der Zustand reist als Fokuswert der Szene
  (`focusedSceneValue`) vom Fenster zum Menü. Am iPad nicht eingeführt.
- **UI-26.2 Betrachter-Tastatur.** ← und → blättern ohne Modifikator, Leertaste blättert vor, Esc schließt über
  denselben Weg wie „Fertig“ (und bleibt gesperrt, solange Striche übernommen werden).
- **UI-26.3 Kontextmenüs.** Wo es nur Wischaktionen gab (Schuljahre, Leistungsnachweise in der Planwoche) oder nichts
  (Stundenzeilen der Tagesansicht und von Vorbereiten): dasselbe als Kontextmenü mit denselben Aktionen wie die
  vorhandenen Knöpfe – Ausfall markieren/aufheben, Material weiterreichen, in Vorbereiten dazu „Vertretungsstunde“.
  Das Material einer Stunde in Vorbereiten ist am Mac auswählbar; ⌫ entfernt es (`onDeleteCommand`).
  Kontextmenüs gelten auch am iPad (langes Drücken), ohne dass sich dort etwas verschiebt.
- **UI-26.4 Hilfe als eigenes Fenster.** Am Mac öffnet „Hilfe › Frontstage-Hilfe“ (⌘?) ein eigenes Fenster
  (`Window`, genau eine Instanz) statt eines Blatts, das das Hauptfenster sperrt. Eine Rückmeldung daraus schließt das
  Fenster zuerst, damit die Aufnahme das Hauptfenster zeigt. Das iPad behält das Blatt; die Hilfeknöpfe in den Leisten
  bleiben unverändert (Blatt).
- **UI-26.5 Fenstergröße.** Anfangsgröße 1180 × 760 pt, Mindestgröße 900 × 560 pt. Breite des Minimums: App-Seitenleiste
  (~200, Systemwert) + Listenspalte (~260) + Detail für zwei Kacheln (2 × 200 + 8 + 2 × 16 = 440). Höhe: wie die Anzeige
  als Blatt (560). Die Zahlen sind Rechnung aus dem Code, nicht am Gerät gemessen.
- **UI-26.6 Hover und Tooltips.** Kachel und Kapsel bekommen am Mac unter dem Zeiger eine dezente Verdichtung der
  Tönung (Akzent mit 8 % Deckkraft), ohne Rahmen und Schatten (UI-5) und ohne Bewegung (UI-14). Alle Knöpfe, die nur ein
  Symbol zeigen, tragen `.help(…)` mit dem Wortlaut ihrer Beschriftung.
- **UI-26.7 Werkzeugleiste.** In Tagesansicht und Vorbereiten steht das Blättern am Mac links (`.navigation`), die
  ändernde Aktion „Vertretungsstunde“ rechts (`.primaryAction`); die Hilfe bleibt rechts. Am iPad unverändert.

**Kontext:** HIG macOS: Menüleiste als vollständige Übersicht der Befehle, nicht greifende Befehle ausgegraut;
Kontextmenüs für Aktionen auf Zeilen, weil es am Mac keine Wischgesten gibt; Hilfe als eigenes Fenster; Tooltips an
Symbolknöpfen; Blättern links, ändernde Aktionen rechts in der Werkzeugleiste.

**Verworfen, jeweils mit Vorzug:**
- Eigenes Menü „Gehe zu“ für Heute und Blättern: trennt Ansicht und Navigation sauber. Aber ein Menü mehr, und
  Kalender legt dieselben Befehle in „Darstellung“.
- ⌘1 bis ⌘5 auch am iPad mit Tastatur: nützlich auch dort. Aber ändert das iPad ohne Auftrag; später gesondert.
- Leertaste im Betrachter nur über die Knöpfe der Leiste: ein Kürzel je Knopf. Darum ein unsichtbarer zweiter Knopf
  statt eines Tastendruck-Abfängers (`onKeyPress`), der erst greift, wenn die Ansicht den Fokus hat.
- Hilfe weiter als Blatt: weniger Aufwand. Aber ein Blatt sperrt das Hauptfenster; Hilfe soll neben der Arbeit offen
  stehen können.
- Hover mit Rahmen oder Schatten: deutlicher. Verstößt gegen UI-5.
- Feste Fenstergröße ohne Mindestgröße: nichts zu bestätigen. Aber ein zu schmales Fenster quetscht Leiste, Liste und
  Detail ineinander.

**Konsequenzen mit Kosten:**
- ⌘← und ⌘→ sind in Textfeldern „Zeilenanfang/-ende“. Als Menükürzel der Szene greifen sie womöglich auch dort
  (Vorbereiten: Thema, Hausaufgaben). Am Gerät prüfen (Q-65); Ausweichen wäre ⌥⌘← und ⌥⌘→.
- Die Hilfe-Knöpfe in den Leisten öffnen weiter ein Blatt, das Menü ein Fenster: zwei Wege zur selben Hilfe, bis die
  Leisten umgestellt sind (nicht Teil dieses Beschlusses).
- Am Gerät bestätigen (UI-2, Q-64).

**Revisit if:** Mac-Bildschirmfotos zeigen eine andere Dichte, Fenstergröße oder Hover-Stärke; oder „Einrichten“ zieht in
die Einstellungen (⌘,) um, dann entfällt der fünfte Bereich im Menü (UI-23).

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Zu UI-26.1: Solange in Vorbereiten eine Stunde geöffnet ist, sind „Woche zurück/vor“ und „Diese
Woche“ grau; Q-65 bleibt offen. Zu UI-26.3: Material entfernen (Menü, Wischen, ⌫) fragt nach; „Ausfall aufheben“ gibt es
nur für von Hand markierte Ausfälle. Zu UI-26.5: Die Mindestbreite des Detailbereichs ist 460 pt (vorher gerechnet mit
440); die Rechnung deckt Übersicht und Wochenraster mit Regal nicht ab (Q-102). Blätter haben am Mac feste
Größenbereiche; das Tafel-Blatt mindestens 720 × 480 (Wunsch 900 × 620). Zu UI-26.6: Symbolknöpfe tragen `.help`.

*Seit 2026-12-17 (UI-31):* Zu UI-26.1: Das Menü „Darstellung“ zeigt sechs Bereiche mit ⌘1 bis ⌘6; „Sitzpläne“ ist ⌘5,
„Einrichten“ ⌘6. Das gilt auch für den Verweis „⌘1 bis ⌘5“ in UI-29.

---

### UI-28 — Glas und Jetzt-Moment: Die laufende Stunde tritt nach vorn, Glas trägt die Bedienung

- category: erscheinungsbild
- Constrained by: UI-1, UI-2, UI-7, UI-9, UI-11

**Entscheidung (Andreas, 2026-12-12, „Glas + Bühnen-Moment“):** Die Idee des App-Icons (UI-1: die Stunde tritt nach
vorn auf die große Fläche) wird in der Oberfläche eingelöst, mit den Mitteln von iPadOS/macOS 26 statt gegen sie. Die
Einzelwerte sind Startpunkte; bestätigt werden sie an den Bildschirmfotos des nächsten Laufs (Q-66).

- **UI-28.1 Jetzt-Moment.** Der Detailkopf der laufenden Stunde trägt unter dem Titel die Kapsel „Jetzt · noch 23 Min.“
  (größer als in der Liste), darunter eine 4 pt hohe Fortschrittslinie der Stunde: Spur in der Auswahlfarbe, Füllung in
  Textfarbe – nie Gelb, weil Gelb auf Elfenbein nur etwa 1,4:1 erreicht. Die Listenkapsel heißt „Jetzt · 23 Min.“. In
  der Pause zeigt die automatisch gewählte nächste Stunde „beginnt in 8 Min.“. Die Zahl ändert sich im vorhandenen
  30-s-Takt ohne Animation.
- **UI-28.2 Typografie mit Gewicht.** Detailtitel halbfett, Listentitel und Materialnamen mittel, Zeiten und Restzeit
  mittel mit Tabellenziffern. Angaben in der Liste 13 statt 11 pt. Weiterhin kein Grau als Rangmittel.
- **UI-28.3 Glas trägt, der Grund läuft durch.** Die Stundenliste bekommt keinen eigenen deckenden Grund mehr; das
  Elfenbein bzw. Braunschwarz läuft unter die schwebende Glasspalte des Systems. Die Auswahlfläche bleibt.
- **UI-28.4 Smartboard-Leiste schwebt.** Statt eines Bands über die volle Breite ein schwebendes Glas-Bedienelement mit
  Rand (16 pt seitlich, 12 pt unten), Inhalte laufen darunter durch; die Vorschau mit konzentrischem Radius.
- **UI-28.5 Luft im Detail.** Rand 24–32 pt, Abschnitte 24 pt, Kacheln 12 pt Abstand, Mindestbreite 240 pt. Die Liste
  bleibt kompakt (UI-4).
- **UI-28.6 Kacheln zeigen ihr Material.** Obere Hälfte ein Vorschaubild der ersten Seite oder Folie, darunter Name und
  Fuß; ohne lokale Datei wie bisher. Der vorhandene Zoom in die Anzeige startet am Bild.
- **UI-28.7 Eine Sprache für alle Bereiche.** Vorbereiten und Jahresplan übernehmen die Zeilengrammatik der
  Tagesansicht (UI-6, UI-11) statt `.headline` und Grau; der Jahresplan bekommt eine Spalte „KW“ in Tabellenziffern.
- **UI-28.8 Eigene Skala für den Mac.** Detailtitel 26, Material 15, Listentitel 13 (mittel), Angaben 11, Zeilen 28–32 pt
  (macOS kennt kein Dynamic Type).
- **UI-28.9 Icon in Ebenen, eigenes Symbol für „Heute“.** Das App-Icon als Ebenen-Datei (Petrol-Grund, Stundenblöcke,
  gelbe Fläche), daraus die dunkle, klare und eingefärbte Variante; ein eigenes Symbol mit dem Icon-Motiv für „Heute“.
- **UI-28.10 Leere Zustände sagen, wie es weitergeht.** Ferien: „Unterricht wieder ab Montag, 3. November“. Tag ohne
  Unterricht: „Nächste Stunde: Dienstag, 1. Stunde · 8b Englisch“ als Knopf zu diesem Tag.
- **UI-28.11 Bewegung mit Richtung.** Tag und Woche vor/zurück schieben in Pfeilrichtung (bei „Bewegung reduzieren“
  Überblendung); Zahlen der Arbeitszeit mit Zahlenübergang. In der Tagesansicht bleiben Zahlen unanimiert.

**Kontext:** Zwei unabhängige Gutachten (Skills `apple-design` und `frontend-design`, isoliert) kamen zum selben Befund:
Eigenständig sind Icon und Gelb-Regel, in der Oberfläche kommt beides nur als 11-pt-Kapsel an; die Tagesansicht ist eine
Systemliste mit gleichen Kacheln, Vorbereiten und Jahresplan sprechen eine andere Sprache. Ein Blick auf die laufende
Stunde im Stehen fragt „wie lange noch?“ – die App hatte die Antwort, zeigte sie aber nicht. Unter dem Zielsystem 26
zeichnet SwiftUI die Spalte als schwebendes Glas; der eigene deckende Grund arbeitete dagegen. Entwürfe als
HTML-Annäherung am 2026-12-12 im Gespräch, keine echten Renderings.

**Verworfen, jeweils mit Vorzug:**
- „Bühne“ (dunkle Petrol-Spalte, die Jetzt-Stunde als gelber Block, der in die helle Bühne übergeht): die stärkste
  Wiedererkennung. Verworfen, weil die deckende Spalte gegen das Glas von iPadOS 26 arbeitet und bei Spiegelung auf den
  Beamer den Blick der Klasse anzieht (Q-19); den Kern (die Stunde tritt nach vorn) trägt UI-28.1.
- „Stundenzeiger“ (Liste als Zeitachse, Höhe nach Dauer, Jetzt-Linie): am nützlichsten für Doppelstunden. Zurückgestellt,
  weil es UI-4 und UI-13 am stärksten umbaut; als eigene Runde nach den Bildschirmfotos wieder aufzunehmen.
- „Tafel“ (dunkelgrün, Kreide): kollidiert mit der Funktion Tafel (FR-12) und kippt ins Verspielte.
- Designsystem aus `ui-ux-pro-max` (Plus Jakarta Sans, Landing-Page-Muster, Scroll-Animationen): für Webseiten gebaut;
  bestätigt nur die Petrol-Familie (UI-9).

**Konsequenzen mit Kosten:**
- Ändert UI-4 (Detail luftiger, Kachelhöhe), UI-5 (Glasspalte statt eigener Fläche, schwebende Smartboard-Leiste), UI-6
  (Gewicht als zweites Rangmittel; der Grund „Inter Regular“ trug nach UI-7 nicht mehr), UI-12 (Kapsel mit Zahl), UI-13
  (Zeile „wie es weitergeht“ im leeren Detail), UI-14 (Verbot gilt für animierte Wechsel, nicht für eine still
  wechselnde Zahl; Tageswechsel mit Richtung). Die alten Wortlaute bleiben stehen.
- Vorschaubilder brauchen einen Bild-Cache und zeigen bei reiner Spiegelung mehr als ein Name (Q-66, Q-19).
- Umsetzung erst nach dem Zusammenführen von Sitzplan, OneDrive direkt und Ferien-Import, weil dieselben Dateien
  berührt werden.

**Revisit if:** Die Bildschirmfotos zeigen, dass die Summe im Unterricht nicht ruhig genug ist, oder Glas über Elfenbein
trüb wirkt.

**Umsetzung (2026-12-13, Branch `feature/design-glas`, noch ohne CI-Lauf und ohne Bildschirmfotos):**
- UI-28.1 umgesetzt: Kapsel „Jetzt · noch 23 Min.“ (Detail) bzw. „Jetzt · 23 Min.“ (Liste), Fortschrittslinie 4 pt
  (Spur Auswahlfarbe, Füllung Textfarbe), „beginnt in 8 Min.“ hinter der Stundenzeile. Der Moment kommt aus dem Kern
  (`LessonMoment`); „beginnt in“ trägt nur die nächste Stunde und nur innerhalb von 60 Minuten. Zahl ohne Animation.
- UI-28.2 umgesetzt: Gewicht je Stufe der Skala (Detailtitel halbfett; Listentitel, Material, Aktion, Kapsel mittel),
  Zeiten mittel mit Tabellenziffern, Listenangaben 13 pt. Gilt auch im Sitzplan und in den Klassenlisten.
- UI-28.3 umgesetzt: Liste ohne eigenen Grund, Elfenbein läuft unter die Glasspalte; Auswahlfläche bleibt (im Systemton
  der Systemstil). Detail mit `backgroundExtensionEffect()`, damit der Grund unter die Spalte reicht.
- UI-28.4 umgesetzt: `GlassEffectContainer` mit Glas in abgerundetem Rechteck (Radius 26), Rand 16/12, Innenabstand 10,
  Vorschau mit Radius 16 (26 − 10, konzentrisch gerechnet).
- UI-28.5 umgesetzt: Rand 32/24 pt, Abschnitte 24, Kacheln 12 Abstand und 240 Mindestbreite; am Mac 24/20, 20, 200.
- UI-28.6 umgesetzt: Vorschaubild über Quick Look nur bei lokal aktueller Datei, im Speicher zwischengehalten; scheitert
  es, bleibt die Kachel ohne Bild. Der Zoom startet am Bild. Kacheln mit und ohne Bild sind verschieden hoch, das Gitter
  ist oben bündig.
- UI-28.7 umgesetzt: Vorbereiten (Wochenzeilen, Stundendetail) und Jahresplan (Spalte „KW“, Wochenzeile kurz „Woche 3 ·
  …“) in der Grammatik der Tagesansicht, Grau durch Textfarbe ersetzt.
- UI-28.8 umgesetzt: Mac-Skala Detailtitel 26, Material/Thema 15, Listentitel/Aktion/Kapsel 13, Detailangaben 12,
  Listenangaben 11; Zeilen 32 pt.
- UI-28.9 nicht umgesetzt: Die Ebenen-Datei entsteht nur in Icon Composer, das eigene Symbol nur sicher in der App SF
  Symbols; beides liegt bei Andreas (Q-67). Der Reiter „Heute“ behält sein Systemsymbol.
- UI-28.10 umgesetzt: Ferien mit „Unterricht wieder ab …“ (in Vorbereiten als Knopf zu dieser Woche), Tag ohne Unterricht
  mit Knopf „Nächste Stunde: …“ zu diesem Tag (Wochentag innerhalb von sechs Tagen, sonst Datum).
- UI-28.11 umgesetzt: Tag, Woche und Jahresplan-Woche schieben in Pfeilrichtung (bei „Bewegung reduzieren“
  Überblendung); Uhr und Kennzahlen der Arbeitszeit mit Zahlenübergang.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Zu UI-28.2 und UI-28.7: Die Zeile „Frühere Jahre“ folgt der gemeinsamen Zeilengrammatik,
Spaltenbreiten wachsen mit der Schrift. Zu UI-28.8: Zeilen in Stundendetail, Zuordnen, Übernehmen und OneDrive-Auswahl
haben die Zeilenhöhe der Plattform (Mac 32, iPad 44 pt).

### UI-27 — Ferien übernehmen: Blatt aus „Unterrichtsfrei“, Auswahl oben, Vorschau darunter
- category: 1
- Constrained by: UI-13, UI-15, FR-7, FR-7.1, ADR-0023
**Entscheidung:** „Einrichten › Unterrichtsfrei“ bekommt in der Leiste neben „+“ den Knopf **„Ferien übernehmen“**
(`square.and.arrow.down`). Ist die Liste leer, steht er zusätzlich unter dem Leertext. Er öffnet ein Blatt im Aufbau
der vorhandenen Blätter (`Form` in `NavigationStack`, „Abbrechen“ links, „Übernehmen“ rechts):
1. **Auswahl:** „Bundesland“ (Menü mit den 16 Ländern, anfangs „Wählen“), bei Ländern mit Schularten „Schulart“ (Menü,
   vorgewählt die erste), „Schuljahr“ (Segment: laufendes und nächstes, „2026/27“), Schalter „Gesetzliche Feiertage“
   (an). Die App merkt sich die Wahl auf dem Gerät.
2. **Vorschau:** Sobald ein Land gewählt ist, lädt das Blatt („Ferien werden geladen …“) und zeigt dann Abschnitte mit
   Anzahl: „Kommt dazu“, „Wird ersetzt“, „Schon von Hand eingetragen“ und eingeklappt „Bleibt“. Jede Zeile wie in der
   Liste: Bezeichnung, darunter das Datum. Fußzeile: „Von Hand eingetragene Zeiträume bleiben unberührt.“
3. **Fehler und leere Antwort:** im Vorschau-Abschnitt eine Aussage mit Symbol (`wifi.exclamationmark`): „Die Ferien
   ließen sich nicht laden. Prüfe die Internetverbindung.“ bzw. „Der Ferienkalender antwortet gerade nicht.“, darunter
   „Erneut versuchen“ und „Du kannst Ferien auch von Hand eintragen.“ Ohne Ferien: „Für dieses Schuljahr gibt es noch
   keine Ferientermine.“ „Übernehmen“ bleibt in allen drei Fällen gesperrt.
4. **Namensnennung** als Fußzeile des Formulars: „Ferientermine: OpenHolidays API (openholidaysapi.org),
   Datenbanklizenz ODbL. Abgefragt werden nur Bundesland und Schuljahr.“
In der Liste trägt ein übernommener Zeitraum unter dem Datum die Fußnote **„Übernommen“**; sonst bleibt die Liste,
wie sie ist. Wortlaut nach UI-15, Texte mit Präfix `holidays.`. Nach best practice (Apple HIG: Blatt für eine
abgeschlossene Aufgabe, Bestätigen rechts, Abbrechen links; Inhalt vor dem Ausführen zeigen) entschieden, von Andreas
delegiert (2026-12-12); am Gerät bestätigen.
**Kontext:** Ist-Zustand ist die Liste „Unterrichtsfrei“ mit „+“ und dem Blatt „Zeitraum hinzufügen“
(`NonTeachingPeriodsView`, Systemmittel, Gestaltung offen). Übernehmen kommt ein- bis zweimal im Jahr vor und
ersetzt womöglich Einträge; deshalb ein Blatt mit Vorschau statt eines Knopfs, der sofort schreibt.
- Übernehmen im Schuljahr (Einrichten › Schuljahre) — dort wird ein Schuljahr ohnehin angelegt; aber Ferien gehören zu
  „Unterrichtsfrei“, und das Schuljahr des Jahresplans ist ein anderer Zeitraum (erster bis letzter Schultag).
- Übernehmen ohne Vorschau — ein Tipp weniger; aber die Lehrkraft sähe nicht, was ersetzt wird.
- Eigene Seite statt Blatt — mehr Platz für lange Listen; aber ein seltener Vorgang braucht keinen Platz in der
  Navigation.
- Bundesland als Liste mit 16 Zeilen statt Menü — alles auf einen Blick; aber das Blatt würde lang, bevor die Vorschau
  beginnt.
- Zwei Knöpfe in der Leiste von „Unterrichtsfrei“ statt einem.
- Am Mac und am iPad dasselbe Blatt; am Mac öffnet es in fester Größe.
**Revisit if:** Lehrkräfte suchen das Übernehmen beim Schuljahr oder übersehen „Übernommen“ in der Liste.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* „Erneut versuchen“ zeigt nur das Ergebnis des neuesten Abrufs.

### UI-24 — Sitzplan-Editor: Raster links, Bearbeitungsbereich rechts, Tausch mit zwei Tipps

- category: 1
- Constrained by: FR-22, ADR-0021, UI-11, UI-13, UI-15, UI-16

Stand 2026-12-15: Tische als Flächen, Aussehen offen in Q-71, FR-22.10.

Seit 2026-12-17: Der Editor liegt unter „Sitzpläne › 8b“ (UI-31); „Einrichten › Klassen“ gibt es nicht mehr.

**Entscheidung:** Der Sitzplan-Editor ist eine eigene Seite unter „Einrichten › Klassen › 8b › Sitzpläne“, im Aufbau von
UI-16: links das **Raster** des Raums, rechts dauerhaft ein **Bearbeitungsbereich** (System-Inspector, `.inspector`).

- **Raster in Lehrersicht:** Die Tafel steht als schmale Leiste „Tafel“ **unten**, Reihe 1 direkt darüber – so, wie die
  Lehrkraft vorne steht und in die Klasse schaut. Ein Platz ist eine Kachel (Ecken nach UI-10) mit dem Anzeigenamen in
  Textgröße; ein freier Platz zeigt „frei“ in sekundärer Farbe. Plätze eines Tischs stehen eng beieinander (2 pt),
  zwischen Tischen bleibt ein Gang (16 pt), damit „neben“ sichtbar ist.
- **Zwei Arbeitsweisen** über ein Segment in der Leiste: „Belegung“ (Vorgabe) und „Aufbau“. Im Aufbau schaltet ein Tipp
  eine Zelle zwischen Platz und keinem Platz, leere Zellen zeigen einen gestrichelten Rahmen, Namen bleiben sichtbar,
  aber zurückgenommen. „Aufbau übernehmen“ (Menü) kopiert den Aufbau eines anderen Sitzplans der Klasse.
- **Tauschen mit zwei Tipps:** Der erste Tipp wählt einen Platz (Systemauswahl, UI-5), der zweite tauscht. Wer im
  Bereich „Ohne Platz“ gewählt ist, setzt sich mit dem nächsten Tipp auf einen Platz; ist er belegt, wird getauscht.
  Ziehen gibt es im MVP nicht.
- **Bearbeitungsbereich**, von oben: ist ein Platz gewählt, dessen Kopf („Reihe 2, Platz 3“, Name) mit „Festhalten“
  (`pin`) bzw. „Nicht mehr festhalten“; darunter „Hinweise“, „Ohne Platz“, „Sitzregeln“ und „Wünsche“. Sitzregeln sind
  eine Liste mit Schalter je Regel und „Regel hinzufügen“ (Menü: fester Platz, vorne, Einzelplatz, nicht
  nebeneinander); Wünsche sind zwei Schalter („Junge/Mädchen gemischt“, „Möglichst vorne“ mit Personenwahl).
- **Erzeugen** ist der Hauptknopf der Leiste (`shuffle`, „Erzeugen“). „Als aktuellen Sitzplan nutzen“ steht daneben;
  ist der Plan aktuell, steht dort „Aktuell“ mit Haken, nicht tippbar.
- **Verletzte Regel** (nach einem Tausch): Die betroffenen Plätze tragen ein kleines `exclamationmark.triangle.fill` in
  Signalfarbe; unter „Hinweise“ steht die Regel in Textfarbe mit Namen („Max M. sitzt neben Tom B.“), UI-11. Der Tausch
  bleibt.
- **Unerfüllbarer Auftrag:** Der bisherige Plan bleibt stehen; „Hinweise“ zeigt oben eine ruhige Aussage (UI-13) mit
  Symbol und Grund in ganzen Sätzen („5 sollen nach vorne, vorne sind 4 Plätze.“), bei verantwortlichen Regeln deren
  Liste. Unerfüllte Wünsche stehen als Zahl darunter („2 Tische sind nicht gemischt.“). Kein Alert.

Nach Apples Richtlinien entschieden, von Andreas delegiert (2026-12-12); am Gerät bestätigen.

**Kontext:** Es gibt noch keinen Ist-Zustand; Nullpunkt war UI-16 übertragen auf den Sitzplan. Gleicher Moment in allen
Varianten: 8b mit 8 erfundenen Namen, zwei Reihen mit je zwei Doppeltischen, „Max M. nicht neben Tom B.“ verletzt.
HIG-Gründe: Ein Inspector zeigt Eigenschaften der Auswahl neben dem Inhalt und wird bei schmaler Breite von selbst
ein Blatt; Segmente für sich ausschließende Ansichten desselben Inhalts; Ziehen braucht laut HIG eine gleichwertige
Alternative, und zwei Tipps sind mit VoiceOver, Maus und Stift gleich gut; Fehler und Hinweise nahe am Inhalt statt im
Alert, der die Arbeit unterbricht. Lehrersicht als Grundstellung, weil der Editor beim Vorbereiten und im Raum vorne
benutzt wird; die Sicht der Klasse gehört zur Anzeige (UI-24.1).

**Verworfen, jeweils mit Vorzug:**
- Raster über die volle Breite, Regeln und „Ohne Platz“ in Blättern — größte Kacheln, längere Namen passen; aber das
  Blatt verdeckt das Raster genau dann, wenn man Regel und Platz zusammen sehen will (wie beim Stundenplan, UI-16).
- Drei Spalten (Klassenliste, Raster, Regeln) — alles gleichzeitig; aber das Raster wird am iPad quer zu schmal für
  vier Doppeltische, hochkant unbenutzbar.
- Tauschen nur durch Ziehen — direkt und anschaulich; aber ohne gleichwertigen Weg für VoiceOver und Mac-Trackpad, und
  ein versehentliches Ziehen beim Scrollen tauscht still.
- Ohne Arbeitsweisen: Plätze per Kontextmenü an- und ausschalten — kein Modus; aber den Aufbau zu zeichnen sind dutzende
  Tipps, die über ein Menü je dreimal so lang dauern.
- Tafel immer oben (Landkartenblick) — vertraut von Papierplänen; aber links und rechts sind dann aus Sicht der Klasse,
  und die Lehrkraft vorne muss im Kopf spiegeln.

**Konsequenzen mit Kosten:**
- Wie UI-16 verliert das Raster die Breite des Bereichs; bei 14 Spalten werden Namen gekürzt (Mitte, UI-15).
- Ein Modus mehr: Im „Aufbau“ lässt sich nicht tauschen; das Segment steht deshalb immer sichtbar in der Leiste.
- Zwei Tipps zum Tauschen brauchen einen sichtbaren gewählten Zustand und „Auswahl aufheben“ (erneuter Tipp, Esc am
  Mac).
- Festhalten erzeugt eine Sitzregel; sie erscheint sofort unter „Sitzregeln“ und lässt sich dort ausschalten.

**Revisit if:** Am Gerät zeigt sich, dass Lehrkräfte ziehen wollen (dann Ziehen als zusätzlichen Weg), oder dass sie die
Tafel oben erwarten.

**Umsetzung nach HIG-Prüfung (2026-12-12, `apple-design`, delegiert):** Jeder Platz ist ein echter Knopf (Fokus,
Tastatur, Full Keyboard Access) und mindestens 44 × 44 pt groß; passt der Raum so nicht, scrollt das Raster, statt die
Plätze kleiner zu machen. Bei schmaler Breite (iPad, Split View) startet der Editor ohne Bereich. Liefert „Erzeugen“
keinen Sitzplan, öffnet sich der Bereich mit dem Hinweis, und VoiceOver spricht ihn; weiter kein Alert. Löschen geht
zusätzlich über das Kontextmenü, „Sitzplan löschen“ fragt nach. Offen für die Prüfung am Gerät: Dynamic Type in den
Plätzen (Namen bleiben einzeilig und werden kleiner) und der Kontrast belegter Plätze im „Aufbau“.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Planname und Raum zeigen nach dem Sichern den gesicherten Stand (gekürzt, leer wird zum alten) und
übernehmen den Stand eines anderen Geräts, solange nicht getippt wird.

### UI-24.1 — Sitzplan in der Stunde als Blatt; am Smartboard Sicht der Klasse mit großen Namen

- category: 1
- Constrained by: FR-22.5, FR-22.6, ADR-0021, UI-12, UI-13, Q-19, Q-37

**Entscheidung:** In der Unterrichtsstunde öffnet die Kapsel „Sitzplan“ (`person.3.sequence`) ein **Blatt** in voller
Höhe mit dem aktuellen Sitzplan der Klasse. Titel ist der Name des Sitzplans, als Titelmenü mit den übrigen Sitzplänen
der Klasse. In der Leiste: der Umschalter „Sicht der Klasse“ (`arrow.up.arrow.down`; dreht um 180 Grad, Tafel dann
oben), „Am Smartboard zeigen“ wie bei Material und Tafel (UI-12) und „Fertig“. Das Raster ist dasselbe wie im Editor
(UI-24), nur lesend: Anzeigenamen an Plätzen, keine Regeln, kein Geschlecht, keine Hinweise, kein Tippen auf Plätze.
Ohne Sitzplan zeigt das Blatt eine ruhige Aussage „Für die 8b gibt es noch keinen Sitzplan.“ mit „Sitzplan anlegen“
(führt zu „Einrichten › Klassen“), UI-13.

Am **Zweitbildschirm** steht der Sitzplan immer in der Sicht der Klasse, Tafel oben, über die ganze Fläche mit Rand.
Die Namen stehen einzeilig in SF Rounded halbfett, so groß, wie es die Kachel zulässt (Größe aus der Kachelhöhe,
höchstens bis zur Breite gekürzt; bis zur halben Größe verkleinert, bevor gekürzt wird). Keine Farbe außer den
Grundtönen der Tafel-Leiste und Kacheln, keine Symbole. „Schließen“ in der Smartboard-Leiste führt zum Klassenbildschirm.

Nach Apples Richtlinien entschieden, von Andreas delegiert (2026-12-12); Lesbarkeit aus der letzten Reihe am Gerät
bestätigen.

**Kontext:** Der Sitzplan wird in der Stunde kurz nachgesehen („Wer ist das hinten links?“) und dann geschlossen; ein
Blatt hält dabei den Ort in der Tagesansicht, so wie das Notenschlüssel-Blatt (UI-21). Die Tagesansicht kann für die
Klasse sichtbar sein (Q-19); deshalb zeigt auch das Blatt nur Namen. Q-37 (Klassenbildschirm auf Distanz) ist offen,
daher hier nur so viel festgelegt, wie der Sitzplan braucht.

**Verworfen, jeweils mit Vorzug:**
- Sitzplan als weitere Spalte der Tagesansicht — immer sichtbar; aber für 32 Namen zu schmal, und die Spalte wäre bei
  Spiegelung dauerhaft für die Klasse zu sehen.
- Popover an der Kapsel — leichter als ein Blatt; aber zu klein für einen ganzen Raum, am iPad hochkant ohnehin ein Blatt.
- Eigene Seite in der Navigation — mehr Platz; aber man verlässt die Stunde und muss zurückfinden.
- Am Zweitbildschirm wahlweise Lehrersicht — eine Einstellung mehr; aber die Klasse liest ihn, und dafür ist nur ihre
  Sicht richtig.

**Konsequenzen mit Kosten:**
- Das Blatt verdeckt die Stunde, solange es offen ist; „Fertig“ und Wischen schließen es.
- Lange Namen werden am Smartboard kleiner als kurze; einheitliche Größe für alle wäre ruhiger, aber bei einem langen
  Namen für alle zu klein.
- Solange das Blatt offen ist, bietet die Rückmeldung kein Fensterfoto an (FR-22.7).

**Revisit if:** Q-37 legt eine Schriftgröße für den Klassenbildschirm fest, oder die Namen sind aus der letzten Reihe
nicht lesbar.

**Umsetzung (2026-12-12, delegiert):** Die ruhige Aussage ohne Sitzplan nennt den Weg „Einrichten › Klassen“ als Text
statt eines Knopfs „Sitzplan anlegen“: Ein Knopf öffnete aus der Stunde heraus den Editor mit den Sitzregeln, und die
gehören nicht in eine Ansicht, die die Klasse sehen kann (FR-22.7, Q-19). Die Kapsel erscheint nur, wenn die Klasse im
Schuljahr der Stunde eine Klassenliste hat. Kein Fensterfoto auch, solange der Sitzplan am Smartboard steht, weil das
Vorschaubild der Smartboard-Leiste ihn im Fenster zeigt.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Wie ADR-0024 festlegt, erscheint der Sitzplan am Zweitbildschirm erst nach dem Dialog „… am
Smartboard zeigen?“ (FR-22.6) – anders als Material und Tafel; der Satz „wie bei Material und Tafel (UI-12)“ gilt für
die Markierung, nicht für das Zeigen. Solange ein Sitzplan gezeigt ist oder hinter „Dunkel“ wartet, hat die
Smartboard-Leiste „Schließen“ (`xmark`, VoiceOver „Sitzplan schließen“) nach den Inhaltsknöpfen, kompakt als Symbol
neben dem Menü. In Regieansicht und Mac-Bühne gibt es den Knopf noch nicht. Er schließt außerdem beim Stundenwechsel
(FR-22.6).

*Seit 2026-12-17 (UI-31):* Die ruhige Aussage ohne Sitzplan nennt den Bereich „Sitzpläne“ statt „Einrichten › Klassen“.
Dasselbe Blatt öffnet sich auch ohne Stunde aus der Liste einer Klasse („Sitzplan ansehen“).

---

### UI-29 — Mac: Übersicht, Stundenbühne und Wochenraster statt der iPad-Form

- category: navigation
- Constrained by: UI-2, UI-8, UI-9, UI-11, UI-12, UI-19, UI-26, UI-28

**Entscheidung (Andreas, 2026-12-13, an drei gerenderten Richtungen im HTML-Nachbau):** Der Mac erbt nicht länger die
Gestaltung des iPads; UI-2 gilt am iPad weiter. Gewählt ist die Kombination „C als Startbildschirm, B für Vorbereiten,
A für die laufende Stunde“ („passt so“). Die Einzelwerte sind Startpunkte, bestätigt an den Bildschirmfotos des
Mac-Laufs.

- **UI-29.1 Übersicht (Richtung C).** „Heute“ öffnet am Mac mit einem Kachelgitter (FR-4.1): links über zwei Zeilen
  die Kachel „Jetzt“ (Klasse · Fach 40 pt halbfett, Thema, Restzeit als Ring in Gelb, darunter das Material als drei
  große Ziele, das erste im Akzent); rechts „Heute“ (Zeiten in Tabellenziffern, die laufende Stunde mit gelbem Punkt),
  „Arbeitszeit · diese Woche“ (Summe und Balken Mo–Fr, heute im Akzent), „Noch offen“ (Stunden ohne Material, ein Knopf
  zu Vorbereiten) und „Bald“ (Tage bis zu den nächsten Ferien). Kacheln Radius 18, Abstand 12. Ohne laufende Stunde
  zeigt „Jetzt“ die nächste mit „beginnt in …“ (UI-28.1), ohne Unterricht die Aussage des Tages (UI-13).
- **UI-29.2 Stundenbühne (Richtung A).** Oben der Tag als Zeitstrahl in Glas: Stunden als Blöcke in ihrer Dauer, die
  gewählte im Akzent, Freistunden schraffiert, die Uhrzeit als gelbe Linie mit Uhrzeit-Marke. Darunter die Bühne
  (deckend, Radius 20): Kapsel „Jetzt · noch 23 Min.“ (UI-28.1), Thema 34 pt halbfett, Klasse · Fach · Stunde · Raum,
  Fortschrittslinie, Material als Vorschaubilder in Reihenfolge (UI-28.6), das erste mit Rahmen im Akzent, darunter
  Hinweis und „Danach“ als ruhige Flächen. Rechts eine Glasspalte (242 pt) mit Sitzplan und Leistungsnachweisen; die
  Bedienung für den Zweitbildschirm aus dem Mockup bleibt weg, bis Q-68 beantwortet ist. Geändert 2026-12-13 (Q-68 mit
  Ja beantwortet): Ist ein Zweitbildschirm verbunden (FR-11.9), steht oben in der Glasspalte seine Bedienung wie im
  Mockup – Vorschaubild mit grünem Punkt, Klassenbildschirm, Material, Tafel, Dunkel, Timer, Arbeitsform; ohne
  Bildschirm nur eine Zeile „Kein Bildschirm verbunden“. Die runde Leiste des iPads (UI-30.2) gibt es am Mac nicht.
  Geändert 2027-01-02: Bleibt der Bildschirm frei, steht dort „Zweiter Bildschirm ist frei“ (UI-61).
- **UI-29.3 Wochenraster (Richtung B).** Vorbereiten zeigt am Mac Mo–Fr als Spalten und die Stunden als Zeilen (FR-3.6).
  Karten weiß mit Haarlinie, Radius 12, links ein 4 pt breiter Streifen in der Farbe des Fachs; die Farbe wird aus dem
  Fachnamen fest einer von sechs Tönen zugeordnet, nicht gespeichert. Ohne Material: gestrichelter Rand und „Material
  fehlt“; unterrichtsfreie Zeiträume als schraffierte gelbe Fläche mit Namen; heute im Akzent, die laufende Stunde mit
  gelbem Ring. Ziehen über eine Karte färbt sie in der Auswahlfarbe mit „Hier ablegen“. Fuß: „17 von 24 Stunden
  vorbereitet“ mit Balken. Rechts das Materialregal in Glas (280 pt): Quelle als Pfad, Dateien mit Symbol, Name und wo
  sie schon verwendet sind.
- **UI-29.4 Menüleiste.** Während einer Unterrichtsstunde trägt die Uhr der Menüleiste (UI-19) eine gelbe Kapsel
  „9c · 23 Min.“; ihr Menü nennt Stunde und „Danach“ (FR-4.3).
- **UI-29.5 Hell und dunkel.** Alle drei Ansichten folgen dem Erscheinungsbild (UI-8, FR-16.2); das Mockup zeigte die
  Übersicht dunkel, hell steht sie auf Elfenbein. Entschieden nach UI-8, von Andreas delegiert.
- Die Seitenleiste und ihre Bereiche bleiben (UI-26.1, ⌘1 bis ⌘5); ⌘K-Suche ist Later (FR-3.7). Geändert 2026-12-30: ⌘K
  öffnet den Schnellzugriff (UI-40), die Übersicht folgt UI-41.

**Kontext:** Rückmeldung von Andreas am 2026-12-13: „das UI für macOS ist wirklich Müll … ich will Design und
Funktionalität“. Ist-Zustand: Der Mac zeigt die iPad-Form (Liste und Detail, UI-3) mit dem Mac-Feinschliff aus UI-26.
Der Mac dient vor allem dem Vorbereiten (FR-3, Q-2), unterrichtet wird am iPad.

**Verworfene Varianten:**
- *Nur A (Stundenbühne als Hauptansicht):* Vorzug: stärkster Jetzt-Moment. Verworfen, weil am Mac vor allem
  vorbereitet wird und der Bühne ohne Zweitbildschirm (Q-68) die Hälfte fehlt.
- *Nur B (Wochenraster als Start):* Vorzug: das Werkzeug fürs Vorbereiten. Verworfen als Start, weil es keinen Blick
  auf heute gibt.
- *Nur C (Übersicht):* Vorzug: geringster Aufwand. Verworfen allein, weil Vorbereiten dann die iPad-Form behielte.
- *Ist-Zustand mit mehr Feinschliff:* von Andreas abgelehnt.

**Konsequenzen:** Drei neue Ansichten nur am Mac (`#if os(macOS)`), Tagesansicht und Vorbereiten am iPad bleiben
unberührt; der Mac hat damit eine eigene Gestaltungslinie, die bei jeder Änderung an iPad-Ansichten mitgeprüft werden
muss. Aufwand hoch. Ohne Mac im Haus ist die Sichtprüfung nur über die Bildschirmfotos des CI-Laufs möglich.

**Revisit if:** Andreas sieht die Ansichten am Gerät, oder Q-68 wird beantwortet.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Zu UI-29.1: Jede offene Stunde unter „Noch offen“ ist anklickbar und öffnet ihre Stundenbühne (Q-74
im PRD). Die Wochensumme der Arbeitszeit zählt Montag bis Sonntag; Balken Montag bis Freitag, Samstag und Sonntag dazu,
wenn der Stundenplan dort Stunden hat oder Zeit erfasst ist. „Jetzt“ und Bühne markieren „Am Smartboard“ wie das iPad.
Zu UI-29.2: Überschneidende Stunden im Zeitstrahl behalten je Spur die volle Blockhöhe (44 pt); ausgefallene tragen
`xmark.circle`, nur das Symbol in Signalfarbe (auch am iPad). Das Feld heißt „Bereitlegen“ (vorher „Hinweis“).
Zu UI-29.1 und UI-29.3: Kacheln und Karten zeigen das Ausfall-Symbol, VoiceOver sagt „fällt aus“ bzw. „läuft jetzt“.
Zu UI-29.3: Eine Karte zeigt das Thema, sonst das geplante Thema aus dem Jahresplan, ohne Material einzeilig unter
„Material fehlt“; Klasse und Fach als Tooltip. Das Regal öffnet Unterordner („‹ Name“ zurück, Pfad
„Freigabe › Ordner“), jede Datei hat im Kontextmenü „Zuordnen …“ und ihren Namen als Tooltip.

### UI-30 — iPad: Stundenbühne mit schwebender Leiste; mit Zweitbildschirm die Regieansicht

- category: navigation
- Constrained by: UI-2, UI-5, UI-23, UI-28, UI-29

**Entscheidung (Andreas, 2026-12-13, an drei gerenderten Richtungen im HTML-Nachbau `mockup/ipad-richtungen.html`):**
Am iPad zeigt eine Unterrichtsstunde künftig die Stundenbühne (Richtung A) wie am Mac (UI-29.2). Sobald ein
Zweitbildschirm verbunden ist (Apple TV oder Kabel), wechselt die Stunde in die Regieansicht (Richtung C).
Wortlaut: „sobald ein Apple TV verbunden ist C“. Die Einzelwerte sind Startpunkte, bestätigt an den Bildschirmfotos
des nächsten Laufs.

- **UI-30.1 Stundenbühne am iPad.** Oben der Tag als Zeitstrahl in Glas (wie UI-29.2), links davon ein runder Knopf
  für die Liste der Stunden (UI-23 bleibt: die Seitenleiste ist aufklappbar). Darunter die Bühne (deckend, Radius 30):
  Kapsel „Jetzt · noch 23 Min.“, Thema 40 pt halbfett, Klasse · Fach · Stunde · Raum, Fortschrittslinie, das Material
  als große Vorschaubilder in Reihenfolge (das erste mit Rahmen im Akzent), darunter „Bereitlegen“ und „Danach“ als
  ruhige Flächen. Sitzplan und Tafel als Kapseln oben rechts in der Bühne.
- **UI-30.2 Die Smartboard-Leiste wird zur runden Leiste.** Eine schwebende Glaskapsel (Höhe 76, Radius 38, unten 16
  pt Rand) statt der bisherigen Leiste (UI-28.4): links die Vorschau mit grünem Punkt für „verbunden“, dann Material,
  Tafel, Klasse und Dunkel als Knöpfe aus Symbol und kurzem Wort, nach einem Trenner Timer und Arbeitsform. Kein Text
  bricht um; reicht die Breite nicht, fallen zuerst die Wörter weg, die Symbole bleiben (Ziel ≥ 44 pt).
- **UI-30.3 Regieansicht bei verbundenem Zweitbildschirm.** Links groß ein Live-Bild dessen, was die Klasse sieht
  (FR-11.5), darauf wird mit dem Stift geschrieben wie in Anzeige und Tafel; darunter die Seiten- oder Folienleiste und
  die Stiftwerkzeuge mit Abdecken, Tafel und Dunkel. Rechts eine Spalte ruhiger Kästen: Restzeit, Timer, Arbeitsform,
  Sitzplan, Danach. Die runde Leiste entfällt hier, ihre Funktionen stehen in der Spalte.
- **UI-30.4 Wechsel.** Mit dem Verbinden wechselt die geöffnete Stunde ohne Handgriff in die Regieansicht, beim Trennen
  zurück in die Stundenbühne – mit der Überblendung aus UI-14. Bei reiner Bildschirmspiegelung gibt es keine
  Regieansicht: die Klasse sähe sonst die Bedienung. Entschieden nach FR-6.2, von Andreas delegiert.
- Richtung B (Stunden als Kartenstapel) ist verworfen, siehe unten.

**Kontext:** Rückmeldung vom 2026-12-13 mit Bildschirmfoto: Die Smartboard-Leiste bricht am iPad Wörter Buchstabe für
Buchstabe um (Sofortkorrektur in PR #67). Zusammen mit UI-29 wollte Andreas auch für das iPad ein Mockup.

**Verworfene Varianten:**
- *B · Kartenstapel (Stunden als Wallet-Karten, Wischen zur nächsten):* Vorzug: am schnellsten im Stehen. Verworfen,
  weil der Tag nicht im Blick ist und iPad und Mac auseinanderliefen.
- *Nur C:* Vorzug: man sieht immer, was vorne zu sehen ist. Verworfen ohne Zweitbildschirm, weil die linke Hälfte dann
  leer bliebe.
- *Ist-Zustand (Liste und Detail mit schwebender Leiste, UI-28):* Vorzug: kein Umbau. Verworfen, weil die Leiste schon
  in der Breite scheitert und die Stunde nicht nach vorn tritt.

**Konsequenzen:** Ändert UI-28.4 (Form der Leiste) und die Detailansicht der Tagesansicht im Unterricht (UI-4, UI-5).
Stundenbühne und Zeitstrahl werden zwischen Mac (UI-29) und iPad geteilt; Plan 24 baut sie zuerst für den Mac, das
iPad folgt in einem eigenen Teilplan. Die Regieansicht braucht ein Live-Bild des Zweitbildschirms in voller Größe
statt des kleinen Vorschaubilds; Aufwand hoch.

**Revisit if:** Andreas sieht die Ansichten am Gerät, oder der Wechsel beim Verbinden stört im Unterricht.

*Geändert 2026-12-31 (UI-49, delegiert):* Zu UI-30.1: „Material hinzufügen“ ist eine Kachel, Sitzplan und „…“ stehen als große
Knöpfe in der Bühne. Zu UI-30.2: Die Leiste ist 84 pt hoch mit Radius 24. Zu UI-30.3: Im Live-Bild wird nicht mehr
geschrieben; Anzeige und Tafel öffnen als Vollbild. Aufbau der Regieansicht: UI-49.1.

*Geändert 2026-12-16 (Review-Behebung, delegiert):* Zu UI-30.1: An leeren Tagen stehen Stand der Quelle und „Material ohne Stunde“ über der Aussage
(UI-13). Zu UI-30.2: Der gewählte Knopf der runden Leiste hat Fläche und Inhalt nach den Rollen aus UI-8 (Text- und
Grundfarbe des Themas) statt der Systemfarben; das ersetzt „deckend primary“ vom 2026-12-13. Die Timer-Knöpfe sind am
iPad mindestens 44 × 44 pt, „Beenden“ ist nicht destruktiv. „Standbild“ ohne Kamerabild sagt „Noch kein
Kamerabild …“.

---

### UI-31 — Sitzpläne als eigener Hauptbereich

- category: navigation
- Constrained by: UI-2, UI-23, UI-26, FR-22, ADR-0021, ADR-0024

**Entscheidung:** „Sitzpläne“ (`rectangle.grid.3x2`, das Symbol des Sitzplans in der Smartboard-Leiste) ist der sechste
Hauptbereich, in der Leiste und in der Seitenleiste zwischen „Arbeitszeit“ und „Einrichten“; „Einrichten“ bleibt der
letzte Eintrag (UI-23). Aufbau der Übersicht und der Klassenseite seit 2026-12-30: UI-38. Der Bereich zeigt die Klassenübersicht, die bisher unter „Einrichten › Klassen“ stand
(Titel „Sitzpläne“), mit Klassenliste, Sitzplänen und Sitzregeln je Klasse; der Eintrag unter „Einrichten“ entfällt, es
gibt einen Ort und keinen zweiten Weg. In der Liste einer Klasse öffnet „Sitzplan ansehen“ (`person.3.sequence`, wie der
Knopf in der Stunde) dasselbe Blatt wie in der Unterrichtsstunde (UI-24.1): lesend, „Sicht der Klasse“, „Drucken …“,
„Am Smartboard zeigen“ mit Rückfrage (ADR-0024). Der Knopf erscheint nur, wenn die Klasse mindestens eine Person hat.
Am Mac wählt ⌘5 „Sitzpläne“ und ⌘6 „Einrichten“ (UI-26.1). Der Hilfeknopf der Übersicht bleibt beim Thema Datenschutz.
Beschluss von Andreas am 2026-12-17 („globale Funktionen, Sitzpläne usw. sollten im Menü auch auftauchen, nicht so
versteckt“); Name, Ort in der Reihenfolge, Symbol und Knopf delegiert.

**Kontext:** Ist-Zustand: Klassenliste, Sitzpläne und Sitzregeln liegen unter „Einrichten › Klassen“, ansehen lässt sich
ein Sitzplan nur aus einer Stunde heraus. Die frühere, nur delegierte Festlegung „kein sechster Bereich“ (Teilplan 21,
PRD-Changes 2026-12-12) ist damit abgelöst. Sie stützte sich auf die Sorge, ein Bereich „Klassen“ sähe nach
Schülerverwaltung aus (Out of Scope); der Name „Sitzpläne“ nennt das Werkzeug, nicht die Personen.

**Verworfen, jeweils mit Vorzug:**
- Bereich „Klassen“: kürzer und umfasst auch die Klassenliste. Aber er sähe nach Schülerverwaltung aus, und die ist
  ausdrücklich nicht Teil des Produkts.
- Zweiter Weg zusätzlich zu „Einrichten › Klassen“: niemand sucht den alten Ort vergeblich. Aber zwei Orte für dasselbe,
  mit zwei Navigationsstapeln, die dieselbe Klasse zugleich offen halten können.
- Nur ein Menüeintrag am Mac (Menü „Darstellung“ oder eigenes Menü): die iPad-Leiste bleibt bei fünf Einträgen. Aber am
  iPad bliebe der Sitzplan so versteckt wie vorher.

**Konsequenzen mit Kosten:**
- Sechs Einträge in Leiste und Seitenleiste. Im Hochformat zeigt die iPad-Leiste schon heute nur drei Bereiche und den
  Überlauf-Pfeil (CI-Bildschirmfotos vom 2026-12-16); „Sitzpläne“ liegt dort ebenfalls im Überlauf.
- Am Mac rückt „Einrichten“ von ⌘5 auf ⌘6; wer ⌘5 gewohnt war, landet jetzt in „Sitzpläne“.
- Die Übersicht bleibt als Tab stehen, solange die App läuft; ändern sich die Klassen des Stundenplans oder der Tag,
  baut sie sich neu auf (eine offene Klasse schließt dann).
- Ein Sitzplan lässt sich jetzt auch außerhalb einer Stunde am Smartboard zeigen. Er schließt dann erst, wenn eine
  laufende Stunde endet oder eine andere Klasse folgt (FR-22.6), sonst über „Am Smartboard ausblenden“ im Blatt oder
  „Schließen“ in der Smartboard-Leiste.
- Am Gerät bestätigen (UI-2).

**Revisit if:** „Einrichten“ zieht am Mac in die Einstellungen (⌘,) um (dann rückt „Sitzpläne“ ans Ende), weitere
Bereiche kommen dazu (dann die Leiste insgesamt prüfen), oder Lehrkräfte suchen die Klassenliste weiter unter
„Einrichten“.

### UI-32 — iPhone: Lücken füllen statt Uhr bedienen

- category: navigation
- Constrained by: UI-2, UI-15, UI-19, FR-20.10, FR-20.11, FR-20.12, ADR-0025

**Entscheidung:** Das iPhone hat drei Bereiche in der Tab-Leiste: „Heute“, „Auswertung“ und „Einrichten“. „Heute“ ist
eine Spalte aus drei Karten: oben die Uhr („Was machst du gerade?“, UI-19), darunter der Tagesrückblick, darunter der
Korrekturstapel. Eine Lücke steht als Zeile mit Zeitspanne und Dauer, darunter drei vorgeschlagene Tätigkeiten als Kapseln
und, randlos, „Andere Tätigkeit“ und „Frei“ – „Frei“ trägt nichts ein und soll nicht wie eine vierte Tätigkeit aussehen.
Ein Tipp trägt ein, ohne Blatt und ohne Rückfrage; „Rückgängig“ steht sechs Sekunden unten
(UI-19). Ist der Tag erklärt, steht dort „Keine offene Lücke“. „Auswertung“ ist die vorhandene Ansicht ohne Uhr. In der
Live-Aktivität steht bei einem Stapel „Heft fertig“ gefüllt neben „Stoppen“. Einen Stapel entfernt die App erst nach
Rückfrage, weil sein Stand nicht zurückzuholen ist. Geprüft mit dem Skill `apple-design` am Code. Delegiert, 2026-12-29; am Gerät bestätigen (UI-2).

**Kontext:** Ist-Zustand: kein iPhone. Die Uhr aus UI-19 verlangt, dass man an sie denkt; vergessene Zeiten lassen sich
nur im Blatt „Nachtragen“ mit fünf Feldern nachholen. Der Stundenplan erklärt den größten Teil des Schultags schon.

**Verworfen, jeweils mit Vorzug:**
- Nur die Uhr, wie am iPad: vertraut und am schnellsten gebaut. Aber sie löst das Vergessen nicht.
- Zeitstrahl des Tages mit Ziehen: zeigt den Tag auf einen Blick. Aber Ziehen ist auf dem Telefon ungenau und mit
  VoiceOver schwer zu bedienen.
- Alle Tätigkeiten je Lücke zeigen: kein zweiter Tipp für seltene. Aber acht Knöpfe je Lücke verdecken den Tag.

**Konsequenzen mit Kosten:**
- Drei Vorschläge können falsch liegen; dann kostet es zwei Tipps mehr.
- Die Uhr sieht am iPhone anders aus als am iPad (Knöpfe ohne Symbol, schmaler).
- „Frei“ und Stapel fehlen am iPad (Q-105).

**Revisit if:** Testerinnen füllen Lücken meist über „Andere Tätigkeit“ (dann Vorschläge ändern), oder der Rückblick soll
auch am iPad erscheinen.

*Geändert 2026-12-29 (UI-33):* „Heute“ ist keine Spalte aus drei Karten mit der Uhr oben mehr. Die drei Bereiche, die
Antworten je Lücke, „Rückgängig“ und die Live-Aktivität gelten weiter.

### UI-33 — iPhone „Heute“: Der Tag ist ein Band, eine Lücke ein Loch darin

- category: 1
- Constrained by: UI-7, UI-10, UI-11, UI-14, UI-28, UI-32, FR-20.10, FR-20.11, ADR-0025

**Entscheidung:** „Heute“ zeigt zuerst den Tag, nicht die Uhr. Von oben nach unten:
- **Wochenleiste:** heute und die sechs Tage davor. Ein Ring unter dem Tag heißt: hier ist noch eine Lücke offen. Bei
  Bedienungshilfe-Größen steht dort das Menü „Tage mit Lücken“.
- **Arbeitszeit des Tages** in der Größe des Detailtitels. Jede Antwort lässt die Zahl sichtbar wachsen.
- **Tagesband**, 72 pt hoch: gehaltener Unterricht im Akzent mit der Klasse, kommender Unterricht getönt, Einträge in der
  Farbe ihrer Tätigkeit mit Symbol, „Frei“ nur als Kontur, Lücken als offene Stelle mit gestricheltem Rand und Plus. Die Lücke, nach
  der gefragt wird, ist getönt und durchgezogen umrandet. Ein Tipp auf eine Lücke fragt nach ihr, ein Tipp auf einen
  Eintrag öffnet ihn. Es wird nur getippt, nie gezogen.
- **Eine Frage auf einmal:** Zeitspanne, Dauer und drei Tätigkeiten als Kacheln mit Symbol; randlos darunter „Andere
  Tätigkeit“ und „Frei“. Nach einer Antwort folgt die nächste Lücke.
- **Korrekturstapel ohne Karte:** Die Hefte stehen als Striche nebeneinander, fertige in der Farbe der Korrektur; ab 61
  Heften ein durchgehender Balken. „Heft fertig“ geht über die ganze Breite.
- **Die Uhr** steht als Glasleiste über den Tabs, in jedem Bereich: links „Was machst du gerade?“ oder Tätigkeit, Klasse
  und Dauer, rechts Start (Menü) oder Stopp. Ein Tipp auf den Text öffnet ein Blatt mit Klasse, Fach und allen Tätigkeiten.

Geprüft mit dem Skill `apple-design` am Code und an echten Bildern aus dem Simulator (hell, dunkel, sehr große Schrift; Lauf
52620512722). Delegiert, 2026-12-29, auf den Wunsch „mach sie richtig geil“; am Gerät bestätigen (UI-2).

*Geändert 2026-12-30 (delegiert):* Auch die laufende Erfassung im Tagesband und in der Liste öffnet auf Tipp ihr Blatt. Vorher
tat sie als einzige nichts.

**Kontext:** Ist-Zustand (UI-32) waren drei Karten. Oben nahm die Uhr rund ein Drittel des Bildschirms ein, obwohl die App
gerade ohne Uhr auskommen soll. Bei zwei Lücken standen neun gleich aussehende Kapseln untereinander, der Tag selbst war
nirgends zu sehen, und nach der letzten Antwort änderte sich fast nichts. Vier Aufbauten in echter iPhone-Breite (393 pt)
mit den Beispieldaten der App verglichen, hell und dunkel; HTML-Nachbau, keine echten Renderings.

**Verworfen, jeweils mit Vorzug:**
- Uhr zuerst (UI-32): am schnellsten zu starten. Aber die Lücken, um die es geht, beginnen erst in der Mitte.
- Zeitachse von oben nach unten: zeigt jede Stunde mit Fach und lässt Platz für Text. Aber der Tag ist länger als der
  Bildschirm, und bei zwei Lücken stehen wieder zwei Knopfgruppen da.
- Eine Frage füllt den Bildschirm: größte Trefferflächen, am schnellsten beantwortet. Aber der Tag ist nicht zu sehen, und
  ohne Lücke bleibt der Bildschirm leer.
- Zeitstrahl mit Ziehen (schon in UI-32): bleibt verworfen, das Band ist nur zum Tippen.

**Konsequenzen mit Kosten:**
- Eine zweite Lücke ist nicht sofort beantwortbar; sie kommt nach der ersten oder nach einem Tipp im Band.
- An langen Tagen (etwa mit Elternabend) werden die Stücke schmal; dann fehlen Klasse und Symbol. Dieselben Zeiten stehen
  ausklappbar unter „Zeiten des Tages“ als Text, Einträge dort mit ganzer Zeile zum Antippen; bei Bedienungshilfe-Größen
  ersetzt diese Liste das Band und steht unter der Frage. Lücken behalten 44 pt Trefferfläche.
- Nach einer Antwort nimmt die nächste Frage 0,35 s lang keinen Tipp an, damit ein Doppeltipp nicht zwei Lücken füllt.
- Vier Kachelsymbole erreichen hell nur etwa 2,6:1 auf der Kachel; das Wort darunter trägt die Bedeutung (UI-11).
- Schrift im Band, in der Wochenleiste und in der Uhr-Leiste wächst nur bis zur größten Größe vor den Bedienungshilfen.
- Der Akzent trägt die größte Fläche; ein frei gewählter Akzent kann einer Tätigkeitsfarbe gleichen (Q-49).
- Die Uhr sagt ihre Tätigkeit nur noch in einer Zeile; „Wechseln zu“ braucht einen Tipp mehr (Blatt).

**Revisit if:** Testerinnen halten das Band für eine Anzeige und tippen nicht hinein, oder die Uhr-Leiste stört in
„Auswertung“ und „Einrichten“.

### UI-34 — iPad: Schnellzugriff als eigener Eintrag am Ende der Leiste

- category: navigation
- Constrained by: UI-2, UI-6, UI-11, UI-14, UI-15, UI-23, UI-28, UI-30.1, UI-31, FR-23

**Entscheidung:** Die Leiste am iPad endet mit einer Lupe, getrennt von den sechs Bereichen: „Schnellzugriff“, mit
Tastatur ⌘K. Der Mac behält seine sechs Bereiche, Menüs und Kürzel (eigene Form seit 2026-12-30: UI-40). Das Suchfeld steht immer sichtbar unter dem Titel
(im ersten Bild vom 2026-12-30 war es zu einer zweiten Lupe geschrumpft); die Tastatur erscheint erst beim Antippen
oder mit ⌘K. Ohne Eingabe steht von oben nach unten:
- **Jetzt / Als Nächstes:** eine deckende Fläche wie die Stundenbühne (Radius 30) mit Kapsel „Jetzt · noch 25 Min.“ oder
  „Als Nächstes“, Klasse und Fach, Zeit, Thema; darunter höchstens vier Materialkacheln, die erste mit Akzentrahmen,
  und die Kapseln „Tafel“ und „Stunde zeigen“.
- **Angeheftet**, **Zuletzt geöffnet**, **Klassen**, **Schnell erledigt** als Kacheln in einem Raster, das der Breite
  folgt: Titel im Akzent, eine Zeile darunter in Textfarbe. Leere Abschnitte fehlen.
- Knopf „…“ oben rechts an jeder Materialkachel, ebenso gedrückt halten: „Anheften“ bzw. „Nicht mehr anheften“, und
  solange eine Stunde läuft „In die laufende Stunde legen“. Nur gedrückt halten wurde verworfen: ruhigere Kacheln, aber
  niemand fände das Anheften (`apple-design`, Kontextmenüs).

Mit Eingabe stehen dieselben Kacheln als Treffer: Material, Stunden, Bereiche. Alles öffnet in „Heute“; eine eigene Anzeige
gibt es hier nicht. Bei großer Schrift brechen Kacheln und Knöpfe um, gekürzt wird nichts.

Delegiert, 2026-12-29; ohne Rendering gebaut, am Gerät bestätigen (UI-2).

**Kontext:** Material von gestern oder aus einer anderen Klasse brauchte am iPad bis zu fünf Schritte: „Heute“, Tag
blättern, Liste, Stunde, Kachel. Aus „Vorbereiten“ oder „Sitzpläne“ führte kein direkter Weg zurück in die laufende
Stunde. Die Leiste hat schon sechs Einträge (UI-31).

**Verworfen, jeweils mit Vorzug:**
- Eigene Anzeige im Schnellzugriff: Man bliebe, wo man ist. Aber Zweitbildschirm und Zoom-Übergang bekämen einen
  zweiten Gastgeber, und nach „Fertig“ stünde man nicht in der Stunde.
- Schwebendes Blatt über jedem Bereich: am schnellsten erreichbar. Aber es stört sich mit offenen Blättern und Vollbildern.
- Ein neuntes Anheften verdrängt das älteste: kein gesperrter Menüpunkt. Aber Angeheftetes verschwände unbemerkt.

**Konsequenzen mit Kosten:**
- Ein siebter Eintrag in der Leiste; hochkant rücken die Bereiche enger zusammen oder hinter den Pfeil.
- Ein Material aus dem Schnellzugriff wechselt den Bereich; zurück geht es über die Leiste.
- Acht Plätze sind eine feste Grenze; ab dann steht „Anheften (alle 8 Plätze belegt)“ ausgegraut im Menü.
- „Klassenbildschirm zeigen“ ist ohne verbundenen Bildschirm ausgegraut und nennt den Grund.
- Während einer offenen Anzeige oder Tafel wirkt ⌘K nicht.
- Angeheftetes und Verlauf gibt es je Gerät, nicht abgeglichen (FR-23.2).

**Revisit if:** Testerinnen suchen Material weiter über die Tage in „Heute“, die Leiste wird hochkant zu eng, oder der
Mac soll dieselbe Suche bekommen (FR-3.7).

### UI-35 — iPad: Bereiche öffnen mit der passenden Stunde, die Bühne nutzt ihre Höhe

- category: 1
- Constrained by: UI-3, UI-4, UI-6, UI-11, UI-13, UI-28.7, UI-28.11, UI-30.1, FR-3, FR-4.4, FR-15.2

**Entscheidung:** Kein Bereich beginnt am iPad quer mit einer leeren rechten Hälfte.
- **Vorauswahl:** „Vorbereiten“ öffnet mit der laufenden, sonst der nächsten Stunde der Woche, nach einem Wochenwechsel
  mit der ersten der neuen Woche. „Jahresplan“ öffnet den Plan zu dieser Stunde, sonst den ersten. Nur bei regulärer
  Breite; eine eigene Wahl bleibt immer stehen.
- **Wochenspalte** 340 bis 440 pt, ideal 380. ‹ „Diese Woche“ › steht als Glaskapsel fest über der Liste. Passen
  „8b · Englisch“ und die Uhrzeit nicht nebeneinander, steht die Zeit darunter; Titel und Thema werden nicht mehr gekürzt.
- **Stundenbühne:** Die Fläche füllt die Höhe bis zur Smartboard-Leiste. Unter den Kacheln steht „Letzte Stunde · Di., 17.
  Nov.“ als ruhige Fläche mit dem Material der vorigen Stunde dieser Klasse in diesem Fach; ein Tipp öffnet es.

Delegiert, 2026-12-29; ohne Rendering gebaut, Breiten und Abstände am Gerät bestätigen (UI-2).

**Kontext:** Vorbereiten und Jahresplan zeigten beim Öffnen rechts nur den Hinweis, etwas zu wählen. In der schmalen
Wochenspalte waren Titel oder Uhrzeit gekürzt, und das Blättern verschwand im Überlauf der Werkzeugleiste. Die Bühne
endete bei zwei Kacheln auf halber Höhe, und der Anschluss an die letzte Stunde kostete mehrere Tipps.

**Verworfen, jeweils mit Vorzug:**
- Zuletzt gewählte Stunde merken: vertraut nach dem Zurückkehren. Aber am nächsten Morgen zeigt sie die falsche.
- Auch im schmalen Fenster vorauswählen: einheitlich. Aber dort schöbe sich das Detail ungefragt über die Liste.
- „Letzte Stunde“ zeigt die letzte Stunde *mit* Material: seltener leer. Aber dann steht unter „Letzte Stunde“ eine ältere.
- „Letzte Stunde“ als große Kacheln: sofort erkennbar. Aber sie konkurrieren mit dem Material von heute.

**Konsequenzen mit Kosten:**
- Die Wochenliste verliert oben eine Zeile an die feste Leiste, das Stundendetail in Vorbereiten einige Punkt Breite.
- Lange Fächernamen machen Wochenzeilen zweizeilig; die Zeilen sind dann verschieden hoch.
- Hatte die vorige Stunde kein Material, fehlt der Abschnitt ohne Erklärung.
- Ist die laufende Woche vorbei, ist ihre letzte Stunde gewählt, nicht die nächste Woche.

**Revisit if:** Testerinnen tragen Angaben versehentlich in die vorausgewählte Stunde ein, oder „Letzte Stunde“ fehlt zu
oft, weil dazwischen Stunden ohne Material liegen.

---

### UI-36 — Material über den Titel der Anzeige wechseln

- category: 1
- Constrained by: UI-4, UI-20, UI-30, FR-5

**Entscheidung:** Hat die Stunde mehr als ein Material, das die Anzeige selbst zeigt, ist der Titel am iPad ein Menü mit
allen davon, das gezeigte mit Häkchen. Ein Tipp wechselt, ohne die Anzeige zu schließen; die Notizen des vorigen werden
gespeichert wie bei „Fertig“. In der Regieansicht (UI-30) entfällt das Menü, dort stehen die Kacheln daneben. „Fertig“
schließt sofort, geschrieben wird im Hintergrund. Delegiert.
*Geändert 2026-12-31 (UI-49):* Auch aus der Regieansicht öffnet die Anzeige als Vollbild; das Menü steht deshalb immer da.

**Kontext:** Vom Arbeitsblatt zur Präsentation waren es drei Schritte: „Fertig“, Kachel suchen, tippen. Der Titel als Menü
ist das Muster des Systems für „dieses Dokument und seine Geschwister“ (`toolbarTitleMenu`).

**Verworfen, jeweils mit Vorzug:**
- Reiter über dem Dokument — jedes Material sichtbar; aber eine Zeile weniger für das Blatt, auch wenn man nie wechselt.
- Zur Seite wischen — schnellste Geste; aber Wischen blättert schon.
- „Tafel“ im selben Menü — alles an einem Ort; aber die Tafel ist eine andere Ansicht mit eigenem Zustand, und die
  Smartboard-Leiste darunter führt schon zu ihr.

**Konsequenzen mit Kosten:**
- Zwischen zwei Materialien zeigt der Zweitbildschirm kurz den Klassenbildschirm, bis das neue geladen ist.
- Den kleinen Pfeil am Titel muss man einmal entdecken; die Hilfe nennt ihn.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte wechseln häufig zwischen mehr als fünf Materialien.

---

### UI-37 — iPhone: Wischen führt zurück und blättert

- category: navigation
- Constrained by: UI-14, UI-28.11, UI-32, UI-33, FR-20.10, ADR-0025

**Entscheidung:** Auf den Wunsch von Andreas („Navigation mit zurück wischen usw.“), Einzelheiten delegiert, 2026-12-29:
- **Orte sind Seiten, Eingaben sind Blätter.** „Einträge“ und die Einstellungen der Arbeitszeit schieben sich am iPhone als
  Seite herein; ein Wisch vom linken Rand oder „Zurück“ führt zurück. Was „Abbrechen“ und „Sichern“ hat (Nachtragen, Eintrag
  ändern, neuer Stapel), bleibt ein Blatt. Die Einstellungen haben als Seite kein „Sichern“: Änderungen gelten sofort.
- **„Heute“:** Die sieben Tage liegen nebeneinander. Nach rechts wischen zeigt den Tag davor, nach links geht es Richtung
  heute. Die Seite folgt dem Finger und rastet ein, die Wochenleiste wandert mit. „Rückgängig“ führt zum Tag der Antwort.
- **„Auswertung“:** Dieselben Richtungen blättern durch Wochen, Monate und Schuljahre, mit dem Übergang aus UI-28.11.
- Jeder Wechsel ist kurz zu spüren. Wochenleiste und Pfeile bleiben: Wischen ist nie der einzige Weg.

**Kontext:** Bisher öffnete am iPhone fast alles als Blatt; zurückwischen ging nur in „Einrichten“. Für den Tag davor
musste man die kleine Zahl oben treffen.

**Verworfen, jeweils mit Vorzug:**
- Zwischen den drei Bereichen wischen: ein Finger für alles. Aber dieselbe Geste blättert schon Tage, und Tab-Leisten
  wischen am iPhone nirgends.
- Auch Eingaben als Seite: überall dieselbe Geste. Aber ein Wisch verwürfe Eingetipptes, ohne dass es jemand merkt.
- Lücken wegwischen für „Frei“: schnell. Aber die Geste ist nicht zu sehen und stieße mit dem Tageswechsel zusammen.

**Konsequenzen mit Kosten:**
- Die App rechnet bei jeder Änderung sieben Tage statt einem.
- Die Auswertung folgt dem Finger nicht; sie blättert erst beim Loslassen.
- Das Band (UI-33) bleibt nur zum Tippen; ein Wisch darüber wechselt den Tag.
- Am Gerät bestätigen (UI-2).

**Revisit if:** Testerinnen wechseln beim Scrollen versehentlich den Tag.

### UI-38 — Sitzpläne: Klassen als Kacheln mit Miniatur, auf der Klassenseite der Sitzplan zuerst

- category: navigation
- Constrained by: UI-5, UI-9, UI-10, UI-13, UI-24, UI-31, FR-22.1, ADR-0021

**Entscheidung:** Delegiert, 2026-12-30, nach drei Rückmeldungen aus TestFlight:
- **Übersicht:** Jede Klasse ist eine Kachel mit der Miniatur ihres Sitzplans, darunter Klasse, Name des Sitzplans und Zahl
  der Personen. Die Miniatur zeigt den aktuellen, sonst den ersten Sitzplan in Lehrersicht: belegte Plätze kräftig, freie
  zurückgenommen, unten die Tafel, **keine Namen**. Fehlen Namen oder Sitzplan, sagt die Kachel das.
- **Klassenseite:** Zuoberst der Sitzplan groß und mit Namen, darunter „Sitzplan ansehen“, „Sitzplan bearbeiten“ und „Neuer
  Sitzplan“. Weitere Sitzpläne folgen als Kacheln, zuletzt die Namen in so vielen Spalten, wie passen.
- **Löschen** steht sichtbar unter „…“ am Sitzplan und als „Person löschen“ im Blatt der Person, dazu im Kontextmenü.
- Reicht die Breite nicht für lesbare Namen (72 pt je Platz), steht oben die Miniatur statt des Rasters.

**Kontext:** Ist-Zustand war eine Systemliste: in der Übersicht schmale Zeilen mit „n Personen“ am rechten Rand, in der
Klasse bis zu 35 Namen in voller Breite und die Sitzpläne erst darunter. Der Bereich heißt „Sitzpläne“ und zeigte auf den
ersten beiden Ebenen keinen.

**Verworfen, jeweils mit Vorzug:**
- Liste behalten und nur die Abschnitte tauschen: kleinster Eingriff, Wischen bleibt. Aber die Übersicht bliebe leer, und
  die Namen füllten weiter eine Spalte über die ganze Breite.
- Zwei Spalten, links Namen, rechts Sitzplan: alles auf einen Blick. Aber hochkant und in schmalen Fenstern bleibt für
  beide zu wenig; der Bearbeitungsbereich im Editor zeigt „Ohne Platz“ schon daneben.
- Klasse öffnet gleich den Editor: ein Tipp weniger. Aber ohne Namen gibt es nichts zu setzen, und ein Tipp verschöbe
  versehentlich jemanden.
- Namen in der Miniatur: gleich lesbar. Aber die Übersicht zeigt bewusst keine Namen (ADR-0021).

**Konsequenzen mit Kosten:**
- Wischen zum Löschen entfällt auf beiden Ebenen; der Weg führt über „…“ oder das Blatt.
- Die Übersicht liest bei jeder Änderung die Sitzpläne aller Klassen, in einem Zug (`seatingPlansByClass`).
- Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte suchen die Namensliste, oder die Miniaturen ähneln sich zu sehr, um beim Finden zu helfen.

*Geändert 2027-01-02 (delegiert):* Die Namen stehen als Tabelle statt in Spalten, „Person löschen“ unter „…“ der Zeile (UI-60).

### UI-39 — Formulare am Mac: gruppiert wie am iPad, Seiten mit begrenzter Breite

- category: 8
- Constrained by: UI-26, UI-28.8

**Entscheidung:** Delegiert, 2026-12-30, nach zwei Rückmeldungen vom Mac: Jedes `Form` nutzt den gruppierten Stil. Seiten
unter „Einrichten“ sind höchstens 720 pt breit und mittig, der Grundton füllt das Fenster. Im Wochen-Dialog stehen Thema und
Notizen je unter einer eigenen Überschrift über die ganze Breite; Beschriftung und Feld eines Leistungsnachweises stehen
nebeneinander.

**Kontext:** Ohne Angabe zeichnet SwiftUI ein `Form` am Mac als zweispaltiges Raster mit rechtsbündiger Beschriftung. In
„Einrichten“ schrumpften Ziele zu kleinen Knöpfen mit weißen Balken darüber und darunter, im Wochen-Dialog waren Felder
abgeschnitten. Fünf Blätter hatten den gruppierten Stil schon.

**Verworfen, jeweils mit Vorzug:**
- Zweispaltiges Raster behalten und nachbessern: der ältere Mac-Stil. Aber die Systemeinstellungen sind längst gruppiert,
  und Seiten mit Zielen lassen sich darin nicht abbilden.
- Volle Fensterbreite: kein leerer Rand. Aber Beschriftung und Wert stehen in einem breiten Fenster weit auseinander.

**Konsequenzen mit Kosten:**
- Neue Formulare brauchen `.formStyle(.grouped)`, Seiten dazu `settingsPageWidth()`; am iPad ändert beides nichts.
- Neben der mittigen Spalte reagiert das Scrollrad nicht.
- Am Gerät bestätigen (UI-2).

**Revisit if:** „Einrichten“ zieht am Mac in die Einstellungen (⌘,) um.

### UI-40 — Mac: Schnellzugriff als Befehlspalette über dem Fenster

- category: navigation
- Constrained by: UI-8, UI-11, UI-26, UI-34, FR-23.4

**Entscheidung:** Delegiert, 2026-12-30. ⌘K legt eine 640 pt breite Palette (Glas im Grundton, Radius 22) oben mittig über das
abgedunkelte Fenster. Oben das Suchfeld mit Fokus, darunter Zeilen in Gruppen, unten die drei Tasten ↑↓, ↩ und esc.
- **Reihenfolge ohne Eingabe:** laufende oder nächste Stunde (höchstens vier Materialien, „Tafel“, „Stunde zeigen“),
  Angeheftet, Zuletzt geöffnet, Handgriffe, Klassen. Mit Eingabe: Material, Stunden, Bereiche, Handgriffe.
- **Wahl:** Die gewählte Zeile ist im Akzent gefüllt. Der Zeiger tönt nur, er wählt nicht. Der Fokus bleibt im Suchfeld.
- **Anheften** steht als Nadel an der gewählten und der überfahrenen Zeile, dazu im Kontextmenü.
- **Einstiege:** oben in der Seitenleiste ein Knopf in Form eines Suchfelds mit „⌘K“, dazu der Menüeintrag in „Darstellung“.

**Kontext:** Der Schnellzugriff vom iPad fehlte am Mac. Am Mac liegen die Hände auf der Tastatur; die HIG empfiehlt, die Suche
oben in der Seitenleiste anzubieten und beim Öffnen gleich ins Feld zu setzen (`search-fields.md`).

**Verworfen, jeweils mit Vorzug:**
- Eigener Eintrag wie am iPad (UI-34): eine Form für beide. Aber der Bereich wechselte schon beim Suchen, und ⌘1 bis ⌘6
  verlören ihre Entsprechung.
- Blatt (`sheet`): Abdunkeln und Esc vom System. Aber es schiebt sich langsam herein, und ein Klick daneben schließt nicht.
- Eigenes schwebendes Fenster (`NSPanel`) wie Spotlight: auch über anderen Apps. Aber Erscheinungsbild, Datenort und Fokus
  müssten in ein zweites Fenster getragen werden.
- Kacheln wie am iPad: größere Vorschau. Aber Pfeiltasten brauchen eine eindeutige Reihenfolge.

**Konsequenzen mit Kosten:** Zwei Oberflächen für einen Bereich, gemeinsam sind Modell, Suche und Verlauf. Über einem offenen
Blatt bleibt ⌘K ohne Wirkung. Am Gerät bestätigen (UI-2): Tastatur und VoiceOver zeigt kein Bildschirmfoto.

**Revisit if:** Lehrkräfte wollen den Schnellzugriff aus anderen Apps öffnen.

### UI-41 — Mac: Übersicht mit „Jetzt“ über die ganze Breite

- category: 1
- Constrained by: UI-6, UI-11, UI-13, UI-28, UI-29, FR-4.1

**Entscheidung:** Delegiert, 2026-12-30; ändert UI-29.1. „Jetzt“ steht oben über die ganze Breite: Klasse · Fach in einer
Zeile (34 pt), Thema, Zeit, Restzeit-Ring, bis zu vier Materialien, „Stunde zeigen“ und „Danach“. Darunter drei Spalten
gleicher Höhe: „Heute“ (Thema in zweiter Zeile), „Noch offen“ (fünf Stunden, zweizeilig) und übereinander „Arbeitszeit“ und
„Bald“. An Tagen ohne Stunden entfällt „Heute“. Jede Kachel ist so hoch wie ihr Inhalt, die Seite scrollt bei Bedarf und ist
höchstens 1240 pt breit. Zeilen, die sich öffnen lassen, tönen sich unter dem Zeiger.

**Kontext:** Das Kachelgitter füllte immer die Fensterhöhe. In den Bildern des Mac-Laufs standen große leere Flächen neben
gekürzten Materialnamen, „9c · Mathematik“ brach um, und von den offenen Stunden waren nur vier zu sehen.

**Verworfen, jeweils mit Vorzug:**
- Gitter behalten und nur die Schrift verkleinern: kleinster Eingriff. Aber die leeren Flächen blieben.
- „Jetzt“ als Bühne mit Tafel und Glasspalte: ein Klick weniger. Aber zwei Bühnen verwischen, wo man gerade ist.

**Konsequenzen mit Kosten:** In einem hohen Fenster bleibt unten Grundton frei. Am Gerät bestätigen (UI-2).

**Revisit if:** Die laufende Stunde hat regelmäßig mehr als vier Materialien.

### UI-42 — Mac-Feinschliff: Knopfhöhe, Leisten und Titel

- category: 8
- Constrained by: UI-14, UI-18, UI-26, UI-29, UI-35

**Entscheidung:** Delegiert, 2026-12-30, nach einer Durchsicht aller Mac-Bilder gegen die HIG:
- **Knöpfe** sind am Mac mindestens 32 pt hoch statt 44 (HIG: 28 pt); der Fokusring folgt ihrer Form.
- **Blättern** steht auch am Mac rechts, „Heute“ entfällt dort als Knopf (⌘T und Zurück bleiben); ändert UI-26.
- **Bühne:** Kapseln in der Glasspalte sind gleich breit, der Sperrhinweis bricht um.
- **Jahresplan:** Fenstertitel „Jahresplan“ statt „Frontstage“, Vorauswahl wie am iPad (UI-35). Die Liste ist eine Glasfläche
  von 240 pt neben dem Plan, in der Form des Materialregals.
- **Arbeitszeit:** Tätigkeiten als gleich breite Kacheln mit Symbol (UI-33), Umschalter und Zeitraum in einer Zeile, Pfeile ohne
  Kasten, vier gleiche Kennzahlen in einer Reihe; ändert UI-18 am Mac.

**Kontext:** Auf der Bühne standen zwei gleiche Pfeile „‹“ nebeneinander, der eine hieß Zurück, der andere Vortag. Tippflächen
vom iPad zogen Mac-Knöpfe zu großen Kästen auf. Im Jahresplan stand links vom Plan eine leere Fläche, so breit wie die
Seitenleiste (Bilder aus Lauf 52734620719): Die geteilte Ansicht in der Seitenleiste zählte deren Breite doppelt.

**Verworfen, jeweils mit Vorzug:**
- „Heute“ behalten: gewohnt aus Kalender. Aber der Titel der Übersicht heißt schon so, und Zurück führt dorthin.
- Geteilte Ansicht im Jahresplan behalten: Spalte in der Breite ziehbar. Aber die leere Fläche ließe sich nur mit einem
  Abzug nach Augenmaß schließen.
- Knöpfe mit 28 pt: Standardmaß. Aber neben Kacheln wirken sie verloren, und 32 pt trifft man leichter.

**Konsequenzen mit Kosten:** Wer Blättern links gewohnt ist, sucht einmal. Am Gerät bestätigen (UI-2).

**Revisit if:** Rückmeldungen vom Mac nennen zu kleine Knöpfe.

### UI-43 — Die Fachfarbe trägt den Tag

- category: 3
- Constrained by: UI-8, UI-11, UI-28.1, UI-29.3, UI-41

**Entscheidung:** Delegiert, 2026-12-30, nach einer Suche nach Vorbildern. Die sechs Fachfarben des Wochenrasters gelten in
allen Ansichten des Tages, vergeben unter allen Fächern des Stundenplans:
- **Mac:** „Jetzt“ und der Kopf der Bühne tragen einen Hauch der Fachfarbe (höchstens 22 %, auslaufend). In der Tagesliste
  steht je Stunde ein Streifen; die laufende liegt auf Gelb mit „noch 30 Min.“, eine vergangene trägt einen Haken.
- **Mac und iPad:** Im Zeitstrahl trägt jeder Block den Streifen. Materialkacheln ohne Vorschaubild zeigen das Symbol der Dateiart.
- **Palette (UI-40):** Treffer sind am Wortanfang fett, der übrige Titel steht beim Suchen normal. Esc leert zuerst die Eingabe und schließt dann.
- Farbe steht nie allein, das Fach steht immer daneben. Bei „Kontrast erhöhen“ entfällt der Hauch.

**Kontext:** Alle Kacheln der Übersicht hatten dieselbe Fläche, und nichts verband sie mit dem farbigen Wochenraster. Vorbilder:
Tide Guide (Apple Design Award 2026, Visuals and Graphics) nimmt seine Farben aus dem Inhalt; Things behält unter Liquid Glass
seine eigene Handschrift (MacStories); Superhuman beschreibt Rangfolge und Umschalten der Befehlspalette mit ⌘K. Apples
Galerie zum neuen Design ließ sich nicht auslesen.

**Verworfen, jeweils mit Vorzug:**
- Ganze Kacheln in der Fachfarbe: kräftiger. Aber Akzent, Gelb und Warnfarbe verlören ihre Bedeutung.
- Farben je Dateiart: schneller zu unterscheiden. Aber zwei Farbordnungen auf einer Fläche heben sich auf.
- Mehr Glas im Inhalt: näher an macOS 26. Aber Apple sieht Glas für Leisten vor, nicht für Inhalt.

**Konsequenzen mit Kosten:** Ab dem siebten Fach wiederholen sich Farben. Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte wollen ihren Fächern eigene Farben geben.

---

### UI-44 — Pause: Die Uhr steht, der Weg zurück ist der große Knopf

- category: 1
- Constrained by: UI-11, UI-15, UI-18, UI-19, UI-33, FR-20.13

**Entscheidung:** Delegiert, 2026-12-30.
- **Uhr-Karte:** Läuft die Uhr, steht „Pausieren“ (`pause.fill`, getönte Kapsel) unter dem gefüllten „Stoppen“. In der Pause
  bleibt die Karte stehen: Dauer angehalten, darüber mit Pausensymbol „Pausiert seit 14:50 · 12 Min.“; gefüllt ist dann
  „Fortsetzen“, „Stoppen“ steht getönt darunter. Beide Knöpfe sind gleich breit.
- **Leiste am iPhone, Widget, Live-Aktivität:** die nachrangige Aktion nur als Symbol, die Hauptaktion als breite Kapsel bzw.
  gefüllter Kreis. In der Pause ersetzt das Pausensymbol den farbigen Punkt.
- **Menüleiste am Mac:** `pause.circle` neben der stehenden Dauer.
- **Einträge:** zwei Zeilen; an der ersten „Danach Pause 14:50–15:05 (15 Min.)“, an einer offenen „Pausiert“.

**Kontext:** Eine angehaltene Uhr sieht aus wie eine hängende. Symbol und Wort sagen deshalb immer, dass sie pausiert.

**Verworfen, jeweils mit Vorzug:**
- Ein Knopf, der zwischen Pausieren und Fortsetzen wechselt, „Stoppen“ im Menü: ruhiger. Aber Stoppen ist die häufigste Handlung.
- Karte in der Pause grau: fällt auf. Aber Grau heißt hier „nicht verfügbar“, und Farbe allein trägt keinen Zustand.
- Beide Teile zu einer Zeile zusammenfassen: kürzer. Aber Ändern und Löschen beträfen dann zwei Einträge auf einmal.

**Konsequenzen mit Kosten:** Die Karte wird eine Zeile höher. Im kleinen Widget teilen sich zwei Knöpfe die Breite; reicht sie
nicht, bleibt vom breiten Knopf nur Wort oder Symbol. Am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte stoppen versehentlich, wenn sie pausieren wollten.

### UI-45 — Einwilligung: zwei gleiche Knöpfe, nichts vorgewählt

- category: 1
- Constrained by: ADR-0029, FR-24, FR-24.1

**Entscheidung:** Delegiert, 2026-12-30. Die Frage nach Nutzungsdaten ist ein Blatt mit Überschrift, drei kurzen Absätzen und den Wegen zu
„Das wird gesendet“ und „Datenschutz“. „Nein danke“ und „Mitmachen“ stehen nebeneinander am unteren Rand: gleiche Breite, gleicher Stil,
keiner gefüllt, keiner auf ↩, immer ohne Scrollen zu sehen. Wegwischen zählt nicht als Antwort. Unter „Einrichten“ genügt ein Schalter
für an und aus.

**Kontext:** Sonst ist bei uns die Hauptaktion gefüllt. Bei einer Einwilligung wäre das eine Lenkung; die Datenschutzkonferenz verlangt
gleichwertige Antworten (OH Digitale Dienste, Rn. 58–60, 135–137).

**Verworfen, jeweils mit Vorzug:**
- „Mitmachen“ gefüllt: mehr Zustimmungen und das gewohnte Bild. Aber keine freie Wahl.
- Systemabfrage (`alert`): kürzer. Aber sie trägt weder die Angaben noch die Vorschau.
- Nur der Schalter, ohne Frage: am ruhigsten. Aber fast niemand fände ihn.

**Konsequenzen mit Kosten:** Vermutlich machen weniger mit. Das Blatt erscheint einmal ungefragt.

**Revisit if:** weniger als ein Viertel der Geräte antwortet überhaupt.

### UI-46 — Video: Ausschnitte als Knöpfe, das Smartboard zeigt nur das Bild

- category: bedienverhalten
- Constrained by: ADR-0030, FR-25, FR-25.1, FR-25.2

**Entscheidung:** Grundriss von Andreas angenommen, Einzelheiten delegiert, 2026-12-30. Unter dem Video stehen drei Zeilen: die
Ausschnitte als Kapseln („Ganzes Video“ zuerst, der gewählte gefüllt), der Regler mit Stand und Ende, darunter die Tasten mit
„Abspielen“ als gefülltem Knopf in der Mitte. Ein Tipp auf einen Ausschnitt spielt sofort, ein Tipp ins Bild hält an und spielt weiter.
Zeiten zählen immer im ganzen Video. Am Mac: Leertaste und Pfeiltasten.

Das Blatt „Ausschnitte“ spielt das Video nur am Gerät. „Anfang setzen“ und „Ende setzen“ gelten für den gewählten Ausschnitt; gespeichert
wird erst mit „Fertig“, „Abbrechen“ fragt bei Änderungen nach. Es öffnet aus der Anzeige, aus dem Menü der Kachel und beim Vorbereiten.

**Ergänzt 2027-01-02 (delegiert):**
- **Ton:** eine vierte Zeile unter den Tasten, mittig: „Ton: Apple TV“ und daneben das Zeichen für die Auswahl. Bliebe der Ton am Gerät,
  während die Klasse das Bild sieht, steht dort mit Warnzeichen „Der Ton bleibt am iPad, nicht am Smartboard.“ Kein Dialog, keine Sperre.
- **Reihenfolge:** Zeilen im Blatt ziehen oder das Menü mit den Pfeilen („Nach oben“, „Nach unten“) nutzen; es erscheint ab zwei Ausschnitten.

Für YouTube gilt UI-62: Die Tasten stehen auch in der Regieansicht unter dem Bild, und ein Tipp ins Bild hält nicht an.

**Kontext:** Vor der Klasse zählt ein Tipp. Der Systemplayer kennt keine Ausschnitte und zeigte seine Bedienung mit.

**Verworfen, jeweils mit Vorzug:**
- Systemplayer (`VideoPlayer`): vertraut, nichts zu bauen. Aber ohne Ausschnitte.
- Zwei Griffe am Regler: anschaulich. Aber in einem langen Video mit dem Finger nicht auf die Sekunde zu treffen.
- Ausschnitte nacheinander von selbst abspielen: weniger Tipps. Aber die Lehrkraft redet meist dazwischen.
- Ton nur bei einem Problem zeigen: ruhiger. Aber „kommt er im Raum an?“ will man vor der Stunde wissen, auch wenn es passt.
- Nur ziehen, ohne Menü: eine Taste weniger. Aber mit VoiceOver und am iPad ohne Übung schwer zu finden.

**Konsequenzen mit Kosten:** Mit Smartboard läuft das Bild am Gerät als Folge von Einzelbildern und kann ruckeln; am Smartboard ist es
flüssig. Bild in Bild und Untertitelwahl gibt es nicht.

**Revisit if:** Lehrkräfte Untertitel oder langsames Abspielen verlangen.

---

### UI-47 — Verschlüsselung: ein geführtes Blatt, der Code als sieben Kacheln

- category: bedienverhalten
- Constrained by: ADR-0031, ADR-0032, FR-29, FR-29.1

**Entscheidung:** Delegiert, 2026-12-31.
- **Heute:** eine ruhige Zeile mit offenem Schloss, „Später“ und „Einrichten“; nie im Unterricht, nie bei verbundenem Bildschirm.
- **Blatt „Daten verschlüsseln“:** Hinweis, Code, zwei Gruppen abtippen, Fortschritt. Je Schritt ein gefüllter Knopf am unteren Rand.
- **Code:** sieben nummerierte Kacheln in fester Zeichenbreite, darunter „Drucken“ und „Teilen“. Wird der Bildschirm gespiegelt, bleibt er
  verborgen, bis man „Trotzdem zeigen“ wählt; das gilt auch für den Kopplungscode mit Schlüssel. War ein anderes Gerät beim Einschalten
  schneller, zeigt das Blatt dessen Code und sagt, dass der vorige nicht mehr gilt.
- **Ohne Schlüssel:** ein Schloss, zwei Sätze und zwei Wege (Code eingeben, Gerät koppeln) statt der Bereiche; „Einrichten“ bleibt offen.
- **Einrichten:** Status, „Wiederherstellungscode zeigen“ und die Codeeingabe, wenn ein Schlüssel fehlt. Am iPhone kein Einschalten.

**Kontext:** Ein verlorener Code heißt verlorene Daten (RISK-25). Die Hürde steht deshalb vor dem Einschalten, nicht danach.

**Verworfen, jeweils mit Vorzug:**
- Von selbst einschalten: niemand vergisst es. Aber der Code bliebe ungesichert, und Geräte mit älterer Version zeigten plötzlich nichts.
- Nur ein Haken „Ich habe den Code gesichert“: ein Schritt weniger. Aber der Haken ist schnell gesetzt.
- Den ganzen Code abtippen: sicherer. Aber 28 Zeichen schrecken ab.
- Sperre über der ganzen App: eindeutig. Aber Datenort, Hilfe und Rückmeldung wären nicht erreichbar.

**Konsequenzen mit Kosten:** Der Hinweis kommt täglich wieder, bis eingeschaltet ist. Ausschalten gibt es nicht.

**Revisit if:** Lehrkräfte im Test den Ablauf abbrechen oder den Code nicht wiederfinden.

### UI-49 — iPad: „Heute“ und Regieansicht mit großen Flächen, Schreiben im Vollbild

- category: navigation
- Constrained by: UI-2, UI-13, UI-28, UI-30, ADR-0024

**Entscheidung:** Auftrag von Andreas, 2026-12-31 („alles muss groß und gut bedienbar sein“), Form delegiert.

- **UI-49.1 Regieansicht.** Ab 900 pt Breite zwei Spalten. Links eine dunkle Fläche „Das sieht die Klasse“: das Live-Bild
  (höchstens 440 pt breit), daneben **Klasse** und **Dunkel** als 64 pt hohe Tasten, bei gezeigtem Sitzplan auch
  **Sitzplan** und Schließen. Darunter Kacheln: zuerst die Tafel, dann das Material, dann „Material hinzufügen“. Rechts
  (380 pt) die Stunde, Timer, Arbeitsform, Sitzplan und „Danach“ als Knopf zur nächsten Stunde. Schmaler oder bei sehr
  großer Schrift steht alles in einer Spalte.
- **UI-49.2 Timer und Arbeitsform.** Ein Tipp auf 5, 10, 15 oder 20 Minuten startet. Andere Zeiten stellen − und +. Läuft
  der Timer, stehen dort große Ziffern, „Anhalten“, „+1 Min.“ und „Beenden“. Die drei Arbeitsformen liegen offen da, ein
  zweiter Tipp schaltet aus. Kein Knopf darin ist niedriger als 60 pt.
- **UI-49.3 Tafel und Anzeige öffnen immer als Vollbild,** auch mit Zweitbildschirm. Die Seitenleiste der Tafel lässt sich
  ausblenden; Blättern und „Seite hinzufügen“ stehen in der Werkzeugleiste.
- **UI-49.4 Smartboard-Leiste.** 84 pt hoch, Radius 24 statt halber Höhe, Vorschau 120 × 68 pt weiter links. „Tafel“ öffnet
  unter „Heute“ direkt das Tafelbild der gewählten Stunde.
- **UI-49.5 Kachel „Tafel“** zeigt die erste Seite des Tafelbilds und die Zahl der Seiten, auch am Mac. Daran ist zu sehen,
  dass das Tafelbild gespeichert ist.
- **UI-49.6 Seltenes im Menü „…“** (52 pt): „Stunden anzeigen“, Material weiterreichen und Ausfall markieren. In der Bühne
  lässt sich ein Ausfall mit einem sichtbaren Knopf aufheben.

**Kontext:** Rückmeldungen aus TestFlight zu 0.1.10: Die Regieansicht zeige zu viel Unwichtiges, auf dem kleinen Bild lasse
sich nicht schreiben, der Weg von „Heute“ zum Tafelbild sei zu lang, die Vorschau solle weiter nach links und eckiger sein.
Die 44 pt der HIG sind ein Mindestmaß für ruhige Bedienung; im Unterricht wird im Stehen und mit halbem Blick getippt.

**Verworfen, jeweils mit Vorzug:**
- Schreiben im Live-Bild (UI-30.3, Q-69): Timer und Arbeitsform blieben daneben sichtbar. Aber die Fläche ist zu klein zum
  Schreiben; genau das war die Rückmeldung.
- Live-Bild vergrößern und die rechte Spalte einklappen: eine Ansicht für alles. Aber hochkant bliebe es klein, und die
  Bedienung wäre wieder versteckt.
- Timer und Arbeitsform als Menüs in einer Leiste: spart Platz. Aber jeder Griff braucht zwei Tipps und genaues Zielen.
- Vorschaubild der Tafel weglassen: weniger zu laden. Aber dann bleibt unklar, ob etwas gespeichert ist.

**Konsequenzen mit Kosten:** Ändert UI-30.1 bis UI-30.3 und löst die Antworten zu Q-69 und Q-70 ab. Wer im Vollbild schreibt,
erreicht den Timer nur über die Smartboard-Leiste der Anzeige. Mit vielen Materialien muss die linke Spalte scrollen.

**Revisit if:** Der Timer wird während des Schreibens oft gebraucht, oder die Flächen sind am Gerät immer noch zu klein.

*Geändert 2026-12-31 (UI-51):* Aufbau der Regieansicht (UI-49.1) und Anfangszustand der Leisten (UI-49.3) gelten nach UI-51.

*Geändert 2026-12-31 (UI-52):* In der Regieansicht öffnen Tafel und Material nicht mehr als Vollbild, sondern im Bild der Klasse.

---

### UI-50 — Klassenbildschirm wächst mit dem Bildschirm

- category: typografie
- Constrained by: FR-11, FR-11.2, FR-11.3

**Entscheidung:** Alle Maße gelten für 960 × 540 pt und wachsen mit der engeren Seite des Bildschirms (delegiert, 2026-12-31).
Bezugsgrößen: Klasse und Fach 64, Hausaufgabe 44. Der Timer steht auf dem Klassenbildschirm unten rechts mit 150, über
Material, Tafel und Sitzplan als Karte oben rechts mit 60. Vorschau am iPad und Beamer zeigen dasselbe Verhältnis.

**Kontext:** Rückmeldung zu 0.1.10: „Der Timer ist sehr klein“. Feste Schriftgrößen waren auf einem Beamer mit 1920 × 1080 pt
nur halb so groß wie in der Vorschau. Teilantwort auf Q-37 (Schriftgröße); Farben und Symbole bleiben offen.

**Verworfen, jeweils mit Vorzug:**
- Nur den Timer vergrößern: kleine Änderung. Aber Klasse, Thema und Arbeitsform wären ebenso klein geblieben.
- Größe einstellbar machen: passt zu jedem Raum. Aber noch eine Einstellung, die vor der Klasse niemand sucht.

**Konsequenzen mit Kosten:** Lange Themen und Hausaufgaben werden bis auf die Hälfte verkleinert, danach abgeschnitten.

**Revisit if:** Aus der letzten Reihe ist etwas nicht lesbar.

---

### UI-51 — iPad: Schreiben ohne Leisten, Regieansicht mit großem Bild

- category: navigation
- Constrained by: UI-2, UI-13, UI-49, FR-13, ADR-0024

**Entscheidung:** Auftrag von Andreas, 2026-12-31, nach den Bildern zu UI-49; Einzelheiten delegiert. Vorgegeben sind: große
Fläche beim Schreiben, die laufende Stunde klein, keine nächste Stunde, ein Schloss an Gesperrtem, Material als Liste.

- **UI-51.1 Schreiben.** Tafel und Anzeige öffnen ohne Leisten. Seitenleiste der Tafel und Smartboard-Leiste sind anfangs zu;
  je ein Knopf in der Werkzeugleiste holt sie. Die Tafel reicht dann bis an den Rand. Läuft der Timer, steht die Restzeit
  neben dem Knopf der Smartboard-Leiste. Die Seitenleiste merkt sich das Gerät, die Smartboard-Leiste ist bei jedem Öffnen zu.
- **UI-51.2 Laufende Stunde.** Eine schmale Zeile: Restzeit, Klasse · Fach, Thema, Zeit und „…“, darunter die
  Fortschrittslinie. Fehlt Breite, fällt zuerst das Thema weg. Die nächste Stunde steht nicht mehr da.
- **UI-51.3 Bild der Klasse.** Es füllt die Breite seiner Spalte, im Querformat so hoch, dass alles ohne Scrollen passt. Darunter
  stehen **Tafel**, **Klasse** und **Dunkel** als 72 pt hohe Tasten, bei gezeigtem Sitzplan auch **Sitzplan** und Schließen.
  Rechts (360 pt) Timer, Arbeitsform und Sitzplan. Zwei Spalten gibt es im Querformat ab 900 pt, sonst eine.
- **UI-51.4 Material** ist eine Liste zum Aufklappen, anfangs zu, mit der Anzahl in der Kopfzeile. Eine Zeile zeigt Symbol,
  Name und Zustand, ist mindestens 60 pt hoch und hat dasselbe Menü wie die Kachel. Der Zustand bleibt je Gerät gemerkt.
- **UI-51.5 Nicht freigeschaltet.** Timer und Arbeitsform schrumpfen auf je eine 44 pt hohe Zeile mit Schloss, Tafel und Klasse
  tragen ein kleines Schloss in der Ecke, auch in der Smartboard-Leiste. Ein Tipp führt zum Angebot. VoiceOver sagt „Nicht
  freigeschaltet“.

**Kontext:** In UI-49 war das Live-Bild höchstens 440 pt breit, die Stunde nahm einen großen Kasten ein, und ohne Kauf stand
dort ein großer Knopf. Beim Schreiben kosteten Seitenleiste (220 pt) und Smartboard-Leiste (84 pt) dauerhaft Fläche.

**Verworfen, jeweils mit Vorzug:**
- Leisten beim ersten Strich von selbst ausblenden: kein Knopf nötig. Aber die Seite springt unter dem Stift.
- Material offen als Kacheln lassen: ein Tipp weniger. Aber mit vielen Dateien schiebt es das Bild und die Tasten weg.
- Gesperrtes ganz ausblenden: noch ruhiger. Aber dann weiß niemand, dass es die Funktion gibt.

**Konsequenzen mit Kosten:** Ändert UI-49.1 und UI-49.3. Material braucht nach dem ersten Mal einen Tipp mehr, wenn die Liste zu
ist. Beim Schreiben sind Timer und Umschalten einen Tipp weiter weg. Was danach kommt, steht nur noch in „Heute“ und am Mac.

**Revisit if:** Die Leiste wird beim Schreiben ständig geholt, oder die Materialliste steht bei allen immer offen.

*Geändert 2026-12-31 (UI-52):* Aufbau der Regieansicht (UI-51.2 bis UI-51.5) gilt nach UI-52. UI-51.1 gilt weiter, wo Tafel und Anzeige
als Vollbild öffnen (ohne Zweitbildschirm).

---

### UI-52 — Regieansicht: ein Bild, in dem geschrieben wird

- category: navigation
- Constrained by: UI-2, UI-12, UI-13, FR-11.8, FR-12, FR-13

**Entscheidung:** Von Andreas am 2026-12-31 aus drei Entwürfen gewählt (Variante C, „baue es genau so“). Das Bild der Klasse ist
so groß wie möglich und bleibt immer an derselben Stelle; Tafel und Material öffnen genau dort.

- **UI-52.1 Aufteilung.** Kopfzeile, Bild im Format 16:9, vier Tasten, eine Werkzeugzeile. Die Maße hängen nur vom Fenster ab, nie
  vom Inhalt. Bereichsleiste, Navigationsleiste und Smartboard-Leiste sind ausgeblendet; **Heute** oben links führt hinaus.
- **UI-52.2 Tasten.** **Klasse**, **Tafel**, **Material** und **Dunkel**, 72 pt hoch, das Gewählte in der Akzentfarbe. Der Wechsel
  sichert Offenes zuerst; scheitert das, bleibt es stehen. Material klappt über seiner Taste als Liste auf und schließt sich nach
  der Wahl. Bei „Dunkel“ ist auch das Bild am iPad schwarz und nimmt keinen Stift an.
- **UI-52.3 Werkzeugzeile.** Beim Unterrichten: Timer mit 5, 10, 15 und 20 Minuten, Sitzplan, Arbeitsform. Beim Schreiben: Stifte in
  Blau, Schwarz, Rot und Grün, Marker, Radierer, **Zurück**, links Blättern und was zur Seite gehört, rechts der Timer als eine Taste.
- **UI-52.4 Kopfzeile.** Restzeit, Klasse · Fach, Thema, Zeit. Fehlt Breite, fallen zuerst Thema und Zeit weg.
- **UI-52.5 Nicht freigeschaltet.** Timer und Arbeitsform sind kleine Zeilen mit Schloss, Klasse und Tafel tragen eines in der Ecke.
- **Delegiert entschieden:** im Hochformat zwei Werkzeugzeilen; das Symbol „Timer“ für andere Zeiten; Marker und Systempalette („…“);
  ein Popover „Tafelwerkzeuge“ mit dem, was in der Seitenleiste stand; Hilfe oben rechts; nach **Heute** die Taste **Regieansicht**
  zurück; offene Tafel und offenes Material überstehen Gong und gezogenes Kabel; der Sitzplan bleibt auch ohne Kauf erreichbar.

**Kontext:** In UI-51 sprang das Bild beim Öffnen von Tafel oder Material zum Vollbild, und zum Umschalten oder für den Timer musste
erst eine Leiste geholt werden. Am iPad 13" quer füllt das Bild nun rund 75 % der Fläche, am iPad 11" rund 61 %.

**Verworfen, jeweils mit Vorzug:**
- Variante A (UI-51, Bild links, Spalte rechts, Schreiben im Vollbild): größte Schreibfläche. Aber zwei Ansichten und ein Sprung dazwischen.
- Variante B (Bild randlos, Bedienung schwebt darüber): noch größer. Aber Tasten verdecken, was die Klasse sieht.

**Konsequenzen mit Kosten:** Ändert UI-49.3 und UI-51 für die Regieansicht; ohne Zweitbildschirm gilt UI-51.1 weiter. Die Schreibfläche
ist kleiner als im Vollbild, am 11" deutlich. Andere Bereiche sind einen Tipp weiter weg. Ausfall, Weiterreichen und die Hinweise zur
Quelle (UI-13) stehen nur noch in „Heute“.

**Revisit if:** Am 11" ist das Schreiben zu klein, oder jemand sucht in der Regieansicht die anderen Bereiche.

---

### UI-53 — Verwaltungsseite: dieselbe Gestaltung wie die App, mit Seitenleiste

- category: navigation
- Constrained by: UI-5, UI-6, UI-8, UI-9, UI-10, UI-11, UI-15, ADR-0015

**Entscheidung:** Auftrag von Andreas vom 2027-01-01 („Überarbeite das UI der Admin Page mit Skills“), Ausführung delegiert.
Die Verwaltungsseite (`/admin`) bekommt kein eigenes Aussehen, sondern übernimmt die Beschlüsse der App.

- **UI-53.1 Navigation.** Ab 1000 px eine feste Seitenleiste mit Haarlinie, darunter eine Kopfzeile mit aufklappbarem Menü, das die
  aktuelle Seite nennt. Ein Zähler steht nur, wo etwas zu tun ist; null zeigt nichts. Ungebautes erscheint nicht.
- **UI-53.2 Seiten.** Überschrift, darunter Zustand und Umfang, rechts höchstens eine Hauptaktion (Petrol, Kapsel). Angaben stehen als
  Bezeichnung und Wert in Abschnitten; geändert wird auf einer eigenen Seite.
- **UI-53.3 Zustand.** Symbol mit Wort wie UI-11: Farbe nur im Symbol, das Wort in Textfarbe, auch bei Feldfehlern. Gelb heißt „bald handeln“, Rot „abgelaufen“ oder „gesperrt“.
- **UI-53.4 Listen.** Ein Link je Zeile, die ganze Zeile ist Trefferfläche. Am Telefon bleiben Name und Zustand, Weiteres steht klein
  unter dem Namen; nichts rollt quer, ausgenommen die Zwölf-Wochen-Tabelle (neueste Woche zuerst). Ab zehn Schulen stehen Suche und
  Filter nach Zustand über der Liste.
- **UI-53.5 Folgen.** Sperren und Löschen gehen über eine Bestätigungsseite, die die Folge nennt. Nach Sperren und Archivieren steht
  „Rückgängig“ in der Meldung. Meldungen verschwinden nicht von selbst. Rot gefüllt ist nur der Knopf, der endgültig löscht; läuft die
  Lizenz noch, braucht das Löschen ein Häkchen. Fehler zeigen eine Seite mit Klartext und Rückweg.
- **UI-53.6 Schrift.** Nunito, vom eigenen Server; die runde Systemschrift der App gibt es nur auf Apple-Geräten. Ausnahme von UI-6: In
  Formularen und Tabellen tragen auch Fett (Bezeichnung des Feldes, Name der Zeile, neue Rückmeldung) und Grau (Nebenangabe) den Rang.

**Kontext:** Bis dahin schlicht nach Browserstandard (Q-47), mit gleichrangigen Knöpfen, ohne Zähler, und die Schulliste war am Telefon
abgeschnitten. Mit Schulen, Rechnungen und Anfragen werden aus zwei Bereichen sechs. Alles muss ohne JavaScript und ohne Inline-Stile gehen.

**Verworfen, jeweils mit Vorzug:**
- Bisherige obere Leiste: kein Umbau, volle Breite. Aber bei sechs Bereichen und Zählern bricht sie um.
- Kacheln mit Kennzahlen auf der Übersicht: wirkt reich. Aber bei wenigen Schulen zeigt die Liste „Zu erledigen“ mehr und führt direkt hin.
- Seitliche Fenster und Bearbeiten in der Zeile: ein Schritt weniger. Aber nicht ohne JavaScript, und Fehler sind schwerer zu zeigen.
- Eigenes Aussehen für die Verwaltung: freie Wahl. Aber ein zweites Gestaltungssystem zu pflegen, für einen einzigen Nutzer.

**Konsequenzen mit Kosten:** Die Navigation steht zweimal im Quelltext. Jede Seite fragt einmal zusätzlich die Datenbank (Zähler). Die Schrift
kostet einmalig rund 31 KB. Vertragsdatum und Sperre brauchen einen Klick mehr. Das Schulportal (FR-13.3) übernimmt dieselbe Gestaltung.

**Ergänzt 2027-01-01 (Rechnungen, FR-18.8, Ausführung delegiert):** Die Seiten zu Aufträgen und Rechnungen folgen UI-53.1 bis UI-53.6; was dabei
festgelegt wurde:

- **Navigation:** „Rechnungen“ kommt als Bereich dazu, mit Zähler für überfällige. Aufträge stehen bei ihrer Schule, Einstellungen zu Rechnungen unter
  „Einstellungen“.
- **Liste:** eine für alles, Überfälliges zuerst, dann das Neueste; Filter nach Stand und Jahr. Am Telefon stehen Empfänger und offener Betrag unter
  der Nummer. Die Positionen eines Auftrags stehen dort untereinander statt als Tabelle.
- **Hauptaktion:** Auftrag und Rechnung zeigen in Petrol den nächsten Schritt, den ihr Stand verlangt (annehmen, ausstellen, verschicken, Zahlung
  eintragen); alles andere ist nachrangig.
- **Zustand:** wie UI-53.3. Rot im Symbol heißt auch „überfällig“, Petrol auch „teilweise bezahlt“ und „bezahlt“; „offen“ und „storniert“ bleiben neutral.
- **Unumkehrbares:** Annehmen, Ausstellen, Stornieren und Löschen haben eine eigene Seite, die die Folge nennt. Ausstellen und Stornieren sind petrol,
  weil sie zum Ablauf gehören; rot gefüllt ist weiter nur das endgültige Löschen. Fehlt etwas, nennt die Seite jeden Punkt mit Verweis, statt den
  Knopf ohne Erklärung zu sperren.
- **Umsatz:** als Zahlen und Prozent unter der Liste, nicht als Balken. Der Entwurf zeigte einen Balken auf der Übersicht; dort steht jetzt nur ein
  Hinweis, wenn etwas zu tun ist. Geändert 2027-01-01 (Endprüfung, delegiert): Die Übersicht zeigt den Umsatz des Jahres immer, sobald es eine Rechnung
  gibt, als eigener Abschnitt unter „Zu erledigen“, mit denselben Zahlen und ohne Farbe oder Symbol. Der Hinweis ab 80 % bleibt in „Zu erledigen“.
- **Hinweise vor dem Handeln (ergänzt 2027-01-01):** Was nicht sperrt, aber Folgen hat (Codes gelten ohne Rechnung, weniger Codes schon vor dem Beginn,
  keine Zustimmung zur E-Rechnung), steht als gelber Hinweis mit Folge und nächstem Schritt über der Hauptaktion.

**Geprüft:** vier Gutachten (`impeccable critique`, `web-design-guidelines`, `enterprise-ux-patterns`, `dataviz`), blind füreinander; kein
Widerspruch zwischen ihnen.

**Revisit if:** Mehr als eine Person arbeitet in der Verwaltung.

---

### UI-54 — Startseite: Angebot für Schulen als eigener Abschnitt und kleine Karte

- category: layout
- Constrained by: UI-10, FR-19.5, FR-19.1

**Entscheidung:** Freigabe von Andreas vom 2027-01-02 („Passt so“) für Abschnitt, Karte statt Pop-up und Flyer; Ausführung delegiert. Alles entsteht
aus dem, was die Startseite schon hat; neue Farben oder Schriften gibt es nicht.

- **UI-54.1 Abschnitt.** Zwischen Preisen und Daten, auf hellem Blaugrün, damit er sich vom Petrol davor und der Nacht danach abhebt. Links Überschrift,
  Stand, Preis und die einzige gelbe Kapsel, rechts drei Aussagen wie bei den Daten. Der Preis steht groß in der Farbe der Uhrzeiten; was ihn
  einschränkt, steht direkt darunter und nicht in einer Fußnote.
- **UI-54.2 Karte.** Unten rechts, am Telefon über die Breite, quer in einer Zeile. Fläche ist aufgehelltes Petrol mit Schatten, wie die Auswahlknöpfe der
  Station „Smartboard“: So ist sie auf jeder Fläche der Seite zu erkennen. Der Verweis ist unterstrichen und keine gelbe Kapsel, weil die im Kopf
  schon steht. Eine Frage, ein Verweis, ein Kreuz; kein Bild, kein Preis.
- **UI-54.3 Zurückhaltung.** Sie steigt einmal kurz auf, bei reduzierter Bewegung steht sie sofort da. Passt sie nicht in ein Viertel der Höhe (sehr
  große Schrift), erscheint sie nicht. Mit der Tabulatortaste kommt sie direkt nach dem Abschnitt, bei dem sie erschienen ist.
- **UI-54.4 Flyer.** Aufbau wie der vorhandene A5-Flyer, aber auf hellem Blaugrün statt Petrol, damit beide im Stapel zu unterscheiden sind. Er spricht
  niemanden direkt an, weil Schulleitungen sonst mit „Sie“ angeschrieben werden.

**Verworfen:** Pop-up (unterbricht); gelbe Karte (Gelb heißt „Jetzt“ und Handlung); Karte in Papierton (verschwindet auf hellen Flächen).

**Kosten:** Die Startseite wird um einen Abschnitt länger, und der Verweis auf das Formular steht dort zweimal (hier und bei den Daten).

**Revisit if:** Die Fassung für Schulen ist fertig, oder über die Karte kommt niemand zur Anfrage.

### UI-55 — Vorladen: Stand in Worten, Knopf in der Woche

- category: layout
- Constrained by: UI-11, UI-13, UI-28.7, UI-35, FR-3.8

**Entscheidung:** Auftrag von Andreas vom 2027-01-02 („Button im Plan mit vorladen“), Form delegiert. Gebaut aus vorhandenen Bausteinen.

- **UI-55.1 iPad.** In Vorbereiten die erste Zeile der Woche: „Woche vorladen“ in der Akzentfarbe, darunter der Stand in Textfarbe, rechts ein Zeichen.
  Sie fehlt, wenn die Woche ab heute kein Material hat. Beim Laden bleibt sie lesbar statt auszugrauen.
- **UI-55.2 Mac.** Im Fuß des Wochenrasters rechts neben „17 von 24 Stunden vorbereitet“: Zeichen, Stand, Knopf. Nur eine Zeile.
- **UI-55.3 Einrichten › Ablage.** Abschnitt „Material vorladen“: Zeitraum, Stand, höchstens zehn fehlende Dateien mit Grund, „Jetzt laden“.
- **UI-55.4 Worte.** Eine Hauptzeile; darunter nur, was Aufmerksamkeit braucht (kein Internet, neuere Version fehlt, nur mit Internet). „Geprüft um“
  steht nur da, wenn jede Datei seit dem Start verglichen wurde.

**Verworfen:** Knopf in der Werkzeugleiste (am iPad rutscht ein dritter in den Überlauf, UI-35, und der Stand hat keinen Platz); Hinweis in Heute (die
Kacheln zeigen den Zustand je Material schon); Prozentbalken (die Zahl der Dateien sagt mehr).

**Kosten:** Die Woche am iPad beginnt eine Zeile tiefer. Die Form ist am Gerät noch nicht gesehen.

---

### UI-56 — Links: im selben Menü wie Dateien, die Kachel sagt, was dahinter liegt

- category: bedienverhalten
- Constrained by: ADR-0030, FR-26.1, UI-46, UI-49

**Entscheidung:** Delegiert, 2027-01-02. „Material hinzufügen“ ist immer ein Menü: Aus OneDrive (nur angemeldet), Aus Dateien, Link einfügen. Das Blatt hat
zwei Felder, Adresse und Name, und sagt beim Eintippen, was ein Tipp auf die Kachel tun wird. Ein Link steht als Kachel ohne Vorschaubild zwischen den
Dateien; Symbol und Fußzeile nennen die Art (Film, YouTube, Weltkugel). „Link bearbeiten“ steht im Menü der Kachel. Lässt sich ein Videolink nicht
abspielen, bietet die Anzeige „Im Browser öffnen“ an und öffnet ihn nie von selbst.

**Ergänzt 2027-01-02 (FR-26, delegiert):** Ein Tipp auf einen YouTube-Link öffnet die Anzeige (UI-62, UI-63) statt des Browsers; das Blatt sagt das beim Eintippen.

**Kontext:** Die Lehrkraft denkt in Material, nicht in Datei oder Adresse.

**Verworfen, jeweils mit Vorzug:**
- Eigener Knopf „Link“ neben „Material hinzufügen“: ein Tipp weniger. Aber ein weiterer Knopf an jeder Stunde.
- Titel und Vorschaubild der Seite laden: hübscher. Aber das Einfügen verriete fremden Servern die Vorbereitung.
- Browser von selbst öffnen wie bei fremden Dateiformaten: ein Tipp weniger. Aber die Klasse sähe womöglich eine ungeprüfte Seite.

**Konsequenzen mit Kosten:** Ohne Microsoft-Anmeldung braucht das Hinzufügen einer Datei einen Tipp mehr als bisher.

**Revisit if:** FR-27 oder FR-28 gebaut wird.

### UI-57 — Vorbereitung verschieben: Karte auf Karte, Belegtes tauscht, Rückgängig statt Rückfrage

- category: bedienverhalten
- Constrained by: FR-8.1, UI-19, UI-26, UI-29.3

**Entscheidung:** Delegiert, 2027-01-02. Am Mac zieht man die Karte einer Stunde auf eine andere; beim Ziehen hängt „8b · Englisch“ am Zeiger, das Ziel zeigt
wie bei Material die Auswahlfarbe und „Hier ablegen“. Danach steht unten für 6 Sekunden, was geschehen ist, mit „Rückgängig“ (Form wie UI-19). Ist das Ziel
schon vorbereitet, tauschen beide Stunden. „Vorbereitung verschieben …“ steht im Kontextmenü, in den Einzelheiten der Stunde und in den VoiceOver-Aktionen der
Karte und öffnet eine Liste der Zielstunden; was dort tauschen würde, ist gekennzeichnet. Sucht die App eine Finder-Datei in OneDrive (FR-3.9), dreht
sich auf der Karte solange das kleine Ladezeichen.

**Kontext:** Umgeplant wird oft mehrmals hintereinander. Eine Rückfrage je Schritt wäre im Weg, ein stiller Verlust nicht hinnehmbar.

**Verworfen, jeweils mit Vorzug:**
- Am belegten Ziel zusammenlegen: nichts muss zurückwandern. Aber zwei Themen und zwei Tafelbilder ließen sich nicht mehr trennen.
- Vor jedem Verschieben fragen: niemand verschiebt aus Versehen. Aber der Schritt ist ohnehin umkehrbar.
- Am Ziel schon beim Ziehen „Tauschen“ statt „Hier ablegen“: klarer vorab. Aber die Karte weiß vor dem Ablegen nicht, was gezogen wird.
- Ziehen in der Liste am iPad: gleiche Geste wie am Mac. Aber gedrückt halten öffnet dort schon das Kontextmenü, und die Zielwoche ist selten ganz zu sehen.

**Konsequenzen mit Kosten:** Die Karten haben einen eigenen Knopfstil und dunkeln beim Drücken nicht mehr ab. Nach 6 Sekunden führt am iPad nur noch ein zweites
Verschieben zurück.

**Revisit if:** das iPad ein Wochenraster bekommt.

### UI-60 — Klassenliste: eine Tabelle, in der man direkt schreibt

- category: bedienverhalten
- Constrained by: UI-9, UI-10, UI-11, UI-15, UI-38, FR-22.1, FR-22.7, ADR-0021

**Entscheidung:** Delegiert, 2027-01-02, nach zwei Rückmeldungen aus TestFlight. Löst in UI-38 die Namen in Spalten und das Blatt der Person ab; der
Sitzplan bleibt davor.

- **Zeile:** Name als Textfeld auf getönter Fläche (Ecken 10 pt, beim Tippen mit Rahmen in Akzent), daneben das Geschlecht, am Ende „…“ mit „Löschen“ und
  Rückfrage. Haarlinien zwischen den Zeilen, Überschriften „Name“ und „Geschlecht“, höchstens 720 pt breit.
- **Geschlecht:** drei Segmente „Weiblich“, „Männlich“, „Keine Angabe“, ein Tipp je Person. Passen sie nicht neben den Namen, wird daraus ein Menü, in sehr
  schmalen Fenstern und bei Bedienungshilfen-Schriftgrößen unter dem Namen.
- **Hinzufügen:** Die letzte Zeile ist leer. Return übernimmt den Namen und lässt den Fokus dort; Return ohne Text beendet die Eingabe. In einer Namenszeile führt
  Return zum nächsten Namen. Das Plus in der Leiste springt in die leere Zeile, „Mehrere Namen …“ über der Tabelle öffnet das Blatt für Listen und Dateien.
- **Sichern** beim Verlassen des Felds, ohne Knopf. Esc am Mac verwirft. Hinweise stehen unter der Zeile, um die es geht, nie in einem Dialog.
- **„Geschlecht zeigen“** (Andreas, 2027-01-02): Schalter über der Tabelle, beim Öffnen der Seite aus und nicht gemerkt. Ohne ihn stehen nur Namen da.
- **Gespiegelt** fehlt die Spalte „Geschlecht“ auch bei eingeschaltetem Schalter, ein Satz darunter sagt warum.

**Kontext:** Bisher vier Schritte je Person (antippen, Menü, wählen, „Fertig“), bei 30 Personen 120. HIG: Menschen dürfen eine Tabelle bearbeiten, wo es sinnvoll
ist; Spalten tragen Überschriften; Segmente eignen sich für wenige, eng verwandte Angaben zu einem Gegenstand (`lists-and-tables.md`, `segmented-controls.md`).

**Verworfen, jeweils mit Vorzug:**
- `Table` des Systems: am Mac vertraut, Spalten sortierbar. Aber sie rollt für sich in der Seite, und schmal zeigt sie am iPad nur die erste Spalte.
- Kürzel „w | m | –“: passt in jede Breite. Aber erklärungsbedürftig, und VoiceOver läse Buchstaben.
- Leere Zeile oben: ohne Rollen zu sehen. Aber neue Namen erschienen dann weit weg am Ende; das Plus führt ebenso schnell hin.
- Papierkorb statt „…“: ein Tipp weniger. Aber 30 rote Symbole untereinander, gleich neben dem Geschlecht.
- Mehrere auswählen und Geschlecht gemeinsam setzen: bei gleichen Angaben schneller. Aber ein Modus mehr für etwas, das jetzt einen Tipp kostet.

**Konsequenzen mit Kosten:**
- Die Liste ist länger als in Spalten: 30 Personen sind am iPad rund zwei Bildschirmhöhen.
- Ein Tipp mehr, bevor sich das Geschlecht setzen lässt. Dauerhaft sichtbar hat Andreas verworfen: Wer der Lehrkraft über die Schulter sieht, läse es mit.
- Segmente wachsen nicht mit der Schriftgröße des Systems; erst die Bedienungshilfen-Größen wechseln zum Menü.
- Fokus nach Return, Tastatur und VoiceOver am Gerät bestätigen (UI-2).

**Revisit if:** Lehrkräfte wollen sortieren oder die Reihenfolge ändern.

### UI-61 — Mac: Der zweite Bildschirm gehört der Lehrkraft, bis Unterricht ist

- category: bedienverhalten
- Constrained by: UI-15, UI-26, UI-29.2, UI-40, FR-11.11

**Entscheidung:** Delegiert, 2027-01-02 (Auftrag von Andreas). Gebaut aus vorhandenen Bausteinen.

- **Einrichten › „Zweiter Bildschirm“** (nur Mac): Auswahl „Klassenbildschirm zeigen“ mit „Nur im Unterricht“ (Vorgabe), „Immer“, „Nur auf Knopfdruck“. Darunter
  ein Satz mit den Zeiten und dem Kürzel.
- **Menü „Darstellung“**, unter dem Schnellzugriff: „Klassenbildschirm zeigen“ oder „Klassenbildschirm ausblenden“, ⇧⌘K. Ohne zweiten Bildschirm ausgegraut.
- **Stundenbühne:** Ist der Bildschirm frei, steht in der Glasspalte „Zweiter Bildschirm ist frei“ mit dem Knopf „Klassenbildschirm zeigen“. Trägt er den
  Klassenbildschirm, steht unter der Bedienung „Klassenbildschirm ausblenden“.
- **Schnellzugriff:** „Klassenbildschirm zeigen“ steht auch bei freiem Bildschirm in der Palette.
- **Kein Dialog,** weder beim Verbinden noch beim Wechsel.

**Kontext:** An der Dockingstation verdeckte der Klassenbildschirm den zweiten Monitor, sobald Frontstage lief, und ließ sich nicht wegnehmen.

**Verworfen, jeweils mit Vorzug:**
- Beim Verbinden fragen: nie falsch geraten. Aber im Klassenraum steht die Frage vor dem Unterricht im Weg, am Schreibtisch käme sie jeden Tag.
- Nur die Einstellung: am einfachsten. Aber wer denselben Mac im Unterricht und am Schreibtisch nutzt, müsste sie täglich zweimal ändern.
- Dockingstation und Smartboard am Gerät unterscheiden: träfe auch in der Freistunde zu. Aber jeder Raum hat einen anderen Beamer, und die App müsste sie lernen.

**Konsequenzen mit Kosten:**
- Wer den Stundenplan nicht eingetragen hat, sieht den Klassenbildschirm erst auf Knopfdruck. Bisher erschien er immer.
- In einer Vertretung ohne Eintrag und beim Ausprobieren im leeren Raum ist ein Griff nötig.
- Am Schreibtisch in der Schule erscheint er vor der nächsten Stunde trotzdem; ⇧⌘K nimmt ihn für diese Unterrichtszeit weg.

**Revisit if:** Lehrkräfte blenden ihn vor dem Unterricht regelmäßig aus oder suchen ihn im Klassenraum.

---

### UI-62 — YouTube: nichts über dem Player, die Tasten stehen darunter

- category: bedienverhalten
- Constrained by: ADR-0030, FR-26, UI-46, UI-52, UI-56

**Entscheidung:** Delegiert, 2027-01-02. Der Auftraggeber sieht die Form mit den Bildern aus dem CI-Lauf; am Gerät ist sie noch nicht gesehen.

- **UI-62.1 Tasten.** Immer unter dem Bild, auch in der Regieansicht. Es sind dieselben wie bei eigenen Videos (UI-46): Ausschnitte, Regler, Tasten, Ton. Ein
  Tipp ins Bild gehört YouTube (Werbung, Logo) und hält nicht an. Der Player selbst zeigt keine Regler.
- **UI-62.2 Ein Player.** Steht er am Smartboard, zeigt das Gerät statt des Bildes eine ruhige schwarze Fläche mit „Das Video läuft am Smartboard“. Die
  kleinen Vorschauen zeigen dafür nur ein Symbol und „YouTube-Video“.
- **UI-62.3 Timer.** Am Smartboard ein Streifen unter dem Player, Ziffern rechts, weiß auf Schwarz. Der Player wird dafür kleiner. „Zeit ist um“ steht neben den
  Ziffern, damit das Bild dabei nicht noch einmal die Größe ändert.
- **UI-62.4 Etwas anderes gewählt.** Bei Tafel, Klassenbildschirm oder „Dunkel“ steht am Gerät Schwarz an der Stelle des Players, die Tasten sind gesperrt.
- **UI-62.5 „Dunkel“.** Wer am Mac ein YouTube-Video öffnet, beendet damit „Dunkel“ immer; am iPad in der Anzeige nur ohne Smartboard. In der Regieansicht und mit
  verbundenem Smartboard am iPad bleibt es dunkel. Wird das Smartboard bei „Dunkel“ getrennt, gilt dieselbe Regel. Das Video steht danach still. Frage,
  Laden und Fehler sind am Gerät auch bei „Dunkel“ zu sehen.
- **UI-62.6 Blätter und Menüs.** Öffnet sich am Gerät ein Blatt oder Popover der App über dem Player, hält er vorher an; der Kurz-Tipp der Smartboard-Leiste
  entfällt dort. Menüs des Systems, die die Lehrkraft selbst öffnet, dürfen kurz darüber liegen: Die App erfährt das Öffnen nicht verlässlich. Bei der Abnahme ansehen.
- **UI-62.7 Blatt „Ausschnitte“.** Der Player ist dort 200 bis 280 Punkt hoch. Nimmt die Tastatur den Platz, schrumpft die Fläche, das Video hält an, und die Liste
  bleibt bedienbar.
- **UI-62.8 Geht nicht.** Ein Satz zum Grund und „In YouTube öffnen“ an der Stelle des Videos. Live-Übertragungen und zum Einbetten gesperrte Videos haben einen
  eigenen Text, alles andere einen gemeinsamen.
- **UI-62.9 Nicht mehr zu sehen.** Geht die App am iPad in den Hintergrund oder wird sie am Mac ausgeblendet (⌘H), hält der Player an. Das minimierte Fenster
  hält ihn nur an, wenn er am Gerät steht; am Smartboard läuft er für die Klasse weiter.

**Kontext:** YouTube verbietet alles, was vor dem Player liegt, und verlangt mindestens 200 × 200 Punkt. Laufen darf er nur, solange ihn jemand sieht.

**Verworfen, jeweils mit Vorzug:**
- Tasten über dem Bild wie bei eigenen Videos in der Regieansicht: größeres Bild. Aber verboten.
- Bild vom Player am iPad mitlaufen lassen: die Lehrkraft sähe, was die Klasse sieht. Aber eine Kopie des Inhalts, und ob sie überhaupt ein Bild zeigte, ist nicht dokumentiert.
- Zwei Player: an beiden Orten ein Bild. Aber doppelte Werbung und doppelter Ton, und sie laufen auseinander.
- Timer als Karte auf dem Bild wie sonst: das Bild bliebe groß. Aber verboten.
- Schwarze Fläche über den Player legen oder ihn nur anhalten: er müsste nicht umziehen. Aber das eine verdeckt ihn, das andere zeigt ihn trotz „Dunkel“.
- „Dunkel“ beim Öffnen immer behalten: vorhersehbar. Aber am Mac bliebe eine schwarze Fläche mit gesperrten Tasten und ohne Ausweg.

**Konsequenzen mit Kosten:** Das Bild in der Regieansicht ist kleiner als bei eigenen Videos. Die Lehrkraft sieht das laufende Video nur am Smartboard. Ohne Smartboard ist bei Tafel,
Klassenbildschirm oder „Dunkel“ auch das Bild am Gerät schwarz. Am Mac wird ein dunkles Smartboard beim Öffnen wieder hell. Beim Laden erscheint der Player kurz am Gerät,
bevor er umzieht. Werbung lässt sich am Smartboard nicht überspringen.

**Revisit if:** Werbung am Smartboard stört im Unterricht (dann ein Weg, den Player ans Gerät zu holen), oder YouTube ändert die Regeln.

---

### UI-63 — YouTube: die Frage steht an der Stelle des Videos

- category: bedienverhalten
- Constrained by: FR-26, UI-45

**Entscheidung:** Delegiert, 2027-01-02; den Wortlaut der Frage hat der Auftraggeber freigegeben, die Form mit den zwei gleichen Knöpfen am selben Tag an den
Mac-Bildern aus dem CI-Lauf bestätigt (dort ohne den Link zu unserer Datenschutzerklärung, den nur der signierte Bau zeigt). Vor dem ersten YouTube-Video steht die Frage dort, wo das Video erscheinen wird, nur am Gerät:
Überschrift, zwei Absätze, drei Links, darunter „In YouTube öffnen“ und „Erlauben“, gleich groß und gleich gestaltet, immer ohne Scrollen zu sehen. Nimmt die
Lehrkraft die Erlaubnis zurück, während ein Video offen ist, steht dort wieder die Frage. Unter „Einrichten“ zeigt ein Abschnitt „YouTube“ den Stand, das
Zurücknehmen und die Links; erteilen lässt sich die Erlaubnis nur bei der Frage.

**Kontext:** Wer ablehnt, soll das Video trotzdem sehen können. Die Antwort gehört zu dem Moment, in dem sie etwas bewirkt.

**Verworfen, jeweils mit Vorzug:**
- Eigenes Blatt: fällt mehr auf. Aber ein Fenster mehr über einem Fenster, das ohnehin leer ist.
- „Erlauben“ hervorheben: weniger Nachdenken. Aber keine freie Wahl (wie UI-45).
- Vorab unter „Einrichten“ fragen: im Unterricht käme nichts dazwischen. Aber ohne Anlass versteht niemand, worum es geht.
- Nach dem Zurücknehmen die Anzeige schließen: räumt auf. Aber es sähe nach einem Fehler aus.

**Konsequenzen mit Kosten:** Wer erst vor der Klasse das erste Mal ein YouTube-Video öffnet, muss dort lesen und antworten, auf jedem Gerät einmal.

**Revisit if:** die Frage im Unterricht aufhält, oder ihr Text sich ändert (dann fragt die App neu).

---

## Wiederkehrende Fallen

- **Eine Farbe, die zwei Dinge bedeutet, bedeutet keines.**
- **Zustände nicht allein am Farbton unterscheiden.**
- **Was nur durch Bewegung erkennbar ist, ist in einem Standbild nicht vorhanden.**
- **Abwesenheit und Leere dürfen nie gleich aussehen.** Hier besonders: „keine Unterrichtsstunde“,
  „Unterrichtsstunde ohne Material“, „Material nicht verfügbar“ und „Ausfall“ sind vier Aussagen.
- **Jede angezeigte Zahl wird aus den Daten berechnet**, nie danebengepflegt.
- **Der leere Zustand ist eine Aussage, keine Abwesenheit.**

## Open Questions

- Q-19: Die Tagesansicht ist während des Unterrichts per Bildschirmspiegelung für die Klasse sichtbar. Was darf dort stehen, was nicht (z. B. Material anderer Klassen, Lösungen, Namen von Dateien wie „KA 1 9b“)? — eingegrenzt 2026-11-13 durch FR-6.2: Mit Zweitbildschirm sieht die Klasse die Tagesansicht nicht. Offen bleibt die Frage für reine Bildschirmspiegelung (z. B. beim Wechsel zu einer anderen App, RISK-5). Ergänzt 2026-11-22: Für die Lösung (FR-6.3) beantwortet – bei erkannter Spiegelung ausgeblendet, mit Warnung und „Trotzdem zeigen“ (UI-17).
- ~~Q-21~~: Was zeigt der Zweitbildschirm, solange kein Material geöffnet ist (FR-6.2) – eine leere Fläche, Klasse und Fach der laufenden Unterrichtsstunde, die Uhrzeit, etwas anderes? → answered 2026-11-13: den Klassenbildschirm mit Klasse, Fach, Uhrzeit, Stundenende, Thema, Hinweis, Timer und Arbeitsform (FR-11, FR-11.1 bis FR-11.3). Wie er aussieht, ist wie jede Kategorie hier offen.
- Q-37: Wie zeigt sich der Klassenbildschirm auf Distanz (FR-11 bis FR-11.3)? (Schriftgrößen beantwortet 2026-12-31 durch UI-50, der Rest bleibt offen.) Offen seit Teilplan 07, gebaut mit Systemvorgaben: Schriftgrößen (Systemstile, aus dem Klassenraum vermutlich zu klein), Farben, Symbole der Arbeitsform (`person`, `person.2`, `person.3`), Material der Timer-Karte, Timer-Signal (Platzhalter Sinus 880 Hz, dreimal), Wortlaut.
- Q-38: Wie sieht die Tafel aus (FR-12 bis FR-12.7)? Offen seit Teilplan 07, gebaut mit Systemvorgaben: Breite (220 pt) und Reihenfolge der Seitenleiste, Seitenvorschauen statt Nummern, Farbe und Abstand der Linien und Karos, Farbe der Abdeckung (Platzhalter Schwarz; die Systemhintergrundfarbe wäre auf der weißen Seite am Tablet unsichtbar), Farbe der Streifen neben der Seite am Zweitbildschirm (Platzhalter Schwarz), Wortlaut „Letztes Tafelbild“. Ergänzt 2026-12-16 (Review, HIG iPad 10): Die feste Breite der Seitenleiste gilt auch eingebettet in der Regieansicht und in Split View.
- Q-39: Wie sieht das Kaufangebot aus (FR-13)? Offen seit Teilplan 07: Wortlaut (Platzhalter) und Anordnung von Titel, Hinweis, Produktansicht und „Käufe wiederherstellen“. Ergänzt 2027-01-01 (ADR-0035): Eigene Ansicht statt der StoreKit-Darstellung, nach bestem Wissen gebaut, kein Beschluss: Umfang als Liste, darunter Jahresabo (Farbe der laufenden Stunde), Monatsabo und Einmalkauf (Akzenttönung) als Zeilen mit Preis und Zeitraum; ein Tipp öffnet Apples Kaufdialog. Kandidat für eine Design-Runde.
- ~~Q-41~~: Rot („Entfällt“) und Orange („Material nicht verfügbar“) erreichen als kleiner Text auf dem hellen warmen Grund nur 3,35:1 bzw. 2,07:1 (Ziel 4,5:1). Dunklere Signaltöne für hell (z. B. Rot `#C4271D`, Orange `#B25C00`), Signal nur im Symbol und Text in Textfarbe, oder Signal als getönte Fläche? Gehört zu Runde 8 (Zustände). Gefunden in Runde 6. → answered 2026-11-15: Signalfarbe nur im Symbol (≥ 3:1), Wort in Textfarbe (UI-11).
- Q-46: Wie sieht die Startseite aus (FR-19)? Sie ist eine neue Oberfläche außerhalb der Referenz aus UI-2 (Web, Modus Persuade statt Operate). Bis zur Antwort: Die Gestaltung entsteht beim Bau (Teilplan 13) mit dem Skill `design-taste-frontend`, von Andreas delegiert; Darstellungen der App folgen UI-6 bis UI-12 (warmer Grundton, Petrol-Akzent, Rundschrift als Ersatz für SF Rounded). Das Ergebnis wird danach hier als Beschluss festgehalten oder in einer Design-Runde bestätigt.
- ~~Q-47~~: Wie verhält und zeigt sich die Verwaltungsseite (FR-18.1)? Neue Oberfläche außerhalb von UI-2 (Web, datendicht, nur für den Betreiber). Bis zur Antwort: Verhalten nach `design:enterprise-ux-patterns` (Liste mit Filtern, leere/Fehler-Zustände, Löschen mit Rückfrage), Aussehen schlicht nach Systemstandard des Browsers mit den Grundtönen aus UI-8; entschieden beim Bau (Teilplan 12), von Andreas delegiert. → answered 2027-01-01: wie die App, mit Seitenleiste (UI-53).
- ~~Q-48~~: HIG-Befunde zur Lösungsspalte (UI-17, Gutachten `apple-design` am 2026-11-22), umzusetzen mit der nächsten App-Änderung, damit kein eigener CI-Lauf nötig ist: (1) Kopfzeilen-Knöpfe der Spalte ohne 44-pt-Trefferfläche; (2) „Ausblenden“ mit `xmark` liest sich als modales Schließen – anderes Symbol, Wortlaut bleibt; (3) `sidebar.right` passt nicht, wenn die Lösung unter dem Blatt steht; (4) „Seite x von y“ von Blatt und Lösung klingen in VoiceOver gleich; (5) „Seiten koppeln“ nur als Symbol, ohne `.help`; (6) „Lösung ersetzen/entfernen“ nur im Kontextmenü der Kachel, nicht in der Anzeige (Vorschlag: Menü am Leistenknopf „Lösung“). → answered 2026-11-30: alle sechs Befunde umgesetzt – (1) Kopfzeilen-Knöpfe mit 44-pt-Trefferfläche, (2) „Ausblenden“ mit `eye.slash`, (3) Leistensymbol `sidebar.right` nebeneinander, `rectangle.split.1x2` übereinander, (4) VoiceOver „Lösung, Seite x von y“, (5) „Seiten koppeln“ mit `.help` und Beschriftung, (6) Leistenknopf „Lösung“ als Menü: Tippen blendet ein/aus, Einträge „Lösung ersetzen …“ und „Lösung entfernen“.
- Q-49: Unterricht trägt in den Diagrammen der Arbeitszeit den Akzent (UI-18). Der Standard-Akzent Petrol ist im
  Farbprüfer nach `dataviz` zu wenig gesättigt, und ein frei gewählter Akzent (FR-16.1) kann einer Tätigkeitsfarbe
  gleichen. Bis zur Antwort: Akzent wie beschlossen, Tätigkeiten immer mit Wort und in fester Reihenfolge; Prüfung
  am Gerät, ggf. eigene feste Farbe für Unterricht.
- Q-57: Welches Symbol tragen der Leistenknopf „Notenschlüssel-Rechner“ im Jahresplan und der Knopf „Notenschlüssel“ am
  Leistungsnachweis (UI-21)? Gebaut mit `list.number` (eigene Wahl beim Bau); das HIG-Gutachten `apple-design`
  (2026-12-12, Befund 12) stellt es in Frage. Bis zur Antwort: `list.number`.
- Q-64: Stimmen die Zahlen des Mac-Feinschliffs (UI-26) am Gerät? Fenster 1180 × 760 pt anfangs und 900 × 560 pt
  mindestens (aus dem Code gerechnet), Hover-Tönung 8 %, Blättern links in der Werkzeugleiste, Hilfefenster 560 × 680 pt.
  Bis zur Antwort: wie beschlossen.
- Q-65: Greifen ⌘← und ⌘→ (Tag/Woche blättern, UI-26.1) auch, wenn ein Textfeld den Fokus hat, und nehmen dort „Zeilenanfang/
  -ende“ weg? Am Mac mit Vorbereiten (Thema, Hausaufgaben) prüfen. Bis zur Antwort: wie beschlossen; Ausweichen wäre
  ⌥⌘← und ⌥⌘→.
- Q-66: Bleiben Vorschaubilder der Kacheln (UI-28.6) bei reiner Spiegelung auf den Beamer vertretbar, etwa bei einer Klassenarbeit? Hängt an Q-19; bis zur Antwort am Gerät prüfen. Dazu: Werte von UI-28 an den Bildschirmfotos des nächsten Laufs bestätigen.
- Q-67: Wer legt das App-Icon in Ebenen und das eigene Symbol „Heute“ an (UI-28.9)? Beides ist ohne Mac nicht
  erzeugbar, deshalb liegt es bei Andreas: (1) In Icon Composer eine `.icon`-Datei aus den Ebenen Petrol-Grund,
  Stundenblöcke und gelbe Fläche anlegen (Vorlage `design/icon/frontstage-app-icon.svg`, für die getönte Variante
  `frontstage-app-icon-mono.svg`), die dunkle, klare und eingefärbte Darstellung prüfen und die Datei in Xcode als
  App-Icon statt `AppIcon.appiconset` eintragen. (2) In der App SF Symbols eine Symbolvorlage exportieren, das
  Icon-Motiv (Stundenblöcke, vorderer Block hervorgehoben) einzeichnen, als Symbol Image Set in `Assets.xcassets`
  importieren und am Reiter „Heute“ (`AppSection`) einsetzen. Bis dahin: bisheriges Icon und Systemsymbol.
- ~~Q-68~~: siehe PRD – soll der Mac im Unterricht den Beamer bespielen? Bis dahin zeigt die Stundenbühne (UI-29.2) keine Bedienung für den Zweitbildschirm. → answered 2026-12-13: Ja, siehe UI-29.2 und FR-11.9.
- ~~Q-69~~: Soll in der Regieansicht im Live-Bild mit dem Stift geschrieben werden (UI-30.3)? Dafür müssten Betrachter und Tafel als Teil der Regieansicht statt als Vollbild laufen; bis dahin öffnet ein Tipp aufs Live-Bild Anzeige bzw. Tafel. → answered 2026-12-13: Ja (Andreas). Betrachter und Tafel laufen bei verbundenem Zweitbildschirm im Live-Bild der Regieansicht statt als Vollbild; eigener Teilplan 27 nach Teilplan 26. → changed 2026-12-31 (UI-49, delegiert nach Rückmeldung von Andreas): wieder Vollbild, weil sich auf der kleinen Fläche nicht schreiben ließ. → changed 2026-12-31 (UI-52, Andreas): Ja, im Bild der Klasse, das jetzt fast den ganzen Bildschirm füllt.
- ~~Q-70~~: Sollen in der Regieansicht die Knöpfe Klasse, Sitzplan und Dunkel gesperrt sein, solange Anzeige oder Tafel eingebettet offen sind? Heute bleiben sie aktiv; dann stimmt „Das sieht die Klasse“ kurz nicht, und die Striche sind am Zweitbildschirm nicht zu sehen (Teilplan 27, Review). → answered 2026-12-14: Nein, nicht aktiv (Andreas). Solange Anzeige oder Tafel eingebettet offen sind, sind Klasse, Tafel, Sitzplan und Dunkel gesperrt; die Smartboard-Leiste entfällt in der eingebetteten Anzeige. → gegenstandslos seit 2026-12-31 (UI-49): Es gibt keine eingebettete Anzeige mehr. → changed 2026-12-31 (UI-52): Tafel und Material stehen wieder im Bild; die Tasten bleiben aktiv, weil ein Tipp das Offene zuerst sichert und schließt.
- Q-71: Aussehen des Vorlagenblatts („Vorlage …“), der Tischflächen im Sitzplan und des Ausdrucks (FR-22.10, FR-22.11)? Umgesetzt nach UI-24 und UI-24.1 mit Systemvorgaben und ohne eigenen Beschluss; offen sind Fläche und Trennlinie der Tische (Kontrast hell und dunkel), Abdunkeln belegter Plätze im Aufbau, Vorschau im Blatt und das Druckbild. Bis zur Antwort gilt die gebaute Form; Runde über `/design:design-runde`.
- Q-95: Soll ein Start über die Adresse `frontstage://worktime…` (Mac-Widget) eine Rückfrage bekommen? — Empfehlung: so lassen (ADR-0018, UI-19); wer mehr Schutz will, braucht einen neuen Beschluss.
- Q-96: Der Satz des Kurzbefehls („Starte …“) steht fest auf Deutsch. — Empfehlung: erst mit einer zweiten Sprache umstellen.
- Q-97: „Tafel“ öffnen hebt „Dunkel“ am Zweitbildschirm auf, Material öffnen nicht. — Empfehlung: beide gleich behandeln, „Dunkel“ bleibt, bis die Lehrkraft es aufhebt.
- Q-98: Bekommt der Mac eine eigene Einstellungs-Szene (⌘,), und wird dort bzw. in den Arbeitszeit-Einstellungen einheitlich sofort übernommen statt „Sichern“? — Empfehlung: ja, gemeinsam entscheiden.
- Q-99: Am Mac Anzeige (und Tafel) als eigenes Fenster statt Blatt, und die Stunde im Wochenraster als Inspector statt als nachgeschobene Seite? — Empfehlung: eigenes Fenster zuerst; Inspector mit der Überarbeitung des Wochenrasters.
- Q-100: Mac-Verhalten: Widerrufen (⌘Z) über die Arbeitszeit hinaus, fehlende Menübefehle, gemerkter Fensterzustand, Rückmeldungsblatt nur im auslösenden Fenster statt in jedem? — Empfehlung: Rückmeldungsblatt je Fenster zuerst, die übrigen als ein Paket.
- Q-101: Welche Formularstile gelten am Mac? — Empfehlung: in einer Design-Runde entscheiden.
- Q-102: Übersicht bei kleiner Fensterhöhe und Wochenraster bei Mindestbreite: scrollen, Regal ausblendbar oder größere Mindestgröße? — Empfehlung: scrollende Variante der Übersicht, Regal ausblendbar, 900 × 560 bleibt; Mindestbreite neu rechnen.
- Q-103: Grautöne über Deckkraft (hell 4,45:1 bzw. 4,20:1), Glas auf Inhalt und der Fachton Petrol gleich dem Akzent (UI-28.7, UI-29.2, UI-29.3)? — Empfehlung: eine Design-Runde.
- Q-104: Hover-Rückmeldung an Karten und Zeilen und Tastaturfokus für die Zeilen des Materialregals? — Empfehlung: beides, zuerst der Tastaturfokus.
- Q-119: Welche Farbe zeigt Fehler im Formular der Website (`--error` in `server/landing/assets/site.css`, hell `#a8261f`, dunkel `#ffb0a6`)? Sie ist mit dem Anfrageformular für Schulen (FR-18.9) ohne Beschluss entstanden. — Empfehlung: so lassen und beim nächsten Gestaltungsdurchgang der Website mit entscheiden.

## Changes

- 2027-01-02: UI-62 changed — UI-62.9: Player hält an, wenn App oder Fenster am Mac verschwinden (FR-26, Schlussprüfung, delegiert)
- 2027-01-02: UI-62 new, UI-63 new, UI-46 und UI-56 ergänzt — YouTube-Player mit Tasten darunter, Timer als Streifen, Frage an der Stelle des Videos (FR-26, delegiert; Vorlage mit den Bildern steht aus)
- 2027-01-02: UI-63 changed — Form der Frage an den Mac-Bildern vom Auftraggeber bestätigt, Inhalt unverändert
- 2027-01-02: UI-57 new — Vorbereitung verschieben: Karte auf Karte, Tauschen, Rückgängig (FR-8.1; Idee aus den Rückmeldungen, Form delegiert, Plan 41)
- 2027-01-02: UI-60 new, UI-38 changed — Klassenliste als Tabelle (FR-22.1; zwei Rückmeldungen aus TestFlight, Form delegiert)
- 2027-01-02: UI-61 new, UI-29.2 changed — zweiter Bildschirm am Mac frei bis zum Unterricht, Menübefehl und Einstellung (FR-11.11; Auftrag von Andreas, Form delegiert)
- 2027-01-02: UI-55 new — Vorladen: Zeile in der Woche, Fuß am Mac, Abschnitt in Einrichten › Ablage (FR-3.8; Auftrag von Andreas, Form delegiert)
- 2027-01-02: UI-54 new — Angebot für Schulen auf der Startseite: Abschnitt, Karte, Flyer (FR-19.5; Freigabe von Andreas, Ausführung delegiert)
- 2027-01-01: UI-53 changed — Umsatz des Jahres immer in der Übersicht, Hinweise vor dem Handeln (Endprüfung FR-18.8, delegiert)
- 2027-01-01: UI-53 changed — Seiten zu Aufträgen und Rechnungen ergänzt (FR-18.8, delegiert); Verweis des Schulportals berichtigt (FR-13.3 statt FR-18.8)
- 2027-01-01: UI-53 new, Q-47 beantwortet — Verwaltungsseite übernimmt die Gestaltung der App (Auftrag von Andreas, delegiert)
- 2026-12-31: UI-47 new — Verschlüsselung einschalten, Code, fehlender Schlüssel (FR-29, FR-29.1, delegiert)
- 2026-11-13: DESIGN.md new — leer angelegt, alle Kategorien offen
- 2026-11-13: Q-19 changed, Q-21 new — Zweitbildschirm (FR-6.2) grenzt Q-19 ein und wirft die Frage nach seinem Ruhezustand auf
- 2026-11-13: Q-21 answered — beantwortet durch FR-11 (Klassenbildschirm)
- 2026-11-13: UI-1 new — App-Icon „Heute“, gewählt aus sechs Entwürfen
- 2026-11-13: UI-1 changed — Produktname „Frontstage“ statt „Pult“; Icon bleibt, Quelldateien umbenannt nach `design/icon/frontstage-app-icon*.svg`
- 2026-11-14: Q-37, Q-38, Q-39 new — Gestaltungslücken aus Teilplan 07 (Klassenbildschirm, Tafel, Kaufangebot), gebaut mit Systemvorgaben; die Prüfung nach `apple-design` steht noch aus
- 2026-11-14: UI-2 new — Runde 0: Referenz Tagesansicht am iPad quer, Modus Operate, gerendert per HTML-Nachbau
- 2026-11-14: UI-3 new — Runde 1: Tagesansicht als Liste und Detail, gewählt aus vier Varianten
- 2026-11-15: UI-4 new — Runde 2: Dichte bleibt beim Ist-Zustand (Zeilen füllen die Höhe), Skala des Detailbereichs festgelegt
- 2026-11-15: UI-4 changed — Andreas wählt doch die kompakte Dichte (B) statt des Ist-Zustands (A)
- 2026-11-15: UI-5 new — Runde 3: Trennung der Ebenen mit Systemmitteln (Spaltenlinie, Systemauswahl, getönte Ziele in Systemfarbe), nach HIG-Gutachten
- 2026-11-15: UI-6 new — Runde 4a: Hierarchie im Text nur über die Größe
- 2026-11-15: UI-7 new — Runde 4b: Schrift SF Rounded (ohne gerenderten Vergleich)
- 2026-11-15: UI-8 new — Runde 5: warme Grundtöne (Elfenbein/Braunschwarz); UI-5 gilt in der Struktur, Farben eigene statt Systemgrau
- 2026-11-15: UI-8 changed — warmer Grundton ist der Standard; System, kühl und Petrol werden wählbare Grundtöne (FR-16)
- 2026-11-15: UI-9 new — Runde 6: Standard-Akzent Petrol, deckende Tönung, Signalfarben festgehalten; Q-41 new — Kontrast der Signalfarben auf hellem Grund
- 2026-11-15: UI-10 new — Runde 7: Formen beim Ist-Zustand (Kacheln 16, Auswahl 10, Knöpfe Kapsel)
- 2026-11-15: UI-11 new — Runde 8a: Aussagen mit Signalfarbe nur im Symbol (nach best practice, von Andreas delegiert); Q-41 answered
- 2026-11-15: UI-12, UI-13, UI-14, UI-15 new — Runden 8b, 8c, 9, 10 von Andreas delegiert, nach Apples Richtlinien entschieden (Gutachten apple-design)
- 2026-11-16: Q-46, Q-47 new — Startseite und Verwaltungsseite als neue Oberflächen außerhalb von UI-2 (FR-18.1, FR-19, ADR-0015); Aussehen entsteht beim Bau, keine UI-Beschlüsse jetzt
- 2026-11-20: UI-16 new — Runde 1 für den Stundenplan-Editor: Raster mit festem Bearbeitungsbereich statt Blatt (Andreas aus vier Varianten)
- 2026-11-22: UI-17 new — Lösung als zweite Spalte der Anzeige, nur am Tablet (FR-6.3; nach best practice, von Andreas delegiert); Q-19 ergänzt
- 2026-11-22: Q-48 new — HIG-Befunde zur Lösungsspalte (UI-17), umzusetzen mit der nächsten App-Änderung
- 2026-11-30: UI-18 new — Bereich Arbeitszeit: Uhr oben, Auswertung darunter, ein Zeitraum für alles (FR-20; nach best practice, von Andreas delegiert)
- 2026-11-30: Q-48 answered — alle sechs HIG-Befunde der Lösungsspalte umgesetzt (UI-17 unverändert im Beschluss)
- 2026-11-30: Q-49 new — Farbe des Unterrichts in den Diagrammen der Arbeitszeit (UI-18)
- 2026-11-30: UI-19 new — Arbeitszeit außerhalb der App: Widget, Live-Aktivität, Menüleiste, Rückgängig-Hinweis (FR-20.7 bis FR-20.9; delegiert)
- 2026-11-30: UI-19 changed — Konsequenzen ergänzt nach Abschluss- und HIG-Prüfung: Systemakzent in den Widgets, getönter Stil, Kapselhöhe und Anordnung, Kurznamen, kleines Mac-Widget ohne Knöpfe, weggewischte Live-Aktivität bleibt weg
- 2026-12-01: UI-20 new — Präsentation in der Anzeige: wie ein PDF, Menü „Notizen“, Sprechernotizen als Spalte, ruhiger Stand-Hinweis (FR-6.4 bis FR-6.7; delegiert)
- 2026-12-12: UI-20 changed — Bestätigung des Übernehmens warnt jedes Mal: Präsentation in PowerPoint zuerst schließen (FR-6.6, RISK-14; Entscheidung von Andreas)
- 2026-12-12: UI-21 new — Notenschlüssel als Blatt: Eingaben oben, Tabelle darunter, Notenspiegel eingeklappt und nicht gespeichert (FR-21; nach best practice, von Andreas delegiert)
- 2026-12-12: UI-21 changed — Umsetzung festgehalten nach Abschlussprüfung und HIG-Gutachten: Tabelle mit Punktbereich statt „ab …“, Hinweis „Wird nicht gespeichert.“ als Fußzeile, „Abbrechen“ und gesperrtes Wegwischen bei ungültiger Eingabe, „Schlüssel entfernen“ am Formularende mit Rückfrage, Rechner mit eigenem Titel und „Schließen“
- 2026-12-12: Q-57 new — Symbol der Knöpfe zum Notenschlüssel (`list.number`) offen
- 2026-12-12: UI-22 new — Zeitraster: Beginn verschiebt die Stunde mit gleicher Dauer, Ende ändert die Dauer, überlappende Nachbarstunden rücken minimal weiter (FR-1.2; Wunsch von Andreas, Umsetzung delegiert)
- 2026-12-12: UI-23 new — iPad startet mit der Leiste oben, Seitenleiste aufklappbar; „Einrichten“ unten anheften verworfen (ein in der Seitenleiste ausgeblendeter Tab fehlt auch oben) (Andreas, TestFlight-Rückmeldung)
- 2026-12-12: UI-26 new — Mac-Feinschliff: Menü „Darstellung“ (⌘1 bis ⌘5, ⌘T, ⌘←/⌘→), Betrachter-Tastatur, Kontextmenüs, Hilfe als Fenster, Fenstergröße, Hover und Tooltips, Werkzeugleiste (nach Apples Richtlinien, von Andreas delegiert)
- 2026-12-12: Q-64, Q-65 new — Zahlen des Mac-Feinschliffs und ⌘←/⌘→ in Textfeldern am Gerät prüfen
- 2026-12-12: UI-28 new — Glas und Jetzt-Moment (Andreas wählt „Glas + Bühnen-Moment“ aus zwei Gutachten und drei Entwürfen); UI-4, UI-5, UI-6, UI-12, UI-13, UI-14 changed wie in UI-28 beschrieben; verworfen: „Bühne“, „Stundenzeiger“ (zurückgestellt), „Tafel“
- 2026-12-12: Q-66 new — Vorschaubilder bei Spiegelung, Werte von UI-28 an Bildschirmfotos bestätigen
- 2026-12-12: UI-25 new — OneDrive-Auswahl als Blatt mit Ordnern und Suche, Quelle im Menü „Material hinzufügen“ (FR-3.5, ADR-0022; delegiert, Teilplan 22)
- 2026-12-12: UI-27 new — Ferien übernehmen: Blatt aus „Unterrichtsfrei“ mit Auswahl (Bundesland, Schulart, Schuljahr, Feiertage) und Vorschau, Fehler als Aussage mit „Erneut versuchen“, Namensnennung OpenHolidays/ODbL, „Übernommen“ in der Liste (FR-7.1, ADR-0023; nach best practice, von Andreas delegiert)
- 2026-12-12: UI-24 new — Sitzplan-Editor: Raster in Lehrersicht links, Inspector rechts, Segment „Belegung/Aufbau“, Tausch mit zwei Tipps, Hinweise statt Alert (FR-22.2 bis FR-22.4; nach Apples Richtlinien, von Andreas delegiert)
- 2026-12-12: UI-24.1 new — Sitzplan in der Stunde als Blatt mit Umschalter „Sicht der Klasse“; am Smartboard immer Sicht der Klasse mit großen Namen (FR-22.5, FR-22.6; delegiert)
- 2026-12-12: UI-24.1 changed — Umsetzung: ohne Sitzplan der Weg als Text statt Knopf „Sitzplan anlegen“, damit der Editor mit den Sitzregeln nicht aus der Stunde öffnet (FR-22.7, Q-19); kein Fensterfoto, solange der Sitzplan am Smartboard steht (delegiert)
- 2026-12-12: UI-24 changed — Umsetzung nach HIG-Prüfung: Plätze als Knöpfe mit mindestens 44 pt, Raster scrollt statt zu schrumpfen, Bereich bei schmaler Breite anfangs zu, Hinweis nach erfolglosem „Erzeugen“ sichtbar und gesprochen, Löschen auch per Kontextmenü, Rückfrage vor „Sitzplan löschen“ (delegiert)
- 2026-12-13: UI-28 changed — Umsetzung festgehalten (Abschnitt „Umsetzung“); Abweichungen von den Startwerten, jeweils delegiert nach Apples Richtlinien: Mac-Detailangaben 12 statt 11 pt (Abstand zu den Listenangaben bleibt sichtbar); Mac-Kacheln Mindestbreite 200 statt 240 (zwei Spalten im kleineren Mac-Fenster); Leistenradius 26 mit Innenabstand 10, Vorschau 16 von Hand konzentrisch gerechnet statt `ConcentricRectangle` (am Bau nicht belegt prüfbar); „beginnt in“ nur innerhalb von 60 Minuten, sonst stünde morgens eine Stundenzahl in der Kapsel
- 2026-12-13: UI-28 changed — die Uhr der Arbeitszeit rollt mit dem Zahlenübergang jede Sekunde; Spannung zu UI-14 (ruhige Oberfläche), an den Bildschirmfotos zu prüfen; Ausweichen wäre der Übergang nur für die Kennzahlen
- 2026-12-13: UI-28 changed — Blättern ohne Beschnitt, weil `.clipped()` Liste und Detail an der sicheren Fläche unter Leisten und Glasspalte abschneidet; die alte Seite schiebt kurz über den Rand
- 2026-12-13: UI-28 changed — „frei“ im Sitzplan bleibt sekundär (Platzhalter statt Rang, kein Inhalt); Leertext im Stundendetail von Vorbereiten ist jetzt die Aussage „Ohne Material“ der Tagesansicht; Jahresplan zeigt Spalte „KW“ und die Wochenzeile kurz „Woche n · Thema“
- 2026-12-13: UI-28 changed — UI-28.9 nicht gebaut: kein eigenes SF-Symbol als handgeschriebene Vorlage, weil ein fehlerhaftes Symbol-Set den Bau des Asset-Katalogs bricht und sich ohne Mac nicht prüfen lässt
- 2026-12-13: Q-67 new — App-Icon in Ebenen (Icon Composer) und eigenes Symbol „Heute“ (SF Symbols) legt Andreas an
- 2026-12-13: UI-29 new — eigene Mac-Oberfläche: Übersicht als Start, Stundenbühne, Wochenraster mit Materialregal, Stunde in der Menüleiste; gewählt von Andreas an drei gerenderten Richtungen
- 2026-12-13: UI-30 new — iPad: Stundenbühne mit runder Leiste, mit verbundenem Zweitbildschirm die Regieansicht; gewählt von Andreas an drei gerenderten Richtungen; ändert UI-28.4
- 2026-12-13: UI-29 changed — UI-29.2 zeigt die Bedienung des Zweitbildschirms in der Glasspalte, Q-68 mit Ja beantwortet
- 2026-12-13: UI-28 changed — UI-28.4 Smartboard-Leiste passt sich der Breite an: erst alles in einer Zeile mit Beschriftungen, dann kompakt (Symbole statt Überschriften, Menü statt Segmente, Verbindungsstand als Symbol), zuletzt zwei Zeilen neben der Vorschau; Anlass: Rückmeldung zu 0.1.1 am iPad, Beschriftungen brachen je Buchstabe um und der Start-Knopf schrumpfte zum leeren Balken
- 2026-12-13: UI-30 changed — umgesetzt (Teilplan 25): runde Leiste 76 pt, Radius 38, Rand unten 16, Vorschau 104×58 aspect-fit mit Rand (FR-11.5), Knöpfe Material/Tafel/Klasse/Sitzplan/Dunkel mit Symbol und Kurzwort; Bühne mit Zeitstrahl, Radius 30, Thema 40 pt, Kacheln ≥ 300 mit Vorschau 180; Regieansicht mit Live-Bild und Spalte 360 pt
- 2026-12-13: UI-30.2 changed — Abweichungen (delegiert): vier statt drei Rückfallstufen der Leiste (letzte = zweizeilige Form aus UI-28.4); gewählter Knopf deckend `primary` mit hellem Inhalt (kehrt sich im Dunkelmodus um); „Dunkel“ ist Umschalter (zweites Tippen → vorheriger Inhalt); „So verbinden“ ohne Wort als Symbol `tv.slash`; die Klassensteuerung ist nur bei voller Breite beschriftet
- 2026-12-13: UI-30.1 changed — Abweichungen (delegiert): „Danach“ ohne Raum, weil `Lesson` kein Raumfeld hat; der runde Knopf links vom Zeitstrahl ist der Systemknopf der Seitenleiste; Hausaufgabe als dritte ruhige Fläche neben „Bereitlegen“ und „Danach“; bei eingeklappter Liste hängen Tagesbedienung (Blättern, Heute, Hilfe), Tagestitel und Statusleiste an der Bühne; „Material ohne Stunde“ als Zeile, die die Liste öffnet
- 2026-12-13: UI-30.3 changed — Abweichung: Stift im Live-Bild vorerst als Tipp, der Anzeige bzw. Tafel öffnet. Grund: Betrachter und Tafel sind Vollbild-Ansichten über der ganzen Tagesansicht; solange Material oder Tafel am Zweitbildschirm stehen, ist die Regieansicht verdeckt – das Live-Bild zeigt in der Praxis Klasse, Sitzplan oder Dunkel. Schreiben im Spiegel braucht einen Umbau von Betrachter und Tafel → Q-69. Statusleiste und ein Knopf „Stunden anzeigen“ (ohne gewählte Stunde) in der Spalte; das Live-Bild folgt dem Erscheinungsbild des Beamers, die übrige Fläche ist dunkel. Das Blatt „Sitzplan“ schließt sich beim Trennen des Bildschirms (Wechsel zur Bühne)
- 2026-12-13: Q-69 new — Stift im Live-Bild der Regieansicht (UI-30.3)
- 2026-12-13: Q-69 answered — Ja: Stift im Live-Bild wie UI-30.3 beschlossen; der Tipp zum Öffnen der Anzeige bzw. Tafel ist eine Zwischenstufe bis Teilplan 27
- 2026-12-13: UI-29 changed — UI-29.4 umgesetzt wie beschlossen: gelbe Kapsel in der Menüleiste als gerendertes Bild (Entscheidung Andreas 2026-12-13, „gelb hinterlegt, wie UI-29.4“)
- 2026-12-13: UI-29 changed — umgesetzt (Teilplan 24): Übersicht mit Zeitstrahl in Glas (Blockhöhe 44 pt, überschneidende Stunden als Spuren), Fachfarben nach Position unter den eigenen Fächern (sechs Töne, kein Gelb); Stundenbühne über `-FrontstageOpenStage` und „Stunde zeigen“ aus der Menüleiste; Wochenraster mit Weg zur nächsten Unterrichtswoche auch in Ferienwochen; Materialregal 280 pt mit Quelle als Pfad und Verwendung je Datei (Woche ± 4 Wochen)
- 2026-12-13: UI-29.2 changed — Abweichung (delegiert): die Bühne zeigt unter „Danach“ keinen Raum, weil `Lesson` kein Raumfeld hat
- 2026-12-13: UI-29.2 changed — umgesetzt (Teilplan 26): oben in der Glasspalte der Bühne Vorschau des Zweitbildschirms (volle Spaltenbreite, Radius 10, Format des Bildschirms) mit grünem Punkt unter „Das sieht die Klasse“, darunter Klasse, Material, Tafel, Sitzplan (nur mit Klassenliste), Dunkel aus Symbol und kurzem Wort in drei Spalten (zweite Reihe statt Abschneiden), darunter Timer und Arbeitsform senkrecht; ohne Bildschirm nur „Kein Bildschirm verbunden“. Delegiert: Zweitbildschirm als randloses AppKit-Fenster über der Menüleiste des externen Bildschirms (SwiftUI kennt keine Bildschirmliste); externer vor eingebautem Bildschirm, gespiegelte nie; „Material“ öffnet das erste Material der Stunde in der Anzeige (Blatt), ist schon Material am Bildschirm, wählt es nur aus; die Glasspalte scrollt bei kleinem Fenster
- 2026-12-13: UI-30.3 changed — umgesetzt (Teilplan 27, Q-69): Mit Zweitbildschirm öffnen Anzeige und Tafel in der Regieansicht an der Stelle des Live-Bilds und werden dort mit dem Stift beschrieben; „Fertig“ zeigt wieder das Live-Bild. Delegiert: Die Form friert ein, solange Anzeige oder Tafel offen sind (Trennen beim Schreiben wechselt erst nach „Fertig“); eingebettet sind Material-Kacheln, Tafel-Knopf und Tipp aufs Live-Bild gesperrt, damit nie zwei Ansichten denselben Bildschirm bespielen; ein Wechsel von Stunde, Tag, Breite oder Reiter schließt das Eingebettete (Striche werden gesichert). Die Abweichung „Stift vorerst als Tipp“ ist damit aufgehoben
- 2026-12-13: UI-29.2 changed — Mac: Spiegelt der Mac per AirPlay, zeigt die Glasspalte „Bildschirm wird gespiegelt“ statt „Kein Bildschirm verbunden“, darunter „So verbinden“ als Popover (Kontrollzentrum › Bildschirmsynchronisierung › Apple TV › „Als separaten Bildschirm verwenden“; Kabel als Weg ohne Schulnetz); Knopf im Stil eines Links (delegiert, kein Beschluss vorhanden)
- 2026-12-13: Q-70 new — Modusknöpfe der Regieansicht, solange Anzeige oder Tafel eingebettet offen sind
- 2026-12-14: Q-70 answered — Modusknöpfe gesperrt, solange Anzeige oder Tafel eingebettet offen sind
- 2026-12-14: UI-30.3 changed — Eingebettet sind auch Klasse, Sitzplan und Dunkel gesperrt (Q-70), damit der Bildschirm immer zeigt, worauf die Lehrkraft schreibt; die eingebettete Anzeige zeigt keine eigene Smartboard-Leiste, Timer und Arbeitsform stehen in der Spalte
- 2026-12-15: Q-71 new — Aussehen von Vorlagenblatt, Tischflächen und Ausdruck des Sitzplans (FR-22.10, FR-22.11)
- 2026-12-15: UI-24 changed — Abweichung im Code: Der Wortlaut „Ein Platz ist eine Kachel“ ist durch zusammenhängende Tischflächen überholt (FR-22.10: Tische sind Einheiten, Doppeltisch = eine Fläche über zwei Plätze, an den Seiten des U senkrecht); im Editor kommt der Knopf „Vorlage …“ im Modus „Aufbau“ dazu. Das Aussehen ist nicht beschlossen, nur nach UI-24 und UI-24.1 gebaut (Q-71); kein neuer Gestaltungsbeschluss
- 2026-12-16: UI-3, UI-9, UI-11, UI-13, UI-15, UI-17, UI-18, UI-21, UI-24, UI-24.1, UI-26, UI-27, UI-28, UI-29, UI-30 changed — Rückfluss der Behebung nach dem Review vom 2026-12-16; die einzelnen Änderungen stehen am jeweiligen Beschluss (Sitzungsnotiz)
- 2026-12-16: Q-21 changed — Die Zeile vom 2026-11-13 sagte „removed“; die Frage ist beantwortet, nicht entfernt
- 2026-12-16: Q-38 changed — HIG iPad 10 ergänzt
- 2026-12-16: Q-95 bis Q-104 new
- 2026-12-17: UI-31 new — „Sitzpläne“ als sechster Hauptbereich zwischen Arbeitszeit und Einrichten, mit „Sitzplan ansehen“ ohne Stunde; „Einrichten › Klassen“ entfällt (Andreas: Sitzpläne „nicht so versteckt“; Name, Ort und Knopf delegiert); verworfen: Bereich „Klassen“, zweiter Weg neben „Einrichten › Klassen“, nur ein Menüeintrag am Mac
- 2026-12-17: UI-23 changed — sechs statt fünf Einträge; „Einrichten“ bleibt der letzte, davor „Sitzpläne“ (UI-31)
- 2026-12-17: UI-24 changed — der Editor liegt unter „Sitzpläne › 8b“ statt „Einrichten › Klassen › 8b“ (UI-31)
- 2026-12-17: UI-24.1 changed — die Aussage ohne Sitzplan nennt den Bereich „Sitzpläne“; dasselbe Blatt öffnet auch ohne Stunde aus der Liste einer Klasse (UI-31)
- 2026-12-17: UI-26.1 changed — Menü „Darstellung“ mit sechs Bereichen, ⌘5 „Sitzpläne“, ⌘6 „Einrichten“ (vorher ⌘5); betrifft auch den Verweis in UI-29 (UI-31)
- 2026-12-29: UI-32 new — iPhone mit Heute, Auswertung und Einrichten; Lücken füllen statt Uhr bedienen (FR-20.10, ADR-0025), delegiert
- 2026-12-29: UI-33 new — iPhone „Heute“ mit Wochenleiste, Tagesband und einer Frage auf einmal, Hefte als Striche, Uhr als Leiste über den Tabs; delegiert; verworfen: Uhr zuerst, Zeitachse, eine Frage je Bildschirm
- 2026-12-29: UI-32 changed — Aufbau von „Heute“ durch UI-33 ersetzt
- 2026-12-29: UI-34 new — Schnellzugriff am iPad als letzter Eintrag der Leiste, mit Suche und ⌘K (FR-23), delegiert; verworfen: eigene Anzeige, schwebendes Blatt. UI-23 und UI-31 gelten weiter: „Einrichten“ bleibt der letzte Bereich, der Schnellzugriff steht dahinter
- 2026-12-29: UI-35 new — Vorauswahl in Vorbereiten und Jahresplan, breitere Wochenspalte mit fester Wochenleiste, Bühne füllt die Höhe, „Letzte Stunde“; delegiert. UI-28.7 (Zeit darf unter den Titel) und UI-30.1 (Bühne) changed
- 2026-12-29: UI-18 changed — Woche mit sieben beschrifteten Tagen, „Wann“ mit gefüllten Zellen, gleich hohe Kacheln; am iPhone kleinere, einzeilige Zahlen; delegiert
- 2026-12-29: UI-20 changed — einmalige Frage, danach direktes Speichern ohne Rückfrage, Stand in „Heute“ und an der Kachel (Vorgabe von Andreas, ADR-0026; Form delegiert)
- 2026-12-29: UI-36 new — Material über den Titel der Anzeige wechseln; „Fertig“ schließt sofort; delegiert; verworfen: Reiter, Wischen, „Tafel“ im Menü
- 2026-12-29: UI-37 new — iPhone: Seiten statt Blätter für Orte, Tage und Zeiträume wischen (Wunsch von Andreas, Einzelheiten delegiert)
- 2026-12-31: UI-49 new, UI-50 new — „Heute“ und Regieansicht mit großen Flächen, Klassenbildschirm wächst mit (Rückmeldungen zu 0.1.10, Form delegiert); UI-30.1 bis UI-30.3 und UI-36 changed, Antworten zu Q-69 und Q-70 abgelöst, Q-37 zur Schriftgröße teilweise beantwortet
- 2026-12-31: UI-52 new, UI-49 und UI-51 changed, Q-69 und Q-70 changed — Regieansicht als ein Bild, in dem geschrieben wird (Variante C, gewählt von Andreas; Einzelheiten delegiert)
- 2026-12-31: UI-51 new — Schreiben ohne Leisten, Regieansicht mit großem Bild, Materialliste, Schloss an Gesperrtem (Auftrag von Andreas, Einzelheiten delegiert); UI-49.1, UI-49.3 changed
- 2026-12-30: UI-18 changed, UI-33 changed — „Ändern …“ an der laufenden Uhr, laufende Erfassung im Tagesband antippbar (FR-20.1, delegiert)
- 2026-12-30: UI-19 ergänzt — Mitteilung bei einem Start auf einem anderen Gerät (FR-20.14, Wunsch von Andreas, Form delegiert)
- 2026-12-30: UI-46 new — Video mit Ausschnitten (FR-25, FR-25.1; Grundriss von Andreas angenommen, Einzelheiten delegiert)
- 2026-12-30: UI-45 new — Frage nach Nutzungsdaten (FR-24, delegiert), noch nicht freigeschaltet
- 2026-12-30: UI-44 new, UI-18 und UI-19 ergänzt — Pausieren und Fortsetzen (Wunsch von Andreas, Form delegiert, FR-20.13)
- 2026-12-30: UI-43 new — Fachfarbe in Übersicht, Zeitstrahl und Bühne, Dateisymbole, Treffer in der Palette (Auftrag von Andreas nach Vorbildern zu suchen, delegiert); UI-29.1, UI-29.2, UI-30.1 changed
- 2026-12-30: UI-40 new, UI-41 new, UI-42 new — Schnellzugriff am Mac, neue Übersicht, Mac-Feinschliff (Wunsch von Andreas, delegiert); UI-18, UI-26, UI-29.1, UI-34 und UI-35 am Mac changed
- 2026-12-30: UI-38 new, UI-39 new, UI-31 ergänzt — Sitzpläne als Kacheln, Sitzplan vor den Namen, Mac-Formulare gruppiert (fünf Rückmeldungen aus TestFlight, delegiert)
