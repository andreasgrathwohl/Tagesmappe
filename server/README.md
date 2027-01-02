# Frontstage-Dienst

Rückmeldedienst (`/api/v1/feedback`), Nutzungsdaten (`/api/v1/usage`, ADR-0029), Verwaltung (`/admin`) und Startseite (`/`, `/impressum/`,
`/datenschutz/`) in einem Prozess. Python 3.12, FastAPI, SQLite, Jinja2. Alle Beispieladressen sind
Platzhalter (`example.com`).

## Voraussetzungen

- Ein Linux-Server mit Docker und Docker Compose.
- Ein Reverse-Proxy mit TLS davor (unten Caddy). Der Dienst selbst spricht nur HTTP und lauscht nur auf
  `127.0.0.1:8000`.
- Zum Erzeugen des Passwort-Hashs lokal `uv` oder ein Python 3.12 mit installierten Abhängigkeiten.

## Einrichten

1. `.env` aus der Vorlage anlegen: `cp .env.example .env`.
2. Geheimnisse erzeugen und eintragen (`APP_KEY`, `SESSION_SECRET`):
   `openssl rand -base64 48`
3. Passwort-Hash für die Verwaltung erzeugen:
   `uv run python -m frontstage_service.hash_password` (fragt das Passwort ab, mindestens 12 Zeichen) und
   die Ausgabe als `ADMIN_PASSWORD_HASH` eintragen. **Den Hash in einfache Anführungszeichen setzen:**
   Compose ersetzt `$…` in `env_file`-Werten ohne Anführung oder in doppelten, und der Argon2-Hash besteht
   aus `$`-Abschnitten. `.env.example` zeigt es so.
4. Starten: `docker compose up -d --build` (`TRUSTED_PROXIES` setzt `docker-compose.yml`, siehe Reverse-Proxy)
5. Prüfen: `curl -fsS http://127.0.0.1:8000/healthz` liefert `{"status":"ok"}`.

## Variablen

| Variable | Pflicht | Vorgabe | Bedeutung |
|---|---|---|---|
| `APP_KEY` | ja | – | Schlüssel der App, mindestens 32 Zeichen |
| `SESSION_SECRET` | ja | – | Geheimnis des Sitzungs-Cookies, mindestens 32 Zeichen |
| `ADMIN_PASSWORD_HASH` | ja | – | Argon2-Hash des gemeinsamen Verwaltungspassworts; gilt nur, solange es kein Konto gibt (siehe Verwaltung: Konten) |
| `DATA_KEY` | empfohlen, für Schulen Pflicht | leer | 32 Byte als base64; verschlüsselt Texte, Bilder und Schuldaten (siehe Verschlüsselung) |
| `BACKUP_DIR` | für Rechnungen Pflicht | leer | Ordner für die tägliche verschlüsselte Sicherung; leer = aus (siehe Sicherung) |
| `SMTP_HOST` | nein | leer | Mailserver zum Verschicken der Rechnungen, etwa `mail.example.com`; leer = aus (siehe Rechnungen verschicken) |
| `SMTP_FROM` | mit `SMTP_HOST` | – | Absenderadresse, ohne Namen |
| `SMTP_USER`, `SMTP_PASSWORD` | nein | leer | Anmeldung am Mailserver; nur beide zusammen, ohne Umlaute |
| `SMTP_SECURITY` | nein | `tls` | `tls` (von Anfang an verschlüsselt) oder `starttls`; unverschlüsselt geht nicht |
| `SMTP_PORT` | nein | `465`, bei `starttls` `587` | Port des Mailservers |
| `RETENTION_DAYS` | nein | `365` | Aufbewahrung der Rückmeldungen in Tagen |
| `COOKIE_SECURE` | nein | `true` | Sitzungs-Cookie nur über HTTPS und HSTS senden; im Stack fest `true` |
| `NOINDEX` | nein | `false` | Suchmaschinen aussperren; im Stack fest `true` |
| `TRUSTED_PROXIES` | – | setzt die Compose-Datei | Adresse, deren `X-Forwarded-For` geglaubt wird |
| `LEGAL_NAME`, `LEGAL_ADDRESS`, `LEGAL_EMAIL`, `LEGAL_PHONE` | nein | leer | Anbieterangaben für Impressum und Datenschutz |
| `TESTFLIGHT_URL` | nein | leer | Öffentlicher TestFlight-Link (`https://testflight.apple.com/join/…`); gesetzt lädt die Startseite zum Testen ein |
| `CLOUDFLARE_TUNNEL_TOKEN` | nur Stack | – | Token des Cloudflare Tunnels |

Wer `RETENTION_DAYS` ändert, muss den Datenschutztext (`landing/datenschutz/`, „zwölf Monate“) anpassen.

## Verschlüsselung der Rückmeldungen

