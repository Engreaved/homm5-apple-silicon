#!/bin/bash
# @name: homm5-mutate
# @description: Mutation campaign for this repository: for each named mutation it copies the tree, applies the change, proves the file actually differs (a no-op mutant would look like a survivor), runs tests/run-tests.sh and prints whether the suite caught it. Usage: tests/mutate.sh; prints one line per mutation plus the failing assertions.
# @tags: homm5, mutation-testing, tests, bash

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$(cd "$HERE/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

apply() { # $1 file, $2 mode
  python3 - "$1" "$2" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); mode = sys.argv[2]; s = p.read_text()
if mode == "no-both-guards":
    s = s.replace("    H5_Game.exe) continue ;;\n", "").replace('rm -f "$FLAT/H5_Game.exe"\n', "")
elif mode == "no-continue":
    s = s.replace("    H5_Game.exe) continue ;;\n", "")
elif mode == "no-rm":
    s = s.replace('rm -f "$FLAT/H5_Game.exe"\n', "")
elif mode == "no-post-verify":
    i = s.find('[ -f "$FLAT/H5_Game.exe" ]'); s = s[:i] if i > 0 else s
elif mode == "mismatch-exits-0":
    s = s.replace('  exit 3\nfi', '  exit 0\nfi', 1)
elif mode == "invert-hash":
    s = s.replace('"$expected" != "$actual"', '"$expected" = "$actual"')
elif mode == "no-chmod":
    s = s.replace('chmod +x "$OUT/Contents/MacOS/launch"\n', "")
elif mode == "break-fps-regex":
    s = s.replace('grep -oE "new [0-9.]+ display [0-9.]+"', 'grep -oE "NEW [0-9.]+ DISPLAY [0-9.]+"')
p.write_text(s)
PY
}

run() { # $1 label, $2 file, $3 mode
  local work="$TMP/w"; rm -rf "$work"; cp -R "$SRC" "$work"
  apply "$work/$2" "$3"
  if diff -q "$SRC/$2" "$work/$2" >/dev/null; then
    printf '%-24s %-28s %s\n' "$1" "$2" "MUTATION DID NOT APPLY"
    return
  fi
  local out; out=$(bash "$work/tests/run-tests.sh" 2>&1); local rc=$?
  printf '%-24s %-28s %s\n' "$1" "$2" "$([ $rc -ne 0 ] && echo 'caught' || echo 'survived')"
  printf '%s\n' "$out" | grep '^FAIL' | head -3 | sed 's/^/    /'
}

printf '%-24s %-28s %s\n' "mutation" "file" "suite"
echo "-------------------------------------------------------------------------"
run "both symlink guards"   scripts/flatten-install.sh   no-both-guards
run "symlink guard only"    scripts/flatten-install.sh   no-continue
run "rm before copy only"   scripts/flatten-install.sh   no-rm
run "post-copy verify"      scripts/flatten-install.sh   no-post-verify
run "mismatch exits 0"      scripts/run-homm5.sh         mismatch-exits-0
run "inverted hash test"    scripts/run-homm5.sh         invert-hash
run "no chmod on launch"    scripts/make-app.sh          no-chmod
run "fps regex broken"      scripts/measure-homm5-fps.sh break-fps-regex
