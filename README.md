# ST-Neo

A free, open-source, native remake of the engine for **School Tycoon** (2004, Cat Daddy Games),
built with Godot 4. 64-bit, for Windows, Linux and macOS, with no Wine or Proton.

**Bring your own copy.** ST-Neo contains no game data. It loads the models, textures, sounds,
music and rules from a School Tycoon disc (or a rip of one) that you own. We do not condone piracy,
and this repository will never host or link to game files.

ST-Neo is an unofficial fan project. It isn't affiliated with or endorsed by the original
developer or publisher. "School Tycoon" is used only to say which game's files ST-Neo reads.

## Status

The asset pipeline (M1), asset viewer (M2) and the three maps (M3) work. Nothing is playable yet. See [ROADMAP.md](ROADMAP.md).

- **In Godot:** open `game/` and run it. The first screen imports your disc (drive, `.iso`, `.bin`/`.cue`
  or an installed copy) into `user://import/`: models as `.glb`, textures and UI images as PNG, sounds and music as
  WAV, and game rules and text as JSON. A full import takes about 40 seconds.
- **Asset viewer:** once your disc is imported, click **Open Viewer** on the importer screen (or launch it directly):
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

## Contributing

See [AGENTS.md](AGENTS.md). The rules there apply to humans too, above all: never commit game files.

## Credits

- **AlphaYellow**: the School Tycoon Widescreen & FOV Fix
  ([AlphaYellowWidescreenFixes](https://github.com/alphayellow1/AlphaYellowWidescreenFixes), MIT). ST-Neo's
  world camera uses its widescreen method: the original's field of view is horizontal at 4:3 and is widened
  for wider screens so they show more to the sides (Hor+), with its FOVFactor and ZoomFactor settings for
  the zoom limits (`game/world/game_camera.gd`).

## License

[GPL-3.0-or-later](LICENSE). Anyone who distributes a modified version must publish its source
under the same license.
