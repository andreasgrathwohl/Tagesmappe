# Texte für den App-Store-Eintrag

Quelle der Texte, die in App Store Connect stehen. Abgeleitete Darstellung: Was die App kann und was Abo und Einmalkauf
freischalten, entscheidet das PRD (FR-13); ändert sich dort etwas, wird dieser Text mitgezogen und in App Store Connect
neu eingetragen. Sprache Deutsch, Anrede „du“ wie in der App.

Grenzen von Apple: Untertitel 30 Zeichen, Werbetext 170, Beschreibung 4000, Schlüsselwörter 100 (mit Komma getrennt,
ohne Leerzeichen; Wörter aus Name und Untertitel zählen schon und gehören nicht hinein). Werbetext lässt sich jederzeit
ohne neue Version ändern, alle anderen Texte nur mit einer neuen Version.

Bewusst nicht behauptet: nichts zu Datenschutzrecht („DSGVO-konform“ o. ä.), solange Impressum und Datenschutzerklärung
nicht fertig sind (Q-44); keine Schulmanager-Anbindung (abgeschaltet, ADR-0016); kein Preis (der App Store zeigt
ihn selbst an).

## Untertitel (App-Informationen)

```
Unterrichtstag auf einen Blick
```

## Werbetext (je Version, iOS und macOS)

```
Material einmal den Stunden zuordnen – im Unterricht nur noch antippen. Tagesansicht, Präsentation mit Stift, Tafel, Jahresplanung und Arbeitszeit in einer App.
```

## Schlüsselwörter

```
Lehrer,Lehrkraft,Stundenplan,Unterricht,Schule,Smartboard,Tafel,Unterrichtsplanung,Arbeitszeit,PDF
```

## Beschreibung

```
Frontstage ist dein Tagesbegleiter für den Unterricht – auf iPad und Mac.

Bereite dein Material vor, wann es dir passt. Im Unterricht siehst du nur den heutigen Tag: Stunde antippen, das Material öffnet sich, die Klasse sieht es an der Wand. Kein Suchen in Ordnern, kein Wischen durch Dateien vor 30 Augenpaaren.

VORBEREITEN, WIE ES DIR PASST
• Material den Stunden deiner Woche zuordnen – auch mehrere Dateien je Stunde
• Für Parallelklassen mit einem Tipp übernehmen
• Fällt eine Stunde aus, wandert das Material einfach weiter
• Dein Material bleibt, wo es ist: iCloud Drive, OneDrive, Google Drive oder jeder andere Ort in der Dateien-App – immer im aktuellen Stand

IM UNTERRICHT: EIN TIPP, UND ES LÄUFT
• Die Tagesansicht zeigt nur heute – klar und ruhig, auch in der Fünf-Minuten-Pause
• PDFs, Bilder und PowerPoint-Präsentationen aus OneDrive zeigt Frontstage selbst, mit dem Stift zum Hineinschreiben
• Smartboard oder Beamer zeigen nur das Material – Tagesansicht, Sprechernotizen und Lösungen bleiben auf deinem iPad
• Stiftnotizen gehören zur jeweiligen Stunde, die Originaldatei bleibt unverändert
• Striche aus der Stunde übernimmst du auf Wunsch direkt in die PowerPoint-Präsentation

EIN STUNDENPLAN, DER MITDENKT
• A/B-Wochen, Ferien, Ausfall und Vertretungen
• Thema, Bereitlegen und Hausaufgabe direkt an der Stunde

DAS SCHULJAHR IM GRIFF
• Je Fach und Jahrgang das Schuljahr in Unterrichtswochen planen: Themen, Tests, Klassenarbeiten
• Frühere Jahre nebeneinander ansehen und den Vorjahresplan übernehmen
• Das Wochenthema erscheint beim Vorbereiten als Vorschlag

DEINE ARBEITSZEIT, EHRLICH ERFASST
• Mit einem Tipp starten und stoppen – am iPad oder am Mac, beide sehen dieselbe Erfassung
• Der Unterricht zählt automatisch aus dem Stundenplan mit
• Woche, Monat und Schuljahr mit Jahreskonto und Ferienausgleich, Ausfuhr als CSV
• Widget, Live-Aktivität auf dem Sperrbildschirm, Siri und Kurzbefehle, am Mac direkt in der Menüleiste
• Am iPhone: Lücken im Schultag mit einem Tipp füllen und Hefte beim Korrigieren zählen

KLASSENBILDSCHIRM UND TAFEL – IM ABO ODER ALS EINMALKAUF
• Ist gerade nichts geöffnet, zeigt die Wand Klasse, Fach, Uhrzeit und Thema der Stunde
• Timer und Arbeitsform für die ganze Klasse sichtbar
• Ein Tipp macht dein iPad zur Tafel – das Tafelbild bleibt bei der Stunde
• Eigene Farben und Erscheinungsbild ganz nach deinem Geschmack
Jahresabo, Monatsabo und Einmalkauf schalten dasselbe frei, auf all deinen Geräten. Ein Abo verlängert sich automatisch, bis du es kündigst – spätestens 24 Stunden vor Ende des Zeitraums in den Einstellungen deiner Apple-ID. Deine Tafelbilder bleiben auch danach gespeichert.
Nutzungsbedingungen: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://frontstage.grathwohl.dev/datenschutz/

DEINE DATEN BLEIBEN BEI DIR
Kein Frontstage-Konto, keine Werbung, kein Tracking. Stundenplan und Zuordnungen liegen in deinem iCloud oder deinem OneDrive, dein Material bleibt in deiner Ablage – nichts davon auf unseren Servern. iPad und Mac gleichen sich darüber ab.

HILFE, WENN DU SIE BRAUCHST
Ein Fragezeichen an jedem Bildschirm erklärt, was du gerade siehst – auch ohne Internet. Ideen und Hinweise schickst du direkt aus der App, mit Bildschirmfoto zum Markieren und Schwärzen.

Frontstage – damit vorne alles läuft.
```

## Adressen

| Feld | Wert |
|---|---|
| Support-URL | `https://frontstage.grathwohl.dev/` |
| Marketing-URL | `https://frontstage.grathwohl.dev/` |
| Datenschutz-URL (App-Datenschutz) | `https://frontstage.grathwohl.dev/datenschutz/` |

## Was nicht in App Store Connect hochgeladen wird

- **App-Symbol:** kommt aus dem Build (`Frontstage/Resources/Assets.xcassets/AppIcon.appiconset`, UI-1). App Store
  Connect zeigt es, sobald der erste Build verarbeitet ist; hochladen lässt es sich dort nicht.

## Bildschirmfotos

Fertig unter `werbung/app-store/` (iPad 13" quer, 2752 × 2064; Mac 2880 × 1800), in der Reihenfolge der Dateinamen hochladen. Sie zeigen
die erfundene Beispielschule. Bilder bezahlter Funktionen tragen „Mit Abo oder Einmalkauf“. Neu bauen: `werbung.md`.