Mit `DATA_KEY` legt der Dienst Text, Thema, Notiz, Geräteangaben und Bilder verschlüsselt ab (AES-256-GCM,
ADR-0031). Lesbar bleiben, weil Filter und Verwaltung sie brauchen: Kennungen, Zeitpunkte, Art, Bearbeitungsstand,
App-Version, Zahl der Anhänge und die Summen der Nutzungsdaten. Verwaltung und Ausfuhr zeigen alles wie bisher; eine
heruntergeladene Ausfuhr ist Klartext.

**Einrichten:**

1. Schlüssel erzeugen: `openssl rand -base64 32`
2. **Zuerst sichern**, getrennt vom Datenvolumen und von dessen Sicherungen (z. B. im Passwortspeicher).
3. Als `DATA_KEY` setzen: im Dockhand-Stack als Umgebungsvariable (ohne Anführungszeichen), lokal in `.env`.
4. Stack neu bereitstellen. Beim Start verschlüsselt der Dienst den vorhandenen Bestand und meldet im Log
   „Bestand verschlüsselt: …“.

**Zu beachten:**

- **Verlust des Schlüssels heißt: Rückmeldungen, Schulen, Rechnungsempfänger, Aufträge, Rechnungen, die Konten der Verwaltung, alle Sicherungen und das
  Geheimnis des zweiten Faktors sind nicht mehr lesbar.** Es gibt keinen zweiten Weg.
- Ohne `DATA_KEY` läuft der Dienst unverschlüsselt und warnt beim Start. Sobald etwas verschlüsselt ist, startet er
  ohne den Schlüssel oder mit einem anderen nicht mehr und verändert nichts.
- Einen Schlüsselwechsel gibt es nicht.
- **Sicherungen von vorher bleiben Klartext.** Sie und liegengebliebene Abzüge (`/data/backup.db`,
  `attachments-backup`) löschen.
- Keine ältere Fassung des Dienstes über einen verschlüsselten Bestand starten: Sie zeigt Geheimtext, und eine dort
  gespeicherte Notiz macht die Rückmeldung für die neue Fassung unlesbar. Eine Fassung ohne Schulverwaltung fragt
  außerdem nicht nach dem zweiten Faktor: Dann reicht wieder das Passwort. Eine Fassung ohne Konten fragt wieder nach dem gemeinsamen Passwort,
  ohne zweiten Faktor und auch von Personen, die inzwischen gesperrt sind.
- Geschützt sind das Volume und seine Sicherungen, nicht ein Server im Betrieb: Wer die Variablen des Stacks lesen
  kann, hat auch den Schlüssel.

## Schulen und Lizenzen

Unter `/admin/schools` verwaltet der Betreiber Schulen, Rechnungsempfänger und Lizenzen (FR-18.5). Zwei Dinge müssen vorher eingerichtet sein:

1. `DATA_KEY` (Abschnitt Verschlüsselung).
2. Ein eigenes Konto (siehe Verwaltung: Konten); der zweite Faktor entsteht dabei mit. Ohne Konto genügt der zweite Faktor unter „Einstellungen“.

Namen, Anschriften, Kontakte und Notizen liegen verschlüsselt. Lesbar sind Kennungen, Zahl der Codes und Datumsangaben.

## Anfragen von Schulen

Unter „Einstellungen → Anfragen von Schulen“ (FR-18.9) schaltet der Betreiber das Formular unter `/schule/anfrage/` ein und aus. Vorgabe ist aus; es
gibt keine Umgebungsvariable dafür. Zum Einschalten braucht es `DATA_KEY`, den zweiten Faktor und das Häkchen, den Datenschutz-Text gelesen zu haben.
Schritte: `docs/release/pruefliste.md`, Abschnitt 23.

- Die Anfragen stehen unter `/admin/requests`, erreichbar über „Schulen“ und die Übersicht. Der Dienst verschickt dazu keine E-Mail, auch nicht an den
  Betreiber.
- Grenzen: je Absender 20 Sendeversuche je Minute (auch Wiederholungen und Tippfehler), davon gespeichert 3 je Stunde und 10 je Tag; über alle 50
  gespeicherte je Stunde, höchstens 200 offene. Wie bei den Rückmeldungen zählt der Absender nach `TRUSTED_PROXIES`.
- Log: „alle Plätze belegt“ heißt, dass mehr Anfragen zugleich kamen, als der Dienst speichern konnte, oder die Datenbank hängt; „verstecktes Feld“
  zählt Programme. Je höchstens eine Zeile pro Minute, ohne Inhalt und ohne Adresse.
- Offene Anfragen löscht der tägliche Aufräumlauf sechs Monate nach dem letzten Kontakt. Angenommene Schulen ohne Bestellung löscht er
  nicht; die Übersicht meldet sie. Mails zu Anfragen ohne Bestellung löscht der Betreiber selbst im Postfach.
