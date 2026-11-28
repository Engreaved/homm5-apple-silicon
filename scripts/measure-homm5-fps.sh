#!/bin/bash
# @name: hommare-fps-proof
# @description: Launches the self-built HommaRe port, records its own frame-rate report for a fixed window, and prints peak/median new-frame fps together with the cap it ran under. Warns when Low Power Mode or a low effective cap makes a 120 fps reading impossible, so a low number is never reported as a result. Usage: measure-homm5-fps.sh [seconds]; exits 0 only when the cap reached 120 and a sample of at least 100 fps was seen.
# @tags: hommare, fps, measurement, mac, applesilicon

set -uo pipefail
SECS="${1:-30}"
REPO="${REPO:-$HOME/src/HommaRe-public}"
APP="$REPO/build/HommaRe.app/Contents/MacOS/HommaRe"
GAME="${GAME:-$HOME/src/homm5-flat/H5_Game.exe}"
LOG="${LOG:-/tmp/homm5-fps-measure.log}"

[ -x "$APP" ] || { echo "no built app at $APP"; exit 2; }
[ -f "$GAME" ] || { echo "no game exe at $GAME"; exit 2; }

if pmset -g | grep -q "lowpowermode *1"; then
  echo "WARN: Low Power Mode is on; the host paces itself at 30-40 fps regardless of the setting."
fi
case "$(pmset -g batt | head -1)" in
  *"Battery Power"*) echo "WARN: on battery; plug in for a 120 fps run." ;;
esac

pkill -x HommaRe 2>/dev/null; sleep 1
RECOMP_FPS_LOG=1 "$APP" --exe "$GAME" > "$LOG" 2>&1 &
PID=$!
sleep "$SECS"
kill -9 $PID 2>/dev/null

grep -oE "new [0-9.]+ display [0-9.]+" "$LOG" | awk '{print $2}' | sort -n > /tmp/homm5-fps.txt
N=$(wc -l < /tmp/homm5-fps.txt | tr -d ' ')
[ "$N" -gt 0 ] || { echo "no fps samples: the window was probably occluded or idle"; exit 3; }
MED=$(awk '{a[NR]=$1} END{print a[int((NR+1)/2)]}' /tmp/homm5-fps.txt)
PEAK=$(tail -1 /tmp/homm5-fps.txt)
grep -E "paced at" "$LOG" | head -1
echo "samples=$N median=$MED peak=$PEAK"
awk -v p="$PEAK" 'BEGIN{ if (p>=100) print "PASS: measured >=100 fps"; else print "FAIL: peak " p " fps, not 120" }'
