# Freigabe an Schulen und „Zulassung“ — Prüfnotiz vom 2027-01-01

Befunde mit Quelle, keine Entscheidungen. Keine Rechtsberatung. „Gelesen“ heißt: Seite oder PDF selbst gelesen.

## Gibt es eine Zulassung?

- Eine zentrale Zulassungsstelle für Organisations-Apps von Lehrkräften wurde nicht gefunden. Es entscheidet die Schulleitung als
  datenschutzrechtlich Verantwortliche, beraten von der oder dem Datenschutzbeauftragten.
- **eduCheck digital** (FWU, Auftrag der Länder, <https://educheck.schule/>): Prüfverfahren für digitale Bildungsmedien im Aufbau
  (Prüfkatalog V0.2, 2024). Kein Weg zum Einreichen und keine Kosten gefunden. Frontstage ist kein Bildungsmedium mit fachlichem Ziel und
  passt eher nicht. Kontakt laut Seite: educheck@fwu.de.

## Baden-Württemberg

Quelle, gelesen S. 1–30: FAQ „Datenschutz an Schulen EU-DSGVO“, Kultusministerium, Stand 05/2024
(<https://ka.schulamt-bw.de/site/pbs-bw-km-root/get/documents_E911488542/KULTUS.Dachmandant/KULTUS/Schulaemter/schulamt-karlsruhe/FAQ%20Datenschutz%20an%20Schulen%20EUDSGVO.pdf>).

- Private Geräte: Antrag mit Anlage 1 der VwV „Datenschutz an öffentlichen Schulen“, Genehmigung durch die Schulleitung (Nr. 24, 25).
- Gerät **und App** müssen angezeigt und genehmigt sein; die App muss „datenschutzrechtlich geeignet und zulässig“ sein (Nr. 37).
- Eintrag im Verzeichnis der Verarbeitungstätigkeiten ist Pflicht, auch für Software auf privaten Geräten (Nr. 36, 37).
- Verschlüsselung ist auf mobilen und privaten Geräten vorgeschrieben, grundsätzlich AES-256; ein Gerätecode allein reicht nicht (Nr. 39).
- **Cloud:** Auch Verschlüsseltes ist Auftragsverarbeitung nach Art. 28. Die meisten Anbieter erfüllen die Vorgaben nicht, „daher ist dort
  eine Speicherung von personenbezogenen Daten – auch in verschlüsselter Form – unzulässig“ (Nr. 39).

Folge für Frontstage: Mit Namen ist der Abgleich über das private iCloud in Baden-Württemberg nach diesem Text voraussichtlich nicht
genehmigungsfähig, auch nicht mit ADR-0031. Ohne Klassenliste stellt sich die Frage für Schülerdaten nicht. Es fehlt ein Datenort
„nur auf diesem Gerät“ (Q-112).

## Bayern

Quelle, gelesen: <https://www.km.bayern.de/gestalten/digitalisierung/datensicherheit/private-endgeraete-im-dienstgebrauch>, Stand 08.05.2025.
Die Schulleitung entscheidet, auch über Anwendungen; Geräte sind vorher anzuzeigen; es gelten Mindestsicherheitsstandards.

## Verkauf an Schulen

- In-App-Käufe lassen sich über Apple School Manager nicht gesammelt kaufen; möglich wären eine bezahlte Fassung oder eine Custom App
  (<https://developer.apple.com/custom-apps/>). Betrifft FR-13.2, zurückgestellt.

## Fahrplan

1. Eine Pilotschule mit dem Paket unter `/schule/`: erst ohne Klassenliste, Rückmeldung von Schulleitung und Datenschutz einholen.
2. Lücken daraus schließen (voraussichtlich Q-112, Q-113).
3. Rechtstexte und Vorlagen einmal von einer fachkundigen Person prüfen lassen.
4. Mit einer schriftlichen Genehmigung an Medienzentrum oder Schulträger gehen; sie empfehlen Apps an weitere Schulen.
5. eduCheck digital beobachten und dort anfragen, ob Organisations-Apps vorgesehen sind.

Nicht geprüft: die übrigen vierzehn Länder; der Wortlaut der VwV und der Anlage 1 selbst.