- **Die Datenschutz-Seite ändert sich auch ohne diesen Schalter:** Sie zeigt den Abschnitt zu Bestellungen, sobald eine Schule, ein Rechnungsempfänger,
  ein Auftrag oder ein Beleg gespeichert ist, und den zu Sicherungen mit `DATA_KEY` und `BACKUP_DIR`. `DATA_KEY` allein ändert nichts. Den ganzen Text
  zeigt „Datenschutz-Text ansehen“ an derselben Stelle der Einstellungen, auch ohne `DATA_KEY` und ohne zweiten Faktor.

## Aufträge und Rechnungen

Ein Auftrag beginnt auf der Seite der Schule mit „Rechnung erstellen“; alles Weitere steht unter `/admin/invoices` (FR-18.8). Anlegen
lässt er sich nur mit `DATA_KEY` und eingerichtetem zweiten Faktor. Ausgestellt wird erst, wenn

1. unter „Einstellungen → Rechnungen“ der Absender vollständig ist,
2. der Empfänger eine vollständige Anschrift hat,
3. die letzte Sicherung nach `BACKUP_DIR` höchstens zwei Tage alt ist (siehe Sicherung).

**Eine ausgestellte Rechnung lässt sich weder ändern noch vor Ablauf von acht Jahren löschen, auch keine Probe.** Zum Ausprobieren deshalb einen eigenen
Testbetrieb mit leerer Datenbank nehmen; im echten Dienst zeigt „Vorschau“ ein Muster ohne Nummer.

Vor der ersten echten Rechnung: [Prüfliste, Abschnitt 22](../docs/release/pruefliste.md). Ablauf, Nummern und Aufbewahrung:
[Verfahrensbeschreibung](../docs/release/verfahrensbeschreibung-rechnungen.md).

## Rechnungen verschicken

Ohne `SMTP_HOST` lädst du PDF und XRechnung herunter, verschickst sie selbst und vermerkst das auf der Seite der Rechnung.
Mit `SMTP_HOST` verschickt die Verwaltung Rechnungen, Stornorechnungen und Zahlungserinnerungen; nichts geht ohne Knopfdruck hinaus.

- Die Verbindung ist immer verschlüsselt, Zertifikat und Name des Servers werden geprüft. Nach 15 Sekunden bricht der Dienst ab,
  auch wenn der Server nur tröpfelnd antwortet. Nur das Auflösen des Servernamens kann länger dauern; seine Grenze setzt das System.
  Ein falscher Wert in einer der Variablen verhindert den Start; die Meldung nennt die Variable.
- „Vielleicht angekommen“ heißt: Der Versand lief, aber eine Bestätigung des Mailservers fehlt. Beim Empfänger nachfragen.
- Ob die E-Mail zugestellt wurde, weiß der Dienst nicht. Unzustellbares meldet der Mailserver an `SMTP_FROM`; dieses Postfach lesen.
  Eine Kopie der E-Mail legt der Dienst nirgends ab.
- **Im Dockhand-Stack hat der Dienst keinen Weg nach außen** (Netz `edge` ist `internal`). Zum Verschicken braucht
  `frontstage-service` in `deploy/docker-compose.yml` zusätzlich ein Netz mit Ausgang:

  ```
      networks:
        edge: {}
        egress: {}
  ```

  Danach kann der Dienst jede Adresse im Internet erreichen. Wer das nicht will, lässt `SMTP_HOST` leer oder erlaubt auf dem Host nur den
  Mailserver. Lokal mit `docker-compose.yml` ist nichts zu ändern.

**Herunterladen für die Buchhaltung:** „Rechnungen → Herunterladen“ liefert für einen Zeitraum die Liste der Rechnungen nach Rechnungsdatum
(`rechnungen.csv`), die Liste der Zahlungen nach Eingangsdatum (`zahlungen.csv`) oder ein ZIP mit allen PDF und XML, beiden Listen und `SHA256SUMS` (prüfen
mit `sha256sum -c SHA256SUMS`). `zahlungen.csv` hat eine Zeile je Bewegung: Datum, Betrag (Erstattung oder Korrektur mit Minus), Rechnungsnummer,
Empfänger. Ihre Summe für ein Jahr ist „Eingegangen“ auf der Seite „Rechnungen“; Umsatz außerhalb ist nicht dabei. Ein Jahr lässt sich auch ausführen,
wenn es darin nur Zahlungen gab. Die Dateien sind unverschlüsselt. „Letzter Eingang“ ist der
letzte Tag mit einer Einzahlung, Rückzahlungen zählen nicht; die Spalte ist leer, wenn unterm Strich nichts bezahlt ist. Das ZIP entsteht in `/tmp`, im
Container also im Arbeitsspeicher; bei `mem_limit: 512m` reicht das für einige tausend Belege.

## Grenzen der Annahme

