# Import Pipeline

ST-Neo never ships School Tycoon's content. `ImportJob` (`game/importer/import_job.gd`) reads the player's own disc and writes everything the game needs to the import directory (`user://import`). Game code reads only from that directory. Startup is covered in [Architecture Overview](Architecture-Overview), and the formats of the content files in [Data Files](Data-Files).

## Accepted sources

`GameFiles.open()` and `ImportJob._inspect_source()` accept these sources:

| Source | How it is read |
|---|---|
| Disc image: `.iso` (2048-byte sectors), raw `.bin` (2352-byte sectors), `.cue` | `DiscSource`, then `CabReader` (InstallShield v6 `data1.hdr` + `dataN.cab`, inflated with `RawInflate`, MD5-checked) |
| A disc folder holding `data1.hdr` | Same as a disc image |
| An installed copy (a folder holding `Data/`) | Read from the folder directly |
| `.zip` holding an installed copy or a disc image | `ZipArchive`. A deflated image is first unpacked to `user://import_tmp`, after a free-space check, and deleted when the run ends. |

The importer only takes files under `Data/`. `GameFiles.normalize_path()` turns backslashes into `/` and **lowercases** the path. The `data/` prefix is then removed, so the import is a lowercase mirror of the disc's `Data/` tree. The one exception: wave names extracted from an `.sgt` keep the case they have inside the file.

The command-line importer works too:

```
godot --headless --path game -s res://importer/import_cli.gd -- <source> [out_dir]
```

## What `run()` does

1. **Sort.** Every `Data/` file is sorted into pass 1, the mesh pass, the saves, or skipped.
2. **Remove the old manifest.** `manifest.json` is deleted first, so a half-finished import can never look current.
3. **Pass 1.** Worker threads (processor count − 1, clamped to 1–8) handle textures, `.mob` files, text, string tables, music, fonts, UI containers and plain copies. Each worker is its own `Thread`, not `WorkerThreadPool`, because a full pool deadlocks the engine's own image work.
4. **UI layouts.** `UiLayout.emit_all()` writes one `layout.json` per UI screen.
5. **Music.** Each music WAV is turned into a QOA `.res`, on threads that run alongside the mesh pass.
6. **Mesh pass.** Each `.mesh` becomes a `.glb`, built from the PNGs that pass 1 wrote.
7. **Saves.** Each `.sts` becomes a `.stsave`. This needs `terrain/levels.json` from pass 1.
8. **Report and manifest.** `report.json` is always written. `manifest.json` is written only when there were no errors and no cancel.

## Converters

| Disc file | Code | Output in the import |
|---|---|---|
| `.tex` | `TexDecoder` (+ `Lzo1x`) | `<name>.png` |
| `.mob` | `MobReader` + `TexDecoder` | Folder `<name>.mob/` with `0.png`, `1.png`, … and `blend.json` (one blend mode per entry). Under `terrain/` the textures are scaled down to 256 px on the longest side (`TERRAIN_TEXTURE_MAX`). |
| `.mesh` | `MeshDecoder.parse_all` → `MeshBuilder.build` → `MeshBuilder.save_glb` | `<name>.glb` plus `<name>.nodes.json` |
| `.ini`, `.psys`, `.sndt` | `TextDecode.game_text` + `KvText.parse` | `<name>.json` |
| `.eng` | `TextDecode.eng` + `EngText.parse` | `<name>.json`: `{"version", "strings"}`, in file order |
| `.sgt` | `SgtExtract` + `MsAdpcm.to_qoa` | Folder `<name>.sgt/` with each embedded `<wave>.wav` and a `<wave>.res` (QOA `AudioStream`) |
| `fonts/*.cdf` | `CdfFont` | `<name>.res` (`FontFile`) |
| `ui/**/*.bin`, `main.bin` | `UiBin` | Folder `<name>.bin/` with `N.png`, `index.json` (image names, sizes, bounds) and `widgets.json` |
| `ui/shell/splash/tmovie.bin` | none | Copied unchanged; `IntroMovie` decodes it frame by frame |
| `.wav`, `.ogg`, `.tga`, `.jpg` | none | Copied unchanged |
| `.sts` | `StsReader.read` + `save_as` | `<name>.stsave` in the same folder, e.g. `challenges/games/` |
| `.spt`, `.aud`, `.nvo`, `.dat`, `.dll`, `catcore/*.bin`, unknown types | none | Skipped and listed in the report |

### Meshes

- **Threads.** `MeshBuilder.build()` uses `CpuMesh` and `CpuTexture`, so worker threads never touch the renderer.
- **Axes.** It converts the file's Z-up space to Godot's Y-up.
- **Rigs and animation.** It builds `Skeleton3D`/`Skin` rigs and `AnimationPlayer` clips.
- **Material names.** glTF cannot store some material data, so it is encoded in the material names:
  - `st_blend_<mode>` marks additive or multiply blending, taken from `blend.json`.
  - `st_lm_<page>_` marks a material lit by lightmap page `<page>`. The lightmap comes from `<name>_ltmap.mob/`, or from `datafiles/` for terrain.
