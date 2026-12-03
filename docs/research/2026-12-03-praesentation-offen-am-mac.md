# Prüfnotiz — „In die Präsentation übernehmen“, während die Präsentation am Mac offen ist

Stand 2026-12-03, Recherche in Microsoft-Dokumentation (Graph, OneDrive-API, MS-FSSHTTP, Office-Support) und
öffentlichen Berichten (Microsoft Q&A, Tech Community). Befunde mit Quelle, keine Entscheidung. Kennzeichnung je Zeile:
**[belegt]** = Microsoft-Doku oder Spezifikation, **[berichtet]** = Q&A, Foren, Erfahrungsberichte, **[vermutet]** =
eigene Ableitung ohne Beleg.

## Anlass

Bei einer Lehrkraft entstanden an einem Nachmittag acht Kopien einer Präsentation in OneDrive: „<Name>-<Computername>-N.pptx“
(von der OneDrive-App am Mac) und „<Name> 2.pptx“ (online). Ursache laut Protokoll des Mac: Dieselbe Präsentation war
gleichzeitig in PowerPoint am Mac (über einen Tag offen, durch Ruhezustände und WLAN-Ausfälle) und in PowerPoint am iPad
offen. PowerPoint führt zwei Geräte nur zusammen, solange beide durchgehend online sind; hält eine Seite offline
Änderungen fest, lädt später die ganze Datei hoch — ohne Zusammenführen.

Frontstage beseitigt den Hauptfall, weil das iPad die Präsentation nur noch als Folien-Fassung zeigt (ADR-0019). Übrig
bleibt das Übernehmen (FR-6.6): Die App ersetzt dabei die ganze Datei über Graph (`createUploadSession` mit
`If-Match: <eTag>`). Frage: Was, wenn die Präsentation in diesem Moment in PowerPoint am Mac offen ist?

## 1 — Lässt sich über Graph erkennen, dass die Datei in Office offen ist?

- [belegt] `driveItem` (v1.0) hat keine Eigenschaft für Sperren, offene Sitzungen oder Co-Authoring; `file`, `shared`,
  `pendingOperations`, `malware` sagen dazu nichts. <https://learn.microsoft.com/en-us/graph/api/resources/driveitem?view=graph-rest-1.0>
- [belegt] `publication` (`level = published | checkout`, `checkedOutBy`) zeigt nur ein formales Auschecken, nur per
  `$select` und nur, wo Auschecken unterstützt wird. Eine Co-Authoring-Sitzung ist kein Auschecken.
  <https://learn.microsoft.com/en-us/graph/api/resources/publicationfacet?view=graph-rest-1.0>
- [belegt] In SharePoint sind Auschecken und Sperre unabhängig; `SP.File/LockedByUser` nennt den Inhaber einer Sperre
  (archivierte SP2013-Referenz). <https://learn.microsoft.com/en-us/previous-versions/office/developer/sharepoint-rest-reference/dn450841(v=office.15)>
- [vermutet] `LockedByUser` ist mit dem Graph-Token der App nicht erreichbar (SharePoint-REST braucht ein Token für die
  Tenant-Adresse), für persönliches OneDrive gibt es keine SharePoint-REST-API; ob Co-Authoring-Sperren dort erscheinen,
  ist nicht dokumentiert.
- [belegt] Beim Co-Authoring hält jeder Office-Client eine **geteilte Sperre** (shared lock) mit Ablaufzeit; eine
  exklusive Sperre nur als Rückfall (Co-Authoring aus, ausgecheckt).
  <https://learn.microsoft.com/en-us/openspecs/sharepoint_protocols/ms-fsshttp/87ca4a76-f156-4cc7-b2f2-f7624d5a9887>
- [belegt] Graph kennt diese Sperren: `DELETE` erlaubt `Prefer: bypass-shared-lock` („e.g. from a coauthoring
  session“). Für Upload ist der Header nicht dokumentiert. <https://learn.microsoft.com/en-us/graph/api/driveitem-delete?view=graph-rest-1.0>
- [belegt] Die OneDrive-API kennt Sperr-Fehlercodes (`lockMismatch`, `lockOwnerMismatch`, …), aber **keinen Endpunkt,
  der eine Sperre ausliest**; 423 heißt in der Fehlerliste nur „locked“.
  <https://learn.microsoft.com/en-us/onedrive/developer/rest-api/concepts/errors>, <https://learn.microsoft.com/en-us/graph/errors>
