#!/bin/bash
# App- und UI-Tests im iPad-Simulator. Aufruf: bash scripts/test-ipad.sh <UDID>
# Genutzt von ci.yml und release.yml, damit beide gleich testen.
#
# Warum: Im Lauf 52818914742 (2026-12-30) war der Bau nach 30 Minuten fertig, danach kam 45 Minuten lang nichts, bis der
# Schritt abbrach. xcodebuild startet die App für den Debugger angehalten ("wait_for_debugger" = 1); er verband sich nie,
# und die App stand in `_dyld_start`, bevor eine Zeile von ihr lief. Deshalb hier:
#   1. Tests ohne Debugger. Geändert wird nur das erzeugte Schema auf dem CI-Rechner, in Xcode bleibt der Debugger.
#   2. Bau und Tests getrennt. Kommt nach START_LIMIT keine Testzeile (üblich: 31 s), wird der Simulator zurückgesetzt und
#      nur der Test einmal wiederholt. Ein fehlgeschlagener Test wird nie wiederholt.
# START_LIMIT (Sekunden) ist nur für Probeläufe des Skripts gedacht.
set -u
UDID="${1:?Aufruf: test-ipad.sh <UDID>}"
START_LIMIT="${START_LIMIT:-480}"
SCHEME_FILE="Frontstage.xcodeproj/xcshareddata/xcschemes/Frontstage-iOS.xcscheme"
HERE="$(cd "$(dirname "$0")" && pwd)"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
# Sonst puffert xcodebuild seine Ausgabe, und der Wächter sähe die erste Testzeile zu spät.
export NSUnbufferedIO=YES

# Dieselben Werte, die XcodeGen für `debugEnabled: false` schreibt; der Kurzweg `scheme:` am Ziel kennt die Option nicht.
# Bricht vor dem Bau ab, wenn das Schema anders aussieht als erwartet.
python3 - "$SCHEME_FILE" <<'PY' || { echo "::error::Debugger im Testschema nicht abschaltbar: $SCHEME_FILE"; exit 1; }
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
start = text.index("<TestAction")
end = text.index(">", start)
tag = text[start:end]
tag, debugger = re.subn(r'(selectedDebuggerIdentifier\s*=\s*)"[^"]*"', r'\1""', tag)
tag, launcher = re.subn(r'(selectedLauncherIdentifier\s*=\s*)"[^"]*"',
                        r'\1"Xcode.IDEFoundation.Launcher.PosixSpawn"', tag)
if (debugger, launcher) != (1, 1):
    sys.exit(f"gefunden: Debugger {debugger}, Starter {launcher}")
open(path, "w", encoding="utf-8").write(text[:start] + tag + text[end:])
print("Testschema: ohne Debugger")
PY

COMMON=(-project Frontstage.xcodeproj -scheme Frontstage-iOS -destination "platform=iOS Simulator,id=$UDID"
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO)

bash "$HERE/boot-simulator.sh" "$UDID" || exit 1

# IDEBuildingContinueBuildingAfterErrors: alle Compilerfehler eines Laufs zeigen, nicht nur den ersten Stapel
# (v0.1.1 brauchte zwei Läufe für zwei Fehler in verschiedenen Stapeln).
xcodebuild build-for-testing "${COMMON[@]}" -IDEBuildingContinueBuildingAfterErrors=YES || exit 1
echo "Bau fertig: $(date -u +%T)"

# Rückgabe: Ergebnis von xcodebuild, oder 124, wenn die Tests nicht anliefen.
run_tests() {
  local pid start status
  : > "$LOG"
  rm -rf TestResults.xcresult
  xcodebuild test-without-building "${COMMON[@]}" -resultBundlePath TestResults.xcresult \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 60 \
    -maximum-test-execution-time-allowance 300 > >(tee "$LOG") 2>&1 &
  pid=$!
  start=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    if grep -qE "^Test Suite |Test run started|^Test [Cc]ase " "$LOG"; then
      wait "$pid"
      return
    fi
    if [ $((SECONDS - start)) -ge "$START_LIMIT" ]; then
      mkdir -p Diagnostics
      for P in $(pgrep -x Frontstage); do sample "$P" 3 -file "Diagnostics/start-$P.sample.txt" > /dev/null 2>&1; done
      kill -TERM "$pid" 2>/dev/null
      sleep 5
      kill -KILL "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 1
  done
  wait "$pid"
  status=$?
  # 124 bleibt dem Wächter vorbehalten.
  [ "$status" -eq 124 ] && status=1
  return "$status"
}

run_tests
STATUS=$?
if [ "$STATUS" -eq 124 ]; then
  echo "::warning::Tests liefen in $START_LIMIT s nicht an; Simulator zurücksetzen, ein zweiter Versuch ohne neuen Bau."
  bash "$HERE/boot-simulator.sh" "$UDID" reset || exit 1
  run_tests
  STATUS=$?
  if [ "$STATUS" -eq 124 ]; then
    echo "::error::Die Tests laufen auch im zweiten Versuch nicht an. Kein Test ist fehlgeschlagen; siehe Diagnostics/start-*.sample.txt."
  fi
fi
exit "$STATUS"
