# Architecture Overview

ST-Neo is a Godot 4.8 project written in GDScript. It lives in `game/` and ships no game content. On first run it converts the player's own School Tycoon disc into an **import directory**. Every scene then loads its models, textures, sounds, UI art and rules from that directory.

Other top-level folders in the repo:

| Folder | Contents |
|---|---|
| `tools/` | Python research tools, the build script and the parallel test runner |
| `docs/` | Format specs and behaviour notes |
| `windows-kit/` | Notes for running the original game |

## `game/` layout

| Folder | What it holds |
|---|---|
| `importer/` | Disc readers and converters: `ImportJob`, `GameFiles`, `DiscSource`, `CabReader`, `ZipArchive`, `MeshDecoder`/`MeshBuilder`, `TexDecoder`, `UiBin`/`UiLayout`, `KvText`, `EngText`, `SgtExtract`, `MsAdpcm`, `StsReader`, `CdfFont`. See [Import Pipeline](Import-Pipeline). |
| `scenes/` | The scenes and their scripts. `importer/` is the first-run importer. `shell/` holds the front-end menus, intro, tutorial and the ST-Neo settings page. `world/` holds `world_view.tscn` with the in-game HUD, menus and dialogs. `interior/` shows building interiors. `viewer/` holds the model, audio and particle browsers. |
| `world/` | `World` (terrain, sky, fog, sun and map attachments), `Scenario` (levels and scenario files), `GameCamera`, `AmbientSound`. |
| `build/` | `BuildingCatalog`/`BuildingDef`, `BuildSession` (placement, money, calendar), `LotGrid`, `Footprint`, `GroundTiles`. |
| `people/` | `SchoolSim` (the running school), `PeopleCatalog`/`PersonType`, `Crowd`/`PersonView`, `NavGrid`, `ActionPointDef`. Also the school subsystems: `SchoolNews`, `SchoolComments`, `SchoolBanners`, `SchoolOffers`, `SchoolEvents`, `SchoolHealth`, `GroundsKeeping`, `SoundTriggers`. |
| `sim/` | `SimRules`, `SchoolClock`, `Ledger`, `SaveGame`, `ChallengeRun`, `ChallengeModifiers`, `ChallengeProgress`. |
| `ui/` | The original-UI renderer (`UiScreen`, `UiWidget`, `ScreenFixups`, `UiSounds`, `SaveList`) and `ui/modern/`, the modern UI with its fonts. |
| `util/` | `StringTable`, `UserSettings`, `UiMetrics`, `PadGlyphs`, `SteamKeyboard`, and the autoload scripts. |
| `mods/` | Mod support: `ModLoader` (the `Mods` autoload), `ModContent` (mods' files over the import), `ModStories` (storylines), `StNeoMod` and `ModGame` (the code mod API). See [Mod Format](Mod-Format) and [Scripting API](Scripting-API). |
| `audio/` | `MusicDirector`. |
| `viewer/` | Helpers shared by the asset viewer and the game: `AudioCatalog`, `Psys`/`PsysEmitter`, `BuildSprites`, `Catalog`, `OrbitCamera`. |
| `tests/` | The headless test suite (see below). |
| `tools/` | Godot dev scripts for screenshots and render comparisons. |
| `assets/`, `icon/` | ST-Neo's own art: gamepad prompts and the app icon. |

## Autoloads

These are declared in `game/project.godot`:

| Name | Script | Role |
|---|---|---|
| `Mods` | `mods/mod_loader.gd` | First, so mods load before anything reads content. Finds the mods in `user://mods`, orders the enabled ones, hands their `content/` folders to `ModContent`, registers their themes, mounts code mods' `code.zip`/`code.pck` and starts their `main.gd`. Safe start turns every mod off after a start that crashed. The test runner skips it. |
| `GameLog` | `util/game_log.gd` | Writes `user://logs/latest.log`. At startup it renames the previous log and keeps the newest 5. |
| `PadCursor` | `util/pad_cursor.gd` | Lets a gamepad drive the mouse pointer. A and B click, Start acts as Escape, and so does Android's Back button. |
| `TouchInput` | `util/touch_input.gd` | A long press is a right click. Pan, pinch and twist gestures are sent as signals for the cameras. |
| `Music` | `audio/music_director.gd` | `MusicDirector`, which plays the soundtrack segments. The shell sets `Music.import_dir`. |

Some other global state lives in static variables instead of autoloads:
- `UserSettings.path` (`user://settings.cfg`)
- `SaveGame.dir` (`user://saves`)
- `ChallengeProgress.path` (`user://progress.cfg`)
- `ModContent.dirs` (the enabled mods' folders, in load order)

Outside `game/`, `mods/examples/` holds the example mods (content, theme, code) that the tests also load.

Tests point these at scratch files.

## Startup flow

1. **Importer.** The main scene is `res://scenes/importer/importer.tscn` (`ImporterScreen`). It first applies `UserSettings`. With the user argument `--smoke` it prints a line and quits; `tools/build.sh` uses this for its export smoke test.
2. **Forward check.** It forwards straight to `scenes/shell/shell.tscn` when both of these are true:
   - `ImportJob.has_current_import("user://import")` passes.
   - `ui/shell/main/layout.json` exists in the import.
3. **Import.** Otherwise the player picks a folder or a disc image, and `ImportJob.run()` works on its own `Thread`. `_process` polls `get_progress()`, and Cancel calls `ImportJob.cancel()`. A run with no errors and no cancel forwards to the shell. "Open viewer" opens `scenes/viewer/viewer.tscn` instead.
4. **Shell.** `shell.gd` globalizes `import_dir` and loads `Scenario.levels()` and the shell string tables. It plays `OriginalIntro` if `UserSettings.original_intro()` is set, then shows the original screens through `UiScreen.load_screen(import_dir, "shell/<key>")`. The `_ROUTES` table says which button leads to which screen.
5. **World.** `_start_world()` does this:
   - It shows `loadprogress` and waits two frames.
   - It instantiates `world_view.tscn` **as a child of the shell** (no scene change) and calls `set_import_dir()`.
   - It then calls `select_level()` for Instant Action, `load_game(save)` for Load Game, or `start_challenge(run)` for a challenge.
   - If that fails, it frees the view and shows the menu again with a message.
   - On `quit_requested` it frees the view and shows `main` again, or `challenge` after a challenge.
6. **Re-import.** The ST-Neo settings page calls `ImporterScreen.reimport(tree)`. This reopens the importer and keeps it open, even when the current import is valid.

## How the import directory is found

The import directory is always `user://import`. It is set as a default in `ImporterScreen._OUT_DIR`, `shell.gd` (`@export var import_dir`), `WorldView.import_dir`, and the viewer and browser scenes. On Linux that is `~/.local/share/godot/app_userdata/ST-Neo/import`.

Ways to override it:
- **Command-line importer:** `importer/import_cli.gd` takes an output directory as its second argument.
- **WorldView run on its own:** it reads `--import-dir=PATH` from the user arguments, but only if nobody called `set_import_dir()` first.
- **Tests:** they read the `ST_IMPORT` environment variable.
- **Dev tools:** the `game/tools/*.gd` scripts take `<import_dir>` as an argument.

Loaders never hard-code the location. They take the import directory as a parameter and turn `user://` into an absolute path with `Paths.absolute()` (`util/paths.gd`). See [Import Pipeline](Import-Pipeline).

## Two UIs on one game

**Original UI.** `UiScreen` builds a screen from `ui/<area>/<screen>/layout.json` on the original's 800x600 canvas. Each `UiWidget` emits `widget_pressed(name, instance)`. Fixes for individual screens live in `ScreenFixups`, so `UiScreen` itself never names a screen. The shell always uses these screens. ST-Neo adds its own settings page (`NeoSettingsPage`) and a few buttons on top.

**Modern UI.** This is `ui/modern/`: `ModernHud`, the `ModernWindow` subclasses and `ModernTheme`. It has four themes (Glass, Aero, Chunky, Notebook), is drawn entirely in code and uses no original art. See [docs/modern_ui.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/modern_ui.md).

**How they share the game:**
- The theme comes from `[ui] theme` in `user://settings.cfg`. The default is `original` on desktop and `chunky` on Android.
- `WorldView.set_ui_theme(id, accent)` swaps only the HUD. The school, the clock and any open menus stay as they are.
- `WorldView` owns the game state (`BuildSession`, `SchoolSim`, `Crowd`).
- `ModernHud` only displays state (`show_state`, `set_model` with a `ModernBuildModel`) and emits signals such as `speed_requested`, `action_requested` and `place_requested`.
- `WorldView` connects those signals to the same handlers the original HUD uses, so there is no game logic in the modern UI.
- Menus that the modern UI does not have yet open the original screen on top of it.

## Tests

Tests live in `game/tests/test_*.gd`. Each test file extends `TestCase` and uses `check()`, `check_eq()` and `skip()`. The runner is `tests/run.gd`:

```
"$GODOT" --headless --path game --import      # once, and after adding class_name scripts
"$GODOT" --headless --path game -s res://tests/run.gd
```

- Any engine or script error during a test fails it. A test that triggers errors on purpose sets `expected_errors`.
- `ST_DATA` points to extracted disc files and `ST_IMPORT` to an import directory. Tests that need them skip when they are unset. Other tests use synthetic data written to `TestCase.tmp_dir()`.
- `ONLY=a,b` runs only the test files whose name contains `a` or `b`.
- `SHARD=i/n` runs every n-th test, starting from test i.
- `tools/test_parallel.sh [N]` starts N shards; the default is half the CPU cores. It prints failures, leaks, the five slowest tests and the summed totals, and passes `ST_DATA`, `ST_IMPORT` and `ONLY` through. Set `GODOT` to your Godot binary.

## Tools

**`tools/` (Python 3, standard library only, run with `python3 -I`):**

| Tool | What it does |
|---|---|
| `bin2iso.py` | Converts a raw `.bin` rip to an `.iso` |
| `isextract.py` | Extracts the InstallShield cabinets |
| `tex2png.py`, `bin2png.py`, `mesh2obj.py` | Reference decoders. Their `--manifest` mode prints oracles that the importer tests compare against. |
| `skel_preview.py` | Previews skeletons |
| `build.sh` | Exports Windows, Linux and macOS builds (Android when its SDK is present), then smoke-tests the Linux build |

**`game/tools/` (Godot scripts, need a window):**
- Screenshot scripts: `shot_scene.gd`, `shot_original_ui.gd`, `shot_modern_ui.gd`, `shot_pad.gd`, `shot_pad_menus.gd`. Each starts a matching `*_body.gd`, because a `-s` script compiles before the autoloads exist.
- Comparison scripts: `compare_ui.gd`, `compare_renders.gd`, `compare_world.gd`.

Next: [Import Pipeline](Import-Pipeline) · [Data Files](Data-Files)
