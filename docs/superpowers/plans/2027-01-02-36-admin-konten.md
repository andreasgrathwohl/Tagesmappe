# Admin-Konten mit Rollen – Plan 36

**Ziel:** Mehrere Personen melden sich mit E-Mail, Passwort und zweitem Faktor an der Verwaltung an; zwei Rollen.
**Freigabe:** Andreas, 2027-01-02 („Passt so“) zu: eigenes Konto je Person, zweiter Faktor Pflicht, Rollen Inhaber und Mitarbeit,
Einladung per Link (einmal, 48 Stunden, von Hand verschickt), Sperren sofort, letzter Inhaber nicht sperrbar, Umstieg mit dem bisherigen
Passwort, Notfallbefehl am Server. Alles Weitere unten ist delegiert.
**Nummern:** FR-18.10, ADR-0036 (Amends ADR-0015), AK-221 bis AK-226, RISK-31. Migration 7. (FR-19.5, AK-227 bis AK-229, UI-54 gehören Plan 37.)

## Vorhanden (Pfade unter `server/src/frontstage_service/`)
`admin/auth.py` (Sitzung im signierten Cookie, `require_admin`, `AdminSessionDep`), `admin/routes_auth.py` (Passwort, Code, Begrenzer),
`admin/routes_settings.py`, `second_factor.py` (TOTP, Wiederherstellungscodes, eine Zeile), `reset_second_factor.py`, `db.py` (`_MIGRATIONS`,
bisher 6, ältere nie ändern), `crypto.py` (`ContentCipher`), `sealing.py` (prüft beim Start alles Verschlüsselte), `restore_backup.py`,
`invoices/repository.py` (`audit_log`), `templates/admin/`.

## Entscheidungen
1. **Umstieg:** Solange kein Konto existiert, gilt alles wie bisher (Passwort aus `ADMIN_PASSWORD_HASH`, Faktor freiwillig). Grund: Auf dem
   Server fehlt vielleicht noch `DATA_KEY`; niemand darf ausgesperrt werden. Übersicht und Einstellungen bieten an, das erste Konto anzulegen
   (braucht `DATA_KEY`, sonst Erklärung). Dafür sind das bisherige Passwort und, falls eingerichtet, der bisherige Code nötig. Es entsteht ein
   Inhaber; in derselben Transaktion verschwinden der alte Faktor und seine Codes. Danach gilt das alte Passwort nirgends mehr, alte
   Sitzungen enden. Zwei gleichzeitige Umstiege ergeben ein Konto. `ADMIN_PASSWORD_HASH` bleibt Pflichtvariable (leere Datenbank).
2. **Tabellen:** `admins` (id, content verschlüsselt mit Name und E-Mail, role owner|staff, password_hash Argon2, secret verschlüsselt, last_step,
   session_key, blocked_at, created_at, last_login_at), `admin_recovery_codes` (admin_id, digest, used_at), `admin_links` (id, kind invite|reset,
   admin_id, content, role, token_digest, expires_at, created_by, created_at). `audit_log` bekommt `actor` (Kennung, kein Name). Verschlüsselte
   Werte tragen die Kennung im Kontext; `sealing.py` prüft sie mit. Kein E-Mail-Digest: höchstens 50 Konten, beim Anmelden entschlüsseln
   und vergleichen (ohne Groß/Klein, getrimmt); Eindeutigkeit innerhalb der Transaktion, auch gegen offene Einladungen.
3. **Anmelden:** E-Mail und Passwort, dann immer der Code. Eine Meldung für alles: „E-Mail-Adresse oder Passwort stimmt nicht.“ Unbekannte oder
   gesperrte Adresse: gleich lange Prüfung gegen einen festen Hash. Begrenzer je Absender wie bisher; der für Codes je Konto statt für alle,
   damit ein Konto nicht die anderen sperrt. Zwischenstand und Sitzung sind an Konto und `session_key` gebunden.
4. **Sitzung:** Jede Anfrage liest das Konto (je Anfrage einmal). Sperren, Löschen, Rollenwechsel, neues Passwort und Abmelden erneuern
   `session_key` und wirken sofort, nur für diese Person.
5. **Rechte:** Nur Inhaber: Konten, alle Einstellungen (auch Rechnungseinstellungen und Anfragen ein/aus), jedes Löschen (Schule, Rechnungsempfänger,
   Auftrag, abgelaufene Rechnung, Rückmeldung). Mitarbeit: alles andere, auch Anfragen annehmen und ablehnen, Rechnungen ausstellen und
   stornieren, Ausfuhren. Durchgesetzt im Server mit eigener Abhängigkeit (403-Seite in Alltagssprache, htmx verständlich), in den Seiten
   ausgeblendet. Ein Test geht über **alle** `/admin`-Routen der App und verlangt zu jeder eine Einstufung; eine neue Route ohne Einstufung fällt durch.
