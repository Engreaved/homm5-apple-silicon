# Heroes of Might & Magic V on Apple Silicon, if you bought it on Steam

How we got Heroes V (2006) running **natively** on an Apple Silicon Mac — arm64, Metal, no Wine, no
CrossOver, no Rosetta — from files we bought on Steam, using
[HommaRe](https://github.com/livmaster-dev/HommaRe-public), a static recompilation of the game.

One working install: MacBook Pro 14" (M1 Pro), macOS 27.2, 2026-11-28.

> **Just want it running?** [README.md](README.md) has the short numbered path for each route — GOG,
> Steam, or a build you already have. This document is the long form: what each step does, why the
> traps exist, and what the evidence says.

---

## 0. Read this before you start

- **HommaRe is an unofficial fan project.** It ships no game files, asks you to own the game, and its
  supported input is the **GOG release**, matched by the executable's SHA-256.
- **The supported, simplest and cheapest route is to own the GOG release.** It is DRM-free by design,
  it is the build the project is pinned to, and it is frequently on sale for a few dollars. If you have
  no reason to insist on Steam, buy it there and use HommaRe's ready-made app — everything below is
  unnecessary.
- **This guide is for people who already paid on Steam** and want to use what they own. It documents
  what we did with our own copy. It distributes nothing: no game files, no keys, no patched binaries.
- **What the Steam route needs from you:** a DRM-free executable of *your own copy*, obtained however
  you lawfully can. If you don't have one, stop at §2 and take the GOG route — the rest of this guide
  cannot proceed without it, and it does not supply one.
- **The Steam build is wrapped in Valve's SteamStub DRM**, which encrypts the code section (§2). What
  you do about that on your own copy is your decision and your legal responsibility — in some
  jurisdictions removing such a wrapper is not permitted, and nothing here asks you to. This guide does
  not name or link any tool for it, and does not walk through it: it explains the situation so you can
  make your own informed choice.
- Nothing here is affiliated with or endorsed by Ubisoft, Nival, GOG or Valve.

---

## 1. Get the Windows files, which the Steam Mac client refuses to download

The macOS Steam client cannot install a Windows-only title: the app's manifest says
`oslist "windows"` and there is no macOS depot, so the grey "not compatible" button is not a setting.
**SteamCMD**, Valve's own headless client, can fetch your Windows depots on any OS.

```sh
mkdir -p ~/steamcmd && cd ~/steamcmd
curl -sqL "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_osx.tar.gz" | tar zxvf -
```

Then give SteamCMD **its own home directory**:

```sh
HOME=$HOME/.steamcmd-home ~/steamcmd/steamcmd.sh \
  +@sSteamCmdForcePlatformType windows \
  +force_install_dir "$HOME/Games/HoMM5" \
  +login YOUR_STEAM_LOGIN \
  +app_update 15170 validate +quit
```

Why: on macOS SteamCMD and the Steam client share `~/Library/Application Support/Steam`, so SteamCMD
logs in with your client's cached token and Steam evicts one of the two — the symptom is the client
logging on and off every ten seconds with a "Refresh sign-in" window. With its own HOME, SteamCMD is a
separate device: one Steam Guard code by email, then never again.

Order matters (platform override before `+login`, `force_install_dir` before `+app_update`). A fresh
SteamCMD may abort once (`Abort trap: 6`) while self-updating — rerun it. You should end with
`~/Games/HoMM5/bin/H5_Game.exe` and `~/Games/HoMM5/data/`.

---

## 2. What HommaRe actually needs from you

HommaRe does not run your `.exe`. It is a **static recompilation**: someone already translated the
game's x86 code into C and compiled it for arm64, with Direct3D 9 drawn by Metal. The executable is
used for exactly two things: **identification** (a SHA-256 match so the translated code cannot run
against a version it was not built from) and, if you build the port yourself, analysis.

That is why upstream supports one specific binary — GOG's `bin/H5_Game.exe`. Your Steam copy can
satisfy the rest of the requirements perfectly (its data files are largely the same release), but that
one file is the gate.

### Why Steam's file is different

Steam ships the game inside **SteamStub**, which encrypts the code section and appends a `.bind`
section. You can see that without touching anything — it is just reading the file you own:

```sh
python3 - <<'PY'
import pefile, math
from collections import Counter
pe = pefile.PE("$HOME/Games/HoMM5/bin/H5_Game.exe", fast_load=True)
for s in pe.sections:
    d = s.get_data(); c = Counter(d); n = len(d)
    ent = -sum((v/n)*math.log2(v/n) for v in c.values()) if d else 0
    print(f"{s.Name.rstrip(bytes([0])).decode():8s} {len(d):>9d} bytes  entropy {ent:.2f}")
PY
```

Ours read `.text` at **entropy 8.00** over 12,031,488 bytes with a `.bind` section — encrypted, not
code. Ghidra finds ~17 functions instead of ~50,700 for that reason, and HommaRe answers
*"This is not the supported version"*. (Install `pefile` with `pip3 install pefile`.)

### Your two lawful options

1. **Own the GOG release** — supported, documented, done in twenty minutes. Recommended.
2. **Use a DRM-free executable of your own copy, obtained lawfully where you live, and build HommaRe
   against it** (this is the road we took; §4–§6 are that build). You may find open-source projects that
   remove Valve's SteamStub wrapper from files you own; this guide neither names nor links one, because
   pointing at a circumvention tool reads as an endorsement we are not in a position to give. That
   decision — and its legality where you live — is yours, and the authors of HommaRe have deliberately
   kept their project clear of it.

If you go route 1, stop here and use HommaRe's released app. If you go route 2, continue.

---

## 3. Why your Steam data still helps

HommaRe ships GOG's file manifests; comparing them to a Steam install shows how much is the same
release. This reads only your own files:

```sh
python3 - <<'PY'
import json, hashlib, pathlib
m = json.load(open("launcher-manifests/gog-1207661143-en.json"))   # inside a HommaRe clone
root = pathlib.Path.home()/"Games/HoMM5"
match = differ = missing = 0
for e in m["files"]:
    p = root/e["path"]
    if not p.is_file(): missing += 1; continue
    h = hashlib.sha256(p.read_bytes()).hexdigest()
    match += (h == e["sha256"]); differ += (h != e["sha256"])
print(f"match={match} differ={differ} missing={missing}")
PY
```

Ours: **300 of 394 identical**, 4 differing (the two executables and two DLLs), 90 missing (GOG
metadata and the expansions). The data is the same release; only the wrapped executable is not.

---

## 4. Build HommaRe against your executable

The released app accepts only GOG's exact binaries, so if you are running a different executable you
build the port yourself. The kit is MIT.

```sh
git clone --depth 1 https://github.com/livmaster-dev/HommaRe-public ~/src/HommaRe-public
cd ~/src/HommaRe-public
```

**4a. Point the config at your file.** Replace the `sha256` under `[game]` in `game.toml` with the
hash of the executable you are building against:

```sh
shasum -a 256 /path/to/your/H5_Game.exe
```

**4b. Install the tools.**

```sh
brew install cmake ninja openjdk
export JAVA_HOME=$(/usr/libexec/java_home -v 21 2>/dev/null || echo /opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home)
mkdir -p ~/src/tools && cd ~/src/tools
curl -sL -o ghidra_12.1.3.zip https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.1.3_build/ghidra_12.1.3_PUBLIC_20260817.zip
unzip -q ghidra_12.1.3.zip
cd ~/src/HommaRe-public && python3 -m venv .venv && .venv/bin/pip install capstone pefile numpy Pillow
```

**4c. Two edits macOS forces** (Command Line Tools only, no Xcode):

- `kit/tools/setup.py`: delete `"-noanalysis",` from the `analyzeHeadless` arguments — your build has
  no pre-made annotations, so Ghidra must do the analysis.
- `kit/tools/ExportProgram.java`: Ghidra 12.1.3 ships decompiler natives only for Linux and Windows, so
  remove the `DecompInterface` block and the two places that use `result`; keep writing the `.asm`
  files. The translator reads only the assembly.

**4d. Analyse both binaries.** The game exe is analysed by setup; `granny2.dll` is a second, separate
Ghidra run (`game.toml` names it as an aux module):

```sh
# flatten the install so the exe sits beside data/ and splash.bmp
G="$HOME/Games/HoMM5"; F="$HOME/src/homm5-flat"
mkdir -p "$F"
# Skip the executable: linking it here and then copying over it would write through the
# symlink and replace the file in your Steam install.
for f in "$G"/bin/*; do case "$(basename "$f")" in H5_Game.exe) continue;; esac; ln -sf "$f" "$F"/; done
for d in data datals music video profiles hwcursors DuelPresets Editor _CommonRedist; do ln -sfn "$G/$d" "$F/$d"; done
ln -sf "$G/splash.bmp" "$F/splash.bmp"
cp /path/to/your/H5_Game.exe "$F/H5_Game.exe"   # the export dir is named after this file

.venv/bin/python tools/setup.py --game-dir "$PWD" --install "$F" \
  --ghidra-home ~/src/tools/ghidra_12.1.3_PUBLIC --java-home "$JAVA_HOME"

mkdir -p analysis/ghidra-granny2
~/src/tools/ghidra_12.1.3_PUBLIC/support/analyzeHeadless "$PWD/analysis/ghidra-granny2" HommaReGR2 \
  -import "$F/granny2.dll" -deleteProject -scriptPath "$PWD/kit/tools" \
  -postScript ExportProgram.java "$PWD/analysis/decompiled"
```

If setup reports "Ghidra did not export a function index" while the export clearly ran, it wrote to
`analysis/decompiled/<imported file name>/` — rename that directory to `H5_Game.exe`.

**4e. Translate and compile.**

```sh
.venv/bin/python tools/build.py --game-dir "$PWD" --regenerate --target app --jobs 8
```

Command Line Tools cannot compile the SwiftUI launcher (`SwiftUIMacros … not found`). Build the host
alone:

```sh
cd build/cmake/macos
cmake -DRECOMP_NATIVE_LAUNCHER=OFF . && ninja -j 8 recomp_app
```

~10 minutes to translate 50,700 functions, ~10 more to compile, on an M1 Pro.

---

## 5. Run it

```sh
~/src/HommaRe-public/build/HommaRe.app/Contents/MacOS/HommaRe --exe ~/src/homm5-flat/H5_Game.exe
```

The app is ad-hoc signed; if macOS objects, right-click → Open once.

The `--exe` you pass must be **the same file you hashed in §4a**. A symlink left pointing at another
build — the packed Steam executable, say — fails the hash gate with a message like
`has SHA-256 40c15… expected e5a39…`. That is the check working, not a bug.

---

## 6. Getting 120 fps

Settings live in `build/recomp/profile/mod-settings.json`; the port reads them at start and rewrites
them on exit, so **quit before editing**.

```json
{
 "host.display/frame_limit": 3,
 "host.display/energy_saver": 2,
 "host.display/idle_frames": 0,
 "host.display/render_quality": 0
}
```

- `frame_limit` is an **index**: `{0 = the game's own, 40, 60, 120}`. 3 = 120.
- `energy_saver`: 0 auto, 1 always, 2 never.
- `render_quality`: 0–4, where **4 is half resolution**; 0/1 raise the 3D. If you are CPU-bound it
  costs almost nothing.
- **Low Power Mode wins over everything**: on battery with LPM on, the host paces itself at 30–40 fps
  (measured 30 on a 120 Hz panel, on battery, LPM on). Check `pmset -g | grep lowpowermode` and plug
  in before measuring anything.
- A window macOS considers **covered is capped to 10 fps** — a 0.0 reading means "not visible",
  not "stalled".

Verify with the port's own report:

```sh
RECOMP_FPS_LOG=1 ~/src/HommaRe-public/build/HommaRe.app/Contents/MacOS/HommaRe --exe ~/src/homm5-flat/H5_Game.exe
```

Measured here on a 120 Hz panel: `fps: new 120.0 display 120.0 frame 8.3 ms p95 8.3 ms gpu 1.9 ms`.

---

## 7. When something goes wrong

| symptom | cause and fix |
|---|---|
| Steam client logs in and out every 10 s | SteamCMD shared the client's Steam dir; give it its own HOME (§1) |
| `This is not the supported version` | the executable's SHA-256 is not one the app knows (§2) |
| Ghidra exports a handful of functions | the executable is still wrapped (§2) |
| "Ghidra did not export a function index" | export dir named after the imported file; rename it |
| `ERROR os/mac_arm_64/decompile does not exist` | no macOS decompiler in that Ghidra; skip it in the export script |
| build dies on `SwiftUIMacros` | Command Line Tools only; configure with `-DRECOMP_NATIVE_LAUNCHER=OFF` |
| `Cannot read auxiliary module granny2.dll` | analyse granny2.dll separately (§4d) |
| fps stuck at 40 | Low Power Mode, or `frame_limit` re-seeded to the default |
| fps reads 0.0 | the window is covered or the screen is static; bring it forward |
| "pipeline archive not saved … missing 'vertex' stage" | known upstream issue, harmless to frame rate ([#72](https://github.com/livmaster-dev/HommaRe-public/issues/72)) |

---

## 8. What still does not work (2026-11-28)

- **A blank white box on every pickup.** The dialog paints without content; every pickup shares that
  code path. Not fixed. Reproduce with `RECOMP_D3D9_MISSING_TRACE=1`: the renderer prints one line per
  shader and stage when a sampler the dialog needs is never bound.
- **Heavy scenes run at 53–105 fps, not 120.** fps tracks draw submission, not GPU: 124 draws → 120 fps,
  469 → 120, 819 → 85, 1393 → 59 (GPU idle 10 of 17 ms in the worst case). Getting a full battle to 120
  is per-draw cost in the kit, not a setting.
- **No step debugger** until `sudo DevToolsSecurity -enable`. Work without it:
  `RECOMP_DISCOVERY=<file>` records calls the translation does not carry, and
  `tools/build.py --discovered <file>` folds them back in.
- The expansions (Hammers of Fate, Tribes of the East) are separate binaries; this covers the base game.

---

## Credits

The hard part is [HommaRe](https://github.com/livmaster-dev/HommaRe-public) by livmaster-dev: a static
recompilation that turns the game's x86 into C and compiles it for arm64, with Direct3D 9 drawn by
Metal. This guide only connects the pieces for people who bought the game on Steam.
