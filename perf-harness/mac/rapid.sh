#!/bin/bash
# rapid.sh: Fullscreen captures at a fixed pace, to catch captures lost to file naming.
# usage: rapid.sh <variant base|all> <count> [pace seconds, default 0.7]
# One app launch; one Fullscreen shortcut every <pace> s (the base build's picker gets its confirm
# click inside the same budget). The loop never waits for a capture to finish. Output:
# $WORK/rapid.md and $WORK/rapid-<variant>.tsv (counts).
DIR=$(cd "$(dirname "$0")" && pwd); . "$DIR/lib.sh"
V=$1; N=$2; PACE=${3:-0.7}
SCEN=${SCEN:-copysave}
export EVLOG=$WORK/ev-rapid.log; : > "$EVLOG"
read -r _ DX DY DW DH SCALE <<< "$(main_display)"
app_start "$V" "rapid-$V" "$SCEN"
start=$(date +%s)
for n in $(seq 1 "$N"); do
  t0=$("$PY" -c 'import time; print(time.time())')
  hotkey 3
  if [ "$V" = base ]; then
    c0=$(logcount "taking a screenshot")
    wait_log "taking a screenshot" $((c0 + 1)) 1 || { I click $((DW / 2)) $((DH / 2)) release >/dev/null; click_blue_button >/dev/null; }
  fi
  "$PY" - "$t0" "$PACE" <<'EOF'
import sys, time
left = float(sys.argv[1]) + float(sys.argv[2]) - time.time()
if left > 0:
    time.sleep(left)
EOF
  kill -0 "$APP_PID" 2>/dev/null || { echo "app died at $n"; break; }
done
sleep 8
elapsed=$(( $(date +%s) - start ))
taken=$(logcount "taking a screenshot")
captured=$(logcount "screenshot captured")
failed=$(logcount "screenshot capture failed")
conflicts=$(logcount "filename conflicts")
bundles=$(ls -d "$PROFILE/appdata/screenshots/"*.cap 2>/dev/null | wc -l | tr -d ' ')
exports=$(ls "$PROFILE/export" 2>/dev/null | wc -l | tr -d ' ')
app_stop
printf 'variant\tshortcuts\tstarted\tcaptured\tfailed\tfilename_conflicts\tbundles\texport_files\tseconds\n' > "$WORK/rapid-$V.tsv"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$V" "$N" "$taken" "$captured" "$failed" "$conflicts" "$bundles" "$exports" "$elapsed" >> "$WORK/rapid-$V.tsv"
{
  echo "## Rapid Fullscreen, one shortcut every ${PACE}s ($V)"
  echo
  echo "| shortcuts | captures started | saved | failed | of which filename conflicts | bundles on disk | export files | seconds |"
  echo "|---|---|---|---|---|---|---|---|"
  echo "| $N | $taken | $captured | $failed | $conflicts | $bundles | $exports | $elapsed |"
  echo
  grep -m3 "capture failed" "$APP_LOG" | cut -c1-220 | sed 's/^/    /'
} | tee -a "$WORK/rapid.md"