6. **Konten verwalten** (`/admin/settings/accounts`, Inhaber): Liste (Name, E-Mail, Rolle, Stand, letzte Anmeldung), einladen, offene
   Einladung zurückziehen, Rolle ändern, sperren/entsperren, Zugang zurücksetzen, löschen. Einladen, Zurücksetzen, Rolle ändern und Löschen
   verlangen das eigene Passwort. Der letzte nicht gesperrte Inhaber lässt sich nicht sperren, löschen oder herabstufen (in der Transaktion geprüft,
   auch bei zwei gleichzeitigen Anfragen). Der Link erscheint genau einmal und nie in Log, Protokoll oder Weiterleitung.
7. **Link annehmen** (`/admin/invite`): Das Token steht im Fragment oder im Pfad, in der Datenbank nur sein SHA-256; 32 Byte Zufall, 48 Stunden,
   einmal. Die Adresse darf nicht im Zugriffslog landen (prüfen, wie uvicorn hier loggt; `Referrer-Policy` prüfen). Ohne JavaScript nutzbar.
   Aufrufen verbraucht nichts (Vorschau in Mailprogrammen). Schritte: Name, Passwort zweimal, QR-Code mit Code, dann zehn
   Wiederherstellungscodes. Ein Konto entsteht erst mit bestätigtem Code. Zurücksetzen: dasselbe ohne Name; altes Passwort und Faktor gelten
   bis zum Abschluss. Sperren macht offene Links der Person ungültig. Ungültig, abgelaufen und benutzt: dieselbe Meldung. Begrenzer.
8. **Passwort:** 12 bis 128 Zeichen, keine Zeichenregeln, nicht gleich E-Mail oder Name, Einfügen erlaubt.
9. **Mein Konto** (`/admin/account`, alle): Passwort ändern (bisheriges Passwort und Code), Wiederherstellungscodes erneuern (Code), neues Telefon
   (Passwort und Code oder Wiederherstellungscode, dann neuer QR-Code). Ein Konto ohne Faktor gibt es nicht. Navigation: Name, „Mein Konto“, Abmelden.
   `SecondFactor.is_enabled()` ist wahr, sobald es ein Konto gibt; der alte Abschnitt „Zweiter Faktor“ entfällt dann.
10. **Protokoll:** Kontoereignisse und die bisherigen Einträge der Rechnungen tragen die Kennung der handelnden Person; die Seite der Rechnung zeigt den
    Namen, bei gelöschtem Konto „gelöschtes Konto“. Namen und Adressen nie in Logs oder `audit_log`.
11. **Notfall:** `python -m frontstage_service.reset_admin_access` im Container gibt für einen Inhaber (bei mehreren nach `--email`) einen Link zum Zurücksetzen aus
    und entsperrt ihn. `reset_second_factor` verweist darauf, sobald es Konten gibt.
12. **Rücksicherung:** löscht offene Links, sperrt alle Konten der Mitarbeit (seit der Sicherung könnte jemand gesperrt worden sein) und sagt, dass
    die Inhaber zu prüfen sind.
13. **Kein** Mailversand, kein „Passwort vergessen“ ohne Inhaber, keine weiteren Rollen. Verworfen: freie Rechte je Person (Aufwand ohne Bedarf),
    Faktor freiwillig (Kundendaten und Rechnungen), Passwörter vergeben (der Inhaber kennte sie).

## Aufgaben (je: Test zuerst, grün, Commit)
1. Migration 7, `admins/` (Modelle, Repository), `sealing.py`, TOTP-Teile aus `second_factor.py` wiederverwenden statt kopieren.
2. Anmeldung, Sitzung, Begrenzer, Umstieg. Bestehende Tests laufen unverändert weiter (Betrieb ohne Konto).
3. Rollen: Einstufung aller Routen, 403-Seite, ausgeblendete Aktionen.
4. Konten, Einladung, Zurücksetzen, Mein Konto.
5. Protokoll mit Person, Notfallbefehl, Rücksicherung.
6. Dokumente im selben Durchgang: PRD (FR-18.10, FR-18.7, Glossar „Inhaber“, „Mitarbeit“, AK, RISK-31, Changes, Anhang A), ADR-0036,
   ARCHITECTURE, `server/README.md` (Umstieg, Notfall, ältere Fassung fragt wieder nach dem alten Passwort), Prüfliste Abschnitt 24,
   Verfahrensbeschreibung, Datenschutztext nur, falls er falsch würde.

## Leicht übersehen (je ein Test)
Sitzung nach Sperren mitten in der Arbeit; zwei Inhaber stufen sich gleichzeitig gegenseitig herab; Link zweimal gleichzeitig eingelöst; Einladung an
eine schon vergebene Adresse in anderer Schreibweise; Mitarbeit ruft die Adresse eines Löschformulars direkt auf; alter Passwortlogin nach dem Umstieg;
Umstieg ohne `DATA_KEY`; derselbe TOTP-Code zweimal.
