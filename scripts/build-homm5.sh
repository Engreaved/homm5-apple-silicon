#!/bin/bash
# @name: homm5-build
# @description: Build the native HoMM5 port from a HommaRe clone and your own installed copy: link the install into a flat folder for Ghidra, run the analysis and listing export for the game and granny2, translate to C and compile the arm64 host without the SwiftUI launcher. Refuses to copy an executable through a symlink, which would overwrite the file in your game install.
# @tags: homm5, build, ghidra, static-recompiler, mac, applesilicon

set -uo pipefail
REPO="${REPO:-$HOME/src/HommaRe-public}"
INSTALL="${INSTALL:-$HOME/Games/HoMM5}"
FLAT="${FLAT:-$HOME/src/homm5-flat}"
EXE="${EXE:-}"                     # path to the DRM-free H5_Game.exe you are building against
GHIDRA="${GHIDRA_HOME:-$HOME/src/tools/ghidra_12.1.3_PUBLIC}"
JOBS="${JOBS:-8}"

[ -d "$REPO/kit" ] || { echo "no HommaRe clone at $REPO"; exit 2; }
[ -d "$INSTALL" ] || { echo "no game install at $INSTALL"; exit 2; }
[ -f "$EXE" ] || { echo "set EXE=/path/to/your/H5_Game.exe (the file you hashed into game.toml)"; exit 2; }

cd "$REPO" || exit 1
export JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home 2>/dev/null || echo /opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home)}"
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "no Ghidra at $GHIDRA (set GHIDRA_HOME)"; exit 2; }
[ -x .venv/bin/python ] || { python3 -m venv .venv && .venv/bin/pip -q install capstone pefile numpy Pillow; }

echo "== flatten: link everything except the executable"
mkdir -p "$FLAT"
for f in "$INSTALL"/bin/*; do
  case "$(basename "$f")" in H5_Game.exe) continue;; esac
  ln -sf "$f" "$FLAT"/
done
for d in data datals music video profiles hwcursors DuelPresets Editor _CommonRedist; do
  [ -e "$INSTALL/$d" ] && ln -sfn "$INSTALL/$d" "$FLAT/$d"
done
[ -e "$INSTALL/splash.bmp" ] && ln -sf "$INSTALL/splash.bmp" "$FLAT/splash.bmp"
rm -f "$FLAT/H5_Game.exe"     # never copy through a link into the user's install
cp "$EXE" "$FLAT/H5_Game.exe"

echo "== ghidra: game executable"
.venv/bin/python tools/setup.py --game-dir "$PWD" --install "$FLAT" \
  --ghidra-home "$GHIDRA" --java-home "$JAVA_HOME" || exit 1

echo "== ghidra: granny2.dll (aux module)"
mkdir -p analysis/ghidra-granny2
"$GHIDRA/support/analyzeHeadless" "$PWD/analysis/ghidra-granny2" HommaReGR2 \
  -import "$FLAT/granny2.dll" -deleteProject -scriptPath "$PWD/kit/tools" \
  -postScript ExportProgram.java "$PWD/analysis/decompiled" || exit 1

echo "== translate"
.venv/bin/python tools/build.py --game-dir "$PWD" --regenerate --target app --jobs "$JOBS" || true

echo "== compile (no SwiftUI launcher: Command Line Tools only)"
cd build/cmake/macos 2>/dev/null || { echo "no build/cmake/macos yet"; exit 1; }
cmake -DRECOMP_NATIVE_LAUNCHER=OFF . >/dev/null && ninja -j "$JOBS" recomp_app || exit 1

echo
echo "app: $REPO/build/HommaRe.app"
echo "next: scripts/run-homm5.sh"