- Je Absender 10 Anfragen je Minute und 30 je Stunde; jeder Versuch mit gültigem Schlüssel zählt. Ein Absender ist
  eine IPv4-Adresse oder ein IPv6-/64-Präfix.
- Über alle Absender zusammen 200 gespeicherte Rückmeldungen je Stunde; Abgelehntes zählt hier nicht.
- Je Rückmeldung bis 10 000 Zeichen und 5 Bilder (je 8 MB, zusammen 25 MB, je höchstens 16 Mio. Bildpunkte);
  höchstens zwei Anfragen kodieren gleichzeitig Bilder.

## Verwaltung: Konten

Mehrere Personen melden sich mit E-Mail-Adresse, Passwort und Code an (FR-18.10). Ohne Konto bleibt alles wie bisher: ein gemeinsames Passwort.

**Umstieg:** `DATA_KEY` setzen (Abschnitt Verschlüsselung), „Einstellungen“ öffnen und das erste Konto anlegen. Nötig sind das bisherige Passwort und, falls
eingerichtet, der bisherige Code. Danach gilt das gemeinsame Passwort nicht mehr. `ADMIN_PASSWORD_HASH` trotzdem gesetzt lassen: Ohne ihn startet der Dienst
nicht, und mit einer leeren Datenbank gilt er wieder.

**Rollen:** Inhaber dürfen alles. Mitarbeit darf alles außer Konten, Einstellungen und Löschen.

**Einladen:** „Einstellungen → Konten“. Der Link erscheint einmal, gilt 48 Stunden und nur für ein Konto. Der Dienst verschickt ihn nicht; gib ihn nur der Person
selbst. Ob sie ihn angenommen hat, steht in der Liste.

**Hinweis „Jemand kennt vermutlich dein Passwort“:** Nach dem richtigen Passwort kamen mindestens drei falsche Codes. Warst du das nicht, ändere das Passwort. Damit
enden auch alle offenen Links, die du erstellt hast. Beim Anmelden gelten je Konto und Absender 5 falsche Codes in zehn Minuten und 10 in einer Stunde, über alle
Absender 30 in einer Stunde.

**Begrenzung bei Cloudflare:** Zusätzlich eine Regel für `/admin/login` einrichten (Security → WAF → Rate limiting rules), die auch `/admin/login/code`
umfasst, etwa 20 Anfragen je Minute und IP-Adresse. Sie hält Massen von Anfragen ab, bevor sie die Passwortprüfung belegen. Was der Tarif zulässt, zeigt
Cloudflare dort.

**Telefon oder Passwort verloren:** Mit einem Wiederherstellungscode anmelden und unter „Mein Konto“ das Telefon wechseln, oder ein Inhaber setzt den Zugang zurück.
Lege einen zweiten Inhaber an, damit das immer geht.

**Notfall, kein Inhaber kommt mehr hinein:**

```
docker exec frontstage-service python -m frontstage_service.reset_admin_access
```

Das Kommando entsperrt den Inhaber und gibt einen Link zum Zurücksetzen aus, ohne die Adresse des Dienstes davor. Bei mehreren Inhabern
`--email name@example.com` anhängen. Wer die Ausgabe sieht, kann den Zugang übernehmen.

## Verwaltung: Sitzungen

Die Anmeldung gilt 8 Stunden (serverseitig geprüft); 5 Fehlversuche je Absender sperren 10 Minuten. Abmelden,
ein neuer `ADMIN_PASSWORD_HASH` und jeder Neustart des Dienstes (auch ein Update) beenden alle Sitzungen.
Mit Konten beendet Abmelden nur die eigenen Sitzungen, auf allen Geräten, und ein Neustart keine.
Die Formulare nehmen höchstens 128 KB und keine Dateien an.

## Verwaltung: zweiter Faktor

Dieser Abschnitt gilt, solange es kein Konto gibt. Mit Konten hat jede Person ihren eigenen Faktor.

Einrichten: „Einstellungen“ öffnen, QR-Code mit einer Authenticator-App scannen, den angezeigten Code eingeben. Danach erscheinen **einmalig** zehn
Wiederherstellungscodes; jeder gilt einmal statt des Codes aus der App. Getrennt vom Telefon aufbewahren.

- Telefon und Wiederherstellungscodes verloren: `docker exec frontstage-service python -m frontstage_service.reset_second_factor` schaltet den
  zweiten Faktor aus. Danach den Container neu starten, sonst bleiben offene Sitzungen gültig, und den Faktor neu einrichten.
- Ein neues `SESSION_SECRET` macht alle Wiederherstellungscodes ungültig; der Code aus der App gilt weiter. Danach unter „Einstellungen“ neue erzeugen,
  mit Konten jede Person unter „Mein Konto“.
- Fünf falsche Codes sperren die Codeeingabe zehn Minuten, für alle Absender zusammen. Häuft sich das, kennt jemand das Passwort: Passwort wechseln.

