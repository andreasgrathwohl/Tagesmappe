# Frontstage verteilen – vom Apple-Konto bis TestFlight

Diese Anleitung führt dich einmal durch alles, was außerhalb des Repos nötig ist. Danach gilt: **Tag `vX.Y.Z` pushen →
GitHub Actions baut, signiert und lädt iPad- und Mac-App (je mit Widget-Erweiterung) zu App Store Connect hoch und fügt
den Build der externen TestFlight-Gruppe hinzu.**
Wie der Ablauf im Repo gebaut ist, steht in `docs/ARCHITECTURE.md`, Abschnitt „Bauen und Verteilen“.

Alle Beispiele nutzen Platzhalter. Ersetze `de.beispiel.frontstage` überall durch **deine** Bundle-ID. Echte Werte
gehören nie ins Repo – nur in GitHub-Variablen/-Secrets oder in `Config/Local.xcconfig` (nicht versioniert).

Vor jedem Release, der an andere geht: die [Prüfliste](pruefliste.md) am Gerät abhaken.

## Überblick: was du am Ende eingetragen hast

| Wert | Art auf GitHub | Woher | Beispiel (Platzhalter) |
|---|---|---|---|
| `FRONTSTAGE_BUNDLE_ID` | Repository-Variable | du wählst ihn (Schritt 2) | `de.beispiel.frontstage` |
| `FRONTSTAGE_TEAM_ID` | Repository-Variable | developer.apple.com → Account → Membership details | `ABCDE12345` |
| `CLOUDKIT_CONTAINER_ID` | Repository-Variable | Schritt 2 | `iCloud.de.beispiel.frontstage` |
| `APP_GROUP_ID` | Repository-Variable | Schritt 2 | `group.de.beispiel.frontstage` |
| `ASC_KEY_ID` | Secret im Environment `release` | App Store Connect, API-Schlüssel (Schritt 3) | 10 Zeichen |
| `ASC_ISSUER_ID` | Secret im Environment `release` | App Store Connect, API-Schlüssel (Schritt 3) | UUID |
| `ASC_KEY_P8_BASE64` | Secret im Environment `release` | die `.p8`-Datei, das Skript kodiert sie | – |
| `MSAL_CLIENT_ID` | Secret im Environment `release` | Microsoft Entra (Schritt 5) | UUID |
| `YOUTUBE_API_KEY` | Secret im Environment `release` | [Google Cloud Console](https://console.cloud.google.com/apis/credentials), API-Schlüssel (FR-26); beschränkt auf die Bundle-ID der App und die YouTube Data API v3 | – |
| `FEEDBACK_EMAIL`, `FEEDBACK_URL`, `FEEDBACK_APP_KEY` | Secrets im Environment `release` | Rückmeldedienst (ADR-0015, Q-42); `FEEDBACK_URL` = `https://frontstage.grathwohl.dev` | – |
| `SIGNING_CERT_P12_BASE64`, `SIGNING_CERT_PASSWORD` | Secrets im Environment `release`, optional | Signierzertifikat (Abschnitt „Festes Signierzertifikat“) | – |
| `CLOUDKIT_MANAGEMENT_TOKEN` | Secret im Environment `cloudkit-schema`, optional | CloudKit Console, Management Token (Abschnitt 7, nur für den Workflow) | – |
| `TESTFLIGHT_GROUP`, `TESTFLIGHT_DISTRIBUTE` | Repository-Variablen, optional | Name der externen TestFlight-Gruppe bzw. `false` zum Abschalten der automatischen Verteilung (Abschnitt 6) | – |

Pflicht für einen Lauf sind die ersten sieben (`TESTFLIGHT_*` sind optional). Fehlen `MSAL_CLIENT_ID`, `YOUTUBE_API_KEY` oder die
drei `FEEDBACK_*`, baut der Workflow trotzdem – mit Warnung und Platzhaltern (OneDrive-Anmeldung bzw. Rückmeldedienst
gehen dann nicht, YouTube-Links öffnen im Browser).

**Namensschema** (aus deiner Bundle-ID abgeleitet, so erwartet es `project.yml`):

| Kennung | Schema |
|---|---|
| App (iPad, iPhone und Mac, eine Kennung = Universal Purchase) | `<bundle>` |
| Widget-Erweiterung (iPad, iPhone und Mac) | `<bundle>.widgets` |
| iCloud-Container | `iCloud.<bundle>` |
| App-Gruppe | `group.<bundle>` |
| Microsoft-Weiterleitung | `msauth.<bundle>://auth` |

## 1. Apple Developer Program beitreten

1. Auf [developer.apple.com/programs/enroll](https://developer.apple.com/programs/enroll/) mit deiner Apple-ID
   anmelden (Zwei-Faktor-Anmeldung muss an sein).
2. **Einzelperson** oder **Organisation** wählen. Einzelperson geht sofort; im App Store steht dann dein eigener Name
   als Anbieter. Organisation braucht eine D-U-N-S-Nummer und dauert Tage bis Wochen. Für TestFlight reicht
   Einzelperson; wechseln lässt sich später nur über Apples Support.
3. Jahresgebühr bezahlen (99 € bzw. 99 USD). Die Freischaltung kann bis zu 48 Stunden dauern.
4. Unter **Account → Membership details** die **Team ID** notieren (10 Zeichen) → `FRONTSTAGE_TEAM_ID`.

## 2. Kennungen anlegen (Certificates, Identifiers & Profiles)

Auf [developer.apple.com/account/resources](https://developer.apple.com/account/resources/identifiers/list).
Zertifikate und Profile legst du **nicht** an – das macht Xcode im Workflow selbst (automatische Signierung mit
API-Schlüssel, von Apple verwaltetes Verteilungszertifikat). Ausnahme, optional: ein festes Entwicklungszertifikat
(Schritt 6, „Festes Signierzertifikat“).

1. **iCloud-Container**: Identifiers → `+` → *iCloud Containers* → Beschreibung „Frontstage“, Kennung
   `iCloud.<bundle>`.
2. **App-Gruppe**: Identifiers → `+` → *App Groups* → Beschreibung „Frontstage“, Kennung `group.<bundle>`.
3. **App-ID der App**: Identifiers → `+` → *App IDs* → *App* → Beschreibung „Frontstage“, *Explicit* Bundle ID
   `<bundle>`. Fähigkeiten (Capabilities) anhaken:
   - **iCloud** (mit CloudKit) → *Configure* → Container `iCloud.<bundle>` auswählen
   - **Push Notifications** (CloudKit meldet Änderungen per Push; ohne passt das Profil nicht zum Entitlement)
   - **App Groups** → *Configure* → `group.<bundle>`
   - **In-App Purchase** ist bei jeder App-ID schon an.
   - *Keychain Sharing* gibt es hier nicht als Haken: Die App nutzt ihre eigene Schlüsselbund-Gruppe
     (`$(AppIdentifierPrefix)<bundle>`) und seit v0.1.13 zusammen mit dem Widget `…<bundle>.shared`. Beide beginnen mit dem Teampräfix;
     dafür ist nichts anzulegen.
4. **App-ID der Widget-Erweiterung**: wie 3., Bundle ID `<bundle>.widgets`, Beschreibung „Frontstage Widgets“, nur
   **App Groups** → `group.<bundle>`.
5. **Geräte registrieren – mindestens ein iPad und ein Mac**: *Devices* → `+`, je Gerät Plattform, Name und Kennung.
   **Warum:** Der Workflow archiviert zuerst mit einem *Entwicklungsprofil*, und Apple erzeugt ein Entwicklungsprofil
   mit iCloud, Push und App-Gruppen nur, wenn das Team mindestens ein Gerät der Plattform registriert hat. Ohne Gerät
   scheitert schon der erste Lauf („Your team has no devices from which to generate a provisioning profile“). Der
   Runner selbst wird bewusst nicht registriert (jeder Lauf wäre ein neues Gerät; je Plattform gibt es 100 Plätze
   im Jahr).
   - **iPad (UDID):** iPad per Kabel an einen Mac anschließen → Finder → iPad in der Seitenleiste → auf die Zeile
     unter dem Gerätenamen klicken, bis „UDID“ erscheint → Rechtsklick *UDID kopieren*. Unter Windows zeigt die App
     „Apple-Geräte“ (bzw. iTunes) die UDID, wenn du in der Geräteübersicht auf die Seriennummer klickst.
   - **Mac (Provisioning UDID):** Apple-Menü → *Über diesen Mac* → *Weitere Infos* → *Systembericht* → *Hardware* →
     **Provisioning UDID** (Apple-Chip; bei Intel-Macs die **Hardware-UUID**). Dieser Mac eignet sich gleich für
     Schritt 7.

Eine App-ID gilt für iPadOS und macOS zugleich; eine zweite für den Mac brauchst du nicht.

## 3. App Store Connect

### 3a. App anlegen

[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → *Apps* → `+` → *Neue App*:

- Plattformen **iOS** und **macOS** gleichzeitig anhaken (dieselbe Bundle-ID = ein Kauf gilt auf beiden Geräten,
  „Universal Purchase“).
- Name „Frontstage“ (falls vergeben: Zusatz wählen; die Markenprüfung Q-31 steht noch aus, siehe Schritt 9),
  Primärsprache Deutsch, Bundle-ID `<bundle>` aus der Liste, SKU frei (z. B. `frontstage-001`).
- Danach in der App unter *App-Informationen* die Primärkategorie **Bildung** wählen (der Anlagedialog fragt sie
  nicht ab).
- Untertitel, Werbetext, Beschreibung, Schlüsselwörter und Adressen stehen in [store-texte.md](store-texte.md) – je
  Version für iOS **und** macOS eintragen, die Datenschutz-URL unter *App-Datenschutz*. Das App-Symbol kommt aus dem
  Build, nicht aus App Store Connect.

### 3b. Verträge

*Geschäftliches* (Business) → **Vertrag für kostenpflichtige Apps** (Paid Applications Agreement) annehmen, Bank- und
Steuerangaben eintragen. Ohne gültigen Vertrag liefert StoreKit den In-App-Kauf nicht aus, auch nicht in TestFlight.

### 3c. Abos und Einmalkauf

Drei Produkte, alle schalten dasselbe frei. Die Produkt-IDs genau so übernehmen; sie stehen im Code (`UnlockPlan`) und in
`Frontstage/Resources/Frontstage.storekit`. Apple lässt eine vergebene ID nie ändern und nie neu vergeben.

| Angebot | Wo | Produkt-ID | Dauer | Preis (Deutschland) |
|---|---|---|---|---|
| Jahresabo | *Abonnements*, Gruppe „Frontstage Plus“ | `frontstage.plus.yearly` | 1 Jahr | 11,99 € |
| Monatsabo | *Abonnements*, Gruppe „Frontstage Plus“ | `frontstage.plus.monthly` | 1 Monat | 1,99 € |
| Einmalkauf | *In-App-Käufe*, Nicht-Verbrauchsartikel | `frontstage.classroom` | – | 29,99 € |

**Stand 2027-01-01:** Gruppe und alle drei Produkte sind mit Preis, deutschen Texten und allen Ländern angelegt. Offen: Vertrag für
kostenpflichtige Apps, Kulanzzeitraum. Die Prüfungs-Bildschirmfotos stammen aus Lauf 53165046073, vor den letzten Abständen und Farben.

- **Eine** Abogruppe für beide Abos, beide auf derselben Stufe: So läuft nie ein Monats- neben einem Jahresabo.
- Anzeigename und Beschreibung auf Deutsch, für die Gruppe ebenso. Familienfreigabe aus.
- **Kauf von Mehrplatzlizenzen** bei beiden Abos nicht zulassen (Andreas, 2027-01-01): Schulen kaufen die Schullizenz mit Staffel (ADR-0034).
- **Kulanzzeitraum** (in App Store Connect *Abrechnungsnachfrist*, *Billing Grace Period*) für die Abos einschalten, 16 Tage, alle
  Verlängerungen, *Produktions- und Sandbox-Umgebung*; Apple verlangt dabei eine Zustimmung mit Bezug auf den Vertrag: Scheitert eine Abbuchung, bleibt alles frei,
  während Apple es erneut versucht. Die App erkennt das ohne weiteres Zutun.
- Prüfungs-Bildschirmfoto je Produkt: das Bild `ipad-light-purchaseOffer` aus dem CI-Lauf (`fotos`, `foto_auswahl: purchaseOffer`).
- Alle drei mit der ersten App-Version zusammen zur Prüfung einreichen.
- Apple verlangt bei Abos in der App **und** in der Beschreibung Verlängerung, Nutzungsbedingungen und Datenschutz (Richtlinie 3.1.2);
  beides ist enthalten (`PurchaseOfferView`, [store-texte.md](store-texte.md)).
- Eine Fassung aus TestFlight ist ohne Kauf ganz freigeschaltet (PRD FR-13, `Unlock.runsFromTestFlight`): Testende brauchen weder den
  Vertrag noch die angelegten Produkte. Das Angebot öffnet sich dort unter *Einrichten › Kauf › Angebote ansehen*; Käufe laufen in
  der Sandbox und kosten nichts. Den Ablauf prüft außerdem `FrontstageTests/UnlockTests.swift` mit der `.storekit`-Datei.

### 3d. API-Schlüssel für GitHub Actions

*Benutzer und Zugriff* → *Integrationen* → *App Store Connect API* → *Team-Schlüssel* (beim ersten Mal Zugriff
anfragen) → `+`:

- Name „GitHub Release“, Rolle **Admin**. Grund: Der Workflow lässt Xcode Profile anlegen und mit dem **von Apple
  verwalteten** Verteilungszertifikat signieren; diese Berechtigung (`CLOUD_MANAGED_APP_DISTRIBUTION`) haben
  standardmäßig nur Account Holder und Admin.
- Die **`.p8`-Datei sofort laden** – das geht nur einmal. Sicher ablegen (Passwort-Manager), nie ins Repo.
- **Key ID** steht in der Tabelle neben dem Schlüssel → `ASC_KEY_ID`.
- **Issuer ID** steht über der Tabelle → `ASC_ISSUER_ID`.

## 4. Werte auf GitHub setzen

**Das Repository ist öffentlich.** Deshalb liegen die Secrets nicht repositoryweit, sondern im
[Environment](https://docs.github.com/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
**`release`**, das nur Tags `v*` nutzen dürfen: Ein Lauf von einem beliebigen Branch kommt nicht an den
Admin-API-Schlüssel. Der Workflow verweist mit `environment: release` darauf; die vier Kennungen sind nicht geheim
und bleiben Repository-Variablen.

Voraussetzung: [GitHub CLI](https://cli.github.com/) installiert, `gh auth login` erledigt, Admin-Rechte am Repo.
Im Repo-Ordner in Windows PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\release-einrichten.ps1
```

Das Skript fragt jeden Wert ab, prüft das Format (Team-ID 10 Zeichen, Bundle-ID als umgekehrte Domain, `iCloud.`-
und `group.`-Präfix, UUIDs), schlägt Container und App-Gruppe aus der Bundle-ID vor, liest die `.p8`-Datei und kodiert
sie als Base64. Es zeigt eine Vorschau (Secrets maskiert) und setzt erst nach „j“ – über `gh variable set` bzw.
`gh secret set` mit der Standardeingabe, nie auf der Kommandozeile, nie in einer Datei. Enter überspringt einen Wert;
der bisherige Wert auf GitHub bleibt dann stehen. Du kannst das Skript jederzeit erneut starten.

Fehlt das Environment, legt das Skript es an (`gh api -X PUT repos/<besitzer>/<repo>/environments/release`) und
setzt die Regel „nur Tags `v*`“; die Secrets setzt es mit `gh secret set --env release`.

Von Hand: *Settings → Environments → New environment* „release“ → *Deployment branches and tags* → *Selected
branches and tags* → *Add deployment branch or tag rule* → *Ref type: Tag*, Muster `v*`. Darunter *Environment
secrets* anlegen. Die vier Variablen unter *Settings → Secrets and variables → Actions → Variables*.

## 5. Microsoft Entra (OneDrive-Anmeldung)

Im [Microsoft Entra Admin Center](https://entra.microsoft.com) → *App-Registrierungen* → die Frontstage-Registrierung
(oder neu: *Konten in einem beliebigen Organisationsverzeichnis und persönliche Microsoft-Konten*):

1. *Authentifizierung* → *Plattform hinzufügen* → **iOS/macOS** → Bundle-ID `<bundle>` eintragen. Entra erzeugt die
   Weiterleitung **`msauth.<bundle>://auth`**; sie gilt für iPad und Mac, weil beide dieselbe Bundle-ID haben.
2. Die alte Platzhalter-Weiterleitung (`msauth.com.example.frontstage://auth`) kann bleiben oder weg; sie stört nicht.
3. *Übersicht* → **Anwendungs-ID (Client)** → `MSAL_CLIENT_ID` (Skript aus Schritt 4 erneut starten, nur diesen Wert
   eingeben).
4. *API-Berechtigungen* → *Berechtigung hinzufügen* → *Microsoft Graph* → **Delegierte Berechtigungen** →
   **`Files.Read`** (Lesen, Anmeldung) und **`Files.ReadWrite`** (Übernehmen FR-6.6, Datenablage OneDrive). Nicht
   *Administratorzustimmung erteilen* drücken: Das gilt nur für das eigene Verzeichnis. Die Liste entspricht
   `MicrosoftAccount.scopes` und `dataLocationScopes`; kommt eine Berechtigung im Code dazu, hier nachtragen.
5. *Branding und Eigenschaften* → Logo (quadratisch, höchstens 100 KB; 215 × 215 px aus `AppIcon-iOS-1024.png`
   verkleinert), *URL der Startseite* und *URL zur Datenschutzerklärung* wie in `store-texte.md`. Logo und Namen sieht
   die Lehrkraft im Zustimmungsdialog von Microsoft.

**Wer zustimmen darf:** Persönliche Microsoft-Konten stimmen beim ersten Anmelden selbst zu. Bei **Schulkonten** meldet
Entra auf der Branding-Seite (2026-12-12): Endbenutzer können neu registrierten mehrinstanzenfähigen Apps ohne
verifizierten Herausgeber nicht zustimmen. Bis zur Herausgeberverifizierung (Abschnitt 9) braucht ein Schulkonto die
Freigabe der Schul-IT (Q-34).

Seit Juni 2024 lassen sich App-Registrierungen nur noch in einem Verzeichnis anlegen. Ohne eigenes Verzeichnis entsteht
eines mit einem kostenlosen Azure-Konto; ein Firmen- oder Schulverzeichnis ist dafür ungeeignet, weil die Registrierung
dann dessen Verwaltung untersteht.

## 6. Erste Version zu TestFlight

```powershell
git tag v0.1.0
git push origin v0.1.0
```

Der Workflow **Release** (`.github/workflows/release.yml`) läuft an. Vier Jobs starten gleichzeitig: **Tests** und **Bedientests**
(Kern und App, zusammen rund 20 Minuten, ohne Secrets), **iPad bauen und hochladen** und **Mac bauen und hochladen**. An die externe
Gruppe geht der Build erst, wenn die Tests grün sind. **Schlagen sie fehl, liegt der ungeprüfte Build trotzdem in App Store
Connect**, und die interne Gruppe *Team* bekommt ihn. Dann den Build dort unter *TestFlight* ablaufen lassen, Ursache beheben,
neuer Tag. War nur der Rechner schuld, genügt *Re-run failed jobs*: Es wird nicht neu gebaut, danach wird verteilt. Jeder Bau-Job prüft alle Werte (fehlt einer, bricht er nach Sekunden mit deutscher
Meldung ab), setzt Version `0.1.0` aus dem Tag, erzeugt das Xcode-Projekt, archiviert und lädt seine App hoch. Der
iPad-Bau braucht einen `xcode-27`-Rechner, die Tests laufen auf Apple-Chip (`macos-26`; Ausweg über die Repository-Variable `TEST_RUNNER` = `macos-26-intel`), der Mac-Bau auf Intel; der Mac wartet nicht auf das iPad. Ein Tag startet **nur** diesen Workflow (`ci.yml` läuft nur noch von
Hand). Jede neue Version: neuer Tag (`v0.1.1`, …).

**Build-Nummer** = Laufnummer × 10 + Versuch (`run_number * 10 + run_attempt`), z. B. Lauf 7 → 71, dessen
*Re-run* → 72. So ist sie auch bei *Re-run failed jobs* neu; App Store Connect lehnt eine schon hochgeladene Nummer
ab. **Von Hand starten** (*Actions → Release → Run workflow*): bei *Use workflow from* einen **Tag** wählen (das
Environment lässt nur Tags zu) und die Version `X.Y.Z` eingeben – ohne gültige Version bricht der Lauf ab.

Nach 10–30 Minuten Verarbeitung erscheint der Build in App Store Connect unter *TestFlight*. Interne Tester (bis 100)
können sofort installieren – das sind aber nur Personen, die in App Store Connect unter *Benutzer und Zugriff* mit
einer Rolle angelegt sind und die Einladung angenommen haben (Rolle *Entwickler*, Zugriff nur auf Frontstage, reicht).
Die interne Gruppe heißt *Team* und verteilt neue Builds automatisch. Lehrkräfte als Testerinnen sind in der Regel **externe** Tester (Einladung per E-Mail oder
öffentlichem Link); dafür prüft Apple den ersten Build kurz (Beta App Review).
Die Exportfrage beantwortet die App selbst (`ITSAppUsesNonExemptEncryption = NO`, siehe Schritt 8).

Meldet GitHub „The job was not acquired by Runner“, gab es keinen freien macOS-Rechner; gebaut wurde nichts, und
*Re-run failed jobs* genügt.

Schlägt ein Lauf fehl: Artefakt **ReleaseLogs-iOS** bzw. **ReleaseLogs-macOS** laden und lesen, Ursache beheben, dann **ein** neuer Lauf
(CLAUDE.md, Sparregeln). Das Artefakt enthält nur die Logs von Archiv und Export, gefiltert: Zeilen mit einem
Secret-Wert fehlen, Tokens sind geschwärzt; die ausführlichen Export-Protokolle von Xcode werden nie hochgeladen. Es
bleibt drei Tage.

### Öffentlicher Link: Lehrkräfte melden sich selbst an (FR-19.3)

Mit einem öffentlichen Link braucht niemand eine Einladung per E-Mail: Wer ihn öffnet, tritt in TestFlight selbst
bei. Die Startseite zeigt ihn, sobald er im Dienst hinterlegt ist. Die Beschriftungen folgen der Apple-Hilfe
(englische Oberfläche, siehe Quellen).

1. App Store Connect → *Apps* → Frontstage → *TestFlight*. Unter *Test Information* die Angaben für Testende
   ausfüllen (Beschreibung, *Feedback Email*, *Contact Information*); ohne sie geht kein externer Test.
2. In der Seitenleiste **+** neben *External Testing* → Namen vergeben (etwa „Lehrkräfte“) → *Create*.
3. Gruppe wählen → *Add Builds* → Plattform, Version und Build wählen → *What to Test* ausfüllen → *Submit Review*.
   Apple prüft den ersten Build einer Version (TestFlight App Review), bevor Externe ihn laden können.
4. In der Gruppe unter *Testers* → *Create Public Link* → *Open to Anyone* → *Confirm*. Unter *Tester Limit* eine
   Obergrenze setzen (1 bis 10.000), für den Anfang klein. Link kopieren; er hat die Form
   `https://testflight.apple.com/join/<Code>`.
5. In Dockhand im Stack des Dienstes die Variable `TESTFLIGHT_URL` auf diesen Link setzen und den Stack neu
   bereitstellen. Danach heißen die Knöpfe auf `https://frontstage.grathwohl.dev/` „Jetzt testen“.

Abschalten: in der Gruppe *Manage* neben *Public Link*, oder `TESTFLIGHT_URL` im Stack leeren; die Startseite zeigt
dann wieder „Bald im App Store“. Der Link gilt je Gruppe, nicht je Build: Ein neuer Build muss der Gruppe hinzugefügt
werden (machen die Jobs `distribute-…`), der Link bleibt gleich. iPad- und Mac-Build kommen je für sich in die Gruppe (nächster Abschnitt); von Hand nur, wenn das Verteilen abgeschaltet ist oder scheitert.
Die Testfassung schaltet alles ohne Kauf frei (FR-13).

### Neue Builds automatisch der externen Gruppe hinzufügen

Apple verteilt neue Builds nur an *interne* Gruppen von selbst. Damit die externe Gruppe mit dem öffentlichen Link
immer den neuesten Build bekommt, hat `release.yml` je Plattform einen Job **TestFlight verteilen** (`distribute-ipad`, `distribute-mac`,
`scripts/testflight_distribute.py`, nur Python-Standardbibliothek und `openssl`). Er läuft auf einem Linux-Runner, weil
das Warten auf Apples Verarbeitung (10–30 Minuten) keine macOS-Minuten kosten soll, und startet erst, wenn die
Tests grün sind und seine Plattform hochgeladen ist – auch wenn das Bauen danach an einem späteren Schritt scheiterte.

Was der Job tut, je hochgeladener Plattform:

1. Er meldet sich mit demselben API-Schlüssel an (`ASC_KEY_*`, kurzlebiges Token, im Job ohne Zusatzpaket erzeugt).
2. Er sucht die App über die Bundle-ID und die **eine** externe Gruppe mit öffentlichem Link. Gibt es keine oder
   mehrere, steht eine Warnung im Lauf und er tut nichts (Lauf bleibt grün). Mit der Variable `TESTFLIGHT_GROUP`
   (Gruppenname) wird die Gruppe ausdrücklich gewählt.
3. Er wartet bis zu 45 Minuten, bis Apple den Build verarbeitet hat. Ist das Zeitfenster um, warnt er für das, was
   fehlt, und macht mit dem Vorhandenen weiter. Meldet Apple einen Build als `FAILED` oder `INVALID`, zählt das als
   Fehler dieses Jobs.
4. Er trägt „Was testen“ aus **`docs/release/testhinweise.txt`** ein (höchstens 4000 Zeichen): in jede Sprachfassung,
   die der Build schon hat; gibt es keine, legt er eine deutsche an. Den Text vor einem Tag bei Bedarf anpassen; ist
   die Datei leer, entfällt der Schritt.
5. Er reicht den Build zur Beta-Prüfung ein (außer er ist schon eingereicht, in Prüfung oder freigegeben) und fügt ihn
   der Gruppe hinzu. Fehlt die Exportkonformität, meldet er das als Warnung.

Einstellungen (**Repository-Variablen**, nicht im Environment: die Bedingung des Jobs sieht Environment-Variablen noch
nicht):

| Variable | Wirkung |
|---|---|
| `TESTFLIGHT_GROUP` | optional, Name der externen Gruppe; ohne sie gilt die eine Gruppe mit öffentlichem Link |
| `TESTFLIGHT_DISTRIBUTE` | `false` schaltet den Job ab; jeder andere Wert oder keine Variable lässt ihn laufen |

Gut zu wissen:

- **Apple prüft den ersten Build einer Version voll** (TestFlight App Review). Bis dahin können Externe den Build nicht
  laden; der Job reicht ihn nur ein und kann die Prüfung nicht beschleunigen.
- **Ein Fehlschlag macht den Release nicht rot** (`continue-on-error`). Neu starten geht einzeln: *Actions → Lauf →
  Re-run jobs → TestFlight verteilen* – der Build wird dabei nicht neu gebaut. (Ein *Re-run* des Jobs `release` dagegen
  baut mit neuer Build-Nummer neu.)
- **Rolle des API-Schlüssels:** Der Schlüssel ist schon *Admin* (3d); damit sollte der Job ohne Änderung laufen. Ob
  eine kleinere Rolle genügt, ist **ungeprüft**.
- **Ungeprüft bis zum ersten echten Lauf:** Der Job wurde nur gegen simulierte Antworten getestet
  (`scripts/test_testflight_distribute.py`). Filternamen und Zustandswerte der API stehen teils nur aus dem Gedächtnis
  fest; das Skript filtert deshalb zusätzlich selbst und meldet unbekannte Zustände mit ihrem Namen als Warnung. Den
  ersten Lauf nach einem Tag im Protokoll durchsehen.
- **In den öffentlichen Logs** stehen nur Version, Build-Nummer, die deutschen Zustandsmeldungen je Plattform und bei
  einem Fehler von Apple Status, `code` und `title` – nie der Antwortkörper. Token, Bundle-ID, Kennungen von App,
  Gruppe und Build, der öffentliche Link und Testende erscheinen nicht; das Skript ersetzt bekannte Werte in jeder
  Ausgabe durch `***`. Die Bundle-ID wird mit `::add-mask::` maskiert, im Protokoll des allerersten Schritts des Jobs
  steht die Variable aber noch im Klartext (wie in `release`).

### Was in öffentlichen Logs steht

Logs und Artefakte eines öffentlichen Repos kann jeder lesen. GitHub maskiert Secrets in der Konsole, der Workflow
maskiert sie zusätzlich und gibt MSAL-, YouTube- und Rückmelde-Werte über eine temporäre Datei statt über die Kommandozeile an
`xcodebuild`. **Sichtbar bleiben** Bundle-ID, Team-ID, Container und App-Gruppe (nicht geheim) und der **Name des
Signierzertifikats** – bei einem Konto als Einzelperson ist das dein Klarname („Apple Development: Vorname Nachname“).
Der steht als Anbieter ohnehin im App Store; wer das nicht will, macht das Repository privat. Das Environment
`release` begrenzt, wer einen Lauf mit den Schlüsseln überhaupt starten kann.

**Kosten:** Für öffentliche Repositories sind die Standard-Runner von GitHub, auch macOS, kostenlos
([GitHub Docs: Billing for GitHub Actions](https://docs.github.com/billing/concepts/product-billing/github-actions)).
Die Sparregel „CI kostet Geld“ in `CLAUDE.md` gilt deshalb nur, solange das Repo privat ist oder wird – ob sie
gelockert wird, entscheidest du.

### Festes Signierzertifikat (optional, empfohlen)

Ohne `.p12` legt Xcode in jedem Lauf je Plattform ein **neues** Entwicklungszertifikat an (zwei je Lauf), weil der frische Runner keinen privaten
Schlüssel hat. Die sammeln sich an; ist Apples Obergrenze erreicht, scheitert der Lauf mit „maximum number of
certificates“.

**„Revoke certificate: Your account already has an Apple Development signing certificate for this machine“** (Archive Mac,
zuerst bei `v0.1.9`): Apple ordnet dem Rechner schon ein Zertifikat zu, dessen Schlüssel mit einem früheren Lauf
verschwunden ist. Neu starten hilft nicht. Entweder das Zertifikat des letzten Mac-Laufs widerrufen (nächster Absatz;
hilft voraussichtlich nur für einen Lauf) oder das feste Zertifikat hinterlegen. Danach genügt *Re-run failed jobs*,
ein neuer Tag ist nicht nötig.

**Aufräumen:** *Certificates, Identifiers & Profiles → Certificates* → Typ *Apple Development* → die Zertifikate aus
den Laufzeiten des Workflows (Erstellungsdatum = Lauf) öffnen → *Revoke*. Ein widerrufenes Entwicklungszertifikat
berührt keine ausgelieferte App.

**Einmal ein festes Zertifikat anlegen und als `.p12` hinterlegen** – dann nutzt der Workflow dieses und legt keine
neuen mehr an:

- *Mit Mac:* Xcode → *Settings → Accounts* → Team → *Manage Certificates* → `+` → *Apple Development*. Dann
  *Schlüsselbundverwaltung* → *Meine Zertifikate* → „Apple Development: …“ (mit Schlüssel) → Rechtsklick *Exportieren*
  → Format `.p12`, Passwort vergeben. Hast du ein Zertifikat *Mac Installer Distribution* (für das Mac-Paket), beide
  markieren und gemeinsam in eine `.p12` exportieren.
- *Unter Windows mit OpenSSL:*
  ```
  openssl req -new -newkey rsa:2048 -nodes -keyout signing.key -out signing.csr -subj "/CN=Frontstage CI"
  ```
  Im Portal *Certificates* → `+` → *Apple Development* → `signing.csr` hochladen → `.cer` laden, dann
  ```
  openssl x509 -inform der -in development.cer -out signing.pem
  openssl pkcs12 -export -legacy -inkey signing.key -in signing.pem -out signing.p12
  ```
  (`-legacy`: der Schlüsselbund von macOS liest die neuere Standardverschlüsselung von OpenSSL 3 nicht immer.)
  Danach `signing.key`, `signing.csr` und `signing.pem` löschen.

**Stand 2026-12-30:** hinterlegt, gültig bis 2027-12-30, mit `v0.1.10` für iPad und Mac bewährt. Der private Schlüssel liegt nur
in den Secrets.

Dann `scripts/release-einrichten.ps1` erneut starten, bei der `.p12`-Frage Pfad und Passwort angeben (übrige Werte mit
Enter überspringen). Der Workflow importiert die Datei in einen temporären Schlüsselbund und löscht ihn am Ende. Das
Zertifikat läuft nach einem Jahr ab; dann ebenso erneuern.

### Rückmeldungen lesen

Rückmeldungen kommen an **zwei** Orten an, beide ansehen:

- **Aus der App** (Hilfecenter): Verwaltungsseite des Rückmeldedienstes (ADR-0015).
- **Aus TestFlight** (Bildschirmfoto teilen oder Absturz melden): App Store Connect → *Apps* → Frontstage → *TestFlight* →
  *Feedback* → *Screenshots* bzw. *Crashes*. Die Bilder können echte Namen zeigen: nichts davon ins Repo übernehmen.

## 7. CloudKit-Schema in die Produktion bringen

TestFlight- und App-Store-Builds sprechen **nur** mit der Produktionsumgebung von CloudKit. Dort entstehen keine
Datentypen von selbst; sie müssen in der Entwicklungsumgebung angelegt und dann übertragen werden. **Ohne diesen
Schritt gleicht der iCloud-Datenort zwischen iPad und Mac nicht ab.** Die App selbst arbeitet trotzdem: Die Daten
bleiben lokal auf dem Gerät, nur die Spiegelung fehlt.

**Stand 2027-01-02: übertragen.** Alle 19 Modelltypen (Schemaversion 8) und `DeviceSignal` stehen in der Produktion, auf dem
Weg „Import in der Konsole“. Ob die abgeleiteten Felder vollständig sind, zeigt der erste Abgleich zwischen zwei
TestFlight-Geräten; er steht noch aus. Auch der Datenort OneDrive braucht das Schema: Das Gerätesignal (ADR-0027) schreibt
den Typ `DeviceSignal`.

**Mit v0.1.11 dazugekommen (Schemaversion 6, übertragen 2026-12-31):** zwei Felder in `CD_MaterialLinkRecord`, `CD_videoClipsData`
(Bytes) und `CD_videoClipsData_ckAsset` (Asset). Beide stehen in Production.

**Mit v0.1.13 dazugekommen (Schemaversion 7, ADR-0032, übertragen 2026-12-31, Freigabe Andreas):** `CD_sealedContent` in allen 18 Typen, dazu
`CD_sealedDrawing` in `CD_BoardPageRecord` und `CD_PenNoteRecord` und `CD_sealedBackgroundImage` in `CD_BoardPageRecord`, je als Bytes und Asset
(42 Felder). Zeigt **Deploy Schema Changes…** bei einer späteren Übertragung mehr als die erwarteten Felder: nicht übertragen, erst klären.

**Mit v0.1.16 dazugekommen (Schemaversion 8, FR-26.1, übertragen 2027-01-02, Freigabe Andreas):** ein neuer Typ
`CD_WebLinkRecord` mit 17 Feldern; an den übrigen Typen ändert sich nichts.

### Ohne Mac: Import in der Konsole (empfohlen, ohne Token)

1. [CloudKit Console](https://icloud.developer.apple.com) → *CloudKit Database* → Container → Umgebung *Development* →
   **Export Schema…**, die Datei als `build/current.ckdb` ablegen.
2. `python scripts/cloudkit_schema.py merge --current build/current.ckdb --output build/frontstage.ckdb --report build/report.md`
   und den Bericht lesen: Er nennt die neuen Typen und Felder.
3. **Import Schema…** mit `build/frontstage.ckdb`. Die Konsole prüft die Datei („Validation Passed“) und **ersetzt** damit das
   Schema der Entwicklungsumgebung. Deshalb immer die zusammengeführte Datei nehmen, nie die Ausgabe von `generate`.
4. **Deploy Schema Changes…** zeigt alle Änderungen; erst **Deploy** überträgt sie nach Production, unumkehrbar.
5. Umgebung *Production* → *Record Types*: prüfen, ob die neuen Typen dort stehen. Die Konsole zählt je Typ sechs
   Systemfelder mit.

### Ohne Mac: Workflow `CloudKit-Schema` (Alternative, braucht einen Token)

Der Workflow ist bisher nie gelaufen; das Environment `cloudkit-schema` gibt es noch nicht.

Der Workflow `.github/workflows/cloudkit-schema.yml` leitet das Schema aus den Modellen ab
(`scripts/cloudkit_schema.py`, Abbildung nach Apple „Reading CloudKit Records for Core Data“), liest das bestehende
Schema des Containers, ergänzt nur Fehlendes und lädt es mit `xcrun cktool` in die **Entwicklungsumgebung**. Kein
App-Bau, etwa zwei Minuten macOS-Zeit.

Einmalig einrichten:

1. [CloudKit Console](https://icloud.developer.apple.com) → *Settings* (Abschnitt zu Tokens) → **Management Token** anlegen
   (Rechte: Schema lesen und schreiben, kein Datenzugriff; gilt ein Jahr). Den Wert sofort kopieren, er wird nur
   einmal angezeigt.
2. GitHub → *Settings* → *Environments* → **New environment** `cloudkit-schema` (unter *Deployment branches* auf
   `main` beschränken) → *Add environment secret* `CLOUDKIT_MANAGEMENT_TOKEN` mit dem Wert aus Schritt 1.
3. Die Variablen `FRONTSTAGE_TEAM_ID` und `CLOUDKIT_CONTAINER_ID` aus Abschnitt 4 werden mitbenutzt.

Je Modelländerung (vor dem TestFlight-Build, der sie enthält):

1. *Actions* → **CloudKit-Schema** → *Run workflow* mit `hochladen` = aus: Probelauf. Die Zusammenfassung des Laufs
   nennt die neuen Typen und Felder; CloudKit prüft das Schema, geschrieben wird nichts.
2. Passt der Bericht: noch einmal mit `hochladen` = an. Das Artefakt `cloudkit-schema` enthält das Schema vorher und
   nachher.
3. CloudKit Console → Container → *Schema* → Umgebung *Development* → **Deploy Schema Changes…** → nach
   **Production** übertragen.

Der Workflow lässt sich erst starten, wenn er auf `main` liegt (GitHub zeigt Handstart-Workflows nur von dort).

Was der Generator bewusst nicht kann: Viele-zu-viele-Beziehungen (CDMR), Codable-Strukturen als Eigenschaft und
unbekannte Typen. Dann bricht er mit einer Meldung ab, statt zu raten. Die Abbildung ist aus Apples Dokumentation
abgeleitet, nicht aus einem echten Lauf von `initializeCloudKitSchema` – ob sie vollständig ist, zeigt die erste
Synchronisierung zwischen zwei TestFlight-Geräten. Fehlt ein Feld, nennt die CloudKit Console unter *Logs* den
abgelehnten Datensatz; dann Abbildung ergänzen und den Ablauf wiederholen.

### Mit Mac (Alternative)

Ein Debug-Bau mit den echten Kennungen und angemeldetem iCloud-Konto legt die Typen beim ersten Datensatz selbst in
der Entwicklungsumgebung an: `Config/Local.xcconfig.example` nach `Config/Local.xcconfig` kopieren, Werte eintragen,
`xcodegen generate`, App starten, Datenort iCloud, jeden Bereich einmal mit Daten füllen. Danach **Deploy Schema Changes…** wie oben.

Erwartete Typen (SwiftData setzt `CD_` vor den Modellnamen, Liste wie `ModelContainerFactory.modelTypes`):
`CD_AssessmentRecord`, `CD_BoardPageRecord`, `CD_CoursePlanRecord`, `CD_LessonInfoRecord`, `CD_MaterialLinkRecord`,
`CD_NonTeachingPeriodRecord`, `CD_PenNoteRecord`, `CD_PlanWeekRecord`, `CD_ScheduleChangeRecord`,
`CD_SchoolYearRecord`, `CD_SeatingPlanRecord`, `CD_SeatingRuleRecord`, `CD_StudentRecord`, `CD_ThemeRecord`,
`CD_TimetableEntryRecord`, `CD_TimetableRecord`, `CD_WebLinkRecord`, `CD_WorkTimeEntryRecord`, `CD_WorkTimeSettingsRecord`. Dazu
`DeviceSignal` mit dem Feld `sentAt` (kein Modell; steht in `scripts/cloudkit_schema.py`, `APP_RECORD_FIELDS`).

Achtung: Das Produktionsschema lässt sich nur erweitern, nie zurückbauen (passt zu ADR-0020: Datenformat nur
additiv). Jede neue Modell-Eigenschaft braucht denselben Weg erneut, **bevor** ein Build mit ihr zu TestFlight geht.

## 8. Datenschutzangaben und Exportkonformität

### App-Datenschutz (App Store Connect → App → *App-Datenschutz*)

Passend zu `Frontstage/Resources/PrivacyInfo.xcprivacy`. Ohne YouTube wird nur erhoben, was eine **ausdrücklich gesendete
Rückmeldung** an den eigenen Rückmeldedienst trägt (ADR-0015); Stundenplan, Material und Arbeitszeit bleiben im
eigenen iCloud bzw. OneDrive der Lehrkraft und gelten nicht als „erhoben“.

- „Erhebst du Daten?“ → **Ja**.
- **Nutzerinhalte → Kundensupport** (Text der Rückmeldung, Bildschirmfotos mit Zeichnung/Schwärzung)
- **Nutzerinhalte → Fotos oder Videos** (Bilder, die man aus der Mediathek anhängen kann)
- **Diagnose → Andere Diagnosedaten** (App-Version, System, Modellkennung, Art des Datenorts, Erscheinungsbild,
  Kaufstand – nie der Gerätename)

Für alle drei: Zweck **App-Funktionalität** (Apple zählt Kundensupport dazu), **nicht mit der Identität verknüpft**
(die App sendet keine Konto-, Geräte- oder Werbekennung; die Entwurfskennung ist je Rückmeldung zufällig),
**kein Tracking**.

Eingetragen und veröffentlicht am 2027-01-01 (Freigabe durch Andreas).

**Mit der ersten Fassung mit YouTube (FR-26) kommen drei Angaben dazu** (Q-120, Befund in
[2027-01-02-youtube-regeln.md](../research/2027-01-02-youtube-regeln.md)). Im Manifest stehen sie schon, in App Store Connect erst
eintragen, wenn diese Fassung an Externe oder in den Store geht. Erhoben werden sie von Google, nur nach Erlaubnis in der App:

- **Nutzungsdaten → Produktinteraktion** (welches Video läuft), Zweck App-Funktionalität und Analyse
- **Nutzungsdaten → Werbedaten** (Werbung im Player), Zweck Werbung Dritter
- **Standort → Ungefährer Standort** (Google leitet ihn aus der IP-Adresse ab), Zweck Werbung Dritter

Für alle drei: **nicht mit der Identität verknüpft** (keine Anmeldung, flüchtiger Datenspeicher), **kein Tracking** (Datenschutzmodus von
YouTube). Dass YouTube freiwillig ist, befreit nach Apples Regeln nicht von der Angabe.

Nutzungsdaten (FR-24) sind gebaut, aber ausgeschaltet und deshalb hier **nicht** anzugeben. Was sich mit der Freischaltung ändert, steht
in [nutzungsdaten-texte.md](nutzungsdaten-texte.md).

### Exportkonformität

`ITSAppUsesNonExemptEncryption = NO` steht in beiden Apps; App Store Connect fragt dann nicht nach. Begründung: Die App
verschlüsselt nur über das System – HTTPS mit `URLSession` (Graph, Rückmeldedienst), Schlüsselbund, iCloud – und nutzt
CommonCrypto nur für den Passwort-Hash der (abgeschalteten) Schulmanager-Anmeldung, also zur Authentifizierung. Das
ist von der Exportanmeldung ausgenommen.

Seit v0.1.13 verschlüsselt die App auch Inhalte (ADR-0031), ausschließlich mit CryptoKit aus dem Betriebssystem. Apple nennt Verschlüsselung,
die „limited to that within the Apple operating system“ ist, als Fall ohne Unterlagen; der Wert bleibt deshalb `NO`. Käme ein eigenes
oder fremdes Verfahren dazu, wäre er neu zu prüfen. Keine Rechtsberatung.

## 9. Was vor einer öffentlichen Veröffentlichung noch fehlt

TestFlight geht mit dem Stand oben. Für den **App Store** sind außerdem offen:

| Punkt | Warum es blockiert |
|---|---|
| **Q-31** Markenprüfung „Frontstage“ | Ein Name im Store, der eine eingetragene Marke verletzt, kann zur Entfernung führen. |
| **Q-42** Adresse für Rückmeldungen | Ohne echte Adresse gibt es nur Teilen/Kopieren als Rückfall; die Datenschutzerklärung muss sie nennen. |
| **Q-44** Impressum und Datenschutzerklärung | App Store Connect verlangt eine Datenschutz-URL. Die Texte sind seit 2026-12-02 ausformuliert; es fehlen deine Anbieterangaben: im Dockhand-Stack die Variablen `LEGAL_NAME`, `LEGAL_ADDRESS` (Zeilen mit `|` trennen), `LEGAL_EMAIL` und wahlweise `LEGAL_PHONE` setzen, Stack neu bereitstellen, beide Seiten durchlesen. Solange eine fehlt, steht dort „Entwurf“. Bereits enthalten: Bildschirmfotos einer Rückmeldung können personenbezogene Daten Dritter zeigen (Schülernamen); die App bietet Schwärzen an. |
| Store-Eintrag | Texte und Adressen stehen seit 2026-12-12 ([store-texte.md](store-texte.md)); seit 2027-01-01 auch Beschreibung mit Abo, Bildschirmfotos (iPad 13", iPhone, Mac), Kopfzeile, Bild für die Suchergebnisse, Copyright, Build 0.1.15 (191), Altersfreigabe (4+), Inhaltsrechte und der veröffentlichte App-Datenschutz (Abschnitt 8). Es fehlen nur Kontaktperson und ausführliche Prüfnotiz für Apple; ohne Telefonnummer speichert App Store Connect sie nicht. |
| Herausgeberverifizierung (Microsoft) | Ohne sie können Lehrkräfte mit Schulkonto der App nicht selbst zustimmen (Abschnitt 5, Q-34). Voraussetzungen: Konto im Microsoft AI Cloud Partner Program (kostenlos, liefert die MPN-ID) und eine im Verzeichnis bestätigte eigene Domain als Herausgeberdomäne (bisher die `onmicrosoft.com`-Adresse). Für TestFlight mit persönlichem Konto nicht nötig. |
| Händlerstatus (EU) | App Store Connect verlangt die Angabe nach dem Gesetz über digitale Dienste (Digital Services Act), bevor eine App in der EU verkauft wird. Wer als Händler gilt – bei einer kostenpflichtigen App eines Einzelanbieters wahrscheinlich –, dessen Adresse, Telefon und E-Mail zeigt der Store öffentlich an. Für TestFlight nicht nötig. |
| CloudKit-Schema | Schritt 7 nach jeder Modelländerung. |
| iPhone (ADR-0025) | Mit der ersten Veröffentlichung im Store wird die iPhone-Unterstützung dauerhaft: Ein späteres Update darf sie nicht wieder nehmen. Bis dahin prüfen, ob sie sich im Test bewährt. |

## Lokal am Mac bauen (optional)

`Config/Local.xcconfig.example` nach `Config/Local.xcconfig` kopieren und deine Werte eintragen; `xcodegen generate`
übernimmt sie über `Config/LocalOverrides.xcconfig` für alle Ziele. Die Datei steht in `.gitignore`. Ohne sie gelten
die Platzhalter (`com.example.frontstage`), mit denen `ci.yml` unsigniert baut.

## Quellen

- Apple: [Invite external testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers) (öffentlicher Link, abgerufen 2026-12-17),
  [Configuring your app icon](https://developer.apple.com/documentation/xcode/configuring-your-app-icon),
  [Describing use of required reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api),
  [NSPrivacyAccessedAPITypeReasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons),
  [NSPrivacyCollectedDataType](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype),
  [Purposes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatypepurposes),
  [App privacy details](https://developer.apple.com/app-store/app-privacy-details/),
  [aps-environment](https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment),
  [Adding a build configuration file](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project),
  [Deploying an iCloud container’s schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema),
  [UserRole (App Store Connect API)](https://developer.apple.com/documentation/appstoreconnectapi/userrole),
  Xcode 13 Release Notes (API-Schlüssel für `xcodebuild`), Xcode 15 Release Notes (`-exportArchive` lädt mit
  API-Schlüssel hoch), `xcodebuild -help` (Exportmethode `app-store-connect`).
- GitHub: [Variables](https://docs.github.com/actions/learn-github-actions/variables),
  [Environments](https://docs.github.com/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments),
  [REST: Environments](https://docs.github.com/rest/deployments/environments),
  [REST: Deployment branch policies](https://docs.github.com/rest/deployments/branch-policies),
  [Billing for GitHub Actions](https://docs.github.com/billing/concepts/product-billing/github-actions),
  [Using secrets](https://docs.github.com/actions/security-guides/using-secrets-in-github-actions),
  [gh secret set](https://cli.github.com/manual/gh_secret_set), [gh variable set](https://cli.github.com/manual/gh_variable_set).
- XcodeGen: [ProjectSpec – configFiles, settings](https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md).
