<#
.SYNOPSIS
    Richtet die GitHub-Variablen und -Secrets fuer den Release-Workflow (release.yml) ein.

.DESCRIPTION
    Fragt die Werte aus dem Apple-Developer-Konto, App Store Connect und Microsoft Entra ab, prueft ihr Format,
    zeigt eine Vorschau und setzt sie nach Bestaetigung mit der GitHub CLI:
      Repository-Variablen:           FRONTSTAGE_BUNDLE_ID, FRONTSTAGE_TEAM_ID, CLOUDKIT_CONTAINER_ID, APP_GROUP_ID
      Secrets im Environment release: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64, MSAL_CLIENT_ID, YOUTUBE_API_KEY,
                                      FEEDBACK_EMAIL, FEEDBACK_URL, FEEDBACK_APP_KEY,
                                      SIGNING_CERT_P12_BASE64, SIGNING_CERT_PASSWORD (optional)
    Fehlt das Environment "release", legt das Skript es an (nur Tags v* duerfen es nutzen).
    Werte gehen nur ueber die Standardeingabe an gh, nie auf die Kommandozeile, nie in Dateien oder Logs.
    Eine leere Eingabe ueberspringt den Wert (der bisherige Wert auf GitHub bleibt dann unveraendert).
    Anleitung: docs/release/README.md.

    Voraussetzung: GitHub CLI (gh) installiert und angemeldet (gh auth login), Aufruf im Repo-Ordner.

.EXAMPLE
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
    .\scripts\release-einrichten.ps1

.EXAMPLE
    .\scripts\release-einrichten.ps1 -Repo besitzer/repo

.NOTES
    Diese Datei ist absichtlich ASCII-only (keine Umlaute, auch nicht in Kommentaren): Windows PowerShell 5.1
    liest .ps1 ohne BOM als cp1252.
    Kein Backup moeglich: GitHub gibt Secret-Werte nicht heraus. Die Vorschau nennt, was ueberschrieben wird.
#>
[CmdletBinding()]
param(
    # Ziel-Repository "besitzer/name"; leer = Repository des aktuellen Ordners (gh repo view)
    [string]$Repo = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$TotalSteps = 6
$EnvName = 'release'

function Write-Ok([string]$Text)      { Write-Host ("OK " + $Text) -ForegroundColor Green }
function Write-Skip([string]$Text)    { Write-Host ("SKIP " + $Text) -ForegroundColor Yellow }
function Write-Warnung([string]$Text) { Write-Host ("WARNUNG: " + $Text) -ForegroundColor Yellow }
function Write-Fehler([string]$Text, [string]$Next) {
    Write-Host ("FEHLER: " + $Text) -ForegroundColor Red
    if ($Next) { Write-Host ("        " + $Next) -ForegroundColor Yellow }
}
function Write-Hinweis([string]$Text) { Write-Host ("HINWEIS: " + $Text) -ForegroundColor Yellow }
function Write-Step([int]$N, [string]$Title) { Write-Host ""; Write-Host ("[{0}/{1}] {2}..." -f $N, $TotalSteps, $Title) -ForegroundColor Cyan }

# Startet gh mit Argumenten und gibt $Value ueber stdin weiter (UTF-8 ohne BOM, ohne Zeilenumbruch).
# So steht der Wert nie in der Prozessliste und nie in einer Datei.
function Invoke-GhWithStdin {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:GhPath
    $quoted = @()
    foreach ($a in $Arguments) {
        if ($a -match '[\s"]') { $quoted += ('"' + ($a -replace '"', '\"') + '"') } else { $quoted += $a }
    }
    $psi.Arguments = ($quoted -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Value)
    $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $proc.StandardInput.BaseStream.Flush()
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    return [pscustomobject]@{ ExitCode = $proc.ExitCode; StdErr = $stderr.Trim(); StdOut = $stdout.Trim() }
}

# Ruft gh auf und liefert Exit-Code und stdout. stderr wird verworfen: Unter Windows PowerShell 5.1 mit
# ErrorActionPreference Stop wuerde jede stderr-Zeile eines nativen Befehls sonst zum Abbruch fuehren.
function Invoke-GhQuiet {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & $script:GhPath @Arguments 2>$null
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prev
    }
    return [pscustomobject]@{ ExitCode = $code; Out = (@($out) -join "`n").Trim() }
}

