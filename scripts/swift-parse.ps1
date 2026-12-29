<#
.SYNOPSIS
  Prueft alle Swift-Dateien auf Syntaxfehler (swiftc -frontend -parse) - ohne Typpruefung.

.DESCRIPTION
  Laedt die Umgebung der Swift-Toolchain (Path, SDKROOT aus den Benutzer-/Systemvariablen) wie
  swift-test.ps1; die Visual-Studio-Umgebung wird zum Parsen nicht benoetigt. App-Code (SwiftUI,
  SwiftData) laesst sich auf Windows nicht typpruefen, Syntaxfehler findet dieses Skript aber.
  Ohne -Paths prueft es alle Swift-Ordner der App: Frontstage, FrontstageTests, Shared,
  FrontstageWidgets und FrontstageUITests (das Kern-Paket prueft swift-test.ps1 mit Typpruefung).
  Gibt jede Fehlerzeile mit Pfad relativ zum Repo-Wurzelverzeichnis aus. Exit 1 bei mindestens
  einem Fehler. Aendert keine Dateien.

  Diese Datei enthaelt bewusst nur ASCII-Zeichen (Windows PowerShell 5.1 liest .ps1 ohne BOM als cp1252).

.EXAMPLE
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
  .\scripts\swift-parse.ps1

.EXAMPLE
  .\scripts\swift-parse.ps1 -Paths Frontstage\Data
#>
param(
    [string[]]$Paths = @("Frontstage", "FrontstageTests", "Shared", "FrontstageWidgets", "FrontstageUITests")
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

Write-Host "swift-parse.ps1" -ForegroundColor Cyan
Write-Host "===============" -ForegroundColor Cyan

# [1/3] Umgebung der Swift-Toolchain
Write-Host "[1/3] Swift-Umgebung laden..." -ForegroundColor Cyan
$machinePath = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
$userPath = [System.Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = "$machinePath;$userPath"
$sdkRoot = [System.Environment]::GetEnvironmentVariable("SDKROOT", "User")
if (-not $sdkRoot) { $sdkRoot = [System.Environment]::GetEnvironmentVariable("SDKROOT", "Machine") }
if (-not $sdkRoot) {
    Write-Host "FEHLER: Umgebungsvariable SDKROOT fehlt." -ForegroundColor Red
    Write-Host "        Swift-Toolchain installieren: winget install --id Swift.Toolchain -e --source winget" -ForegroundColor Yellow
    exit 1
}
$env:SDKROOT = $sdkRoot
$swiftc = Get-Command swiftc -ErrorAction SilentlyContinue
if (-not $swiftc) {
    Write-Host "FEHLER: swiftc.exe nicht im Path gefunden." -ForegroundColor Red
    Write-Host "        Swift-Toolchain installieren (siehe oben) und ein neues Terminal oeffnen." -ForegroundColor Yellow
    exit 1
}
Write-Host "OK  $($swiftc.Source)" -ForegroundColor Green

# [2/3] Dateien sammeln
Write-Host "[2/3] Swift-Dateien suchen..." -ForegroundColor Cyan
$files = @()
foreach ($p in $Paths) {
    $full = if ([System.IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $repoRoot $p }
    if (-not (Test-Path $full)) {
        Write-Host "FEHLER: Pfad '$p' existiert nicht." -ForegroundColor Red
        Write-Host "        Vom Repo aus starten oder -Paths mit vorhandenen Ordnern angeben." -ForegroundColor Yellow
        exit 1
    }
    $files += @(Get-ChildItem -Path $full -Recurse -Filter *.swift -File)
}
if ($files.Count -eq 0) {
    Write-Host "FEHLER: Keine *.swift-Dateien unter: $($Paths -join ', ')" -ForegroundColor Red
    Write-Host "        -Paths pruefen." -ForegroundColor Yellow
    exit 1
}
Write-Host "OK  $($files.Count) Dateien" -ForegroundColor Green

# [3/3] Parsen
Write-Host "[3/3] swiftc -frontend -parse ..." -ForegroundColor Cyan
# Alle Dateien in einem Aufruf: Ein Compilerprozess je Datei kostet mehrere Minuten, einer fuer alle rund eine Sekunde.
# Die Dateiliste geht ueber eine Antwortdatei (@datei), weil die Befehlszeile sonst zu lang wird.
$listFile = [System.IO.Path]::GetTempFileName()
$errFile = [System.IO.Path]::GetTempFileName()
try {
    $quoted = @($files | ForEach-Object { '"' + $_.FullName.Replace('\', '/') + '"' })
    [System.IO.File]::WriteAllLines($listFile, [string[]]$quoted)
    # Stderr ohne 2>&1 abfangen: ErrorAction lokal auf Continue, Ausgabe in Datei umleiten.
    $ErrorActionPreference = 'Continue'
    & swiftc -frontend -parse "@$listFile" 2> $errFile | Out-Null
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $output = @(Get-Content -Path $errFile)
} finally {
    $ErrorActionPreference = 'Stop'
    Remove-Item $listFile, $errFile -ErrorAction SilentlyContinue
}
$rootPrefix = $repoRoot.Replace('\', '/') + '/'
# Windows PowerShell stellt der ersten Fehlerzeile "swiftc.exe : " voran.
$lines = @($output | Where-Object { $_ -match ':\d+:\d+: error:' } | ForEach-Object { $_ -replace '^swiftc(\.exe)? : ', '' })
foreach ($l in $lines) {
    Write-Host "FEHLER: $($l.Replace($rootPrefix, ''))" -ForegroundColor Red
}
$errorLines = $lines.Count
$badFiles = @($lines | ForEach-Object { $_ -replace ':\d+:\d+: error:.*$', '' } | Sort-Object -Unique).Count
if ($code -ne 0 -and $errorLines -eq 0) {
    # Der Compiler ist gescheitert, ohne eine Stelle zu nennen: nie als bestanden werten.
    Write-Host "FEHLER: swiftc Exit-Code $code ohne Fehlerstelle. Ausgabe:" -ForegroundColor Red
    $output | Select-Object -First 20 | ForEach-Object { Write-Host "        $_" }
    $errorLines = 1
    $badFiles = 1
}

Write-Host ""
Write-Host "===== Zusammenfassung =====" -ForegroundColor Cyan
Write-Host "OK  Swift-Umgebung" -ForegroundColor Green
Write-Host "OK  $($files.Count) Dateien geprueft" -ForegroundColor Green
if ($badFiles -eq 0) {
    Write-Host "OK  0 Syntaxfehler" -ForegroundColor Green
    exit 0
} else {
    Write-Host "FEHLER: $errorLines Fehlerzeile(n) in $badFiles Datei(en)." -ForegroundColor Red
    Write-Host "        Fehler oberhalb beheben und erneut starten." -ForegroundColor Yellow
    exit 1
}
