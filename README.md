# Heroes of Might & Magic V, natively on Apple Silicon

How to run HoMM5 (2006) on an Apple Silicon Mac as a **native arm64 binary** — no Wine, no CrossOver,
no Rosetta — from a copy you own, using [HommaRe](https://github.com/livmaster-dev/HommaRe-public),
a static recompilation of the game.

**This repository contains no game code and no game data.** It contains a guide, scripts and two
patches. Every build step reads files you already have.

## Read this first

- **The supported route upstream is the GOG release**, matched by SHA-256. If you don't own it there,
  that is the cheapest and shortest path.
- **The Steam build is wrapped in SteamStub.** A DRM-free executable of your own copy is required to
  build the port; this repository does not supply one and does not explain how to obtain one.
- Nothing here redistributes game files, keys or patched binaries. The translation a recompiler
  produces is derived from the game's own instructions, so it is **never** published — you generate it
  on your own machine from your own copy. That is why this repo ships a method, not a build.

## What is here

```
GUIDE.md                    the full walkthrough: SteamCMD depots, Ghidra, translation, 120 fps tuning
scripts/build-homm5.sh      analysis + translation + arm64 compile (refuses to copy through a symlink)
scripts/run-homm5.sh        launch with the hash gate checked before the window opens
scripts/measure-homm5-fps.sh  the port's own frame-rate report, with the cap it ran under
scripts/diag-homm5.sh       renders with missing-sampler tracing for bug hunting
scripts/make-app.sh         wrap the build in a double-clickable .app (Finder, Dock, Steam)
scripts/flatten-install.sh  build the flat folder the port expects, without touching your install
tests/run-tests.sh          behavioural tests for the scripts above
tests/mutate.sh             the mutation campaign behind MUTATION-RESULTS.md
patches/ghidra-macos.patch  two edits Ghidra 12.1.3 on macOS forces on the kit
notes/experience-homm5.md   the lessons: what broke, what the symptom looked like, what fixed it
```

## Tests

```sh
tests/run-tests.sh     # 22 behavioural checks against fixtures, no game install needed
tests/mutate.sh        # breaks the scripts on purpose and reports what the suite catches
```

The suite covers the two things that can hurt a user: the flatten step must never write through a
symlink into their game install, and the launcher must refuse an executable whose SHA-256 does not
match the build. Mutation results are in [MUTATION-RESULTS.md](MUTATION-RESULTS.md) — 5 of 8 mutants
caught, 2 equivalent mutants explained, 1 known gap.

## Quick start

```sh
git clone --depth 1 https://github.com/livmaster-dev/HommaRe-public ~/src/HommaRe-public
cd ~/src/HommaRe-public && git apply /path/to/patches/ghidra-macos.patch

EXE=/path/to/your/H5_Game.exe INSTALL=~/Games/HoMM5 scripts/build-homm5.sh
scripts/run-homm5.sh
scripts/make-app.sh      # optional: a real app for the Dock or a Steam shortcut
```

## What is verified, and what is not

Measured on a MacBook Pro 14" (M1 Pro), macOS 27.2, 2026-11-28, on mains power:

- `fps: new 120.0 display 120.0 frame 8.3 ms p95 8.3 ms gpu 1.9 ms` — 120 Hz locked in light scenes.
- Heavy scenes reach 53–105 fps; frame rate tracks draw submission (124 draws → 120, 819 → 85,
  1393 → 59), not GPU time.
- **A blank white box appears on every pickup.** Undiagnosed; `diag-homm5.sh` is the tool for it.

## Known traps (each one cost time)

- SteamCMD shares the Steam client's data directory unless given its own `HOME`; without it, the
  client logs in and out every ten seconds.
- Ghidra 12.1.3 ships decompiler natives for Linux and Windows only — the export script must not
  require one.
- Command Line Tools cannot build the SwiftUI launcher: configure with `-DRECOMP_NATIVE_LAUNCHER=OFF`.
- The export directory is named after the imported file, so an executable with a different name
  yields "Ghidra did not export a function index".
- A symlinked executable fails the SHA-256 gate; that check exists so translated code never runs
  against a binary it was not built from.
- The D3D9 pipeline archive is not saved on this kit ("missing 'vertex' stage"); frame rate is
  unaffected, tracked upstream as issue #72.

## Licence

The scripts and guide here are MIT. `patches/` applies to MIT-licensed kit code and is provided
under the same terms. HommaRe itself is MIT; Heroes of Might & Magic V is Ubisoft's, and this
repository claims no rights over it.
