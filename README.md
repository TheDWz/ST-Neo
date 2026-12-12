# ST-Neo

A free, open-source, native remake of the engine for **School Tycoon** (2004, Cat Daddy Games),
built with Godot 4. 64-bit, for Windows, Linux and macOS, with no Wine or Proton.

**Bring your own copy.** ST-Neo contains no game data. It loads the models, textures, sounds,
music and rules from a School Tycoon disc (or a rip of one) that you own. We do not condone piracy,
and this repository will never host or link to game files.

ST-Neo is an unofficial fan project. It isn't affiliated with or endorsed by the original
developer or publisher. "School Tycoon" is used only to say which game's files ST-Neo reads.

## Playing ST-Neo

Download ST-Neo for Windows, Linux or macOS, start it, and point it at your School Tycoon disc (or a copy of it
you made). The first run imports the game files, which takes about a minute. [docs/PLAYING.md](docs/PLAYING.md)
covers each system, the import, settings, controls and troubleshooting.

## Status

Instant Action opens Farmland, Beach or City from the main menu. See [ROADMAP.md](ROADMAP.md) for the
current state of the simulation.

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
  in 90° steps, arrow keys, WASD, screen edges or middle-drag to pan).
- **From the command line** (the first command is needed once per checkout, to build Godot's script class cache):
  ```
  godot --headless --path game --import
  godot --headless --path game -s res://importer/import_cli.gd -- /path/to/SchoolV1.cue [out_dir]
  ```
- **Research tools:** in `tools/`; they are also the test oracles. Format notes are in [docs/formats.md](docs/formats.md).

## Controls

| | Mouse and keyboard | Gamepad |
|---|---|---|
| Pan | arrow keys, WASD, screen edges, middle-drag | right stick (analog), d-pad |
| Rotate | Q / E | LB / RB |
| Zoom | mouse wheel | LT out / RT in (hold to repeat) |
| Pointer | mouse | left stick |
| Click / right-click | left / right button | A / B |
| Escape | Esc | Start |

Any standard gamepad works (Xbox, PlayStation and Switch layouts, through Godot's joypad mapping). The pad pointer
wakes on the first gamepad input and steps aside as soon as the mouse moves.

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
unsigned apart from an ad-hoc signature) from the presets in `game/export_presets.cfg`, and checks that the Linux
build starts and reaches the importer (`ST-Neo.x86_64 --headless -- --smoke`). The exports hold the game code
only: no tests, no tools and no game data; players import their own disc on first run.

CI (`.github/workflows/ci.yml`) runs the tests without game data on Linux and Windows for each push to `main`
and each pull request, builds the three exports as artifacts and starts the Windows one. macOS (tests and a
start of the export) runs only on tags and manual runs.

## Contributing

See [AGENTS.md](AGENTS.md). The rules there apply to humans too, above all: never commit game files.

## Credits

- **AlphaYellow**: the School Tycoon Widescreen & FOV Fix
  ([AlphaYellowWidescreenFixes](https://github.com/alphayellow1/AlphaYellowWidescreenFixes), MIT). Its source
  confirmed how the original's camera field of view works, which ST-Neo's widescreen camera builds on.
- **Fonts of the modern UI**: Inter, Noto Sans, Fredoka, Kalam and Nunito, all under the SIL Open Font License 1.1
  (licence texts in `game/ui/modern/fonts/`).

## License

[GPL-3.0-or-later](LICENSE). Anyone who distributes a modified version must publish its source
under the same license.