function ConvertFrom-SecureToPlain([System.Security.SecureString]$Secure) {
    $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

# Fragt einen Wert ab, bis er leer ist (ueberspringen) oder zum Muster passt.
function Read-CheckedValue {
    param(
        [Parameter(Mandatory = $true)][string]$Prompt,
        [Parameter(Mandatory = $true)][string]$Pattern,
        [Parameter(Mandatory = $true)][string]$FormatHint,
        [string]$Default = '',
        [switch]$Secret
    )
    while ($true) {
        $label = $Prompt
        if ($Default) { $label = $Prompt + ' [Enter = ' + $Default + ']' } else { $label = $Prompt + ' [Enter = ueberspringen]' }
        if ($Secret) { $value = ConvertFrom-SecureToPlain (Read-Host -Prompt $label -AsSecureString) }
        else { $value = Read-Host -Prompt $label }
        $value = $value.Trim()
        if ($value -eq '' -and $Default) { $value = $Default }
        if ($value -eq '') { return '' }
        if ($value -cmatch $Pattern) { return $value }
        Write-Fehler ("Ungueltiges Format. Erwartet: " + $FormatHint) "Bitte erneut eingeben oder Enter zum Ueberspringen."
    }
}

function Get-Masked([string]$Value) {
    if ($Value.Length -le 4) { return ('*' * $Value.Length) }
    return ($Value.Substring(0, 2) + ('*' * [Math]::Min(12, $Value.Length - 4)) + $Value.Substring($Value.Length - 2) + ' (' + $Value.Length + ' Zeichen)')
}

Write-Host "release-einrichten.ps1 - GitHub-Variablen und -Secrets fuer release.yml" -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan

# ---------------------------------------------------------------------------------------------------------------
Write-Step 1 "GitHub CLI und Repository pruefen"
$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
if (-not $ghCmd) {
    Write-Fehler "GitHub CLI (gh) nicht gefunden." "Installieren (winget install GitHub.cli), dann 'gh auth login' und das Skript erneut starten."
    exit 1
}
$script:GhPath = $ghCmd.Source
$auth = Invoke-GhQuiet @('auth', 'status')
if ($auth.ExitCode -ne 0) {
    Write-Fehler ("gh ist nicht angemeldet (Exit-Code " + $auth.ExitCode + ").") "Erst 'gh auth login' ausfuehren, dann das Skript erneut starten."
    exit 1
}
if (-not $Repo) {
    $view = Invoke-GhQuiet @('repo', 'view', '--json', 'nameWithOwner', '--jq', '.nameWithOwner')
    if ($view.ExitCode -ne 0 -or -not $view.Out) {
        Write-Fehler ("Repository nicht erkannt (Exit-Code " + $view.ExitCode + ").") "Im Repo-Ordner starten oder -Repo besitzer/name angeben."
        exit 1
    }
    $Repo = $view.Out
}
$envCheck = Invoke-GhQuiet @('api', ('repos/' + $Repo + '/environments/' + $EnvName))
$envExists = ($envCheck.ExitCode -eq 0)
if ($envExists) { Write-Ok ("Environment '" + $EnvName + "' vorhanden") }
else { Write-Hinweis ("Environment '" + $EnvName + "' fehlt - wird nach der Vorschau angelegt.") }
Write-Ok ("gh angemeldet, Ziel-Repository: " + $Repo)

# ---------------------------------------------------------------------------------------------------------------
Write-Step 2 "Werte abfragen (Herkunft je Wert: docs/release/README.md)"
$items = New-Object System.Collections.Generic.List[object]
function Add-Entry([string]$Name, [string]$Kind, [string]$Value) {
    $items.Add([pscustomobject]@{ Name = $Name; Kind = $Kind; Value = $Value; Status = '' })
}

Write-Host "Apple-Kennungen (Certificates, Identifiers & Profiles):"
$bundle = Read-CheckedValue -Prompt "Bundle-ID der App (z. B. de.beispiel.frontstage)" `
    -Pattern '^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z0-9-]+)+$' -FormatHint "umgekehrte Domain, z. B. de.beispiel.frontstage"
if ($bundle -like 'com.example.*') { Write-Warnung "com.example.* ist der Platzhalter aus project.yml - release.yml lehnt ihn ab." }
Add-Entry 'FRONTSTAGE_BUNDLE_ID' 'variable' $bundle

$team = Read-CheckedValue -Prompt "Team-ID (10 Zeichen, Membership details)" -Pattern '^[A-Z0-9]{10}$' -FormatHint "10 Zeichen A-Z und 0-9"
Add-Entry 'FRONTSTAGE_TEAM_ID' 'variable' $team

$defaultContainer = ''; $defaultGroup = ''
if ($bundle) { $defaultContainer = 'iCloud.' + $bundle; $defaultGroup = 'group.' + $bundle }
$container = Read-CheckedValue -Prompt "iCloud-Container" -Pattern '^iCloud\.[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$' `
    -FormatHint "iCloud.<umgekehrte Domain>" -Default $defaultContainer
Add-Entry 'CLOUDKIT_CONTAINER_ID' 'variable' $container

$group = Read-CheckedValue -Prompt "App-Gruppe" -Pattern '^group\.[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$' `
    -FormatHint "group.<umgekehrte Domain>" -Default $defaultGroup
Add-Entry 'APP_GROUP_ID' 'variable' $group

Write-Host ""
Write-Host "App-Store-Connect-API-Schluessel (Benutzer und Zugriff > Integrationen):"
$keyId = Read-CheckedValue -Prompt "Key ID" -Pattern '^[A-Z0-9]{10}$' -FormatHint "10 Zeichen A-Z und 0-9"
Add-Entry 'ASC_KEY_ID' 'secret' $keyId

$issuer = Read-CheckedValue -Prompt "Issuer ID" -Pattern '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' `
    -FormatHint "UUID, z. B. 01234567-89ab-cdef-0123-456789abcdef"
Add-Entry 'ASC_ISSUER_ID' 'secret' $issuer

$p8Base64 = ''
while ($true) {
    $p8Path = (Read-Host -Prompt "Pfad zur .p8-Datei (AuthKey_XXXXXXXXXX.p8) [Enter = ueberspringen]").Trim().Trim('"')
    if ($p8Path -eq '') { break }
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p8Path)
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
        Write-Fehler ("Datei nicht gefunden: " + $full) "Pfad pruefen und erneut eingeben."
        continue
    }
    $p8Text = [System.IO.File]::ReadAllText($full)
    if ($p8Text -notmatch '-----BEGIN PRIVATE KEY-----') {
        Write-Fehler "Die Datei enthaelt keinen privaten Schluessel (BEGIN PRIVATE KEY fehlt)." "Die von App Store Connect geladene .p8-Datei angeben."
        continue
    }
    if ($keyId -and ([System.IO.Path]::GetFileName($full) -notmatch [regex]::Escape($keyId))) {
        Write-Warnung "Der Dateiname enthaelt die Key ID nicht - passt die Datei zum Schluessel?"
    }
    $p8Base64 = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($full))
    $p8Text = $null
    break
}
Add-Entry 'ASC_KEY_P8_BASE64' 'secret' $p8Base64