## Reverse-Proxy (Caddy)

```
frontstage.example.com {
    reverse_proxy 127.0.0.1:8000
}
```

`Strict-Transport-Security` setzt der Dienst selbst, solange `COOKIE_SECURE` an ist (Betrieb hinter TLS); Proxy
und Tunnel müssen dafür nichts einstellen.

Der Dienst glaubt `X-Forwarded-For` nur der Adresse in `TRUSTED_PROXIES`, sonst sieht er alle Absender als eine
Adresse: Die Begrenzung je Absender (siehe Grenzen der Annahme) und die Anmeldesperre gälten dann für alle
gemeinsam. Ein Caddy auf demselben Host kommt **nicht** von `127.0.0.1` beim Container an, sondern über
`docker-proxy` bzw. NAT vom Gateway des Compose-Netzes. `docker-compose.yml` legt dafür ein eigenes Netz mit
festem Teilnetz an (`10.89.250.0/24`, Gateway `10.89.250.1`) und setzt `TRUSTED_PROXIES` auf genau diese
Gateway-Adresse; ein Wert in `.env` wird dort überschrieben. Kollidiert das Teilnetz mit einem vorhandenen Netz,
Teilnetz, Gateway und `TRUSTED_PROXIES` in `docker-compose.yml` gemeinsam ändern. Die Adresse ist nur von diesem
Host aus erreichbar (Port nur auf `127.0.0.1`), daher ist ihr zu vertrauen unbedenklich. Uvicorn nimmt auch
Netzangaben in CIDR-Form an.

Läuft der Proxy stattdessen als Container im selben Compose-Projekt, dort statt `127.0.0.1:8000` den
Dienstnamen `frontstage:8000` eintragen und `TRUSTED_PROXIES` auf die feste Adresse dieses Proxy-Containers setzen.
Prüfen: Elf Anfragen mit unterschiedlichen Adressen in `X-Forwarded-For` (über den Proxy) dürfen keine 429 liefern.

## Betrieb mit Dockhand und Cloudflare Tunnel

`deploy/docker-compose.yml` ist ein Stack für Dockhand, der das Image selbst baut und den Dienst ausschließlich
über einen Cloudflare Tunnel (`frontstage.grathwohl.dev`) erreichbar macht. Es werden **keine Ports veröffentlicht**.
Die Datei `docker-compose.yml` in diesem Ordner bleibt für lokalen Betrieb oder anderes Hosting.

**Aufbau:** Zwei Container. `frontstage-service` hängt nur im internen Netz `edge` (`internal: true`, Teilnetz
`10.89.251.0/24`) und hat keinen Zugang nach außen. `frontstage-tunnel` (cloudflared) hängt in `edge` mit der festen
Adresse `10.89.251.10` und zusätzlich in `egress` für die ausgehende Verbindung zu Cloudflare. Der Tunnel ist lokal
verwaltet und läuft mit Token, das Ziel steht deshalb als `--url http://frontstage-service:8000` im Befehl.
Kollidiert das Teilnetz mit einem vorhandenen, Teilnetz, `ipv4_address` und `TRUSTED_PROXIES` gemeinsam ändern.

**Client-Adresse:** Cloudflare setzt `X-Forwarded-For` (die Adresse des Besuchers steht ganz rechts) und
`Cf-Connecting-Ip`; cloudflared reicht beides durch. Uvicorn wertet `X-Forwarded-For` aus, aber nur, wenn die
Anfrage von `TRUSTED_PROXIES` kommt – hier genau die Adresse des Tunnel-Containers. Das genügt; `Cf-Connecting-Ip`
liest der Dienst nicht. Die Begrenzung und die Anmeldesperre gelten damit je Besucher.

**Einrichten in Dockhand:**

1. Stacks, Neuer Stack, Quelle Git: Repository `https://github.com/andreasgrathwohl/Tagesmappe`, Branch `main`,
   Compose-Pfad `server/deploy/docker-compose.yml`, **Context directory `.`** (Repo-Wurzel). Ohne diese Einstellung
   kopiert Dockhand nur die Compose-Datei, und der Bau scheitert mit „open Dockerfile: no such file or directory“.
   Das Verwaltungspasswort selbst gehört nicht in den Stack, nur sein Hash.
2. Umgebungsvariablen des Stacks setzen (fehlt eine, startet der Stack nicht):
   - `CLOUDFLARE_TUNNEL_TOKEN`: Token des Tunnels `frontstage`.
   - `APP_KEY` und `SESSION_SECRET`: je mindestens 32 Zeichen, z. B. `openssl rand -base64 48`.
   - `ADMIN_PASSWORD_HASH`: Argon2-Hash des Verwaltungspassworts, erzeugt mit
     `uv run python -m frontstage_service.hash_password` im Ordner `server/`. **Ohne Anführungszeichen
     eintragen** (`$argon2id$…`): Dockhand übergibt Stack-Variablen wörtlich, Anführungszeichen landen mit im Wert,
     und der Hash ist dann ungültig – die Anmeldung meldet bei jedem Passwort „Passwort stimmt nicht“. (Anders als in
     einer `.env`-Datei für `docker compose`, siehe Abschnitt oben.) Prüfen im Container: der Wert beginnt mit
     `$argon2id$`, ist rund 97 Zeichen lang und enthält fünf `$`.
