# M10 — Android and touch (private build 1.1)

**Done when** a player can install the APK, import their disc image (or a `.zip` of it) on the phone and play a
school by touch.

**The owner's choices (2026-12-12):**
- The player imports on the device.
- Phones and tablets are both targets.
- The emulator is used for now; the owner tries a real phone later.
- Zips are importable on every platform.
- The APK is signed with ST-Neo's own release key, kept outside git in `~/.config/st-neo/`.
- Players use 16:9/16:10 screens, so widescreen comes first in tests and renders.

## What we had
1.0 for Windows, Linux and macOS: mouse, keyboard and gamepad, with the importer reading a disc folder, `.iso`,
`.bin` or `.cue`. The Android SDK and Godot's templates were installed, but there was no Android preset.

## Phases (board tickets)
**A0. Spike (lead).** On the emulator (`docs/android.md`):
- The importer's own file dialog reads shared storage once the app has All files access. Android's native picker
  (`content://`) can't follow a `.cue` to its `.bin`.
- The Mobile renderer draws the world as on the desktop.
- The emulator crashed in its GPU bridge during the first import.

**A. Android build.**
- THE-151: the preset, the icon, the APK in `tools/build.sh`, the All files access gate, keep-screen-on, half-import
  detection, Back as Escape, and the importer scaled on phones.
- THE-150: import from a `.zip`, either a disc image (read in place when stored, unpacked when deflated) or an
  installed copy.
- THE-153: the mesh pass without the GPU (importer 18).
  - The cause was found by a research subagent: every `get_image()` and `surface_get_arrays()` off the main thread
    waits a frame, about 40,000 of them.
  - On the emulator the import went from 1217 s to 90 s; on the desktop, 41 s to 30 s.

**B. Touch.** THE-149:
- The `TouchInput` autoload: pan, pinch, twist, long press as right click, and taps that act on lift.
- `TouchBuildBar` (Rotate / Place / Cancel / Keep placing).
- Long-press tooltips.

**C. Phone and tablet layout.**
- THE-152: `UiMetrics` (DPI scale, mm targets, safe area), Chunky by default on Android, and a scrolling build
  rail.
- THE-154: main actions and report totals pinned in view, and modals placed below the top bar.

**D. Docs.** `docs/PLAYING.md` (Android install, touch controls), `docs/android.md`, `docs/touch.md`.

**Bugs the owner found in play:**
- THE-155: the building preview sat outside the report card frame on wide windows.
- THE-156: a teacher walked bent over. Godot's glTF loader drops a clip's track whose keys all equal the bone rest,
  so the bone kept the previous clip's pose. All 24 person models had such clips (most only fingers, toes or a few
  degrees); `load_glb` now restores a rest key.

**Pipeline.**
- `tools/test_parallel.sh` gained `ONLY=` and slow-test timing, and the challenge loops are split.
- One full data-suite run per ticket.
- The `dispose()` self-free bug (it broke three modern popup tests whenever `user://` held an import).

## Accepted gaps
- No real phone yet; two-finger gestures were tested only with synthesised events.
- Phone buttons are about 5-8 mm, not 9 mm, because the top bar's width caps the scale (a design decision for later).
- The building lightmaps have never reached the `.glb` files (THE-157, after 1.1).
- A bug hunt on Opus at xhigh effort follows the release (THE-158).
