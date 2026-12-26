# Uphill Rush 6 — reverse-engineering notes

## Scope and evidence

This note records findings from parsing the three ABC blocks in the original SWF, including class traits and method bodies. These are bytecode-level facts, not guesses from constant-pool strings. The current APK shell is still a proof build and is not the repaired port.

## Native game systems already present in the SWF

The original game already contains gameplay UI and input systems that should be integrated rather than replaced with permanent Android-shell buttons:

- `ui.screens.GameWorld` has dedicated methods including `initAccelerate`, `initNitro`, `initMiniMapGroup`, `initEvent`, `initGame`, `accelerate`, `readyGame`, `win`, and `lose`.
- `ui.screens.EditKeyboard` contains keyboard configuration methods such as `initKeyPanel`, `initEvents`, `resetKeyboard`, and `clickSaveBtn`.
- `ui.screens.ControlInfo` has `initKeyPanle`, `creatCustomKey`, and `onGoGameWorldHandler`.
- `game.models.M_GameControl` owns `initKeycode`, `initKeyboardEvent`, `keyDownHandler`, `keyUpHandler`, and simulator-key methods.
- `game.M_GameManager` owns `onKeyDownHander`, `frameHandler`, `enterframe`, `normalStep`, `slowMotionStep`, `start`, `pause`, and the game-control accessor.
- `game.player.Z_Player` has paired press/release actions: `UP_PLAY/UP_STOP`, `DOWN_PLAY/DOWN_STOP`, `LEFT_PLAY/LEFT_STOP`, `RIGHT_PLAY/RIGHT_STOP`, `SPACE_PLAY/SPACE_STOP`, and `TURBO_PLAY/TURBO_STOP`. It also has `STUNE_KEY_PLAY` and its own `enterframe` update.
- `game.newRoads.controlTrigger.ControlTriggerInfo` can prohibit individual directional, space, and turbo inputs, so input integration must preserve those game rules.

### Engineering consequence

The previous AIR shell's always-visible MAP/PAUSE/keyboard-style overlay was the wrong architectural layer and has been replaced. The current touch controls are created only while the original GameWorld display objects are present, attach to Starling's native overlay (or the original Flash root when Stage3D is unavailable), and use the saved `Cookie.keyboard` keycodes. They dispatch press/release keyboard events to the same Stage listeners used by `M_GameControl`, preserving the game's own input rules. The bootstrap also clears only matching `message_txt` keyboard-hint fields in GameWorld, so desktop key labels do not compete with the Android control labels. The original keyboard-editing screens remain intact.

## Verified resize and Stage3D path

The root class initializer sets both `OPEN_STAGE3D_MODE=false` and `AUTO_SWITCH_STAGE3D=false`. `Main.checkStage3D` only invokes the Stage3D checker when `AUTO_SWITCH_STAGE3D` is true; otherwise it starts the Flash renderer directly. Thus the previous APK was not actually exercising the game's Starling/Stage3D renderer despite those classes being present in the SWF.

The Stage3D checker also had an AIR-specific flaw: when `ExternalInterface.available` was false, it skipped context creation and simply assumed Stage3D was available. The build-time SWF patch now enables the game's auto-detection path and makes the checker request a context on `stage.stage3Ds[0]`, the slot Starling uses, so its existing context-created/error callbacks can select Stage3D or the Flash fallback.

The same build-time patch now enables the SWF's existing `__SKIP_SPIL_SDK__` flag and removes the optional language-package bypass in `SpilSetting.init`. Bytecode inspection confirmed that `GamatarSender.checkService` already returns early when the same skip getter is true. This suppresses the Spil/Gamatar portal SDK startup paths for the standalone build; Google Analytics and any unrelated direct network paths still need separate tracing before claiming the entire game is fully offline.

The relevant methods were inspected at bytecode level:

1. `Main.gameStart` creates a logical viewport rectangle using `Root.STAGE_WIGHT` and `Root.STAGE_HEIGHT`, constructs Starling with `StarlingRoot`, and sets the Flash stage scale mode to `NO_SCALE`.
2. `Main.onResize` reads `stage.stageWidth` and `stage.stageHeight`, calculates `scaleW = stageWidth / STAGE_WIGHT` and `scaleH = stageHeight / STAGE_HEIGHT`, then applies those scale factors to the game's root MovieClip.
3. `StarlingRoot.init` creates `container_stl`, adds it to the Starling display tree, and calls `adjustResize`.
4. `StarlingRoot.onResize` delegates to `adjustResize`.
5. `StarlingRoot.adjustResize` calculates a Stage3D `viewPort` rectangle from the logical stage dimensions multiplied by `Main.instance.scaleW/scaleH`, then applies those scale factors to `container_stl.scaleX/scaleY`.

The important finding is that the SWF contains these handlers but the ABC scan found no call/reference wiring either `Main.onResize` or `StarlingRoot.onResize` into a resize listener. Starling itself listens for native Stage resize and dispatches a Starling ResizeEvent, but the game root's own recalculation handler is not visibly subscribed in the compiled code. This is a strong explanation for why the initial shell's `NO_SCALE` change alone did not fix the clipped bottom.

A runtime repair has now been committed in the AIR bootstrap: after the game and Starling root exist, it calls the original `Main.onResize(Event.RESIZE)` and then `Starling.current.root.adjustResize()`. It repeats that sequence for Android Stage resize events. This reuses the game's own scale calculations instead of inventing a second viewport algorithm. The Stage3D overlay is positioned in the original 600×450 logical coordinate space and scaled with the game's stage dimensions. It still needs physical-device validation for the exact Galaxy display bounds and any Android system insets.

## Frame pacing and performance path

- The root class initializer sets `GAME_FRAMERATE = 30`. Bytecode references show this value is used as a timing divisor for frame-based UI/game delays (for example, one-second and three-second delayed callbacks); it is not by itself proof of a hard 30 FPS render cap.
- The game defines `GAME_FRAMERATE` in its root settings.
- `Main` has an `onEnterframeHandler` that runs `Z_Juggler.instance.run()`.
- `game.M_GameManager` has distinct `frameHandler`, `enterframe`, `normalStep`, and `slowMotionStep` paths.
- `game.player.Z_Player` also updates on enter-frame.

A 60 FPS setting in the Android shell is not evidence that the game is actually rendering or simulating at 60 FPS. The next performance pass must trace the `GAME_FRAMERATE` value, Stage3D/Starling render loop, game-manager stepping, slow-motion logic, and texture/resource upload path before changing frame caps.

## Offline and embedded data

The SWF embeds multiple named configuration resources, including vehicle, player, sound, parameter, and design data. External service references also exist in the SWF. These must be traced from method call sites before removing or replacing them; string presence alone does not prove a required runtime dependency.

## Current implementation status

- The first APK build compiles and launches to the game menu on the reported device.
- The first bootstrap overlay was wrong: MAP/PAUSE were visible outside gameplay and the labels used hardcoded keycodes. The current source replaces it with gameplay-state-gated controls attached to Starling's native overlay, reading the saved keycodes from `mData.Cookie.keyboard` and dispatching KEY_DOWN/KEY_UP to the Stage input path.
- The current source also forwards Android resize events into the original `Main.onResize` and `StarlingRoot.adjustResize` methods because the SWF's handlers were not found registered in the ABC scan.
- The build workflow now creates a patched SWF copy (without altering the repository's original asset) that enables the existing Stage3D capability path, repairs its AIR context test to use Starling's Stage3D slot, and suppresses the Spil/Gamatar portal SDK startup paths.
- The user reports bottom-edge clipping, an unusable menu/game transition, unresolved lag, fixed-feeling frame pacing, and missing visual assets/colors.
- These issues have not been device-verified as fixed. Do not describe the current APK as a finished or update-ready port.

## Next implementation sequence

1. Trace resize listener registration and runtime stage bounds; fix the Flash root and Starling viewport/backbuffer as one coordinated path.
2. Remove the always-on shell controls; route Android touch to the existing game input model and use the original in-game controls/UI.
3. Trace frame-rate settings and render/simulation scheduling; measure frame pacing instead of assuming 60 FPS.
4. Trace texture/atlas/embedded-resource loading and rendering compatibility, including any missing color/shader path.
5. Trace nonessential portal/analytics calls and embedded data usage before implementing offline startup.
6. Build a single integrated candidate and verify it on the target device before calling it update-ready.
