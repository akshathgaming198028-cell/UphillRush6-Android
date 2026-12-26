# Uphill Rush 6 — engineering baseline

## Verified source facts
- Original SWF: 10,037,631 bytes; SHA-1: d6d5c4cb55412f0bd5a61f519f351e8240ef257a.
- CWS-compressed SWF v14; decompressed length: 19,566,149 bytes.
- Timeline declares 60 FPS and 3 frames; stage RECT is 600 × 450 logical pixels (4:3).
- 14,084 SWF tags and three ABC bytecode blocks (frame1, frame2, frame3; ABC 46.16).
- 143 embedded DefineBinaryData resources (6,792,431 bytes total).
- ActionScript 3, Starling and Stage3D are present.
- Touch and keyboard input code is present, including TouchEvent, TouchProcessor, initKeyboardEvent, UI_EditKeyboard, and multitouch identifiers.
- Embedded XML includes vehicle, player, sound, parameter, design and particle configuration.

## Direct ABC inspection findings
- The SWF contains Starling's own viewport lifecycle: mViewPort, mPreviousViewPort, mClippedViewPort, updateViewPort, backBufferWidth, backBufferHeight, and configureBackBuffer.
- It also contains game-level resize handlers and a Starling root resize event path (onResize, onStageResize, ResizeEvent).
- Therefore changing only the outer Flash StageScaleMode is not a complete Stage3D resize fix: the Starling viewport/backbuffer must be kept consistent with the actual device surface. The current SHOW_ALL bootstrap setting is not validated as a fix and was reported to produce clipping/blank space on device.
- Touch handling is not absent: game code includes menuTouch, playerTouch, levelTouch, onTouch, TouchProcessor and multitouch support. The remaining task is to verify the coordinate transform and Android touch event path at runtime, not invent a new control scheme before inspecting existing handlers.
- External service strings are confirmed in frame1: Spil service SWF, Spil config/site-lock endpoints, and Gamatar staging/production endpoints. Google Analytics endpoints occur in frame3.
- These are constant-pool findings, not a complete method-level call graph. Do not claim the services have been disabled or that offline mode is complete based on string presence alone.

## Runtime decision
Adobe AIR is the first runtime candidate because it supports Android, ActionScript 3, Stage3D and Starling. This is a compatibility hypothesis, not a passed game test. Ruffle is not the first choice because this title depends heavily on Starling/Stage3D.

## External dependencies found
The SWF contains references to Spil Games services, site-lock/configuration endpoints, Google Analytics, and remote service SWFs/XML. It also contains the __SKIP_SPIL_SDK__ identifier and a conditional check against true. These must be traced in method bytecode before claiming offline operation. Merely omitting Android's INTERNET permission is not a sufficient offline patch. Several named game XML resources are embedded; their presence does not prove every requested file is embedded.

## Current implementation
- Minimal AIR Android shell loads the original SWF from assets/game.swf.
- Initial build target is ARM64 for the Galaxy M56 proof build.
- Earlier device test reached the main menu, but rendering was reported clipped/blank on one side, controls were partly outside the visible area, and performance appeared capped around 30 FPS.
- Network/service calls have not yet been patched out.
- ARMv7 packaging remains a separate compatibility gate.
- No new repair APK has been produced by this inspection pass.

## Next gates
1. Disassemble the three ABC blocks and trace Starling construction, viewport updates, input transforms, service initialization, and asset loading call sites.
2. Implement one coordinated viewport/input/service repair based on those call sites.
3. Package required offline data and verify menu, level loading, vehicle physics, audio, touch, keyboard and save persistence.
4. Measure actual frame pacing on device; a declared 60 FPS setting alone does not prove 60 FPS rendering.
5. Remove INTERNET permission only after all offline paths work.
