#!/bin/bash
# @name: homm5-flatten
# @description: Build the flat folder Ghidra and the port expect from an installed game: symlink every data folder and support file, and place the executable as a real copy. Never copies through a symlink, so the file inside the game install is never replaced. Usage: INSTALL=… FLAT=… EXE=… flatten-install.sh; exits non-zero when the install or the executable is missing.
# @tags: homm5, flatten, install, ghidra, mac

set -uo pipefail
INSTALL="${INSTALL:-$HOME/Games/HoMM5}"
FLAT="${FLAT:-$HOME/src/homm5-flat}"
EXE="${EXE:-}"

[ -d "$INSTALL" ] || { echo "no game install at $INSTALL"; exit 2; }
[ -n "$EXE" ] || { echo "set EXE=/path/to/your/H5_Game.exe"; exit 2; }
[ -f "$EXE" ] || { echo "no executable at $EXE"; exit 2; }

mkdir -p "$FLAT"

# Everything in bin/ except the executable itself: linking the executable here and then
# copying over it would write through the symlink and replace the file in the install.
for f in "$INSTALL"/bin/*; do
  [ -e "$f" ] || continue
  case "$(basename "$f")" in
    H5_Game.exe) continue ;;
  esac
  ln -sfn "$f" "$FLAT/$(basename "$f")"
done

for d in data datals music video profiles hwcursors DuelPresets Editor _CommonRedist; do
  [ -d "$INSTALL/$d" ] && ln -sfn "$INSTALL/$d" "$FLAT/$d"
done
[ -f "$INSTALL/splash.bmp" ] && ln -sfn "$INSTALL/splash.bmp" "$FLAT/splash.bmp"

rm -f "$FLAT/H5_Game.exe"
cp "$EXE" "$FLAT/H5_Game.exe"

[ -f "$FLAT/H5_Game.exe" ] && [ ! -L "$FLAT/H5_Game.exe" ] || { echo "flatten failed: $FLAT/H5_Game.exe is not a regular file"; exit 3; }
same=$(shasum -a 256 "$EXE" | cut -d' ' -f1)
flat=$(shasum -a 256 "$FLAT/H5_Game.exe" | cut -d' ' -f1)
[ "$same" = "$flat" ] || { echo "flatten failed: copied executable does not match the source"; exit 3; }

echo "flattened: $FLAT  (executable copied from $EXE)"
