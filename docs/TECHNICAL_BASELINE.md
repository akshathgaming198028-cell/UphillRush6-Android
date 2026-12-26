# Uphill Rush 6 — engineering baseline

## Verified source facts
- Original SWF: 10,037,631 bytes.
- CWS-compressed SWF v14; decompressed length: 19,566,149 bytes.
- Timeline declares 60 FPS and 3 frames.
- 14,084 SWF tags and three ABC bytecode blocks.
- 143 embedded DefineBinaryData resources (6,792,431 bytes total).
- ActionScript 3, Starling and Stage3D are present.
- Touch and keyboard input code is present.
- Embedded XML includes vehicle, player, sound, parameter, design and particle configuration.

## Runtime decision
Adobe AIR is the first runtime candidate because it supports Android, ActionScript 3, Stage3D and Starling. This is a compatibility hypothesis, not a passed game test. Ruffle is not the first choice because this title depends heavily on Starling/Stage3D.

## External dependencies found
The SWF contains references to Spil Games services, site-lock/configuration endpoints, Google Analytics, and remote service SWFs/XML. It also contains the __SKIP_SPIL_SDK__ identifier and a conditional check against true. These must be traced in ABC bytecode before claiming offline operation. Merely omitting Android's INTERNET permission is not a sufficient offline patch.

## Current implementation
- Minimal AIR Android shell loads the original SWF from assets/game.swf.
- Initial build target is ARM64 for the Galaxy M56 proof build.
- No game compatibility test or APK has passed yet.
- Network/service calls have not yet been patched out.
- ARMv7 packaging remains a separate compatibility gate.

## Next gates
1. Run the first ARM64 APK and capture startup/logcat behavior.
2. Trace ABC code paths for the portal skip flag, XML loading, site-lock, and analytics.
3. Patch/stub non-game portal services and package all required offline data.
4. Verify menu, level loading, vehicle physics, audio, touch, keyboard and save persistence.
5. Remove INTERNET permission only after all offline paths work.