- **Loop modes.** Clip loop modes go into the root's `st_clip_loops` extras.
- **`.nodes.json`.** One row per scene node: `mesh`, `id`, `world` (a 12-float file-space matrix), plus the node's data. The `kind` field is one of `xref`, `area`, `point`, `particles`, `sound` or `sun`. These rows are read by:
  - `World` (map attachments)
  - `Footprint` and `LotGrid`
  - `NavGrid`
  - `ActionPointDef.points_in()`
  - `InteriorView`
  - `EventView`

### UI

Each UI `.bin` becomes a folder of PNGs plus widget records. `UiLayout.emit_all()` then writes `ui/<area>/<screen>/layout.json` for every screen under `ui/shell/` and `ui/ingameui/`, and one for `ui/global/`. It combines the decoded widgets with screen origins measured from the original. Container details are in the "UI containers" section of [docs/formats.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/formats.md).

## Import directory layout

| Path | Contents |
|---|---|
| `manifest.json` | `importer_version`, `source_label`, `files` (each `data/...` path with its byte size) |
| `report.json` | `source`, `label`, `started`, `seconds`, `cancelled`, `imported`, `skipped`, `unsupported`, `errors` |
| `simulation.json`, `groundskeeping.json` | Game rules (`SimRules`) |
| `buildings/<group>.json`, `buildings/decorative/<group>.json` | Building and decoration definitions |
| `buildings/<group>/…` | `.glb`, `.nodes.json`, `*_materials.mob/`, `*_ltmap.mob/` |
| `buildings/actionpoints/**.json` | Action point definitions |
| `people/students.json`, `staff.json`, `studenttraits.json`, plus model folders | People |
| `terrain/levels.json`, `terrain/<map>/`, `terrain/sky.glb` | Levels and map models; terrain lightmaps are in `<map>/datafiles/` |
| `scenario/<map>.json` | Per-map scenario settings |
| `challenges/challenges.json`, `challenges/<easy\|medium\|hard>/*.json`, `challenges/games/*.stsave` | Challenges and their starting schools |
| `ui/*.json` | String tables |
| `ui/shell/<screen>/`, `ui/ingameui/<screen>/`, `ui/global/` | `layout.json` plus `<container>.bin/` folders |
| `fonts/*.res` | Bitmap fonts |
| `sounds/<category>/…` | WAV/OGG files and `.sndt` JSON |
| `sounds/music/<segment>.sgt/` | Music WAVs and their QOA `.res` copies |
| `particles/*.json` | Particle systems and their textures |
| `objects/<name>/` | Disaster, wrench and selection-box models (`EventView`, `SelectionBrackets`) |
| `textures/` | Shared textures, e.g. `emoticon/` (`Crowd`), `pathtextures/` and `lawntextures/` |

Some files are imported but not read by game code yet, for example `html/` and `updater.json`.

## Import versions and re-importing

`ImportJob.IMPORTER_VERSION` is currently `19`.

- **`has_current_import(out_dir)`** checks that `manifest.json` exists and has that version, without needing the disc. The importer screen uses it to skip straight to the shell.
- **`is_current(source, out_dir)`** also checks that the source lists exactly the same `Data/` paths and byte sizes as the manifest. If it does, `run()` returns the stored `report.json`, and the UI shows "Already imported" with an "Import again" button.
- **"Import again"** first deletes the whole import directory (`ImportJob.remove_dir_recursive()`).

**Raise `IMPORTER_VERSION` whenever a converter's output changes.** Older imports then stop counting as current, and the player is sent back to the importer. The settings page's re-import button calls `ImporterScreen.reimport()`, which keeps the importer open even when the import is current. The import only writes inside `user://import`; mods live in `user://mods` and are merged over it at run time (`ModContent`), so a re-import keeps them.

## Reaching imported files from game code

- **Import directory as a parameter.** Loaders take it as a parameter, e.g. `BuildingCatalog.load_from(import_dir)`. Each loader file has its own copy of the static `_resolve_path()`, about 18 identical copies: it globalizes `user://` and `res://` and trims a trailing `/`. Copy it as-is if your new loader needs one.
- **Game paths.** `Scenario.map_game_path(import_dir, game_path, ext)` turns a path as the data files write it (e.g. `Data\Buildings\X\Y.mesh`) into the import's lowercase path with a new extension. `BuildingCatalog.glb_path()` and `PeopleCatalog.glb_path()` call it with `.glb`. `World` and `SoundTriggers` call it with `.json` for `.psys` and `.sndt` files.
- **Models.** Always use `MeshBuilder.load_glb(path)`, never `load()`. It puts back the blend and lightmap materials, adds mipmaps, hides LOD copies and restores the animation loop modes.
- **Images.** Use `Image.load_from_file()` + `ImageTexture.create_from_image()`. Imported PNGs are not Godot resources.
- **Sound.** Use `AudioCatalog.load_stream({"path": ...})` from `viewer/audio_catalog.gd`. It loads OGG, PCM WAV and MS-ADPCM WAV, detecting the format from the file. `AudioCatalog.path_for_detail()` picks a `<name>_hi` variant when one exists. Music is the exception: `MusicDirector._stream()` loads `sounds/music/<segment>.sgt/<wave>.res` with `ResourceLoader.load()`.
- **Fonts.** `UiScreen` loads the `.res` fonts with `load()`.
