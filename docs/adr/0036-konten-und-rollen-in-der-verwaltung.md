---
status: accepted
date: 2027-01-02
reversibility: two-way
area: dienst
---

# ADR-0036 — Konten und Rollen in der Verwaltung

- Amends: ADR-0015

> Freigabe von Andreas vom 2027-01-02 („Passt so“): eigenes Konto je Person, zweiter Faktor Pflicht, Rollen Inhaber und Mitarbeit, Einladung per Link,
> Sperren sofort, letzter Inhaber nicht sperrbar, Umstieg mit dem bisherigen Passwort, Notfallbefehl am Server. Alles Weitere ist delegiert.

## Context and Problem Statement

Die Verwaltung kennt bisher ein gemeinsames Passwort. Sollen mehrere Personen mit Schulen und Rechnungen arbeiten, müssten sie es teilen: Niemand ließe sich
einzeln aussperren, und der Verlauf sagte nicht, wer etwas getan hat. Wie bekommen mehrere Personen Zugang (FR-18.10)?

Two-way: Die Tabellen kommen nur dazu. Werden sie geleert, gilt wieder das gemeinsame Passwort.

## Decision Drivers

- Kundendaten und Rechnungen: Zugang einzeln geben und sofort entziehen
- Niemand darf beim Ausrollen ausgesperrt werden, auch ohne `DATA_KEY`
- Kleiner Dienst, eine Datenbank, kein neues Paket, kein weiterer Anbieter

## Considered Options

1. **Eigene Konten im Dienst** mit zwei festen Rollen.
2. Cloudflare Access oder ein anderer Anmeldedienst vor der Verwaltung.
3. Weiter ein gemeinsames Passwort.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Umstieg:** Ohne Konto gilt alles wie bisher. Das erste Konto ersetzt gemeinsames Passwort und Faktor in einer Transaktion.
  `ADMIN_PASSWORD_HASH` bleibt Pflicht, für eine leere Datenbank.
- **E2 – Speichern:** Name, E-Mail-Adresse und Geheimnis des Faktors verschlüsselt mit `DATA_KEY`, Passwort als Argon2-Hash, Codes und Links nur als
  Prüfwert. Kein Prüfwert der Adresse: Bei höchstens 50 Konten und Einladungen vergleicht der Dienst die entschlüsselten.
- **E3 – Sitzung:** Das Cookie nennt Konto und `session_key`; jede Anfrage vergleicht ihn mit der Datenbank. Ein neuer Schlüssel beendet alle
  Sitzungen der Person, ohne andere zu stören. Änderungen am eigenen Konto vergleichen ihn noch einmal in ihrer Transaktion.
- **E4 – Rollen:** fest im Code, als Abhängigkeit an jeder Adresse. Ein Test verlangt für jede Adresse unter `/admin` eine Einstufung.
- **E5 – Links:** 32 Byte Zufall, 48 Stunden, einmal. Der Inhaber verschickt sie selbst. Die erste Seite nimmt den Link aus der Adresszeile, das
  Zugriffslog kürzt ihn.
- **E6 – Verlauf:** `audit_log` bekommt die Kennung der Person, nie den Namen.
- **E7 – Rückwege:** Befehl am Server für Inhaber; die Rücksicherung sperrt die Mitarbeit und löscht offene Links.
- **E8 – Codes beim Anmelden:** begrenzt je Konto und Absender, dazu je Konto über alle Absender. Nur je Konto sperrte jeder mit dem Passwort die Person aus; nur je
  Absender ließe sich von vielen Anschlüssen raten. Zahlen und Ratewahrscheinlichkeit: FR-18.10, RISK-31.
- **E9 – Neuer Zugang, keine alten Links:** Passwortwechsel, neues Telefon und Zurücksetzen löschen alle Links von und für diese Person. Kosten: Offene Einladungen
  sind dann neu zu erstellen.

### Consequences

- Gut: Zugang lässt sich einzeln geben, sperren und nachvollziehen; der zweite Faktor ist nicht mehr abschaltbar.
- Gut: Ein Neustart, also jedes Update, meldet niemanden mehr ab.
- Schlecht: Der Dienst verwaltet jetzt Passwörter und Zugänge selbst; Fehler darin wiegen schwer (RISK-31).
- Schlecht: Jede Anfrage liest und entschlüsselt ein Konto. Bei dieser Größe ist das nicht spürbar.
- Schlecht: Geht `DATA_KEY` verloren, sind auch die Konten verloren.
- Grenze: Eine ältere Fassung des Dienstes kennt die Konten nicht. Sie fragt nach dem gemeinsamen Passwort, ohne zweiten Faktor.
- Grenze: Der Link läuft durch den Tunnel, Cloudflare kann ihn sehen.

### Confirmation

- `tests/test_admins_repository.py`, `test_admin_accounts_login.py`, `test_admin_roles.py`, `test_admin_accounts.py`,
  `test_admin_accounts_operation.py`, `test_admin_accounts_hardening.py` (AK-221 bis AK-226).
- Am echten Dienst: Prüfliste, Abschnitt 24.

## Pros and Cons of the Options

### Anmeldedienst davor

- Gut: keine Passwörter im eigenen Dienst.
- Schlecht: Der Dienst wüsste ohne weitere Prüfung nicht, wer handelt; Rollen und Verlauf müsste er trotzdem führen. Der Betrieb hinge an einem Anbieter.

### Gemeinsames Passwort

- Gut: nichts zu bauen.
- Schlecht: Wer geht, kennt es weiter; kein Verlauf je Person.

## More Information

- Verworfen: freie Rechte je Person (Aufwand ohne Bedarf), Faktor freiwillig (Kundendaten und Rechnungen), Passwörter vergeben (der Inhaber kennte sie),
  Mailversand und „Passwort vergessen“ ohne Inhaber.
- Plan: `docs/superpowers/plans/2027-01-02-36-admin-konten.md`.
