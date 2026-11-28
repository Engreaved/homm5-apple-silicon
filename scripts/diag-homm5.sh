#!/bin/bash
# @name: diag-homm5
# @description: Launch the HoMM5 port with the renderer's own diagnostics on and capture everything to one log: missing-sampler/shader notices, live resource stats and the frame-rate report. Play until the bug appears, then quit through the game menu so the log flushes. Reads are the user's own licensed install.
# @tags: homm5, port, diagnostics, d3d9, metal, mac

set -uo pipefail
APP="${APP:-$HOME/src/HommaRe-public/build/HommaRe.app/Contents/MacOS/HommaRe}"
EXE="${EXE:-$HOME/src/homm5-flat/H5_Game.exe}"
LOG="${LOG:-/tmp/homm5-diag-$(date +%H%M%S).log}"

[ -x "$APP" ] || { echo "no app at $APP"; exit 2; }
[ -f "$EXE" ] || { echo "no game exe at $EXE (set EXE=…)"; exit 2; }

echo "logging to $LOG"
echo "play until the problem shows, then quit from the game menu (not cmd-Q)"

RECOMP_D3D9_MISSING_TRACE=1 RECOMP_D3D9_STATS=1 RECOMP_FPS_LOG=1 RECOMP_ENERGY=off \
  "$APP" --exe "$EXE" 2>&1 | tee "$LOG"

echo
echo "== summary"
grep -a "paced at" "$LOG" | head -1
grep -ac "missing" "$LOG" | sed 's/^/missing-sampler/shader notices: /'
echo "send: $LOG"