3. Im Cloudflare-Dashboard den öffentlichen Hostnamen `frontstage.grathwohl.dev` dem Tunnel zuordnen (DNS: `CNAME`
   `frontstage` → `<Tunnel-ID>.cfargotunnel.com`, Proxy an; der Tunnel nimmt jeden Hostnamen an, der auf ihn zeigt); das Ziel
   (Ingress) kommt aus dem Befehl, nicht aus dem Dashboard.
4. Stack bereitstellen und `https://frontstage.grathwohl.dev/healthz` prüfen.

**Impressum und Datenschutz:** Name, Anschrift und Kontakt des Anbieters stehen nicht im Repository. Im Stack die
Variablen `LEGAL_NAME`, `LEGAL_ADDRESS` (Zeilen mit `|` trennen, etwa `Musterweg 1|12345 Musterstadt`),
`LEGAL_EMAIL` und wahlweise `LEGAL_PHONE` setzen; lokal stehen sie in `.env`. Solange Name, Anschrift oder E-Mail
fehlen, zeigen `/impressum/` und `/datenschutz/` Platzhalter und den Hinweis „Entwurf“ (Q-44).

**Einladung zum Testen:** Ist im Stack `TESTFLIGHT_URL` auf den öffentlichen TestFlight-Link gesetzt (anlegen:
`docs/release/README.md`, Abschnitt 6), heißen die Knöpfe der Startseite „Jetzt testen“, und der Abschnitt am Ende
führt zu Apple. Ohne die Variable oder mit einem Wert anderer Form bleibt es bei „Bald im App Store“; der Dienst
schreibt dann beim Start eine Warnung ins Log. Die Seite selbst erhebt nichts.

`NOINDEX` ist im Stack auf `true`: Der Dienst sendet `X-Robots-Tag: noindex, nofollow` und liefert eine
`robots.txt` mit `Disallow: /`. Zum Freigeben `NOINDEX: "false"` setzen.

**Sicherung:** Die Daten liegen im Volume `frontstage_frontstage-data` (`/data`). Datenbankabzug wie im Abschnitt
Sicherung, aber mit `docker exec frontstage-service …` statt `docker compose exec` (Dateisystem schreibgeschützt,
`/data` ausgenommen):

```
docker exec frontstage-service python -c "import sqlite3; c=sqlite3.connect('/data/frontstage.sqlite3'); c.execute(\"VACUUM INTO '/data/backup.db'\")"
docker cp frontstage-service:/data/backup.db ./backup-$(date +%F).db
docker exec frontstage-service rm /data/backup.db
docker cp frontstage-service:/data/attachments ./attachments-backup
```

**Update:** In Dockhand den Stack erneut aus Git bereitstellen (Pull and Redeploy). Wegen `pull_policy: build`
baut Dockhand das Image neu; das Volume bleibt erhalten. Für Sicherheitsupdates des Basis-Images (RISK-12)
regelmäßig neu bereitstellen. Das Tunnel-Image ist auf eine Version festgelegt und wird bewusst von Hand angehoben.

## Sicherung

### Tägliche verschlüsselte Sicherung

Mit `BACKUP_DIR` und `DATA_KEY` schreibt der Dienst beim Start und danach täglich die ganze Datenbank samt Belegen
als eine Datei `frontstage-JJJJMMTT-HHMMSS.fsb` (Zeit in UTC), verschlüsselt mit `DATA_KEY`. Jede Datei wird nach
dem Schreiben entschlüsselt und geprüft. Auch jeder Neustart, jede Rechnung und jedes Storno schreibt eine. Ist die
letzte fertige Sicherung älter als zwei Tage, stellt der Dienst keine Rechnung aus; den Stand zeigt die Verwaltung unter
Einstellungen → Rechnungen → Sicherung.

**Aufbewahrt** wird nach Tagen (UTC): aus den 30 neuesten Tagen, an denen es eine Sicherung gibt, je Tag die neueste
Datei, von den zwei neuesten Tagen außerdem alle weiteren, solange sie zu den 30 jüngsten Dateien gehören. **Gelöschte
Daten bleiben damit noch bis zu 30 Sicherungstage lang in den Sicherungen.**

- **Der Ordner gehört auf ein zweites Gerät** (z. B. ein eingehängtes NAS). Dafür sorgt der Betreiber; der Dienst
  kann das nicht prüfen. Den Mount zeigt `docker-compose.yml` als auskommentiertes Beispiel.
