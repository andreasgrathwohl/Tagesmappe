#!/bin/bash
# Simulator starten, mit Zeitgrenze und einem zweiten Versuch. Aufruf: bash scripts/boot-simulator.sh <UDID> [reset]
# Mit `reset` wird vorher zurückgesetzt (genutzt von test-ipad.sh, wenn die Tests nicht anlaufen).
# Genutzt von ci.yml und release.yml, damit beide gleich starten.
#
# Warum: Im Lauf 52721095032 (2026-12-30) blieb der iPad-Simulator bei „Waiting on System App“ stehen. `simctl bootstatus`
# kennt keine Grenze und wartete, bis der Schritt nach 60 Minuten abbrach; gebaut und getestet wurde nichts.
# Normal sind auf den Intel-Rechnern 4:15 bis 6:25 min (sechs Läufe), deshalb 10 min je Versuch.
#
# Endet mit 0, wenn der Simulator bereit ist, sonst mit 1 und einer Fehlermeldung, die den Simulator nennt.
# BOOT_LIMIT und STEP_LIMIT (Sekunden) sind nur für Probeläufe des Skripts gedacht.
set -u
UDID="${1:?Aufruf: boot-simulator.sh <UDID>}"
BOOT_LIMIT="${BOOT_LIMIT:-600}"
STEP_LIMIT="${STEP_LIMIT:-60}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

# macOS bringt kein `timeout` mit. Führt den Befehl aus und beendet ihn nach der Grenze; dann ist der Rückgabewert 124.
with_limit() {
  local limit="$1" pid start
  shift
  "$@" &
  pid=$!
  start=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    if [ $((SECONDS - start)) -ge "$limit" ]; then
      kill -TERM "$pid" 2>/dev/null
      sleep 1
      kill -KILL "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 1
  done
  wait "$pid"
}

# Die Ausgabe von bootstatus (drei Zeilen je Sekunde) geht in eine Datei; im Protokoll reicht der letzte Stand.
boot() {
  : > "$LOG"
  with_limit "$STEP_LIMIT" xcrun simctl boot "$UDID" \
    || echo "Simulator lief schon oder Start schlug fehl; bootstatus prüft gleich."
  with_limit "$BOOT_LIMIT" xcrun simctl bootstatus "$UDID" -b > "$LOG" 2>&1
}

reset() {
  # Der Simulatordienst selbst kann hängen (im selben Lauf antwortete auch `simctl spawn` nicht mehr). launchd startet
  # ihn beim nächsten simctl-Aufruf neu. `erase` geht nur bei ausgeschaltetem Simulator.
  with_limit "$STEP_LIMIT" xcrun simctl shutdown "$UDID" || true
  killall -9 com.apple.CoreSimulator.CoreSimulatorService 2>/dev/null || true
  sleep 2
  with_limit "$STEP_LIMIT" xcrun simctl shutdown "$UDID" 2>/dev/null || true
  with_limit "$STEP_LIMIT" xcrun simctl erase "$UDID" || true
}

echo "Simulator-Start: $(date -u +%T)"
if [ "${2:-}" = "reset" ]; then reset; fi
for ATTEMPT in 1 2; do
  if boot; then
    echo "Simulator bereit: $(date -u +%T) (Versuch $ATTEMPT)"
    exit 0
  fi
  echo "Versuch $ATTEMPT ohne Erfolg: $(date -u +%T). Letzter Stand:"
  tail -n 6 "$LOG"
  if [ "$ATTEMPT" -eq 1 ]; then
    echo "::warning::Simulator startet nicht; zweiter Versuch nach dem Zurücksetzen."
    reset
  fi
done
echo "::error::Der Simulator startet auch im zweiten Versuch nicht. Das ist ein Fehler des Rechners, nicht der App; es wurde nichts gebaut oder getestet."
exit 1
