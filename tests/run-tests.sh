#!/bin/bash
# @name: homm5-tests
# @description: Behavioural tests for the repository scripts, run against fixtures instead of a real game install: the flatten step must never write through a symlink, the launcher must refuse a hash mismatch, the app builder must produce a valid bundle, and the measurement and diagnostic runners must report what they saw. Usage: tests/run-tests.sh; prints one line per case and exits non-zero if any failed.
# @tags: homm5, tests, mutation, bash, mac

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
S="$(cd "$HERE/../scripts" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { printf 'PASS  %-44s %s\n' "$1" "${2:-}"; pass=$((pass+1)); }
bad() { printf 'FAIL  %-44s %s\n' "$1" "${2:-}"; fail=$((fail+1)); }
check() { if [ "$2" = "$3" ]; then ok "$1" "$2"; else bad "$1" "expected [$3] got [$2]"; fi; }

mk_install() {
  mkdir -p "$1/bin" "$1/data" "$1/profiles"
  printf 'PACKED-ORIGINAL' > "$1/bin/H5_Game.exe"
  printf 'dll' > "$1/bin/granny2.dll"
  printf 'map' > "$1/data/land1.pak"
}

I="$TMP/install"; mk_install "$I"
U="$TMP/unpacked/H5_Game.exe"; mkdir -p "$TMP/unpacked"; printf 'UNPACKED' > "$U"

INSTALL="$I" FLAT="$TMP/flat" EXE="$U" "$S/flatten-install.sh" >/dev/null 2>&1
check "T1 flatten exits 0" "$?" "0"
check "T1 install exe untouched" "$(cat "$I/bin/H5_Game.exe")" "PACKED-ORIGINAL"
check "T1 flat exe is the new file" "$(cat "$TMP/flat/H5_Game.exe")" "UNPACKED"
if [ -L "$TMP/flat/H5_Game.exe" ]; then bad "T1 flat exe is a regular file" "symlink"; else ok "T1 flat exe is a regular file"; fi
if [ -L "$TMP/flat/data" ]; then ok "T1 data folder is linked"; else bad "T1 data folder is linked" "not a link"; fi
INSTALL="$I" FLAT="$TMP/flat2" EXE="$TMP/nope.exe" "$S/flatten-install.sh" >/dev/null 2>&1
check "T2 flatten refuses a missing exe" "$?" "2"

REPO="$TMP/repo"; mkdir -p "$REPO/build/HommaRe.app/Contents/MacOS"
printf '[game]\nsha256 = "%s"\n' "$(shasum -a 256 "$U" | cut -d' ' -f1)" > "$REPO/game.toml"
printf '#!/bin/bash\nprintf "launched %s\\n" "$*"\n' > "$REPO/build/HommaRe.app/Contents/MacOS/HommaRe"
chmod +x "$REPO/build/HommaRe.app/Contents/MacOS/HommaRe"
out=$(REPO="$REPO" GAME="$U" "$S/run-homm5.sh" --demo 2>&1); rc=$?
check "T3 launcher runs on matching hash" "$rc" "0"
case "$out" in *launched*) ok "T3 launcher passed the game through";; *) bad "T3 launcher passed the game through" "$out";; esac
printf 'OTHER' > "$TMP/wrong.exe"
out=$(REPO="$REPO" GAME="$TMP/wrong.exe" "$S/run-homm5.sh" 2>&1); rc=$?
check "T4 launcher refuses a hash mismatch" "$rc" "3"
case "$out" in *"hash mismatch"*) ok "T4 mismatch message names the problem";; *) bad "T4 mismatch message" "$out";; esac
out=$(REPO="$REPO" GAME="$TMP/absent.exe" "$S/run-homm5.sh" 2>&1); rc=$?
check "T5 launcher refuses a missing game" "$rc" "2"

OUT="$TMP/app/HoMM V (Native).app"
OUT="$OUT" GAME="$U" ICON=/nonexistent "$S/make-app.sh" >/dev/null 2>&1
check "T6 app builder exits 0" "$?" "0"
[ -f "$OUT/Contents/Info.plist" ] && ok "T6 bundle has Info.plist" || bad "T6 bundle has Info.plist"
[ -x "$OUT/Contents/MacOS/launch" ] && ok "T6 launcher is executable" || bad "T6 launcher is executable"
plutil -lint "$OUT/Contents/Info.plist" >/dev/null 2>&1 && ok "T6 plist parses" || bad "T6 plist parses"
grep -q "HOMM5_GAME" "$OUT/Contents/MacOS/launch" && ok "T6 launcher honours HOMM5_GAME" || bad "T6 launcher honours HOMM5_GAME"

LOUD="$TMP/repo2"; mkdir -p "$LOUD/build/HommaRe.app/Contents/MacOS"
printf '#!/bin/bash\nfor i in 1 2 3 4 5; do echo "fps: new 120.0 display 120.0 frame 8.3 ms"; done\necho "paced at 120.00 Hz"\nsleep 5\n' > "$LOUD/build/HommaRe.app/Contents/MacOS/HommaRe"
chmod +x "$LOUD/build/HommaRe.app/Contents/MacOS/HommaRe"
out=$(REPO="$LOUD" GAME="$U" LOG="$TMP/fps.log" "$S/measure-homm5-fps.sh" 1 2>&1); rc=$?
check "T7 measurement exits 0 on samples" "$rc" "0"
case "$out" in *"samples=5"*) ok "T7 measurement counted the samples";; *) bad "T7 measurement counted the samples" "$out";; esac
case "$out" in *PASS*) ok "T7 measurement reports the pass";; *) bad "T7 measurement reports the pass" "$out";; esac
QUIET="$TMP/repo3"; mkdir -p "$QUIET/build/HommaRe.app/Contents/MacOS"
printf '#!/bin/bash\nsleep 5\n' > "$QUIET/build/HommaRe.app/Contents/MacOS/HommaRe"
chmod +x "$QUIET/build/HommaRe.app/Contents/MacOS/HommaRe"
out=$(REPO="$QUIET" GAME="$U" LOG="$TMP/fps2.log" "$S/measure-homm5-fps.sh" 1 2>&1); rc=$?
check "T8 measurement refuses empty output" "$rc" "3"

DG="$TMP/diagapp"; printf '#!/bin/bash\necho "paced at 120.00 Hz"\necho "missing sampler"\n' > "$DG"; chmod +x "$DG"
out=$(APP="$DG" EXE="$U" LOG="$TMP/diag.log" "$S/diag-homm5.sh" 2>&1); rc=$?
check "T9 diagnostics exits 0" "$rc" "0"
[ -s "$TMP/diag.log" ] && ok "T9 diagnostics wrote a log" || bad "T9 diagnostics wrote a log"

echo
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
