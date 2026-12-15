# Testing and tools

All tests are headless GDScript in `game/tests/`. The render tools in `game/tools/` need a GPU and a window. Builds come from `tools/build.sh`. You need Godot 4.8, set as `GODOT` below.

## Running the tests

```
"$GODOT" --headless --path game --import              # once, and again after adding a class_name script
"$GODOT" --headless --path game -s res://tests/run.gd
GODOT=/path/to/godot tools/test_parallel.sh [N]        # N shards in parallel (default: half the cores)
```

The `--import` step builds the global class cache. Without it, new `class_name` scripts do not resolve.

### The runner (`game/tests/run.gd`)

- Runs every `test_*` method in every `res://tests/test_*.gd` except `test_case.gd`.
- Waits one frame before it starts, so nodes a test adds are inside the tree.
- If a test file fails to compile, the runner prints `FAIL <file> (does not compile)`.
- Engine and script errors fail a test. An `ErrorCounter` logger counts every error a test raises; if that count differs from the test's `expected_errors`, the test fails.
- Prints `ok`, `FAIL` (with each failure message) or `SKIP` (with the reason) for each test. It also prints the time of any test that took over 5 s, then a summary line. The exit code is 1 if anything failed.
- Deletes the scratch directory `TestCase.tmp_dir()` at the end.

| Env var | Read by | Effect |
|---|---|---|
| `ONLY=a,b` | `run.gd` | Run only test files whose name contains `a` or `b` |
| `SHARD=i/n` | `run.gd` | Run every n-th test method, starting at index i |
| `ST_DATA` | `TestCase.st_data()` | Path to an extracted copy of the disc files |
| `ST_IMPORT` | Each test, via `OS.get_environment("ST_IMPORT")` | Path to an import folder |
| `GODOT` | `test_parallel.sh`, `build.sh` | Path to the Godot binary |

- `tools/test_parallel.sh` starts N runs, each with `SHARD=i/N`, and passes `ONLY`, `ST_DATA` and `ST_IMPORT` through to them. It then prints the failures, any "leaked" lines, the five slowest tests and the summed totals. It exits non-zero if a test failed or a shard did not report.
- If `ST_DATA` and `ST_IMPORT` are not set, the tests that need game data call `skip()`. The rest of the suite runs on synthetic data and fixtures (`game/tests/fixtures/`).
- To make an import folder for `ST_IMPORT`, run `"$GODOT" --headless --path game -s res://importer/import_cli.gd -- <source> [out_dir]`.
- The test runner never loads the player's mods (`ModLoader` skips its start under `tests/run.gd`); mod tests start their own loader on a temp folder or set `ModContent.dirs`, and `mods/examples/` doubles as their fixtures.
- None of the test scripts read `XDG_DATA_HOME`. `tools/build.sh` uses it for two things: to find the export templates, and to give the export smoke run an empty `user://`. Tests keep their scratch files under `OS.get_user_data_dir()/test_tmp/<pid>`, so parallel runs do not collide.
- The README says the CI workflow (`.github/workflows/ci.yml`) is switched off for now. Run the suite locally before opening a pull request.

## Writing a test

Each test file extends `TestCase` (`game/tests/test_case.gd`). Every method whose name starts with `test_` is one test.

| API | Use |
|---|---|
| `check(cond, msg)` | Records a failure if `cond` is false |
| `check_eq(actual, expected, msg)` | Records a failure showing the expected and actual values |
| `skip(reason)` | Marks the test as skipped |
| `expected_errors` | Number of engine errors the test raises on purpose |
| `TestCase.st_data()` | Value of `ST_DATA`, or `""` if unset |
| `TestCase.tmp_dir()` | Scratch directory for this process |

Patterns used in the existing tests:

- **Waiting for frames:** a test may `await`. `test_modern_ui.gd` has a local helper, `_frames(n)`, that awaits `process_frame` n times. It is not part of `TestCase`, so copy it if you need it.
- **Settings:** point `UserSettings.path` at a file in `tmp_dir()`, then restore it at the end (see `_scratch` and `_restore` in `test_settings.gd`).
- **Fake input and output:** replace `sink` on `TouchInput`, `PadCursor` or `UiSounds` to capture synthesised events or sound names. Set `UiMetrics.touch_override`, `dpi_override` or `safe_override` to simulate a phone. Reset each one afterwards.
- **Fake clocks:** call `MusicDirector.advance()`, `WorldSounds.tick()` and `AmbientSound.tick()` directly, and seed their `rng`.
- **Game data:** if a test needs it, call `skip()` when `st_data()` or `ST_IMPORT` is empty. Never commit game files or anything made from them (see AGENTS.md).

