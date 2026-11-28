---
id: 2026-11-28-native-macos-game-ports
links:
  - to: 2026-11-28-verification-checks-that-bite
    rel: related
    note: both depend on a check that can fail
promoted_to: null
title: Two working routes to a native Apple Silicon game on Metal, and the traps that eat the day
domain: macos-metal
triggers: [port game to apple silicon, game on metal, rosetta replacement, 120 fps on mac, steam windows game on mac, static recompilation, hommare, electron game mac, steamcmd windows depot, steam DRM unwrap]
outcome: success
confidence: verified
applies_to: [macOS 27 arm64, MacBookPro18,1 M1 Pro, Ghidra 12.1.3, HommaRe v0.1-playable-457, Electron runtime swap]
date: 2026-11-28
review_after: 2027-05-28
supersedes: null
---

## Context

Two games had to run **natively** on an M1 Pro Mac at up to 120 fps, with no Wine, no CrossOver and
no Rosetta: *The Curious Expedition* (2018 Intel-only Electron) and *Heroes of Might and Magic V*
(2006 Win32, D3D9, bought on Steam). Two different routes worked. Neither is the route a tutorial
suggests, and the failures below cost most of the time.

## What worked

### Route A — runtime swap (Electron games)

The game ships an Intel Chromium; replace the runtime, keep the game.

- Install a modern native Electron, point the app bundle at it, leave the game files untouched
  (same saves, same Steam ownership).
- Write the result to `~/Applications` — no admin password.
- Repoint Steam's launcher at the new app so Steam still owns the launch
  (`./install.sh --no-steam` opts out).
- Gatekeeper: a downloaded `Install.command` is quarantined and double-click does nothing.
  `bash /path/to/Install.command` from Terminal is not gated and just works.
- Result on this machine: 640×360 stretched → 1920×1080, ~60 fps → up to the 120 Hz refresh.
  Source: `curious-expedition-metal/` (README, KNOWN-ISSUES, install.sh).

### Route B — static recompilation (native Win32 games)

For a Win32 binary the whole engine must be re-authored as arm64: that is what a static recompiler
does, ahead of time.

1. **Get the Windows build of your own copy.** The Steam macOS client cannot install a Windows-only
   app: appinfo says `oslist "windows"` and there is no macOS depot. SteamCMD can:
   ```sh
   ./steamcmd.sh +@sSteamCmdForcePlatformType windows \
     +force_install_dir "$HOME/Games/HoMM5" +login USER +app_update 15170 validate +quit
   ```
   (`steamcmd_osx.tar.gz` from Valve; the first launch self-updates and may abort once — rerun.)
2. **Is the executable actually code?** Check entropy before believing any tool:
   ```sh
   .venv/bin/python -c "import pefile,math;from collections import Counter;...sections..."
   ```
   HoMM5's Steam `.text`: **entropy 8.00, 12 MB**, plus a `.bind` section of 186,320 B and an entry
   stub `call $+5; pushad; ... call 0x1383390` = SteamStub v3.1. A static recompiler finds 17
   functions instead of 70,000. The whole run is wasted if this is skipped.
3. **Unwrap the DRM (your own copy) or buy the DRM-free build.** Steamless CLI under Mono:
   `mono Steamless.CLI.exe H5_Game.exe` → `H5_Game.exe.unpacked.exe`, 14,574,776 B, entry
   `0x009fd7c3`. The size difference against the GOG build is exactly the `.bind` section.
   Copy plugin DLLs beside the CLI or Mono cannot load `Steamless.API`.
4. **Reconcile against the publisher's own manifest, not a guess.** HommaRe ships GOG manifests;
   comparing our Steam install to `launcher-manifests/gog-*.json` gave **300/394 files byte-identical**,
   4 differing (the exes and two DLLs), 90 missing (GOG metadata + expansions). That is the difference
   between "different build" and "same build, wrapped".
5. **Translate.** Ghidra export → the kit's translator writes C → clang builds arm64 → the kit's Metal
   backend draws D3D9. Two Ghidra runs are needed: the game exe **and** every aux module named in
   `game.toml` (`granny2.dll`), each into `analysis/decompiled/<module>/`.
6. **Run it.** `--exe <install>/bin/H5_Game.exe`; the guest root defaults to the folder above the exe.

### Measuring "120 fps" honestly

- The port's own report is the proof: `RECOMP_FPS_LOG=1` prints
  `fps: new X display Y frame Z ms p95 W ms gpu V ms` to stderr every second.
- Claim only what the log shows. Here: **25 samples ≥100 fps, peak 120.0, frame 8.3 ms, GPU 1.8–3.5 ms**
  on a 120 Hz panel, cap `host.display/frame_limit: 3`.
- The relation that predicts the ceiling: **fps tracks draw submission**, not GPU —
  124 draws → 120 fps, 469 → 120, 819 → 85, 1393 → 59 (GPU idle 10 of 17 ms in that last one).

## What failed

- **SteamCMD and the Steam client share one userdata dir on macOS** (`~/Library/Application Support/Steam`).
  SteamCMD reuses the client's cached token, both connect with it, and Steam evicts one: the client
  entered a logon→logoff loop every 10 s (14 lines in `connection_log.txt`) and popped a
  "Refresh sign-in" window. Fix: give SteamCMD its own HOME (`HOME=~/.steamcmd-home`), which makes it a
  separate device (one Steam Guard email code) and leaves the client untouched — proven by the client's
  connection log mtime not moving.
- **macOS SteamCMD's first run aborts** (`Abort trap: 6`) on the 2020 stub; the self-update replaces it
  with a universal binary and the next run works.