- [berichtet] Microsoft-Moderator (Q&A, 12/2025): kein dokumentierter Endpunkt für den Sperrzustand; Sperren zeigen sich
  erst beim Schreiben (423 bei `PUT /content` oder beim Abschluss einer Upload-Session); 423 als „in Benutzung“, 412 als
  „eTag geändert“ werten; Aktivitäten und Analytics nur Hinweise.
  <https://learn.microsoft.com/en-us/answers/questions/5654593/need-api-to-determine-if-onedrive-sharepoint-docum>
- [belegt] `getActivitiesByInterval` nur für Geschäfts- und Schulkonten, **nicht für persönliche Konten**, und nicht
  für alle Aktionen. <https://learn.microsoft.com/en-us/graph/api/itemactivitystat-getactivitybyinterval?view=graph-rest-1.0>
- [belegt] `/activities` gibt es nur in beta (nicht für Produktivbetrieb), ebenfalls nicht für persönliche Konten.
  <https://learn.microsoft.com/en-us/graph/api/itemactivity-list?view=graph-rest-beta>
- [belegt] Versionen entstehen beim Bearbeiten „periodically … Not all edits and saves create new versions … common when
  autosave is enabled“; keine feste Taktung.
  <https://support.microsoft.com/en-US/SharePoint/lists/documents-and-library/how-versioning-works-in-lists-and-libraries>
- [vermutet] Eine junge `lastModifiedDateTime` zeigt nur, dass vor Kurzem hochgeladen wurde. Eine offene Präsentation
  ohne Änderungen — der Fall aus dem Anlass, über einen Tag offen — ändert den Zeitstempel nicht.
- [vermutet] WOPI-Sperren sieht nur der WOPI-Host (Microsoft) mit Office für das Web; PowerPoint für Mac nutzt
  MS-FSSHTTP.

## 2 — Was tut PowerPoint für Mac, wenn die Datei auf dem Server ersetzt wurde?

- [belegt, nur für Word] Meldungen: „Refresh Recommended“ (neuere Fassung, lokal nichts geändert), „Upload Failed: Save
  as / Discard“ (eigene Änderungen nicht zusammenführbar, AutoSpeichern aus), „Resolve Conflict“, „Upload Pending“
  (offline, Office versucht es weiter). Für PowerPoint gibt es keinen entsprechenden Artikel.
  <https://support.microsoft.com/en-us/word/troubleshoot-common-coauthoring-errors>
- [belegt] PowerPoint: „all non-conflicting changes are automatically merged“; zu AutoSpeichern, „Upload failed“ oder
  einer ersetzten Datei nichts. <https://support.microsoft.com/office/0c30ee3f-8674-4f0e-97be-89cf2892a34d>
- [berichtet] PowerPoint für Mac zeigt „Refresh recommended – A newer version of this file is available on the server“
  mit „Save a Copy“ / „Discard Changes“; solange die Leiste steht, ist AutoSpeichern aus.
  <https://learn.microsoft.com/en-us/answers/questions/5168530/error-message-refresh-recommended>
- [berichtet] PowerPoint für Mac meldet wiederholt „upload failed: changes couldn't be merged with another user's
  changes“ → „save a copy“ / „discard changes“ (2018, AutoSpeichern an).
  <https://techcommunity.microsoft.com/discussions/microsoft-365/co-authoring-in-powerpoint-for-mac---constant-issues-merging-changes/197040>
- [berichtet] OneDrive-Einstellung für Office-Dateien: „Let me choose to merge changes or keep both copies“ oder „Always
  keep both copies“; die lokale Kopie trägt den Computernamen (Hochschul-IT-Seite, kein Microsoft-Text).
  <https://sitssupport.freshdesk.com/support/solutions/articles/12000077793-change-sync-conflict-settings-o365-one-drive->
- [berichtet] OneDrive-PM (2017): ohne Office-Integration legt OneDrive „a second file with the user's conflicting copy“
  an. <https://techcommunity.microsoft.com/discussions/onedriveforbusiness/learn-how-onedrive-sync-works-with-office-2016/41435>
