# Frontstage verteilen – vom Apple-Konto bis TestFlight

Diese Anleitung führt dich einmal durch alles, was außerhalb des Repos nötig ist. Danach gilt: **Tag `vX.Y.Z` pushen →
GitHub Actions baut, signiert und lädt iPad- und Mac-App (je mit Widget-Erweiterung) zu App Store Connect hoch.**
Wie der Ablauf im Repo gebaut ist, steht in `docs/ARCHITECTURE.md`, Abschnitt „Bauen und Verteilen“.

Alle Beispiele nutzen Platzhalter. Ersetze `de.beispiel.frontstage` überall durch **deine** Bundle-ID. Echte Werte
gehören nie ins Repo – nur in GitHub-Variablen/-Secrets oder in `Config/Local.xcconfig` (nicht versioniert).

## Überblick: was du am Ende eingetragen hast

| Wert | Art auf GitHub | Woher | Beispiel (Platzhalter) |
|---|---|---|---|
| `FRONTSTAGE_BUNDLE_ID` | Variable | du wählst ihn (Schritt 2) | `de.beispiel.frontstage` |
| `FRONTSTAGE_TEAM_ID` | Variable | developer.apple.com → Account → Membership details | `ABCDE12345` |
| `CLOUDKIT_CONTAINER_ID` | Variable | Schritt 2 | `iCloud.de.beispiel.frontstage` |
| `APP_GROUP_ID` | Variable | Schritt 2 | `group.de.beispiel.frontstage` |
| `ASC_KEY_ID` | Secret | App Store Connect, API-Schlüssel (Schritt 3) | 10 Zeichen |
| `ASC_ISSUER_ID` | Secret | App Store Connect, API-Schlüssel (Schritt 3) | UUID |
| `ASC_KEY_P8_BASE64` | Secret | die `.p8`-Datei, das Skript kodiert sie | – |
| `MSAL_CLIENT_ID` | Secret | Microsoft Entra (Schritt 5) | UUID |
| `FEEDBACK_EMAIL`, `FEEDBACK_URL`, `FEEDBACK_APP_KEY` | Secrets | Rückmeldedienst (ADR-0015, Q-42) | – |

Pflicht für einen Lauf sind die ersten sieben. Fehlen `MSAL_CLIENT_ID` oder die drei `FEEDBACK_*`, baut der Workflow
trotzdem – mit Warnung und Platzhaltern (OneDrive-Anmeldung bzw. Rückmeldedienst gehen dann nicht).

**Namensschema** (aus deiner Bundle-ID abgeleitet, so erwartet es `project.yml`):

| Kennung | Schema |
|---|---|
| App (iPad und Mac, eine Kennung = Universal Purchase) | `<bundle>` |
| Widget-Erweiterung (iPad und Mac) | `<bundle>.widgets` |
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
API-Schlüssel, von Apple verwaltetes Verteilungszertifikat).

1. **iCloud-Container**: Identifiers → `+` → *iCloud Containers* → Beschreibung „Frontstage“, Kennung
   `iCloud.<bundle>`.
2. **App-Gruppe**: Identifiers → `+` → *App Groups* → Beschreibung „Frontstage“, Kennung `group.<bundle>`.
3. **App-ID der App**: Identifiers → `+` → *App IDs* → *App* → Beschreibung „Frontstage“, *Explicit* Bundle ID
   `<bundle>`. Fähigkeiten (Capabilities) anhaken:
   - **iCloud** (mit CloudKit) → *Configure* → Container `iCloud.<bundle>` auswählen
   - **Push Notifications** (CloudKit meldet Änderungen per Push; ohne passt das Profil nicht zum Entitlement)
   - **App Groups** → *Configure* → `group.<bundle>`
   - **In-App Purchase** ist bei jeder App-ID schon an.
   - *Keychain Sharing* gibt es hier nicht als Haken: Die App nutzt nur ihre eigene Schlüsselbund-Gruppe
     (`$(AppIdentifierPrefix)<bundle>`), dafür ist nichts anzulegen.
4. **App-ID der Widget-Erweiterung**: wie 3., Bundle ID `<bundle>.widgets`, Beschreibung „Frontstage Widgets“, nur
   **App Groups** → `group.<bundle>`.

Eine App-ID gilt für iPadOS und macOS zugleich; eine zweite für den Mac brauchst du nicht.

## 3. App Store Connect

### 3a. App anlegen

