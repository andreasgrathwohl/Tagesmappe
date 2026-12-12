# Design (kurz) — Übernehmen, während die Präsentation in PowerPoint offen ist

Stand 2026-12-12. Kleine Änderung zu FR-6.6 / UI-20.

## Absicht

Dieselbe Präsentation gleichzeitig am Mac (PowerPoint, AutoSpeichern) und auf einem anderen Gerät bearbeitet erzeugt
Konfliktkopien („<Name>-<Computername>-N.pptx“, „<Name> 2.pptx“). Frontstage macht das iPad zum Leser (ADR-0019); die
einzige Stelle, an der die App schreibt, ist „In die Präsentation übernehmen“. Die Lehrkraft soll **vor** dem Schreiben
wissen, dass die Präsentation in PowerPoint geschlossen sein muss.

- **Ziel:** keine stille Gefahr; ein klarer Hinweis an der Stelle, an der die Lehrkraft ohnehin bestätigt.
- **Nicht-Ziel:** eine offene Sitzung erkennen. Das geht über Graph nicht verlässlich (Prüfnotiz
  `docs/research/2026-12-03-praesentation-offen-am-mac.md`).
- **Anti-Ziel:** Übernehmen nach einer Vermutung sperren.

## Varianten

1. **Immer warnen** (gewählt von Andreas): zweiter Absatz in der vorhandenen Bestätigung. Billig, immer wahr. Kosten:
   wird mit der Zeit überlesen.
2. Sperren, wenn die Datei in den letzten N Minuten geändert wurde: verfehlt den Hauptfall (seit Stunden offen, nichts
   geändert) und sperrt kurz nach dem Schließen am Mac.
3. Variante 1 plus schärfere Warnung bei jungem Änderungszeitpunkt und Sperre bei Auschecken (Empfehlung von Claude,
   nicht gewählt).

## Umsetzung

- `viewer.inkCommit.confirm.message`: zweiter Absatz „Ist die Präsentation am Mac oder an einem anderen Gerät in
  PowerPoint geöffnet, schließe sie dort zuerst. Sonst legt PowerPoint womöglich eine Kopie an.“
- `viewer.inkCommit.failed.conflict` (412): statt „Versuche es gleich noch einmal“ der Hinweis, sie zuerst zu schließen.
- 423 („gesperrt“) bleibt wie gehabt: nichts geändert, dort schließen.
- Kein neuer Code, kein Kern-Anteil; nur Texte. Rückfluss: FR-6.6, RISK-14, AK-84 (PRD), UI-20 (DESIGN.md).
