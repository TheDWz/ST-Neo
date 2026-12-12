# Android

ST-Neo on Android: a sideloaded APK (no store). The player copies their own disc image to the device and imports it
there, as on a PC. Phones and tablets, landscape only. What the M10 spike found on the emulator (2026-12-12:
Android 16 x86_64 Pixel 6 image, host GPU through Vulkan):

## Building
- Godot 4.8's Android templates, no Gradle build (`gradle_build/use_gradle_build=false`), debug-signed with
  `~/.android/debug.keystore`. Godot 4.8 needs **build-tools 36.1.0** in the SDK.
- The export needs `rendering/textures/vram_compression/import_etc2_astc=true` (mobile GPUs read ETC2/ASTC) and a
  project icon (it warns without one). ST-Neo's own icon (a plain schoolhouse; SVG sources and the PNGs the Android
  preset uses are in `game/icon/`, the project icon is `game/icon.svg`) is set as both.
- `tools/build.sh` builds `build/android/ST-Neo.apk` (release template, signed with the debug key) when the SDK
  (`ANDROID_HOME`, else `~/Android/Sdk`), `android_release.apk` in the export templates and a debug keystore
  (`GODOT_ANDROID_KEYSTORE_DEBUG_*`, else `~/.android/debug.keystore`) are there; otherwise it says what is missing
  and carries on.
- Environment for a headless export: `ANDROID_HOME`, `JAVA_HOME`, and `GODOT_ANDROID_KEYSTORE_DEBUG_PATH` / `_USER`
  (`androiddebugkey`) / `_PASSWORD` (`android`).
- Architectures: arm64-v8a (phones) and x86_64 (the emulator). The APK is about 58 MB.

## Rendering
The game runs on Godot's **Mobile** renderer (Godot's default for Android: "Vulkan - Forward Mobile"). Farmland in
Instant Action draws as on the desktop: terrain, shadows, the pond, trees, fences, the original HUD. The Compatibility
renderer (for GLES3-only devices) was not tried.

## Importing
The emulator imported `SchoolV1.cue` from Download to the last few files (9,692 of 9,727, all but the manifest and
report written last) when the **emulator itself** crashed (SIGSEGV in its NVIDIA GL bridge, `libgfxstream_backend`),
about 13 minutes in. That speed is the emulator's, not a phone's. To get on, the desktop's import was copied into the
app's storage (`adb shell run-as org.stneo.game`, `files/import`), and the menu and a school opened from it. A full
import on the device is still to be seen with the release build.

## Reading the disc image
- Android hides other apps' files from an app without the **All files access** permission
  (`MANAGE_EXTERNAL_STORAGE`, allowed for a sideloaded app). Without it, Godot's file dialog lists the shared
  folders (Download, Documents, ...) but no files in them.
- With it, the importer's own file dialog (`access = ACCESS_FILESYSTEM`) shows `/storage/emulated/0/Download`, and
  `DiscSource` reads a `.cue` and its `.bin` there with random access, unchanged. So the importer keeps its dialog;
  it only has to ask for the permission first (`OS.request_permissions()`, which opens Android's All files access
  screen for this app) and start the dialog in Download.
- Android's own file picker (a `content://` URI) is not used: a `.cue` names its `.bin` by file name, which a URI
  can't follow.

## What the importer does on Android
- Before **Choose folder...** / **Choose disc image...** it checks All files access
  (`OS.get_granted_permissions()`). If missing it says why in one sentence, calls `OS.request_permissions()` and opens
  the dialog (starting in `/storage/emulated/0/Download`) when the app regains focus, granted or not.
  Not seen on a device: whether `get_granted_permissions()` reports `MANAGE_EXTERNAL_STORAGE` correctly.
- The screen stays on during an import (`DisplayServer.screen_set_keep_on`).
- `manifest.json` is written last, and an import deletes the old one before it changes any file: a killed or
  paused-for-good import is never current, and the next import over its files starts cleanly.
- Back (`NOTIFICATION_WM_GO_BACK_REQUEST`) is Escape, sent by `PadCursor` like the pad's Start; with
  `quit_on_go_back=false` it never quits.
- The importer sets the window's content scale to dpi / 160 (1x to 4x) and gives its buttons a 9 mm minimum height;
  it resets the scale when it closes. Desktop is unchanged.

## Screen
- Landscape (`display/window/handheld/orientation=0`). The system bars still show with `screen/immersive_mode`;
  check after the phone layout work.
- The menus draw at 1:1 pixels and are tiny on a phone: phase C scales them (the importer already is).