[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → *Apps* → `+` → *Neue App*:

- Plattformen **iOS** und **macOS** gleichzeitig anhaken (dieselbe Bundle-ID = ein Kauf gilt auf beiden Geräten,
  „Universal Purchase“).
- Name „Frontstage“ (falls vergeben: Zusatz wählen; die Markenprüfung Q-31 steht noch aus, siehe Schritt 9),
  Primärsprache Deutsch, Bundle-ID `<bundle>` aus der Liste, SKU frei (z. B. `frontstage-001`).
- Kategorie: **Bildung**.

### 3b. Verträge

*Geschäftliches* (Business) → **Vertrag für kostenpflichtige Apps** (Paid Applications Agreement) annehmen, Bank- und
Steuerangaben eintragen. Ohne gültigen Vertrag liefert StoreKit den In-App-Kauf nicht aus, auch nicht in TestFlight.

### 3c. In-App-Kauf

In der App → *Monetarisierung* → *In-App-Käufe* → `+`:

- Typ **Nicht-Verbrauchsartikel** (Non-Consumable), Referenzname „Klassenraum“, Produkt-ID **`frontstage.classroom`**
  (genau so, steht in `Frontstage/Resources/Frontstage.storekit` und im Code).
- Preis: zwischen **14,99 € und 19,99 €** (PRD Q-30, der genaue Betrag wird hier gewählt).
- Anzeigename und Beschreibung auf Deutsch, Prüfungs-Bildschirmfoto des Kaufangebots. Der Kauf wird mit der ersten
  App-Version zur Prüfung eingereicht; in TestFlight lässt er sich vorher kostenlos mit Sandbox-Konten testen.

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

Von Hand ginge es unter *Settings → Secrets and variables → Actions* (Reiter *Variables* bzw. *Secrets*).

## 5. Microsoft Entra (OneDrive-Anmeldung)

Im [Microsoft Entra Admin Center](https://entra.microsoft.com) → *App-Registrierungen* → die Frontstage-Registrierung
(oder neu: *Konten in einem beliebigen Organisationsverzeichnis und persönliche Microsoft-Konten*):

1. *Authentifizierung* → *Plattform hinzufügen* → **iOS/macOS** → Bundle-ID `<bundle>` eintragen. Entra erzeugt die
   Weiterleitung **`msauth.<bundle>://auth`**; sie gilt für iPad und Mac, weil beide dieselbe Bundle-ID haben.
2. Die alte Platzhalter-Weiterleitung (`msauth.com.example.frontstage://auth`) kann bleiben oder weg; sie stört nicht.
3. *Übersicht* → **Anwendungs-ID (Client)** → `MSAL_CLIENT_ID` (Skript aus Schritt 4 erneut starten, nur diesen Wert
   eingeben).

## 6. Erste Version zu TestFlight

```powershell
git tag v0.1.0
git push origin v0.1.0
```

Der Workflow **Release** (`.github/workflows/release.yml`) läuft an: prüft zuerst alle Werte (fehlt einer, bricht er
nach Sekunden mit deutscher Meldung ab), setzt Version `0.1.0` aus dem Tag und die Build-Nummer aus der Laufnummer,
erzeugt das Xcode-Projekt, testet den Kern, archiviert und lädt iPad und Mac hoch. Ein Tag startet **nur** diesen
Workflow (`ci.yml` läuft nur noch von Hand). Jede neue Version: neuer Tag (`v0.1.1`, …); zum erneuten Hochladen
derselben Version den Workflow von Hand starten (*Actions → Release → Run workflow*, Version eingeben) – die
Build-Nummer steigt automatisch.

Nach 10–30 Minuten Verarbeitung erscheint der Build in App Store Connect unter *TestFlight*. Interne Tester (bis 100
Personen aus deinem Team) können sofort installieren; externe Tester brauchen eine kurze Beta-Prüfung durch Apple.
Die Exportfrage beantwortet die App selbst (`ITSAppUsesNonExemptEncryption = NO`, siehe Schritt 8).

Schlägt ein Lauf fehl: Artefakt **ReleaseLogs** laden und lesen, Ursache beheben, dann **ein** neuer Lauf
(CLAUDE.md, Sparregeln).

## 7. CloudKit-Schema in die Produktion bringen

TestFlight- und App-Store-Builds sprechen **nur** mit der Produktionsumgebung von CloudKit. Dort entstehen keine
Datentypen von selbst; sie müssen in der Entwicklungsumgebung angelegt und dann übertragen werden. **Ohne diesen
Schritt gleicht der iCloud-Datenort zwischen iPad und Mac nicht ab.**

1. **Entwicklungsschema erzeugen:** Das geschieht nur durch einen Debug-Bau mit deinen echten Kennungen, der mit
   einem iCloud-Konto läuft – also einmal an einem Mac mit Xcode: `Config/Local.xcconfig.example` nach
   `Config/Local.xcconfig` kopieren, Werte eintragen, `xcodegen generate`, App auf Mac oder iPad starten, Datenort
   iCloud, und jeden Bereich einmal mit Daten füllen (Stundenplan, Zuordnung, Stiftnotiz, Tafel, Jahresplan,
   Arbeitszeit, Erscheinungsbild). Die App legt Typen erst beim ersten Datensatz an; offener Punkt: eine
   Schema-Initialisierung nur im Debug-Bau würde alle Typen auf einmal anlegen (Apple-Doku „Syncing model data
   across a person’s devices“).
2. [CloudKit Console](https://icloud.developer.apple.com) → Container `iCloud.<bundle>` → *Schema* → Umgebung
   *Development* → *Record Types* prüfen. Erwartet (SwiftData setzt `CD_` vor den Modellnamen):
   `CD_AssessmentRecord`, `CD_BoardPageRecord`, `CD_CoursePlanRecord`, `CD_LessonInfoRecord`,
   `CD_MaterialLinkRecord`, `CD_NonTeachingPeriodRecord`, `CD_PenNoteRecord`, `CD_PlanWeekRecord`,
   `CD_ScheduleChangeRecord`, `CD_SchoolYearRecord`, `CD_ThemeRecord`, `CD_TimetableEntryRecord`,
   `CD_TimetableRecord`, **`CD_WorkTimeEntryRecord`**, **`CD_WorkTimeSettingsRecord`**.
3. *Deploy Schema Changes…* → nach **Production** übertragen.

Achtung: Das Produktionsschema lässt sich nur erweitern, nie zurückbauen. Jede neue Modell-Eigenschaft braucht
denselben Weg erneut, **bevor** ein Build mit ihr zu TestFlight geht.

## 8. Datenschutzangaben und Exportkonformität

### App-Datenschutz (App Store Connect → App → *App-Datenschutz*)

Passend zu `Frontstage/Resources/PrivacyInfo.xcprivacy`. Erhoben wird nur, was eine **ausdrücklich gesendete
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

### Exportkonformität

`ITSAppUsesNonExemptEncryption = NO` steht in beiden Apps; App Store Connect fragt dann nicht nach. Begründung: Die App
verschlüsselt nur über das System – HTTPS mit `URLSession` (Graph, Rückmeldedienst), Schlüsselbund, iCloud – und nutzt
CommonCrypto nur für den Passwort-Hash der (abgeschalteten) Schulmanager-Anmeldung, also zur Authentifizierung. Das
ist von der Exportanmeldung ausgenommen. Kommt eigene Verschlüsselung von Inhalten dazu, muss der Wert neu
geprüft werden.

## 9. Was vor einer öffentlichen Veröffentlichung noch fehlt

TestFlight geht mit dem Stand oben. Für den **App Store** sind außerdem offen:

| Punkt | Warum es blockiert |
|---|---|
| **Q-31** Markenprüfung „Frontstage“ | Ein Name im Store, der eine eingetragene Marke verletzt, kann zur Entfernung führen. |
| **Q-42** Adresse für Rückmeldungen | Ohne echte Adresse gibt es nur Teilen/Kopieren als Rückfall; die Datenschutzerklärung muss sie nennen. |
| **Q-44** Impressum und Datenschutzerklärung | App Store Connect verlangt eine Datenschutz-URL; die Startseite zeigt bisher Platzhalter. |
| Store-Eintrag | Bildschirmfotos (iPad 13", Mac), Beschreibung, Support-URL, Altersfreigabe, Prüfnotiz für Apple. |
| CloudKit-Schema | Schritt 7 nach jeder Modelländerung. |

## Lokal am Mac bauen (optional)

`Config/Local.xcconfig.example` nach `Config/Local.xcconfig` kopieren und deine Werte eintragen; `xcodegen generate`
übernimmt sie über `Config/LocalOverrides.xcconfig` für alle Ziele. Die Datei steht in `.gitignore`. Ohne sie gelten
die Platzhalter (`com.example.frontstage`), mit denen `ci.yml` unsigniert baut.

## Quellen

- Apple: [Configuring your app icon](https://developer.apple.com/documentation/xcode/configuring-your-app-icon),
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
  [Using secrets](https://docs.github.com/actions/security-guides/using-secrets-in-github-actions),
  [gh secret set](https://cli.github.com/manual/gh_secret_set), [gh variable set](https://cli.github.com/manual/gh_variable_set).
- XcodeGen: [ProjectSpec – configFiles, settings](https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md).
