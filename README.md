# Uphill Rush 6 — Android

Standalone Android port experiment for the original Uphill Rush 6 SWF.

- AIR + Starling/Stage3D compatibility is the first runtime route being tested.
- Initial proof build targets ARM64 Android.
- The game source belongs at assets/game.swf.
- GitHub Actions builds a debug APK and publishes it as a workflow artifact.

**Status:** project shell created; original game SWF still needs to be placed in the repository at assets/game.swf. The first APK is a compatibility test, not yet an offline-ready release.

See docs/TECHNICAL_BASELINE.md for verified SWF facts and remaining gates.
