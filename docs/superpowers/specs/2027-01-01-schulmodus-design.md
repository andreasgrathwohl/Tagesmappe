# Schulmodus – Entwurf

Status: abgenommen von Andreas am 2027-01-01, mit der Ergänzung „Funktionen freigeben“ (Teil 3). Ausnahme: der Vertrieb am Mac (Teil 4) ist offen.

Kennzeichnung: **[Andreas]** = von ihm gesagt oder gewählt. **[Vorschlag]** = Festlegung des Entwurfs, die er ändern kann.
Was ohne Kennzeichen steht, folgt aus dem Bestand.

## Absicht

Schulen sollen Frontstage für ihr Kollegium kaufen können. Ablauf **[Andreas]**: Die Schule bestellt beim Betreiber und zahlt per
Rechnung. Ihre Lehrkräfte bekommen Zugangscodes. Die Schule verwaltet diese Codes auf einer eigenen Administrationsseite und kann sie
deaktivieren. Der Betreiber erledigt Schulen, Rechnungsstellung „und alles“ in seiner eigenen Verwaltung.

### Ziele

1. Der Betreiber führt Angebot, Auftrag, Rechnung, Zahlung, Erinnerung und Storno in `/admin`, ohne zweites Rechnungsprogramm.
2. Eine Schule verwaltet ihre Codes selbst, ohne Rückfrage beim Betreiber.
3. Eine Lehrkraft gibt einmal einen Code ein und hat alle Funktionen.
4. Der Kauf für einzelne Lehrkräfte (FR-13) bleibt unverändert und wird durch den Schulmodus nicht gefährdet.

### Nicht-Ziele

- Keine Ausgaben, keine EÜR, keine Steuererklärung, keine Bankanbindung. Der Betreiber exportiert für den Steuerberater.
- Keine Online-Bezahlung und keine Selbstregistrierung von Schulen.
  **Geändert 2027-01-01 [Andreas]:** Schulen können über die Website unverbindlich anfragen, siehe „Registrierung“. Ausgeschlossen bleiben
  Online-Bezahlung und ein Zugang, den sich eine Schule selbst anlegt.
- Keine Unterrichtsfunktionen für die Schulverwaltung (Vertretungsplan, gemeinsame Pläne).
- Keine Verwaltung mehrerer Betreiberkonten.

### Was es zum Fehlschlag machen würde

- Die Schule oder der Betreiber sieht Unterrichtsdaten, Klassenlisten, Arbeitszeiten oder wann jemand die App benutzt.
- Eine Lehrkraft verliert beim Sperren oder beim Lizenzende ihre Daten.
- Im Unterricht fällt eine bezahlte Funktion aus, weil Netz oder Dienst fehlen.
- Eine gestellte Rechnung lässt sich nachträglich ändern oder geht verloren.

## Randbedingungen