- [belegt] „Duplicate files in OneDrive“ führt Kopien mit Computernamen auch auf veraltete Anmeldedaten zurück (Mac:
  Schlüsselbund-Eintrag „OneDrive Cached Credential“). <https://support.microsoft.com/en-us/onedrive/duplicate-files-in-onedrive>
- [nicht gefunden] Offizielle Quelle zu Online-Kopien „<Name> 2.pptx“.
- [vermutet] Online, am Mac nichts Ungespeichertes: PowerPoint lädt neu oder bietet „Refresh“ an — harmlos. Online, am
  Mac noch nicht hochgeladene Änderungen: „Upload failed“ mit „Save a Copy“ / „Discard“, AutoSpeichern aus — die
  Lehrkraft muss wählen, eine Kopie entsteht nur, wenn sie „Save a Copy“ wählt. Mac offline (Sperre abgelaufen): Der
  Upload der App geht durch; beim Wiederverbinden entsteht der Konflikt am Mac, je nach Einstellung als Dialog oder als
  Kopie mit Computernamen — genau das Bild aus dem Anlass.

## 3 — Antwortet der Upload mit 423, wenn die Datei offen ist?

- [belegt] `If-Match` an `createUploadSession` → **412**, wenn eTag/cTag abweicht; `conflictBehavior` regelt nur
  Namenskonflikte; 423 ist dort nicht dokumentiert. <https://learn.microsoft.com/en-us/graph/api/driveitem-createuploadsession?view=graph-rest-1.0>
- [belegt, abgeleitet] Jedes Hochladen durch AutoSpeichern ändert den eTag: `If-Match` schützt bereits **hochgeladene**
  Änderungen, nicht Änderungen, die nur am Mac liegen.
- [berichtet] OneDrive for Business/SharePoint: `PUT /content` und der Abschluss einer Upload-Session scheitern mit
  **423**, solange die Datei in Office offen ist (Link oben, Q&A 12/2025).
- [berichtet] SharePoint Online: seit etwa Mitte Dezember 2025 423 auch im Co-Authoring-Modus, vorher ging derselbe
  Upload durch — serverseitig geändert, nicht zugesichert; schon das Öffnen mit Bearbeitungsrecht kann eine Sitzung
  auslösen. <https://techcommunity.microsoft.com/discussions/sharepoint_general/automated-upload-competing-with-users-who-have-a-file-open-in-co-authoring-mode/4488266>
- [berichtet] 423 `resourceLocked` auch bei gesperrter OneDrive-Site — 423 heißt nicht immer „in PowerPoint offen“.
  <https://dell-help.druva.com/en/articles/16161026-onedrive-backup-jobs-are-failing-with-error-esitelocked-and-einternal>
- [nicht belegt] Persönliches OneDrive: weder Doku noch belastbarer Bericht zu 423 bei offener Datei.

## Folgen — Belegtes und Offenes

1. **Vor dem Hochladen** kann die App eine offene PowerPoint-Sitzung **nicht verlässlich** erkennen. Erkennbar ist nur
   ein formales Auschecken (`publication.level = checkout`).
2. **Beim Hochladen** ist 423 bei Schulkonten (OneDrive for Business) das stärkste Signal — berichtet, nicht
   zugesichert. Die App behandelt 423 bereits (`InkCommitFailure.locked`, nichts geändert).
3. `If-Match` (412) schützt schon hochgeladene Stände, **nicht** Änderungen, die nur am Mac liegen (offline, „Upload
   ausstehend“). Genau dieser Fall erzeugt die Kopien.
4. Ein junger Zeitstempel (`lastModifiedDateTime`) ist ein schwaches Zusatzsignal: Er trifft „gerade am Mac
   bearbeitet“, verfehlt aber „seit gestern offen, nichts geändert“.
5. **Am Gerät zu prüfen** (ergänzt die Liste der Prüfnotiz vom 2026-12-01): (a) Schulkonto: Präsentation am Mac offen
   (AutoSpeichern an) → Übernehmen am iPad → kommt 423? (b) dasselbe mit persönlichem Konto; (c) Mac im Flugmodus mit
   ungespeicherter Änderung, am iPad übernehmen, Mac wieder online → was zeigt PowerPoint, entsteht eine Kopie?
   (d) Mac online, keine Änderung → lädt PowerPoint still neu?