- Den Ordner vorher anlegen und für den Nutzer im Container freigeben: `sudo chown 10001:10001 <ordner>`. Der
  Dienst legt ihn nicht an.
- Scheitert die Sicherung, läuft der Dienst weiter und meldet „Sicherung fehlgeschlagen“ im Log. Sie läuft
  neben dem Dienst her: Ein nicht erreichbares Laufwerk hält weder Start noch Aufräumen auf; solange eine hängt,
  meldet jeder weitere Lauf „Sicherung übersprungen“. Dann den Mount prüfen und neu starten.
- **Speicher:** Sichern und Zurückspielen brauchen ungefähr das Dreifache der Datenbankgröße. Bei `mem_limit: 512m`
  wird es ab einer Datenbank von grob 100 MB eng; dann das Limit in der Compose-Datei anheben.
- Ohne `DATA_KEY` ist die Datei nicht zu öffnen. Den Schlüssel getrennt von den Sicherungen aufbewahren.
- **Nicht enthalten sind die Bilder der Rückmeldungen** (kein Beleg, nach zwölf Monaten ohnehin gelöscht).

**Zurückspielen:** Dienst anhalten. Im Datenvolumen darf keine Datenbank mehr liegen: `frontstage.sqlite3` samt
`-wal` und `-shm` vorher wegsichern und entfernen. Dann (Dockhand-Stack; `DATA_KEY` in der Shell gesetzt):

```
docker run --rm -e DATA_KEY -v frontstage_frontstage-data:/data -v /mnt/nas/frontstage-backup:/backup:ro \
  frontstage-service:lokal python -m frontstage_service.restore_backup /backup/frontstage-JJJJMMTT-HHMMSS.fsb /data
```

Lokal mit `docker-compose.yml`:
`docker compose run --rm frontstage python -m frontstage_service.restore_backup /backup/<datei> /data`.

Bei falschem Schlüssel, beschädigter Datei oder vorhandener Datenbank bricht das Kommando ab und schreibt nichts.
**Alles seit der Sicherung fehlt danach:** ausgestellte Rechnungen (ihre Nummern würden neu vergeben, siehe unten), Zahlungen,
Versandvermerke und Protokolleinträge. Zahlungen nach dem Kontoauszug nachtragen.

**Gelöschtes ist wieder da.** Erneut löschen: auf Anfrage gelöschte Rückmeldungen, gelöschte Schulen und Rechnungsempfänger; seit der Sicherung
abgelehnte Anfragen erneut ablehnen. Abgelaufenes löscht der Dienst beim Start selbst. **Das Anfrageformular für Schulen ist nach dem Zurückspielen immer
ausgeschaltet;** das Kommando sagt das. Bei Bedarf unter „Einstellungen → Anfragen von Schulen“ neu einschalten.

**Konten der Verwaltung:** Passwörter, Telefone und Rollen sind auf dem Stand der Sicherung. Das Kommando sperrt alle Konten der Mitarbeit, löscht offene Links
und beendet alle Sitzungen. Danach die Inhaber prüfen (jemand könnte seither gesperrt, herabgestuft oder gelöscht worden sein), die Mitarbeit einzeln
entsperren und Wiederherstellungscodes erneuern. Enthält die Sicherung noch keine Konten, gilt wieder das gemeinsame Passwort.

**Wurden nach der Sicherung noch Belege ausgestellt,** beim Zurückspielen je Reihe die höchste vergebene Nummer
angeben; sie steht auf den versendeten PDF (Rechnung `RE`, Storno `ST`, Angebot `AN`):

```
… restore_backup /backup/<datei> /data --last-number RE-2027-0012 --last-number ST-2027-0002
```

Der Nummernkreis wird dann mindestens auf diesen Stand gehoben, nie gesenkt; das Kommando nennt am Ende den Stand
jeder Reihe. Die Belege selbst fehlen weiterhin in der Datenbank, die versendeten PDF also aufbewahren. Ohne die
Angabe vergibt der Dienst die Nummern ein zweites Mal.

### Abzug von Hand

Die Daten liegen im Volume `frontstage-data` (`/data`: Datenbank `frontstage.sqlite3`, Anhänge unter
`attachments/`). Täglich (z. B. per Cron auf dem Host) einen konsistenten Datenbankabzug ziehen:

```
docker compose exec frontstage python -c "import sqlite3; c=sqlite3.connect('/data/frontstage.sqlite3'); c.execute(\"VACUUM INTO '/data/backup.db'\")"
docker compose cp frontstage:/data/backup.db ./backup-$(date +%F).db
docker compose exec frontstage rm /data/backup.db
```