- **Apple:** Richtlinie 3.1.1 verbietet eigene Lizenzschlüssel zum Freischalten. 3.1.3(c) erlaubt den Zugang zu vorab Gekauftem, wenn die App
  „only sold directly by you to organizations or groups for their employees or students“ ist. Wortlaut am 2027-01-01 auf der Seite
  von Apple geprüft. Ob Apple die Schul-App so annimmt, ist offen. Dagegen
  spricht auch 4.3(a) („Don't create multiple Bundle IDs of the same app“). Anfrage: `docs/release/apple-anfrage-schulversion.md`. Bei einem Nein
  ist die nächste Möglichkeit eine Custom App über Apple School Manager; sie setzt voraus, dass die Schule diesen benutzt.
- **Steuer:** Gelesen in den Gesetzestexten am 2027-01-01, keine Steuerberatung:
  - § 19 UStG: Kleinunternehmer bis 25.000 € Gesamtumsatz im Vorjahr und 100.000 € im laufenden Jahr, über alle Tätigkeiten zusammen.
  - § 34a UStDV: Pflichtangaben der Kleinunternehmerrechnung mit Hinweis auf die Befreiung; eine E-Rechnung ist für sie nie Pflicht.
  - § 14 UStG: Rechnung an eine juristische Person innerhalb von sechs Monaten; elektronischer Versand an Nichtunternehmer mit Zustimmung.
  - § 14b UStG: Rechnungen acht Jahre aufbewahren, ab Ende des Ausstellungsjahres.
- **NFR-2** („Keine Daten auf Servern des Produkts“) bekommt eine eng benannte Ausnahme: Vertrags- und Lizenzdaten der Schulen.
- Der Dienst bleibt ein Prozess mit SQLite (ADR-0015), ausgeliefert als git-verwalteter Dockhand-Stack.
- Keine echten Schulen, Adressen oder Bankdaten im Repo. Auch die Absenderdaten der Rechnung liegen nur in der Laufzeitdatenbank.

## Wege

### App

| Weg | Dafür | Dagegen |
|---|---|---|
| **1. Eigene App „Frontstage Schule“ – gewählt [Andreas]** | passt am besten zu 3.1.3(c); eine Ablehnung träfe den Einzelverkauf nicht | zweiter Store-Eintrag, zweite Prüfung, längerer Release |
| 2. Codefeld in der heutigen App | ein Eintrag, ein Bau | widerspricht 3.1.1 dem Wortlaut nach; gefährdet die bestehende App |
| 3. Bezahlte Fassung über Apple School Manager (bisheriges FR-13.2) | Apple rechnet ab | keine eigene Rechnung, kein Deaktivieren durch die Schule |

### Rechnungen

| Weg | Dafür | Dagegen |
|---|---|---|
| **1. Vollständig in `/admin` – gewählt [Andreas]** | ein Ort für alles | Unveränderbarkeit, Archiv, Sicherung und Verfahrensbeschreibung liegen beim Betreiber |
| 2. Rechnungsprogramm, in `/admin` nur der Status | fremdes Programm trägt das Format und das Archiv | zweites Programm, doppelte Eingabe |

## Begriffe (Vorschlag für das Glossar)

| Begriff | Bedeutung | Im Code |
|---|---|---|
| Schule | Kunde, dessen Lehrkräfte die Schul-App nutzen | `School` |
| Rechnungsempfänger | wer die Rechnung bekommt; die Schule selbst oder ihr Schulträger | `BillingParty` |
| Schullizenz | Recht einer Schule auf eine Zahl von Zugangscodes für einen Zeitraum | `SchoolLicense` |
| Zugangscode | Code für genau eine Lehrkraft | `AccessCode` |
| Schulverwaltung (Zugang) | Person der Schule, die Codes verwaltet | `SchoolAdmin` |
| Schulportal | Administrationsseite der Schule | `portal` |

„Schulverwaltungssystem“ im bestehenden Glossar bleibt etwas anderes (Stundenplan-Quelle).

## Teil 1 – Verwaltung des Betreibers (`/admin`)

Navigation: **Übersicht · Schulen · Rechnungen · Rückmeldungen · Nutzung · Einstellungen**. Startseite wird die Übersicht.

```
Übersicht
  Zu erledigen
    2 Rechnungen überfällig            1.200,00 €   ansehen
    1 Lizenz endet in 30 Tagen         Musterschule ansehen
    3 neue Rückmeldungen                            ansehen
  Umsatz 2027     6.400 € von 25.000 €   [=====---------------]

Musterschule                                  aktiv
  Lizenz     40 Codes · bis 31.07.2027 · 31 vergeben
  Kontakt    Ansprechperson, E-Mail · Schulportal: eingeladen
  Rechnung   an: Schulträger Musterstadt · Leitweg-ID vorhanden
  Vorgänge   AN-2027-0003 angenommen · RE-2027-0007 offen, fällig 15.02.
  [Angebot] [Rechnung] [Lizenz ändern] [Schule sperren]
```

- **Schule:** Name, Ort, Bundesland, Ansprechperson, interne Notiz. Löschen nur ohne Rechnung, sonst archivieren.
- **Rechnungsempfänger:** eigener Datensatz mit Anschrift, E-Mail, Bestellnummer, Leitweg-ID; mehrere Schulen können denselben haben.
- **Lizenz:** Zahl der Codes, Beginn, Ende. Vorgabe für das Ende ist der nächste 31. Juli, frei änderbar **[Vorschlag]**. Mehr Codes während
  der Laufzeit: Zahl erhöhen und eine weitere Rechnung stellen. Verlängern setzt das Ende neu; Codes bleiben gültig. Eine Zahl unter den
  vergebenen Codes wird abgelehnt: erst sperren, dann verringern.
- **Schule sperren** nimmt allen Codes sofort die bezahlten Funktionen, ohne Nachlauf; das Portal ist dann nur noch lesbar. Rückgängig per Knopf.
- **Ein Storno ändert keine Lizenz.** Die Verwaltung fragt danach, ob die Schule gesperrt werden soll.
- **Kein Automatismus bei Zahlungsverzug [Vorschlag]:** Codes gelten ab Auftrag, nicht ab Zahlungseingang. Sperren entscheidet der Betreiber.
- **Anmeldung [Vorschlag]:** Zum bestehenden Passwort kommt ein zweiter Faktor (TOTP, Wiederherstellungscodes), weil hier künftig
  Rechnungen und Kundendaten liegen. Er muss eingerichtet sein, bevor die erste Schule angelegt wird.

## Teil 2 – Rechnungen

> **Gebaut 2027-01-01** (Abschnitt B, Plan 34). Maßgeblich ist jetzt FR-18.8 im PRD. Abweichungen vom Text unten: Angebote lädt der Betreiber
> herunter, der Dienst verschickt sie nicht. Die XRechnung entsteht immer, wenn der Empfänger eine E-Mail-Adresse hat. Der Umsatz steht auf der Seite
> „Rechnungen“, die Übersicht zeigt nur den Hinweis. Ohne frische Sicherung warnt der Dienst nicht nur, er stellt keine Rechnung aus. Ein Rabatt gilt
> für das ganze Dokument, nicht als eigene Zeile. Nach der Endprüfung am selben Tag: Der Umsatz des Jahres steht doch immer in der Übersicht, die
> Ausfuhr hat eine zweite Liste für Zahlungen nach Eingang, und ohne vermerkte Zustimmung zur E-Rechnung warnt der Versand. Vor Teil C zu entscheiden:
> Brauchen Lizenzen Zeiträume (Q-118)?

**Ablauf:** Angebot (freiwillig) → Auftrag → Rechnung → Zahlung → bei Bedarf Erinnerung oder Storno.

- **Preis [Andreas, 2027-01-01]:** Jahreslizenz, gestaffelt, netto je Code und Schuljahr: Codes 1 bis 10 je 9,90 €, 11 bis 30 je 7,90 €, 31 bis 60
  je 5,90 €, ab dem 61. je 4,90 €; mindestens 99 € je Rechnung. Jeder Stufenpreis gilt nur für die Codes in der Stufe, sonst wären 31 Codes billiger
  als 30. Die Staffel steht in den Einstellungen und ist in jedem Angebot und jeder Rechnung überschreibbar. Freie Positionen und Rabattzeilen sind
  möglich. ~~Offen für den Plan zu Abschnitt B: wie Staffel und Mindestbetrag bei einer Nachbestellung im laufenden Jahr gelten.~~ Entschieden 2027-01-01
  (delegiert): Eine Nachbestellung mit demselben Ende kostet die Differenz, als wäre alles auf einmal bestellt; ein bezahlter Zuschlag wird angerechnet.
  Vorgeschlagen wird immer der volle Preis; für ein angebrochenes Jahr trägt
  der Betreiber einen Rabatt ein. Preise sind Nettopreise: Als Kleinunternehmer ist das der Endbetrag, bei Regelbesteuerung kommen 19 % dazu.
  Offene Angebote behalten ihre Steuerart nicht still: Beim Umstellen listet die Verwaltung sie auf, damit sie neu erstellt werden.
- **Entwurf und Ausstellen:** Ein Entwurf ist frei änderbar und hat keine Nummer. „Ausstellen“ vergibt in einer Transaktion die nächste Nummer
  (`RE-JJJJ-NNNN`), friert Inhalt, Absender, Empfänger und Steuerart ein und erzeugt die Dateien mit Prüfsumme. Danach ist nichts mehr
  änderbar oder löschbar, auch nicht über die Datenbankschicht (Trigger). Einzige Ausnahme: Löschen nach Ablauf der Aufbewahrung, mit Protokoll.
- **Korrigieren** heißt stornieren: eine eigene Stornorechnung (`ST-JJJJ-NNNN`) mit Bezug, danach bei Bedarf eine neue Rechnung.
- **Steuerart:** „Kleinunternehmer § 19“ oder „Regelbesteuerung 19 %“, mit Gültig-ab-Datum in den Einstellungen. Vorgabe beim Einrichten ist
  Kleinunternehmer. Die Umstellung nimmt der Betreiber vor, nie der Dienst.
- **Umsatzwächter:** Die Übersicht zeigt den vereinnahmten Umsatz gegen 25.000 € und 100.000 €. Umsätze außerhalb (App Store, andere Tätigkeiten)
  trägt der Betreiber als Jahressumme ein. Ab 80 % erscheint ein Hinweis, mit dem Steuerberater zu sprechen.
- **Dateien:** je Rechnung ein PDF mit eingebetteten Daten (ZUGFeRD, Profil EN 16931) und auf Wunsch eine XRechnung als XML. Mit Leitweg-ID
  ist XRechnung vorausgewählt. Automatisierte Tests prüfen beide Formate gegen den offiziellen Validator.
- **Versand:** per E-Mail aus der Verwaltung, wenn SMTP eingerichtet ist; sonst herunterladen. Hochladen in ein Behördenportal bleibt Handarbeit.
  Die Zustimmung zum elektronischen Empfang ist ein Feld beim Rechnungsempfänger.
- **Zahlung:** Betrag und Datum von Hand, Teilzahlungen möglich. Überfällig ist, was nach Fälligkeit offen ist; Vorgabe 30 Tage **[Vorschlag]**.
- **Erinnerung:** als PDF und E-Mail, ohne Gebühren, nur auf Knopfdruck.
- **Export:** je Zeitraum eine CSV-Liste (Nummer, Datum, Empfänger, Netto, Steuer, Brutto, Zahlungseingänge) und ein ZIP aller Belege.
- **Aufbewahrung:** acht Jahre ab Jahresende, ausgenommen vom Löschlauf der Rückmeldungen. Danach meldet die Übersicht, was gelöscht werden darf.
- **Protokoll:** Ausstellen, Versand, Zahlung, Storno und Einstellungsänderungen stehen mit Zeitpunkt in einem Protokoll, das nur wächst.
- **Sicherung:** Voraussetzung für die erste echte Rechnung. Täglich eine verschlüsselte Sicherung von Datenbank und Belegen an einen zweiten Ort,
  plus eine nachgewiesene Rücksicherung. Die Übersicht warnt, wenn die letzte Sicherung älter als zwei Tage ist.
- **Verfahrensbeschreibung** unter `docs/release/`, damit der Betreiber den Ablauf einer Prüfung erklären kann.

## Registrierung (Schulanfragen)

> **Gebaut 2027-01-01** (Plan 35). Maßgeblich ist FR-18.9 im PRD.

Auftrag **[Andreas]**: „Und Schul Registrierung“. Die Einzelregeln sind delegiert; er kann sie ändern.

- **Anfrage statt Konto.** Die Schule schickt ein Formular und bekommt keinen Zugang; den gibt es erst mit dem Schulportal (Teil 3). Aus der Anfrage
  legt der Betreiber Schule und Rechnungsempfänger an.
- **Standard aus.** Schalter in der Verwaltung, nur mit `DATA_KEY`, zweitem Faktor und gelesenem Datenschutztext. Verworfen: Umgebungsvariable (braucht
  einen neuen Stack-Lauf).
- **Keine automatische Mail** an die angegebene Adresse (sonst Mailschleuder); die Bestätigung steht auf der Seite.
- **Löschen:** Anfragen sechs Monate nach dem letzten Kontakt von selbst, Ablehnen sofort. Angenommene Schulen ohne Bestellung meldet die Übersicht;
  gelöscht wird von Hand. Verworfen: automatisch löschen (von Hand Ergänztes ginge verloren). Kosten: Die Frist hängt am Betreiber.
- **Datenschutzseite folgt dem, was läuft**, mit bedingten Abschnitten für Anfragen, Bestellungen (erst mit gespeicherten Daten) und Sicherungen.
- **Datensparsam und ohne Cookie:** kein Telefon, kein Feld für das Bundesland, keine IP-Adresse in der Datenbank.

## Teil 3 – Schulportal (`/portal`)

```
Musterschule                                   Abmelden
  40 Codes · 31 vergeben · 9 frei · gültig bis 31.07.2027

  [Codes erzeugen]  [Liste drucken]
  Code              Bezeichnung   Stand          Geräte
  FS-7K2M-Q9XT-4HPA  Kürzel MUS    in Benutzung   2      Sperren · Ersetzen
  FS-3DNW-8RCE-VY5J  –             noch frei      0      Sperren · Ersetzen
```

- **Erst mit Vertrag:** Einladen geht nur, wenn bei der Schule das Datum des Vertrags zur Auftragsverarbeitung eingetragen ist.
- **Zugang:** Der Betreiber lädt eine E-Mail-Adresse ein. Der Link gilt sieben Tage und einmal; darüber setzt die Person ihr Passwort. Eine Schule
  kann mehrere Zugänge haben. Passwort vergessen: neuer Link per E-Mail, ohne SMTP erzeugt ihn der Betreiber zum Kopieren.
- **Strikte Trennung:** Jede Abfrage im Portal ist an die Schule der Sitzung gebunden. Eine Portalsitzung öffnet nie `/admin` und umgekehrt.
- **Codes:** erzeugen bis zur Zahl der Lizenz, bezeichnen, sperren, entsperren, ersetzen. Gesperrte Codes geben ihren Platz frei; Entsperren
  braucht einen freien Platz. Ersetzen sperrt den alten und erzeugt einen neuen Code.
- **Bezeichnung** ist freiwillig. Hinweis am Feld: Kürzel genügt, kein Name nötig.
- **Ausgabe:** druckbare Zettel je Code mit Anleitung und QR-Code zur Schul-App.
- **Was die Schule sieht:** ob ein Code benutzt ist und auf wie vielen Geräten. **Nicht:** Zeitpunkte, Gerätenamen, Nutzung.
- **Funktionen freigeben [Andreas]:** „schulen sollen funktionen wie klassenliste freischalten können in ihrer admin seite“. Seite „Funktionen“
  mit einem Schalter je Funktion, gültig für alle Codes der Schule:

  | Funktion | Anfangs **[Vorschlag]** | Umfasst |
  |---|---|---|
  | Klassenliste und Sitzplan | aus | FR-22 samt Unterpunkten |
  | YouTube, Videolinks und Websites | an | FR-26, FR-27 |

  - Beim Einschalten der Klassenliste bestätigt die Schule, dass die Nutzung bei ihr genehmigt ist. Datum und Zugang werden festgehalten.
  - Die Freigabe steht in der signierten Bestätigung und wirkt beim nächsten Kontakt der App, nie während etwas gezeigt wird.
  - Nicht freigegeben heißt: sichtbar mit Schloss und „Von deiner Schule nicht freigegeben“.
  - Wird die Klassenliste wieder abgeschaltet, löscht die App nichts. Vorhandene Listen sind nicht mehr zu sehen, lassen sich aber löschen.
  - Nach Sperre oder Lizenzende gilt die zuletzt bekannte Freigabe weiter.
  - Der Betreiber sieht die Freigaben, ändert sie aber nicht. Weitere Funktionen kommen als neue Zeile dazu; die App übergeht unbekannte.
  - Grenze: Die Freigabe gilt nur in der Schul-App, nicht in der privaten App derselben Person.
- **Rechnungen** sieht die Schule im Portal nicht, weil oft der Schulträger zahlt **[Vorschlag]**.

## Teil 4 – Schul-App „Frontstage Schule“

- **Gleicher Quellcode, eigene Ziele** für iPad/iPhone und Mac samt Widgets, eigene Kennung, eigener Name, unterscheidbares Symbol, eigenes
  URL-Schema. Kein StoreKit-Kauf und kein Kaufangebot, auch kein Hinweis auf andere Kaufwege.
- **Freischaltung** wird eine austauschbare Quelle: in Frontstage wie bisher StoreKit, in der Schul-App die Schullizenz. Die Regel, was
  bezahlt ist, bleibt gleich. Anzupassen sind alle Stellen, die heute das Kaufangebot zeigen (`PaidGate`, `ControlRoomView`, `ControlRoomTools`,
  `QuickAccessPalette`, Wiederherstellen in `SetupView`).
- **Gesperrtes** bleibt sichtbar mit Schloss (UI-51). Statt des Kaufangebots steht dort: „Nicht freigeschaltet. Wende dich an deine Schule.“
- **Erster Start:** Code eingeben oder QR-Code scannen, sonst geht es nicht weiter. Das gilt auch am iPhone. Auch ein
  gesperrter oder abgelaufener Code öffnet die App, dann nur mit dem kostenlosen Kern und ohne Geräteplatz; so kommt nach einer Neuinstallation
  niemand um seine Daten. Ein Code gilt für bis zu fünf Geräte **[Vorschlag]**. Die
  Lehrkraft kann ein Gerät in der App abmelden; „Ersetzen“ im Portal setzt alle zurück.
- **Ohne Netz:** Der Dienst stellt eine signierte Bestätigung aus, 30 Tage gültig **[Vorschlag]**. Die App erneuert sie höchstens einmal am Tag
  und prüft sie ohne Netz. Eine Sperre wirkt beim nächsten Kontakt, spätestens nach 30 Tagen. Ist der Dienst gestört, gilt die letzte Bestätigung.
- **Nie mitten in der Stunde:** Läuft die Bestätigung ab oder kommt eine Sperre an, während etwas am Zweitbildschirm gezeigt wird, wirkt das erst
  nach dem Beenden.
- **Gesperrt oder Lizenz abgelaufen:** Der kostenlose Kern (FR-13) läuft weiter, alle Daten bleiben. Nach dem Lizenzende bleiben die
  bezahlten Funktionen 30 Tage mit Hinweis an **[Vorschlag]**. Keine Bestätigung gilt länger als bis zum Ende dieses Nachlaufs; die Fristen
  addieren sich nicht.
- **Wechsel zwischen beiden Apps:** Beide nutzen denselben iCloud-Container und denselben OneDrive-Ordner. Wer die Schule verlässt, lädt die private
  App und findet seine Daten dort, **sofern das Konto ihm gehört**. Liegen die Daten in einem Apple- oder Microsoft-Konto der Schule, enden sie
  mit diesem Konto; die Anleitung sagt das. Ein Umzug zwischen Konten ist nicht Teil dieses Entwurfs. Bei eingeschalteter Verschlüsselung (FR-29) wird gekoppelt oder der Wiederherstellungscode eingegeben.
- **Übertragen wird nur:** Code, zufällige Gerätekennung, Geräteart. Gespeichert wird zusätzlich das Datum der letzten Erneuerung, nur um alte
  Geräteplätze freizugeben; weder Schule noch Betreiber sehen es in der Oberfläche.
- **Mac – offen:** Für den Mac App Store sagt Richtlinie 2.4.5(vi): „They may not present a license screen at launch, require license keys, or
  implement their own copy protection.“ Ein Code beim Start widerspricht dem. Empfehlung: Die Mac-Fassung für Schulen außerhalb des Mac App
  Store anbieten (Developer ID, von Apple notarisiert), iPad und iPhone über den App Store. Kosten: eigener Weg für Updates am Mac.
  Entschieden wird nach der Antwort von Apple.
- **Vertrieb:** nicht gelistete App (nur über Link), falls Apple das genehmigt; sonst öffentlich gelistet **[Vorschlag]**. Die Prüfer bekommen eine
  Testschule mit Code.

## Daten und Sicherheit

- Codes: 12 zufällige Zeichen ohne verwechselbare Buchstaben. Gespeichert verschlüsselt (Anzeige im Portal) und als HMAC (Suche). Einlösen ist je
  Absender und insgesamt begrenzt; unbekannte Codes bekommen immer dieselbe Antwort.
- `DATA_KEY` wird Pflicht, sobald die erste Schule angelegt wird. Kontakte, Bezeichnungen und Belege liegen verschlüsselt (ADR-0031, E7).
- Der Signierschlüssel der Bestätigungen ist ein eigenes Geheimnis mit Kennung, damit er gewechselt werden kann. Die App trägt nur öffentliche
  Schlüssel, darunter einen Ersatz.
- Nach Vertragsende: Codes, Bezeichnungen, Geräteeinträge und Portalzugänge nach 90 Tagen löschen **[Vorschlag]**; Rechnungen bleiben.
- Für Bezeichnungen und Portalzugänge ist voraussichtlich ein Vertrag zur Auftragsverarbeitung nötig. Der Betreiber lässt ihn vor C prüfen.

## Reihenfolge

Jeder Abschnitt bekommt einen eigenen Plan und ist für sich nutzbar.

| | Inhalt | Voraussetzung |
|---|---|---|
| A | Schulen, Rechnungsempfänger, Lizenzen, Übersicht, zweiter Faktor | Merge von `feature/website-und-freigabe` |
| B | Angebote, Rechnungen, Zahlungen, Export, Sicherung (gebaut 2027-01-01) | A |
| C | Codes, Schulportal, Lizenz-Schnittstelle und Schul-App | A; Antwort von Apple |
| D | Website, Datenblatt, Vorlagen, Datenschutzerklärung | C; Absprache mit der Website-Sitzung |

A und B laufen unter Windows und Linux, ohne macOS-Minuten. C braucht einen CI-Lauf; der Release wird um zwei Uploads länger.

**Vor C:** Anfrage an Apple mit Beschreibung des Modells. Lehnt Apple ab, bleiben A und B brauchbar, und Teil 3 und 4
werden neu entschieden. Codes und Portal entstehen erst mit C, weil Codes ohne Schul-App nichts öffnen.

**Klassenlisten:** Eine Schule in Baden-Württemberg kann Namen in iCloud oder OneDrive voraussichtlich nicht genehmigen (Q-112, Website-Zweig).
Verkauft wird deshalb zunächst mit der Empfehlung „ohne Klassenliste“. Ein Datenort „nur auf diesem Gerät“ ist ein eigenes Vorhaben.

**Vor der ersten echten Rechnung:** Gewerbe und Steuerart geklärt, Muster einer Rechnung vom Steuerberater gesehen, Rücksicherung nachgewiesen.

## Rückfluss nach der Abnahme

- PRD: FR-13.2 geändert (bisheriger Wortlaut bleibt), neue Anforderungen für Verwaltung, Rechnungen, Portal und Lizenz; Nutzerschaft („Nicht
  Zielgruppe: Schulverwaltung“ gilt dann nur noch für den Unterrichtsteil), Glossar, NFR-2, RISK-7, AK ab AK-195, Fragen ab Q-114.
- ADR-0033 Schullizenz mit eigener App und signierter Bestätigung (one-way). ADR-0034 Rechnungen im eigenen Dienst (one-way).
- Architecture Doc, `wiki/`, `README.md`, `server/README.md`. Gestaltung offener Kategorien über `/design:design-runde`.
- PRD und Architecture Doc erst nach dem Merge der Website-Sitzung, weil beide dort geändert sind.

## Dem Bauenden überlassen

Tabellen und Module, Bibliotheken für PDF und E-Rechnung, Form der signierten Bestätigung, Art der Sicherung, Aufbau der XcodeGen-Ziele,
Wortlaut der Oberflächen im Ton von `DESIGN.md`.
