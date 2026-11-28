#!/bin/bash
# @name: homm5-run
# @description: Launch the built port against your own install and refuse to be surprised: it checks the executable against the hash the build expects, warns when Low Power Mode or battery power caps the frame rate, and passes through any extra arguments (e.g. RECOMP_FPS_LOG via the environment).
# @tags: homm5, run, launch, mac, applesilicon

set -uo pipefail
REPO="${REPO:-$HOME/src/HommaRe-public}"
APP="${APP:-$REPO/build/HommaRe.app/Contents/MacOS/HommaRe}"
GAME="${GAME:-$HOME/src/homm5-flat/H5_Game.exe}"

[ -x "$APP" ] || { echo "no app at $APP (build it first)"; exit 2; }
[ -f "$GAME" ] || { echo "no game executable at $GAME"; exit 2; }

expected=$(awk -F'"' '/^sha256/{print $2}' "$REPO/game.toml" 2>/dev/null)
actual=$(shasum -a 256 "$GAME" | cut -d' ' -f1)
if [ -n "$expected" ] && [ "$expected" != "$actual" ]; then
  echo "hash mismatch: the build expects $expected, this file is $actual"
  echo "use the exact executable you hashed into game.toml; a symlink to another build fails here"
  exit 3
fi

pmset -g | grep -q "lowpowermode *1" && echo "warning: Low Power Mode is on; the port paces itself at 30-40 fps"
case "$(pmset -g batt | head -1)" in *"Battery Power"*) echo "warning: on battery; plug in before judging frame rate";; esac

exec "$APP" --exe "$GAME" "$@"
