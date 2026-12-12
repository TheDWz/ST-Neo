# Android

ST-Neo on Android: a sideloaded APK (no store). The player copies their own disc image to the device and imports it
there, as on a PC. Phones and tablets, landscape only. What the M10 spike found on the emulator (2026-12-12:
Android 16 x86_64 Pixel 6 image, host GPU through Vulkan):

## Building
- Godot 4.8's Android templates, no Gradle build (`gradle_build/use_gradle_build=false`), debug-signed with
  `~/.android/debug.keystore`. Godot 4.8 needs **build-tools 36.1.0** in the SDK.
- The export needs `rendering/textures/vram_compression/import_etc2_astc=true` (mobile GPUs read ETC2/ASTC) and a
  project icon (it warns without one).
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

## Screen
- Landscape (`display/window/handheld/orientation=0`). The system bars still show with `screen/immersive_mode`;
  check after the phone layout work.
- The importer and the menus draw at 1:1 pixels and are tiny on a phone: phase C scales them.
