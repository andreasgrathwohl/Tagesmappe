---
status: accepted
date: 2026-12-30
reversibility: one-way
area: dienst
---

# ADR-0029 — Nutzungsdaten nur mit Zustimmung und nur als Summen

- Amends: ADR-0015

> Entscheidung von Andreas vom 2026-12-30: „Ja, Versprechen ändern und Dienst und App jetzt vorbereiten / Du prüfst“.
> Einzelregeln sind delegiert.

## Context and Problem Statement

Der Rückmeldedienst nimmt bisher nur an, was die Lehrkraft ausdrücklich abschickt; NFR-2 und die Datenschutzseite sagen das zu.
Damit ist nicht zu erkennen, welche Funktionen benutzt werden (Q-12). Zu entscheiden ist, ob und wie die App Nutzungsdaten sendet.

`one-way`, weil sich das Vertrauen nicht zurückholen lässt, wenn eine veröffentlichte Zusage einmal geändert ist.

## Decision Drivers

- Entscheidungen über Funktionen sollen sich auf Benutzung stützen
- § 25 TDDDG und DSGVO: Zählen auf dem Gerät und Senden brauchen eine Einwilligung
- Kein weiterer Anbieter, keine Kennung, kein Bestand einzelner Datensätze

## Considered Options

1. **Eigener Dienst, freiwillige Wochenzähler in Stufen, gespeichert werden nur Summen.**
2. Nur Apples Zahlen und eine Umfrage.
3. Fremder Dienst für App-Statistik.

## Decision Outcome

**Entscheidung: Option 1.**

- **E1 – Ab Werk aus.** Ohne gültige Zustimmung zählt und speichert die App nichts.
- **E2 – Zustimmung je Gerät und je Fassung.** Ein neuer Zähler braucht eine neue Fassung und eine neue Frage.
- **E3 – Feste Namensliste, drei Stufen, kein Freitext, keine Kennung.**
- **E4 – Der Dienst addiert beim Empfang** und behält keine einzelne Sendung. Gegen Doppelzählung bleibt 21 Tage eine Prüfsumme
  ohne Verweis auf die Summen.
- **E5 – Summen zwölf Monate**, Anzeige und Ausfuhr erst ab fünf Geräten.
- **E6 – Freischaltung im Bau, nicht vom Server:** Bis Texte veröffentlicht und genug Geräte im Test sind, ist die Funktion im
  Release aus (Q-107).

### Consequences

- Gut: Es gibt keinen Datensatz über ein einzelnes Gerät, der verloren gehen, ausgewertet oder herausverlangt werden könnte.
- Gut: Kein Auftragsverarbeiter über Cloudflare hinaus.
- Schlecht: Die Zusage „Bei uns kommt nur an, was du selbst abschickst“ gilt mit der Freischaltung nur noch für alle, die nicht mitmachen.
- Schlecht: Nur ein Teil macht mit; die Zahlen sind nicht repräsentativ. Eine Person mit zwei Geräten zählt zweimal.
- Schlecht: Nach einem Widerruf lassen sich bereits addierte Werte nicht herausrechnen. Das steht in der Frage.
- Schlecht: Der App-Schlüssel ist auslesbar; erfundene Sendungen sind möglich und nur durch Begrenzung gebremst.

### Confirmation

- Tests: `server/tests/test_api_usage.py`, `test_usage_report.py`, `test_admin_usage.py`; `UsageTests` (Kern); `UsageRecorderTests` (App)
- Vor der Freischaltung: Checkliste in `docs/release/nutzungsdaten-texte.md`

## Pros and Cons of the Options

### Nur Apples Zahlen und eine Umfrage

- Gut: nichts zu bauen, die Zusage bleibt.
- Schlecht: sagt nicht, welche Funktion benutzt wird.

### Fremder Dienst für App-Statistik

- Gut: fertige Auswertungen.
- Schlecht: weiterer Auftragsverarbeiter und fremder Baustein in der App.

## More Information

- Revisit if: ein Zähler beantwortet nach drei Monaten keine der Fragen im Entwurf, oder die Rechtslage zu § 25 TDDDG ändert sich
- Entwurf mit Quellenprüfung: `docs/superpowers/specs/2026-12-30-nutzungsdaten-design.md`
- ADR-0015 (Rückmeldedienst), ADR-0021 (keine Leistungsdaten, kein Freitext je Person)
