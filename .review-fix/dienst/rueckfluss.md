# Rückfluss Bereich „dienst“

## Nachzuziehen

- D1: ADR-0015 / ARCHITECTURE `Area: dienst` / FR-18: je Bild höchstens 16 Mio. Bildpunkte (vorher 40 Mio.), darüber 413; höchstens zwei Anfragen kodieren gleichzeitig Bilder.
- D2: ADR-0015 / ARCHITECTURE `Area: dienst` (Verwaltung), AK-62: Sitzung 8 h serverseitig geprüft; Passwortwechsel, Abmelden und Neustart beenden alle Sitzungen (nach jedem Update neu anmelden).
- D3: AK-61, AK-62, ADR-0015: „je Absenderadresse“ heißt jetzt IPv4-Adresse oder IPv6-/64-Präfix.
- D4: AK-61 / FR-18 / ARCHITECTURE: globale Grenze 200 je Stunde zählt nur gespeicherte Rückmeldungen; eine Ablehnung an ihr verbraucht kein Absender-Kontingent.
- D5/D6: FR-18.1 (Verwaltung, Filter und Ausfuhr): „Von/Bis“ sind Berliner Kalendertage; Daten außerhalb 2000–2999 werden ignoriert, Seitenzahl höchstens 1 000 000.
- D8: ADR-0015 / ARCHITECTURE: Einstellung `PUBLIC_BASE_URL` entfällt (eine im Dockhand-Stack gesetzte Variable stört nicht).
- D9: ARCHITECTURE `Area: dienst`: Admin-Anfragen höchstens 128 KiB mit Content-Length, kein Multipart (413/415).
- D12: FR-18.1: die Detailansicht zeigt „n von m Bildern fehlen“.
- D13: ADR-0015 / ARCHITECTURE: der Dienst setzt HSTS selbst, wenn `COOKIE_SECURE` an ist.

## Delegiert entschieden (two-way)

- Pixelgrenze 16 Mio. statt der vorgeschlagenen 12 Mio.: ein unverkleinertes 12-MP-Foto hat 12,19 Mio. und fiele sonst durch.
- Zusätzlich höchstens zwei gleichzeitige Bildkodierungen: die Pixelgrenze allein schützt das 512-MB-Limit nicht vor parallelen Anfragen. Verworfen: nur die Pixelgrenze.
- Sitzungskennung je Prozess (Zufallswert, Abmelden erneuert ihn). Verworfen: „abgemeldet seit“-Zeitstempel, weil nach einem Neustart abgemeldete Cookies wieder gegolten hätten. Kosten: Neustart meldet ab.
- Abmelden erneuert die Kennung nur bei angemeldeter Sitzung (sonst könnte jeder den Betreiber abmelden).
- D9 als ASGI-Middleware statt `request.form(max_…)`: FastAPI liest bei `Form()`-Routen den Rumpf vor allen Abhängigkeiten. Multipart wird ganz abgelehnt (die Formulare sind URL-kodiert).
- HSTS `max-age=31536000` ohne `includeSubDomains`/`preload` (wie bisher in der Caddy-Anleitung).

## Vorlage (Betreiber)

- D12: Wiederholung mit derselben `clientDraftId`. Empfehlung: fehlende Bilder nachtragen dürfen, nur wenn die Zahl der vorhandenen Dateien kleiner als `attachment_count` ist, die Wiederholung genau `attachment_count` Bilder bringt und die Rückmeldung jung ist (z. B. 24 h); Antwort bleibt 200. Geänderten Text nicht übernehmen (die `clientDraftId` steht für eine abgeschickte Fassung; Stand und Notiz beziehen sich darauf).
- D15 README: „Sicherungen der Rückmeldungen werden höchstens <N Tage> aufbewahrt und dann automatisch gelöscht. Nach dem Zurückspielen sind auf Anfrage gelöschte und abgelaufene Rückmeldungen erneut zu löschen.“ Vorschlag für N: 30; verbindlich erst, wenn die Sicherung so eingerichtet ist.
- D15 Datenschutzseite, bei „Speicherdauer“ ergänzen: „In Sicherungskopien, die uns vor Datenverlust schützen, kann eine gelöschte Rückmeldung noch bis zu <N Tage> enthalten sein; danach ist sie auch dort gelöscht. Wir verwenden Sicherungen nur zur Wiederherstellung.“ Bei „Früher löschen“: statt „dann löschen wir sie sofort“ → „dann löschen wir sie sofort; aus Sicherungskopien verschwindet sie spätestens nach <N Tagen>.“ (Gilt entsprechend für den Widerruf unter „Rechtsgrundlage“.)
- Nebenbefund Datenschutzseite „IP-Adresse höchstens einen Tag im Arbeitsspeicher“: die Begrenzer werden alle 24 h geleert und behalten dabei Treffer der letzten Stunde, im Grenzfall also rund 25 h. Vorschlag: Text „höchstens etwa einen Tag“ oder Leerung stündlich (Codeänderung).
- Falls `RETENTION_DAYS` im Betrieb geändert wird: „zwölf Monate“ auf der Datenschutzseite anpassen.