Das Dateisystem des Containers ist schreibgeschützt, `/data` und `/tmp` ausgenommen. Die Anhänge
(`/data/attachments`) mit `docker compose cp frontstage:/data/attachments ./attachments-backup` mitsichern.
Sicherungen enthalten Rückmeldungen und gehören verschlüsselt und befristet aufbewahrt. Mit `DATA_KEY` sind Texte
und Bilder darin verschlüsselt; den Schlüssel getrennt von ihnen aufbewahren.
**Aufbewahrungsfrist dieser Abzüge: noch festzulegen (Betreiber, Q-82);** die tägliche Sicherung räumt selbst auf. Die
Datenschutzseite sagt Löschung nach zwölf Monaten bzw. auf Wunsch sofort aus unserer Datenbank zu und nennt für die
täglichen Sicherungen 30 Tage, an denen gesichert wurde. In einem Abzug von Hand bleibt Gelöschtes, bis der Abzug gelöscht
ist. Nach dem Zurückspielen eines Abzugs auf Anfrage gelöschte Rückmeldungen, abgelehnte Anfragen sowie gelöschte Schulen
und Rechnungsempfänger erneut löschen und prüfen, ob das Anfrageformular aus sein soll: Anders als `restore_backup` schaltet
das bloße Kopieren es nicht aus. Ebenso sperrt es keine Konten und löscht keine offenen Links: unter „Einstellungen → Konten“ von Hand nachholen.

## Update

```
git pull
docker compose build --pull
docker compose up -d
```

`--pull` holt das aktuelle Basis-Image mit Sicherheitsupdates (RISK-12); regelmäßig wiederholen.

## Löschung auf Anfrage

Wer die Löschung seiner Rückmeldung verlangt, nennt die Kennung aus der Eingangsbestätigung. In der Verwaltung
(`/admin/feedback`) die Rückmeldung über die Kennung suchen, öffnen und löschen; Anhänge verschwinden mit ihr.
Abgelaufene Rückmeldungen löscht der Dienst selbst (`RETENTION_DAYS`, täglich und beim Start).

Nutzungsdaten lassen sich niemandem zuordnen und deshalb nicht einzeln löschen; Summen verfallen fest nach 365 Tagen,
Prüfsummen nach 21. Vor der Freischaltung gilt die Checkliste in `docs/release/nutzungsdaten-texte.md`.

## Aufräumen von Hand

```
docker compose exec frontstage python -m frontstage_service.purge
```

Gibt die Zahl der gelöschten Rückmeldungen aus. Mit `DATA_KEY` löscht das Kommando auch abgelaufene Schulanfragen (ohne Ausgabe dazu). Rechnungen
löscht es nicht. Scheitert ein Schritt, laufen die übrigen trotzdem; das Kommando meldet den Fehler und endet mit Fehlercode 1.

## Offene Punkte

Zu Risiken und offenen Fragen siehe RISK-12 (Betrieb und Sicherheitsupdates), RISK-28 (Rechnungen), RISK-31 (Konten), Q-43 bis Q-45, Q-82 und Q-116 im PRD
(`docs/PRD.md`).

## Entwicklung

```
uv sync
uv run pytest
uv run ruff check .
```

**E-Rechnungen:** Nach Änderungen unter `invoices/` die Musterbelege mit den Prüfwerkzeugen prüfen (Java ab 11, lädt einmalig
rund 80 MB nach `.einvoice-check/`); in GitHub Actions läuft das als Job `einvoice`:

```
uv run python tools/einvoice_check/fetch_tools.py
uv run python tools/einvoice_check/make_samples.py
uv run python tools/einvoice_check/check.py
```

**Anleitung** (`/anleitung/`): Die Inhalte liegen unter `guide/` (eine Datei je Thema, Gerüst `layout.html`, Liste
der Seiten in `tools/build_guide.py`). Nach jeder Änderung dort die Seiten neu bauen und mit einchecken:

```
uv run python tools/build_guide.py
```

Ein Test schlägt fehl, wenn die Seiten unter `landing/anleitung/` nicht zum Bau passen. Beispielansichten bestehen aus
den Bausteinen `ui-*` in `landing/assets/illustrations.css`; sie zeigen nur erfundene Daten.

**Versionsmarke der Stil- und Skriptdateien:** Derselbe Befehl hängt auf allen Seiten (Startseite, Impressum,
Datenschutz, Anleitung) eine Prüfsumme an die Verweise, etwa `/assets/site.css?v=a1b2c3d4e5`. Vor dem Dienst steht ein
Zwischenspeicher (Cloudflare), und auch der Browser behält Stildateien einige Stunden; ohne Marke passen nach einer
Auslieferung neue Seiten und alte Stile nicht zusammen, und Beispielansichten erscheinen als ungestalteter Text. Nach
jeder Änderung unter `landing/assets/` deshalb ebenfalls `uv run python tools/build_guide.py` ausführen und mit
einchecken; ein Test schlägt fehl, wenn eine Marke nicht zum Inhalt der Datei passt.