Write-Host ""
Write-Host "Optional (ohne sie baut release.yml mit Platzhaltern, OneDrive, YouTube bzw. Rueckmeldedienst eingeschraenkt):"
$msal = Read-CheckedValue -Prompt "Microsoft-App-Kennung (MSAL Client ID)" `
    -Pattern '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -FormatHint "UUID aus Microsoft Entra"
Add-Entry 'MSAL_CLIENT_ID' 'secret' $msal
$youTubeKey = Read-CheckedValue -Prompt "API-Schluessel fuer YouTube (YOUTUBE_API_KEY, Eingabe verdeckt)" -Pattern '^[A-Za-z0-9_-]+$' `
    -FormatHint "nur Buchstaben, Ziffern, - und _ (Google Cloud Console)" -Secret
Add-Entry 'YOUTUBE_API_KEY' 'secret' $youTubeKey
$mail = Read-CheckedValue -Prompt "Adresse fuer Rueckmeldungen (FEEDBACK_EMAIL)" -Pattern '^[^@\s]+@[^@\s]+\.[^@\s]+$' -FormatHint "E-Mail-Adresse"
Add-Entry 'FEEDBACK_EMAIL' 'secret' $mail
$url = Read-CheckedValue -Prompt "Adresse des Rueckmeldedienstes (FEEDBACK_URL)" -Pattern '^https://[^\s/]+(/[^\s]*)?$' -FormatHint "https://..."
Add-Entry 'FEEDBACK_URL' 'secret' $url
$appKey = Read-CheckedValue -Prompt "App-Schluessel des Rueckmeldedienstes (FEEDBACK_APP_KEY, Eingabe verdeckt)" -Pattern '^[^\s$]{8,}$' `
    -FormatHint "mindestens 8 Zeichen ohne Leerzeichen und ohne Dollarzeichen" -Secret
Add-Entry 'FEEDBACK_APP_KEY' 'secret' $appKey

Write-Host ""
Write-Host "Optional: festes Signierzertifikat (.p12, Export aus der Schluesselbundverwaltung am Mac, siehe Anleitung):"
$p12Base64 = ''; $p12Password = ''
while ($true) {
    $p12Path = (Read-Host -Prompt "Pfad zur .p12-Datei [Enter = ueberspringen]").Trim().Trim('"')
    if ($p12Path -eq '') { break }
    $p12Full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p12Path)
    if (-not (Test-Path -LiteralPath $p12Full -PathType Leaf)) {
        Write-Fehler ("Datei nicht gefunden: " + $p12Full) "Pfad pruefen und erneut eingeben."
        continue
    }
    $p12Password = ConvertFrom-SecureToPlain (Read-Host -Prompt "Passwort der .p12-Datei (Eingabe verdeckt)" -AsSecureString)
    if ($p12Password -eq '') {
        Write-Fehler "Ohne Passwort laesst sich die .p12-Datei im Runner nicht importieren." "Beim Export ein Passwort vergeben und erneut eingeben."
        continue
    }
    $p12Bytes = [System.IO.File]::ReadAllBytes($p12Full)
    # Nur im Speicher pruefen (EphemeralKeySet): kein Schluessel landet im Windows-Zertifikatspeicher.
    $p12Valid = $true
    try {
        $flags = [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet
        $coll = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2Collection
        $coll.Import($p12Bytes, $p12Password, $flags)
        $certNames = @($coll | ForEach-Object { $_.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false) })
        Write-Ok ("Zertifikate in der Datei: " + ($certNames -join '; '))
        if (@($certNames | Where-Object { $_ -like 'Apple Development*' }).Count -eq 0) {
            Write-Warnung "Kein 'Apple Development'-Zertifikat in der Datei - der Workflow braucht es zum Archivieren."
        }
    } catch [System.Management.Automation.RuntimeException] {
        if ($_.Exception.Message -match 'EphemeralKeySet') {
            Write-Warnung "Pruefung uebersprungen (.NET ohne EphemeralKeySet); das Passwort prueft erst der Runner."
        } else {
            $p12Valid = $false
        }
    } catch {
        $p12Valid = $false
    }
    if (-not $p12Valid) {
        Write-Fehler "Die .p12-Datei laesst sich mit diesem Passwort nicht oeffnen." "Pfad und Passwort pruefen und erneut eingeben."
        $p12Password = ''
        continue
    }
    $p12Base64 = [Convert]::ToBase64String($p12Bytes)
    $p12Bytes = $null
    break
}
Add-Entry 'SIGNING_CERT_P12_BASE64' 'secret' $p12Base64
Add-Entry 'SIGNING_CERT_PASSWORD' 'secret' $p12Password

# ---------------------------------------------------------------------------------------------------------------
Write-Step 3 "Vorschau"
$toSet = @($items | Where-Object { $_.Value -ne '' })
$skipped = @($items | Where-Object { $_.Value -eq '' })
if ($toSet.Count -eq 0) {
    Write-Skip "Nichts eingegeben - es wird nichts gesetzt."
    exit 0
}
Write-Host ("Ziel: " + $Repo + " (Variablen im Repository, Secrets im Environment '" + $EnvName + "')")
if (-not $envExists) { Write-Host ("  anlegen    environment '" + $EnvName + "', nur Tags v* duerfen es nutzen") }
foreach ($i in $toSet) {
    if ($i.Kind -eq 'variable') { $shown = $i.Value } else { $shown = Get-Masked $i.Value }
    Write-Host ("  setzen     {0,-8} {1,-24} {2}" -f $i.Kind, $i.Name, $shown)
}
foreach ($i in $skipped) { Write-Host ("  unveraendert {0,-8} {1}" -f $i.Kind, $i.Name) -ForegroundColor DarkGray }
Write-Host "Folge: Bestehende Werte gleichen Namens auf GitHub werden ueberschrieben (kein Backup moeglich, GitHub gibt Secrets nicht heraus)." -ForegroundColor Yellow
$answer = Read-Host "Jetzt setzen? (j/n)"
if ($answer -notmatch '^[jJyY]') {
    Write-Skip "Abgebrochen auf Wunsch - nichts gesetzt."
    exit 0
}

# ---------------------------------------------------------------------------------------------------------------
Write-Step 4 ("Environment '" + $EnvName + "' einrichten")
$envOk = $true
$envPath = 'repos/' + $Repo + '/environments/' + $EnvName
if (-not $envExists) {
    # Nur benannte Muster duerfen das Environment nutzen (custom_branch_policies); danach das Tag-Muster v*.
    $body = '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
    $r = Invoke-GhWithStdin -Arguments @('api', '-X', 'PUT', $envPath, '--input', '-') -Value $body
    if ($r.ExitCode -eq 0) { Write-Ok ("Environment '" + $EnvName + "' angelegt") }
    else {
        $envOk = $false
        Write-Fehler ("Environment nicht angelegt (Exit-Code " + $r.ExitCode + "): " + $r.StdErr) "Admin-Rechte am Repository pruefen oder das Environment von Hand anlegen (Anleitung Schritt 4)."
    }
}
if ($envOk) {
    # Kein --jq mit Anfuehrungszeichen: Windows PowerShell 5.1 entfernt innere doppelte Anfuehrungszeichen
    # beim Uebergeben an native Programme, der jq-Ausdruck bricht dann und die Regel wurde nie angelegt.
    # Deshalb das JSON hier in PowerShell auswerten.
    $pol = Invoke-GhQuiet @('api', ($envPath + '/deployment-branch-policies'))
    $tagRule = @()
    if ($pol.ExitCode -eq 0) {
        try { $tagRule = @((ConvertFrom-Json $pol.Out).branch_policies | Where-Object { $_.type -eq 'tag' -and $_.name -eq 'v*' }) }
        catch { $pol = [pscustomobject]@{ ExitCode = 1; Out = '' } }
    }
    if ($pol.ExitCode -ne 0) {
        Write-Warnung "Regeln des Environments nicht lesbar - steht es auf 'alle Branches'? Von Hand auf Tag-Muster v* stellen (Anleitung Schritt 4)."
    } elseif ($tagRule.Count -gt 0) {
        Write-Ok "Regel vorhanden: nur Tags v*"
    } else {
        $r = Invoke-GhWithStdin -Arguments @('api', '-X', 'POST', ($envPath + '/deployment-branch-policies'), '--input', '-') -Value '{"name":"v*","type":"tag"}'
        if ($r.ExitCode -eq 0) { Write-Ok "Regel angelegt: nur Tags v*" }
        else { Write-Warnung ("Regel 'nur Tags v*' nicht angelegt (Exit-Code " + $r.ExitCode + "): " + $r.StdErr + " - von Hand nachtragen (Anleitung Schritt 4).") }
    }
}

Write-Step 5 "Werte auf GitHub setzen"
foreach ($i in $toSet) {
    if ($i.Kind -eq 'secret') {
        if (-not $envOk) {
            $i.Status = 'FEHLER'
            Write-Fehler ("secret " + $i.Name + " nicht gesetzt: Environment fehlt.") "Environment anlegen und das Skript erneut starten."
            continue
        }
        $ghArgs = @('secret', 'set', $i.Name, '--env', $EnvName, '--repo', $Repo)
    } else {
        $ghArgs = @('variable', 'set', $i.Name, '--repo', $Repo)
    }
    $result = Invoke-GhWithStdin -Arguments $ghArgs -Value $i.Value
    if ($result.ExitCode -eq 0) {
        $i.Status = 'OK'
        Write-Ok ("{0} {1}" -f $i.Kind, $i.Name)
    } else {
        $i.Status = 'FEHLER'
        Write-Fehler ("{0} {1} nicht gesetzt (Exit-Code {2}): {3}" -f $i.Kind, $i.Name, $result.ExitCode, $result.StdErr) `
            "Rechte am Repository pruefen (Admin noetig) und das Skript erneut starten."
    }
}
# Klartext nicht laenger als noetig halten
foreach ($i in $items) { $i.Value = $null }
$p8Base64 = $null; $youTubeKey = $null; $appKey = $null; $p12Base64 = $null; $p12Password = $null

