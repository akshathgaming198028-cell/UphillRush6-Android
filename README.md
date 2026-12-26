# Uphill Rush 6 — Android reconstruction

Personal Android port experiment built around the original ActionScript 3 SWF.

## Project contents

- Original game asset: `assets/game.swf` (preserved unchanged in the repository).
- AIR Android shell: `src/UR6Bootstrap.as`.
- Build-time SWF patcher: `tools/patch_swf.py`.
- Bytecode investigation notes: `docs/TECHNICAL_BASELINE.md` and `docs/REVERSE_ENGINEERING_NOTES.md`.

## Current engineering work

The build copy of the SWF now enables the game's existing Stage3D capability path, repairs its AIR context check, and skips the Spil/Gamatar portal SDK startup paths for the standalone build. The Android shell forwards resize events into the game's original Flash and Starling resize methods. Gameplay touch controls are created only when the original GameWorld screen is active, attach to Starling's native overlay (or the Flash fallback), use the saved key bindings from the game's Cookie data, and send real press/release keyboard events through the game's input handlers. Desktop key hints are cleared from the in-game hint fields.

The workflow builds ARM64 and ARMv7 debug APKs, increments the Android version for each build, and reuses a persistent Actions-cached signing identity so later builds can install as updates.

## Status

This is still a reconstruction in progress, not a verified release. Successful CI compilation confirms packaging only; it does not prove that the Galaxy M56 runtime has correct visuals, full-screen fit, smooth frame pacing, offline operation, or working touch controls. Those require on-device verification. The original SWF is not overwritten by the build patcher.