## Render and comparison tools (`game/tools`)

These tools need a window and cannot run with `--headless`. Their output shows the player's own game files, so keep it out of the repo. Most entry scripts only add a `*_body.gd` node, because a `-s` script compiles before the autoloads exist.

| Script | Arguments after `--` | Output |
|---|---|---|
| `shot_modern_ui.gd` | `<import_dir> <out_dir> <height> [window=… place=… width=… dpi=… inset=l,t,r,b] [theme …]` | Farmland with the modern HUD, for each theme (the built-in four if none are given; `original` and mod theme ids work too), or with a chosen window open (`student`, `finances`, `settings`, `mods`, `story`, `building`, `school`, …). `place=<def id>` places that building for `building`. `dpi=` renders as a touch device; `inset=` simulates a safe area |
| `shot_original_ui.gd` | `<import_dir> <out_png> <W>x<H> <dpi> [screen:widget[:i] …]` | The original HUD at phone or tablet size with touch on. Steps: `tap=`, `pad=`, `chord=`; `SHOT_PAD_SET=xbox\|deck` renders as a pad player instead |
| `shot_pad.gd`, `shot_pad_menus.gd` | `<import_dir> <out_dir> <W> <H> <theme> <xbox\|deck>` | Pad placing, the paused controls panel, and the modern pad menus |
| `shot_scene.gd` | `<import_dir> <out_dir> [screen:widget …]` | Main menu and world at 1920x1080. `SHOT_SAVE=` loads a save first; `SHOT_SHELL=<screen>[:<button>...]` opens a shell screen and presses our buttons on it, or calls a shell method (e.g. `neosettings:_open_mods:Settings`) |
| `compare_world.gd` | `<import_dir> <sheet.png>` | Each map zoomed out and in, under reference shots from the tutorial |
| `compare_ui.gd` | `<import_dir> <out_dir> <screen>=<ref.png> …` | `UiScreen` renders next to local reference screenshots |
| `compare_renders.gd` | `<import_dir> <sheet.png>` | One model per building category next to the original's build-menu render |

Example: `godot --path game -s res://tools/shot_modern_ui.gd -- <import> <out> 1080 width=2400 dpi=420 inset=96,0,96,0` renders a phone.

If you have no display, run the tool under `gamescope --backend headless … --rendering-driver vulkan`. The header of `shot_modern_ui.gd` shows the full command.

## Building and exporting

`GODOT=/path/to/godot tools/build.sh [out_dir]` (default `build/`, which git ignores):

1. Runs `--import`.
2. Exports the presets **Windows** (`ST-Neo.exe`), **Linux** (`ST-Neo.x86_64`) and **macOS** (`ST-Neo.zip`), and fails if any of them is missing.
3. Exports **Android** (`ST-Neo.apk`, signed with the debug key). This step is skipped, with the reason printed, when the SDK (`ANDROID_HOME`), the `android_release.apk` template or the keystore (`GODOT_ANDROID_KEYSTORE_DEBUG_*`) is missing.
4. Smoke-tests the Linux build: it runs `--headless -- --smoke` with a fresh `XDG_DATA_HOME` and expects the line `ST-Neo smoke: importer reached`.

`game/export_presets.cfg` sets `exclude_filter="tests/*, tools/*"` on every preset, so exports contain only game code and no game data.

## Other scripts (`tools/`)

- `tools/lint.sh`: runs gdlint over the game's GDScript with `game/gdlintrc` (120-character lines, files under 1,000 lines). It needs gdtoolkit 4 (`uv tool install "gdtoolkit==4.*"` or `pip install "gdtoolkit==4.*"`). It exits non-zero on any problem. Keep it at 0. A file over 1,000 lines carries `# gdlint: disable=max-file-lines` on its first line until it is split.
- `tools/make_mod.sh <mod folder> [out.zip]`: packs a code mod's `code/` into `code.zip` and the mod into a zip to share ([Making a Mod](Making-a-Mod)).
- `tools/publish_wiki.sh`: pushes `docs/wiki/*.md` to this wiki; pages removed there are removed here. Android settings are described in [Input and Platforms](Input-and-Platforms).
