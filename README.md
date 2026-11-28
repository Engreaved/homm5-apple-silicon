# Heroes of Might & Magic V — native on Apple Silicon

Run HoMM5 (2006) on an M-series Mac as a **native arm64 binary**: no Wine, no CrossOver, no Rosetta,
no virtual machine. The game's own code is recompiled for arm64 and its Direct3D 9 drawing is done by
Metal, through [HommaRe](https://github.com/livmaster-dev/HommaRe-public).

Measured on a MacBook Pro 14" (M1 Pro, macOS 27.2), on mains power: **120 fps locked** in light scenes
on a 120 Hz display, 53–105 fps in heavy battles.

**No game code and no game data live in this repository.** It is a guide, seven scripts, one build
patch and the notes from making it work. Every step reads files you already own.

---

## Pick your route

| you own | your route | time |
|---|---|---|
**The GOG release** | use HommaRe's released app — nothing to build | 10 min |
**The Steam release** | you need a DRM-free executable of your own copy, then build the port | 30–60 min |
**Nothing yet** | buy the GOG release; it is the build upstream supports | — |

Everything below assumes an Apple Silicon Mac with macOS 14 or newer.

---

## Route A — you own the GOG release (no building)

1. Install HommaRe's released app from [its releases page](https://github.com/livmaster-dev/HommaRe-public/releases).
2. Point it at your GOG install when it asks for the game folder.
3. Play. If macOS blocks the app on first launch, right-click → **Open**.

That is the supported path upstream, and it needs nothing from this repository.

---

## Route B — you own the Steam release

The Steam build is wrapped in **SteamStub**: the code section is encrypted, so a recompiler cannot read
it and HommaRe will reject the file. You need a DRM-free executable of *your own* copy before anything
else works.

> An open-source tool called **[Steamless](https://github.com/atom0s/Steamless)** exists for exactly
> this: it removes Valve's wrapper from a file you own. Whether doing that is lawful depends on where
> you live — in some jurisdictions circumventing a technical protection measure is not permitted even
> for a copy you bought — and this repository neither walks you through it nor supplies the result.
> If you would rather not deal with it at all, Route A costs a few dollars and skips this section.

### 1. Prerequisites

```sh
xcode-select --install                       # Command Line Tools (no full Xcode needed)
brew install cmake ninja openjdk gh
```

You also need ~15 GB free and a copy of the game on Steam.

### 2. Fetch the Windows depots, which the Steam Mac client refuses to

The macOS Steam client cannot install a Windows-only title. Valve's headless client can:

```sh
mkdir -p ~/steamcmd && cd ~/steamcmd
curl -sqL "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_osx.tar.gz" | tar zxvf -

HOME=$HOME/.steamcmd-home ~/steamcmd/steamcmd.sh \
  +@sSteamCmdForcePlatformType windows \
  +force_install_dir "$HOME/Games/HoMM5" \
  +login YOUR_STEAM_LOGIN \
  +app_update 15170 validate +quit
```

Give SteamCMD its **own HOME** or it steals the Steam client's session and the client logs in and out
every ten seconds. You should end up with `~/Games/HoMM5/bin/H5_Game.exe` and `~/Games/HoMM5/data/`.

### 3. Get a DRM-free executable of that copy

Point Steamless at `~/Games/HoMM5/bin/H5_Game.exe` and keep the result somewhere else — do not
overwrite the file SteamCMD installed. You will have a file around **14.5 MB** whose code section is
readable; the packed one is ~185 KB larger and its `.text` section has entropy ≈ 8.00.

If you are unsure which you have:

```sh
python3 - <<'PY'
import math, sys
from collections import Counter
import pefile                      # pip3 install pefile
pe = pefile.PE(sys.argv[1] if len(sys.argv) > 1 else "H5_Game.exe", fast_load=True)
for s in pe.sections:
    d = s.get_data(); n = len(d) or 1; c = Counter(d)
    ent = -sum((v/n)*math.log2(v/n) for v in c.values())
    print(f"{s.Name.rstrip(bytes([0])).decode():8s} {len(d):>9d}  entropy {ent:.2f}")
PY
```

Entropy near 8.00 on `.text` means still wrapped; readable code sits well below that.

### 4. Get the kit and patch it for macOS

```sh
git clone --depth 1 https://github.com/livmaster-dev/HommaRe-public ~/src/HommaRe-public
cd ~/src/HommaRe-public
git apply /path/to/this/repo/patches/ghidra-macos.patch
```

The patch exists because Ghidra 12.1.3 ships decompiler binaries for Linux and Windows only, and a new
game has no pre-made analysis to reuse. Both edits are described in [GUIDE.md](GUIDE.md#4-build-hommare-against-your-executable).

### 5. Point the config at your executable

```sh
shasum -a 256 /path/to/your/unwrapped/H5_Game.exe
```

Put that hash in `game.toml` under `[game] sha256`. This is the gate that stops translated code from
running against a binary it was not built from.

### 6. Build

```sh
cd ~/src/HommaRe-public
EXE=/path/to/your/unwrapped/H5_Game.exe INSTALL=$HOME/Games/HoMM5 \
  /path/to/this/repo/scripts/build-homm5.sh
```

It flattens the install, runs Ghidra over the game and over `granny2.dll`, translates ~50,700
functions to C, and compiles the arm64 host. Roughly 30–60 minutes on an M1 Pro.

### 7. Run

```sh
/path/to/this/repo/scripts/run-homm5.sh
```

The launcher checks your executable against the hash from step 5 before the window opens, and warns
when Low Power Mode or battery power will cap the frame rate.

### 8. Make it an app (and a Steam shortcut, if you want)

```sh
/path/to/this/repo/scripts/make-app.sh      # → ~/Applications/HoMM V (Native).app
```

Then in Steam: **Games → Add a Non-Steam Game → Browse** → pick that app. You get a library tile and
the overlay; you do not get achievements or cloud saves, because Steam does not consider it a Steam app.

### 9. Tune it

Settings live in `build/recomp/profile/mod-settings.json`; the port rewrites them on exit, so quit first.

| key | value | meaning |
|---|---|---|
`host.display/frame_limit` | `3` | index into `{0 = game default, 40, 60, 120}` |
`host.display/energy_saver` | `2` | 0 auto, 1 always, 2 never |
`host.display/idle_frames` | `0` | frames before the host idles |
`host.display/render_quality` | `0` | 0–4, where **4 is half resolution** |

**Low Power Mode beats every setting**: on battery with LPM on the port paces itself at 30–40 fps.
Plug in before you judge anything.

---

## When something goes wrong

| symptom | cause and fix |
|---|---|
Steam client logs in and out every 10 s | SteamCMD shared the client's Steam directory — give it its own `HOME` (step 2) |
`This is not the supported version` | the executable's SHA-256 is not the one in `game.toml` (step 5) |
`has SHA-256 40c15… expected e5a39…` | you launched a symlink to a different build; pass the file you hashed |
Ghidra exports only a handful of functions | the executable is still wrapped (step 3) |
`ERROR os/mac_arm_64/decompile does not exist` | Ghidra has no macOS decompiler; apply the patch (step 4) |
build fails on `SwiftUIMacros` | Command Line Tools only; configure with `-DRECOMP_NATIVE_LAUNCHER=OFF` (the script does) |
`Cannot read auxiliary module granny2.dll` | the aux module needs its own Ghidra run (the script does it) |
fps stuck at 40 or 30 | Low Power Mode and/or battery — check `pmset -g \| grep lowpowermode` |
fps reads 0.0 | the window is covered or the scene is static; bring it forward |
`pipeline archive not saved` | known upstream issue, harmless to frame rate ([#72](https://github.com/livmaster-dev/HommaRe-public/issues/72)) |

Full detail, including what each step does and why: **[GUIDE.md](GUIDE.md)**.

---

## What is verified, and what is not

Verified on the machine above, on mains power:

- 120 fps locked in light scenes on a 120 Hz panel (`fps: new 120.0 display 120.0 frame 8.3 ms`).
- Heavy scenes 53–105 fps; the frame rate tracks draw submission (124 draws → 120 fps, 819 → 85, 1393 → 59).
- The Steam data is byte-identical to the GOG manifest except the four binaries, so the port runs on
  the same assets it was developed against.
- The repository scripts pass 22 behavioural checks, and a mutation campaign confirms which of them
  catch a deliberate break: see [MUTATION-RESULTS.md](MUTATION-RESULTS.md).

Not fixed, and not claimed:

- **A blank white box appears on every pickup.** It is the flyby message panel; its 2x2 black tiled
  background renders white. Diagnosis is in progress, not solved.
- Heavy battles do not hold 120 fps.
- Only the base game is covered — the expansions are separate executables.

---

## Repository map

```
GUIDE.md                        the full walkthrough with the reasoning behind each step
scripts/build-homm5.sh          analysis → translation → arm64 compile (symlink-safe)
scripts/run-homm5.sh            launch, with the hash gate checked first
scripts/measure-homm5-fps.sh    the port's own frame-rate report and the cap it ran under
scripts/diag-homm5.sh           launch with renderer diagnostics for bug hunting
scripts/make-app.sh             wrap the build in a double-clickable .app
scripts/flatten-install.sh      build the flat folder the port expects, without touching your install
tests/run-tests.sh              22 behavioural checks for the scripts, fixtures only
tests/mutate.sh                 the mutation campaign behind MUTATION-RESULTS.md
patches/ghidra-macos.patch      the two edits Ghidra 12.1.3 on macOS forces
notes/experience-homm5.md       what broke, what the symptom looked like, what fixed it
```

## Licence

The scripts, tests and this guide are MIT. `patches/` applies to MIT-licensed kit code and is offered
under the same terms. HommaRe is MIT. Heroes of Might & Magic V is Ubisoft's; this repository claims no
rights over it and distributes none of it.
