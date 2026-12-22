# ST-Neo

A free, open-source, native remake of the engine for **School Tycoon** (2004, Cat Daddy Games),
built with Godot 4.8. 64-bit, for Windows, Linux, macOS and Android, with no Wine or Proton.

**Bring your own copy.** ST-Neo contains no game data. It loads the models, textures, sounds,
music and rules from a School Tycoon disc (or a rip of one) that you own. We do not condone piracy,
and this repository will never host or link to game files.

ST-Neo is an unofficial fan project. It isn't affiliated with or endorsed by the original
developer or publisher. "School Tycoon" is used only to say which game's files ST-Neo reads.

## Playing ST-Neo

Download the build for your system from the [Releases page](https://github.com/TheDWz/ST-Neo/releases): Windows
(`ST-Neo.exe`), Linux (`ST-Neo.x86_64`), macOS (`ST-Neo.zip`) or Android (`ST-Neo-arm64.apk`, sideloaded). Start it and
point it at your School Tycoon disc, a disc image (`.iso`, `.bin`/`.cue`), an installed copy, or a `.zip` of any of
them. The first run imports the game files, which takes about a minute. [docs/PLAYING.md](docs/PLAYING.md) covers
each system, the import, settings, controls and troubleshooting.

## Controls

| | Mouse and keyboard | Gamepad |
|---|---|---|
| Pan | arrow keys, screen edges, middle-drag | right stick (analog), d-pad |
| Rotate | Q / E | LB / RB |
| Zoom | mouse wheel | LT out / RT in (hold to repeat) |
| Pointer | mouse | left stick |
| Click / right-click | left / right button | A / B |
| Escape | Esc | Menu (Start) |

Any standard gamepad works (Xbox, PlayStation and Switch layouts, through Godot's joypad mapping). In both the original
and the modern interfaces the pad plays the whole HUD: X and Y open its menus, the bumpers switch between them and the d-pad moves a
highlight (full layout in [docs/PLAYING.md](docs/PLAYING.md)); it has Steam Deck button icons and runs on a Steam Deck
through Steam. The pad pointer wakes on the first gamepad input and steps aside as soon as the mouse moves. On a
touchscreen (phones, tablets, and Windows or Linux touch screens) a tap clicks, one finger pans, two fingers pinch to
zoom and twist to turn, and a long press is a right
click: see [docs/touch.md](docs/touch.md).

## Status

**The current release is 1.2.5.** 1.0 (December 2026) was the first public release, 1.1 added full controller
support, 1.2 added mods, 1.2.1 fixed an Android crash and added save import and export, 1.2.2 updates itself
from inside the game and lets mods have settings, 1.2.3 fixed see-through effects in interiors and made nurse
and detention visits trips, 1.2.4 added multiplayer over IP and fixed days running at double speed, and 1.2.5
fixes a freeze in the hire window and Windows and Linux players' schools drifting apart. The whole game plays: Instant Action on Farmland, Beach and City, the 27
challenges, the tutorial, saving and loading, students and staff with their needs, classes, comments and
newspaper, disasters, fires and illness, building interiors, the original's music, sounds and interface, and the
star rating and report card, matched against the original wherever it could be measured. On top of the
original's look there are four modern interfaces (Glass, Aero, Chunky, Notebook), any resolution and widescreen,
gamepad and touch controls, and an Android build. See [ROADMAP.md](ROADMAP.md) for what each milestone covered
and what is known to differ.

## Mods

From 1.2, ST-Neo has mods: new buildings with their own models, classes, staff jobs, student types, student
storylines and UI themes, and code mods made in the Godot editor that can change almost anything. Install them
from **Settings → Mods** (Install from file, or drop a `.zip` in the mods folder), turn them on and restart.
Mods that run code are marked and ask before they turn on. Mods are made by players, not by the ST-Neo project:
only use mods you trust. How to install and make them: the [wiki](https://github.com/TheDWz/ST-Neo/wiki), starting
with the [Modding Guide](https://github.com/TheDWz/ST-Neo/wiki/Modding-Guide) and
[Making a Mod](https://github.com/TheDWz/ST-Neo/wiki/Making-a-Mod). Working examples are in
[mods/examples/](mods/examples).

## For developers

- **How the game works:** the [wiki](https://github.com/TheDWz/ST-Neo/wiki) explains the architecture, the import,
  the data files, the simulation, saves, the UI and the tools. Its pages live in [docs/wiki/](docs/wiki) and are
  published with `tools/publish_wiki.sh`.

- **In Godot:** open `game/` and run it. The first screen imports your disc (drive, `.iso`, `.bin`/`.cue`,
  an installed copy, or a `.zip` of either) into `user://import/`: models as `.glb`, textures and UI images as PNG, sounds and music as
  WAV, and game rules and text as JSON. A full import takes about 40 seconds. The main menu opens when
  the import finishes and opens directly on later launches while the import is current.
- **Asset viewer:** once your disc is imported, launch the viewer directly:
  ```
  godot --path game res://scenes/viewer/viewer.tscn
  godot --path game res://scenes/viewer/viewer.tscn -- --import-dir=/path/to/import
  ```
  It has four tabs: **Models** (all 306 models with part visibility toggles and the original build-menu renders),
  **Audio** (sounds, `.sndt` tables and music), **Particles** (live preview of all 94 `.psys` systems) and
  **World** (the Beach, City and Farmland maps with the game's camera: wheel or buttons to zoom, Q/E to rotate
  in 90° steps, arrow keys, screen edges or middle-drag to pan).
- **From the command line** (the first command is needed once per checkout, to build Godot's script class cache):
  ```
  godot --headless --path game --import
  godot --headless --path game -s res://importer/import_cli.gd -- /path/to/SchoolV1.cue [out_dir]
  ```
- **Research tools:** in `tools/`; they are also the test oracles. Format notes are in [docs/formats.md](docs/formats.md).

## Playing the original today

On Windows 10/11, the original game can run with a few tweaks: see [windows-kit/](windows-kit/README.md).

## Tools (Python 3, no dependencies)

```
python3 -I tools/bin2iso.py SchoolV1.bin              # -> SchoolV1.iso
7z x SchoolV1.iso -odisc                              # or mount the ISO
python3 -I tools/isextract.py disc extracted          # unpack + verify the game files
python3 -I tools/tex2png.py extracted/Data/Textures/studentshadow.tex out.png
python3 -I tools/mesh2obj.py extracted/Data/Buildings/Academic/Art/Large/Art_Large_Exterior.mesh out/
python3 -I tools/bin2png.py extracted/Data/UI/SHELL/Main/Main.bin out/
```

## Building ST-Neo

For developers. You need Godot 4.8 and its export templates (Editor → Manage Export Templates, or unpack
`Godot_v4.8-stable_export_templates.tpz` into Godot's `export_templates/4.8.stable` folder). Then:

```
GODOT=/path/to/godot tools/build.sh [out_dir]          # default out_dir: build/ (ignored by git)
```

This exports Windows (`ST-Neo.exe`), Linux (`ST-Neo.x86_64`) and macOS (`ST-Neo.zip`, a universal `.app`,
unsigned apart from an ad-hoc signature) from the presets in `game/export_presets.cfg`, and Android
(`ST-Neo.apk`, signed with your debug key) when the Android SDK is installed (see [docs/android.md](docs/android.md)), and checks that the Linux
build starts and reaches the importer (`ST-Neo.x86_64 --headless -- --smoke`). The exports hold the game code
only: no tests, no tools and no game data; players import their own disc on first run.

Tests: `GODOT=/path/to/godot tools/test_parallel.sh` runs the suite without game data; with `ST_DATA` (your extracted
disc) and `ST_IMPORT` (an import folder) set it also runs the tests that check against the original's files. The CI
workflow (`.github/workflows/ci.yml`) is turned off for now, so run the tests locally before a pull request.

## How it's made

ST-Neo is built with [Claude Code](https://claude.com/claude-code). The project owner decides what the game should do,
plays it and reports what's wrong. Claude does the programming: it worked out the original's file formats, measures
the original's behaviour to write the tests the remake has to pass, plans each milestone for the owner to approve,
splits big features between sub-agents and reviews their work. Other tools: Godot, Python, Blender (for the example
mod's model) and a smaller coding model for simple tasks. No decompiled code is used: the game is rewritten from how
the original behaves and from its data files.

## Contributing

See [AGENTS.md](AGENTS.md). The rules there apply to humans too, above all: never commit game files.

## Credits

- **u/FoodAltruistic215** (Reddit): suggested that code mods ask again after their code changes, which they now do.
- **AlphaYellow**: the School Tycoon Widescreen & FOV Fix
  ([AlphaYellowWidescreenFixes](https://github.com/alphayellow1/AlphaYellowWidescreenFixes), MIT). Its source
  confirmed how the original's camera field of view works, which ST-Neo's widescreen camera builds on.
- **Controller button prompts**: [Xelu's Free Controller Prompts](https://thoseawesomeguys.com/prompts/) by Nicolae
  (Xelu) Berbece, Those Awesome Guys, updated by Paul Paun (CC0). The Xbox Series and Steam Deck sets are in
  `game/assets/pad_prompts/`.
- **Fonts of the modern UI**: Inter, Noto Sans, Fredoka, Kalam and Nunito, all under the SIL Open Font License 1.1
  (licence texts in `game/ui/modern/fonts/`).

## License

[GPL-3.0-or-later](LICENSE). Anyone who distributes a modified version must publish its source
under the same license.