- **HommaRe refuses other executables by SHA-256** and its message is misleading when the value is
  patched by hand (`has SHA-256 <x>, expected <x>` and still exits 2). Build the app from source with
  your own `game.toml` hash instead of patching a shipped one.
- **The Swift launcher needs full Xcode.** With Command Line Tools only,
  `SwiftUIMacros` is missing and the build dies. `cmake -DRECOMP_NATIVE_LAUNCHER=OFF` builds the host
  alone and `--exe` works.
- **Ghidra 12.1.3 ships no macOS decompiler** (`os/` has only linux and win). `ExportProgram.java`
  fails on `DecompInterface`; the translator only needs `.asm`, so skip the decompiler.
- **The export directory is named after the imported file.** A file called
  `H5_Game.exe.unpacked.exe` exports to `analysis/decompiled/H5_Game.exe.unpacked.exe/`, and the build
  then reports "Ghidra did not export a function index". Rename or symlink the input to the exact name
  `game.toml` expects.
- **Apple's Metal archiver drops the entire pipeline cache** when one entry lacks a stage
  (`missing 'vertex' stage in pipeline no. '7'`), so every launch recompiles shaders. Guard
  `archive_add()` with `if (!pd.vertexFunction || !pd.fragmentFunction) return;`.
- **No step debugger on this machine.** `DevToolsSecurity -status` = disabled, and lldb cannot attach
  even to `/bin/echo`; `sample` is refused too. Enabling needs `sudo DevToolsSecurity -enable`.
  Debug without it: the port self-reports missing translations
  (`undeliverable calls: target <addr>`), `RECOMP_DISCOVERY=<file>` + `build.py --discovered` folds
  them back into the translation; plus `RECOMP_FRAME_TIMINGS`, `RECOMP_D3D9_SYNC_STATS`,
  `RECOMP_D3D9_HITCH_MS`.
- **A clean quit is required for the diagnostics to land.** The port writes its undeliverable/discovery
  report at guest exit; killing it, or its own 15 s WM_CLOSE timeout, loses it. Quit from the game menu.

## Commands and versions

```sh
# SteamCMD, isolated so it cannot steal the client's session
HOME=$HOME/.steamcmd-home ~/steamcmd/steamcmd.sh \
  +@sSteamCmdForcePlatformType windows +force_install_dir "$HOME/Games/HoMM5" \
  +login USER +app_update 15170 validate +quit

# unwind Steam DRM on your own copy
mono Steamless.CLI.exe /path/H5_Game.exe          # -> H5_Game.exe.unpacked.exe

# analysis + build (CLT-only: no native launcher, no decompiler)
python3 tools/setup.py --game-dir . --install <flattened install> \
  --ghidra-home ~/src/tools/ghidra_12.1.3_PUBLIC --java-home "$JAVA_HOME"
python3 tools/build.py --game-dir . --regenerate --target app --jobs 10
cmake -DRECOMP_NATIVE_LAUNCHER=OFF . && ninja -j 10 recomp_app

# measure
RECOMP_FPS_LOG=1 ./build/HommaRe.app/Contents/MacOS/HommaRe --exe <install>/bin/H5_Game.exe
```

macOS 27.2 arm64 · Ghidra 12.1.3 + OpenJDK 27 · cmake 4.5.1 · ninja 1.13.2 · Command Line Tools only ·
Mono 6.14.1 · Steamless 3.1.0.5.

## Gotchas

- A window the port considers **covered is capped to 10 fps** (`RECOMP_UNSEEN_FPS`); `fps: new 0.0`
  usually means "not rendered", not "stalled".
- **Low Power Mode caps the port to 40 fps** regardless of settings, and the idle policy to 30. On
  battery with LPM on, a 120 fps run is impossible — check `pmset -g | grep lowpowermode` first.
- `host.display/render_quality` is a **1 → 0.5 scale ladder**, not a quality label: 4 is half
  resolution. At Retina, 2/3/4 all clamp to game-native.
- Deleting a settings key re-seeds the Mac default `frame_limit = 1` (= 40 fps); the app rewrites
  `mod-settings.json` itself, so quit before editing.
- Steam **cannot** install a Windows-only depot on macOS, and the macOS client's "not compatible" is
  not a setting: check `oslist` in appinfo before promising a route.
- Rosetta is on a clock (Apple: macOS 27 is the last release to support it), which is the real reason
  these ports matter beyond frame rate.

## Evidence

- Native run, measured: `fps: new 120.0 display 120.0 frame 8.3 ms p95 8.3 ms gpu 2.9 ms`, 25 samples
  ≥100 fps, from `/tmp/homm5-running.log`; binary `Mach-O 64-bit executable arm64`, non-fat, linking
  Metal/MetalKit/MetalFX.
- SteamStub: `.text` entropy 8.00 over 12,031,488 B; `.bind` 186,320 B; entry disassembly
  `call $+5; pushad`; unpacked size 14,574,776 B = GOG manifest value.
- File reconciliation: 300/394 identical, 4 differing, 90 missing against
  `launcher-manifests/gog-1207661143-en.json`.
- Prior route: `curious-expedition-metal/README.md` (640×360 → 1920×1080, ~60 → up to 120 fps, no
  Rosetta) and its `KNOWN-ISSUES.md`.
- Discovery loop: `guest exit code: 0 / undeliverable calls: 1 distinct target … 00e42190` in the
  session log; `kit/runtime/discovery.cpp` + `build.py --discovered`.

**Not established:** that the undeliverable call is the cause of a blank in-game dialog; sustained
120 fps at maximum quality in heavy scenes (only 53–105 measured there); and whether a GOG-purchased
build behaves identically for the parts our Steam copy lacks (90 files, mostly expansions).
