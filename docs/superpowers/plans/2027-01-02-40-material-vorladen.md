# Plan 40: Material vorladen

**Ziel:** Material lässt sich ohne Internet zeigen: Die App lädt es für einen einstellbaren Zeitraum vor, zeigt, was fehlt, und gleicht von selbst mit OneDrive ab.

**Anlass:** Idee 4S36REKB aus dem Rückmeldedienst. Freigabe von Andreas am 2027-01-02: „mach, 7 Tage als Vorgabe. Noch ein Button im Plan mit vorladen und es muss
automatisch vergleichen, ob es die neuste Version ist.“

**Design-Takt:** Hauptstufe. Gebaut aus vorhandenen Bausteinen (Zeile, Fußleiste, `Form`-Abschnitt); Beschluss UI-55.

## Wege

| Weg | Vorzug | Nachteil |
|---|---|---|
| **Vorhandenes Bereithalten ausbauen** (gewählt) | gleiche Zwischenspeicher, gleicher Abgleich über den eTag, kein neues Datenformat | iPadOS darf `Caches` leeren |
| Eigener dauerhafter Speicher (`Application Support`) | übersteht Platzmangel | doppelte Dateien, eigenes Aufräumen, Kopien außerhalb der Ablage |
| Laden im Hintergrund (`BGProcessingTask`) | Gerät lädt nachts | das System sagt keinen Zeitpunkt zu; später möglich |

## Entschieden

- Zeitraum: nächster Unterrichtstag, 7 Tage (Vorgabe), 14 Tage; je Gerät (`UserDefaults`), weil Speicher und Netz am Gerät hängen. Der nächste Unterrichtstag ist immer dabei.
- „Plan“ = Vorbereiten. Der Knopf lädt die **angezeigte** Woche, auch wenn sie weiter weg liegt als der Zeitraum.
- Abgleich: beim Aktivwerden, mit neuem Netz, alle 15 Minuten im Vordergrund, auf Knopfdruck und vor jedem Öffnen.
- Beim Zuordnen kommt auch die Folien-Fassung einer Präsentation mit.
- Videos weiter nie über Mobilfunk. Word und Excel direkt aus OneDrive werden nicht geladen und als „nur mit Netz“ genannt.

## Schritte

- [x] Kern: `PreloadHorizon`, Zeitraum und Reihenfolge in `PrefetchPlanner`, `PreloadSummary` mit Zuständen; Tests zuerst
- [x] Dienste: Zeitpunkt des Abgleichs in `DirectMaterialService` und `PresentationRenditionService`, ein Lauf zur selben Zeit in `StorageService`
- [x] Auslöser in `RootView`, auch alle 15 Minuten
- [x] Oberfläche: Zeile am iPad, Fußleiste am Mac, Abschnitt in Einrichten › Ablage
- [x] Hilfe, PRD, Architektur, DESIGN, Prüfliste, Sitzungsnotiz
- [x] Ein CI-Lauf auf macOS (53314628249, grün; PR #128)
