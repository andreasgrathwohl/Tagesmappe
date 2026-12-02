<#
.SYNOPSIS
    Richtet die GitHub-Variablen und -Secrets fuer den Release-Workflow (release.yml) ein.

.DESCRIPTION
    Fragt die Werte aus dem Apple-Developer-Konto, App Store Connect und Microsoft Entra ab, prueft ihr Format,
    zeigt eine Vorschau und setzt sie nach Bestaetigung mit der GitHub CLI:
      Variablen: FRONTSTAGE_BUNDLE_ID, FRONTSTAGE_TEAM_ID, CLOUDKIT_CONTAINER_ID, APP_GROUP_ID
      Secrets:   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64, MSAL_CLIENT_ID,
                 FEEDBACK_EMAIL, FEEDBACK_URL, FEEDBACK_APP_KEY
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

$TotalSteps = 5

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
& $script:GhPath auth status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Fehler "gh ist nicht angemeldet (Exit-Code $LASTEXITCODE)." "Erst 'gh auth login' ausfuehren, dann das Skript erneut starten."
    exit 1
}
if (-not $Repo) {
    $Repo = (& $script:GhPath repo view --json nameWithOwner --jq .nameWithOwner)
    if ($LASTEXITCODE -ne 0 -or -not $Repo) {
        Write-Fehler "Repository nicht erkannt (Exit-Code $LASTEXITCODE)." "Im Repo-Ordner starten oder -Repo besitzer/name angeben."
        exit 1
    }
    $Repo = $Repo.Trim()
}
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
Write-Host "Optional (ohne sie baut release.yml mit Platzhaltern, OneDrive bzw. Rueckmeldedienst eingeschraenkt):"
$msal = Read-CheckedValue -Prompt "Microsoft-App-Kennung (MSAL Client ID)" `
    -Pattern '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -FormatHint "UUID aus Microsoft Entra"
Add-Entry 'MSAL_CLIENT_ID' 'secret' $msal
$mail = Read-CheckedValue -Prompt "Adresse fuer Rueckmeldungen (FEEDBACK_EMAIL)" -Pattern '^[^@\s]+@[^@\s]+\.[^@\s]+$' -FormatHint "E-Mail-Adresse"
Add-Entry 'FEEDBACK_EMAIL' 'secret' $mail
$url = Read-CheckedValue -Prompt "Adresse des Rueckmeldedienstes (FEEDBACK_URL)" -Pattern '^https://[^\s/]+(/[^\s]*)?$' -FormatHint "https://..."
Add-Entry 'FEEDBACK_URL' 'secret' $url
$appKey = Read-CheckedValue -Prompt "App-Schluessel des Rueckmeldedienstes (FEEDBACK_APP_KEY, Eingabe verdeckt)" -Pattern '^\S{8,}$' `
    -FormatHint "mindestens 8 Zeichen ohne Leerzeichen" -Secret
Add-Entry 'FEEDBACK_APP_KEY' 'secret' $appKey

# ---------------------------------------------------------------------------------------------------------------
Write-Step 3 "Vorschau"
$toSet = @($items | Where-Object { $_.Value -ne '' })
$skipped = @($items | Where-Object { $_.Value -eq '' })
if ($toSet.Count -eq 0) {
    Write-Skip "Nichts eingegeben - es wird nichts gesetzt."
    exit 0
}
Write-Host ("Ziel: " + $Repo)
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
Write-Step 4 "Werte auf GitHub setzen"
foreach ($i in $toSet) {
    $result = Invoke-GhWithStdin -Arguments @($i.Kind, 'set', $i.Name, '--repo', $Repo) -Value $i.Value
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
$p8Base64 = $null; $appKey = $null

# ---------------------------------------------------------------------------------------------------------------
Write-Step 5 "Kontrolle"
$names = & $script:GhPath variable list --repo $Repo --json name --jq '.[].name'
if ($LASTEXITCODE -ne 0) { Write-Warnung "Variablenliste nicht abrufbar (Exit-Code $LASTEXITCODE)." }
$secretNames = & $script:GhPath secret list --repo $Repo --json name --jq '.[].name'
if ($LASTEXITCODE -ne 0) { Write-Warnung "Secret-Liste nicht abrufbar (Exit-Code $LASTEXITCODE)." }
$present = @($names) + @($secretNames)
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