# ---------------------------------------------------------------------------------------------------------------
Write-Step 6 "Kontrolle"
$vl = Invoke-GhQuiet @('variable', 'list', '--repo', $Repo, '--json', 'name', '--jq', '.[].name')
if ($vl.ExitCode -ne 0) { Write-Warnung ("Variablenliste nicht abrufbar (Exit-Code " + $vl.ExitCode + ").") }
$sl = Invoke-GhQuiet @('secret', 'list', '--env', $EnvName, '--repo', $Repo, '--json', 'name', '--jq', '.[].name')
if ($sl.ExitCode -ne 0) { Write-Warnung ("Secret-Liste des Environments nicht abrufbar (Exit-Code " + $sl.ExitCode + ").") }
$present = @($vl.Out -split "`n") + @($sl.Out -split "`n")
$required = @('FRONTSTAGE_BUNDLE_ID', 'FRONTSTAGE_TEAM_ID', 'CLOUDKIT_CONTAINER_ID', 'APP_GROUP_ID', 'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_KEY_P8_BASE64')
$missingRequired = @($required | Where-Object { $present -notcontains $_ })

Write-Host ""
Write-Host "===== Zusammenfassung =====" -ForegroundColor Cyan
foreach ($i in $items) {
    if ($i.Status -eq 'OK') { Write-Ok ("{0,-24} gesetzt" -f $i.Name) }
    elseif ($i.Status -eq 'FEHLER') { Write-Fehler ("{0,-24} nicht gesetzt" -f $i.Name) "" }
    else { Write-Skip ("{0,-24} keine Eingabe, auf GitHub unveraendert" -f $i.Name) }
}
$failed = @($items | Where-Object { $_.Status -eq 'FEHLER' })
if ($missingRequired.Count -gt 0) {
    Write-Hinweis ("Fuer release.yml fehlen noch: " + ($missingRequired -join ', '))
}
if ($failed.Count -gt 0) {
    Write-Host ("Ergebnis: {0} von {1} Werten nicht gesetzt." -f $failed.Count, $toSet.Count) -ForegroundColor Red
    exit 1
}
if ($missingRequired.Count -gt 0) {
    Write-Host "Ergebnis: gesetzt, aber noch unvollstaendig fuer einen Release-Lauf." -ForegroundColor Yellow
    exit 1
}
Write-Host "Ergebnis: alle Pflichtwerte vorhanden. Naechster Schritt: Tag v0.1.0 pushen (docs/release/README.md)." -ForegroundColor Green
exit 0
