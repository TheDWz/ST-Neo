# ST-Neo M1: Asset pipeline

## Context
ST-Neo (`~/Projects/ST-Neo`, private `TheDWz/ST-Neo`, GPL-3.0) is a Godot 4.7 remake of School Tycoon
that loads everything from the player's own disc. M0 shipped research tools and format notes. M1 turns
a player's disc, ISO, BIN or install folder into assets Godot can use, so M2+ have content to work with.
**Done when:** every file on the disc imports without errors, and a report lists anything deliberately
skipped.

## What the disc holds (surveyed from the extracted files)

| Type | Count | State | M1 action |
|---|---|---|---|
| `.wav` | 1023 | Plain 16-bit PCM (22/44 kHz) | copy as-is |
| `.tga` / `.jpg` / `.ogg` | 65 / 3 / 1 | Standard | copy as-is |
| `.mob` | 411 | **Texture containers**: entries `TextureN.map` + offset/size, `_materials.mob` + `_LtMap.mob` (lightmaps) per mesh. Blobs probably LZO like `.tex` | RE → PNG |
| `.mesh` | 306 | Uncompressed, versions 52/53/55: header (version, vertex count, face count), bounds, named scene nodes ("Scene Root"), u16 indices, float positions | RE → `.glb` |
| `.ini` | 179 | Text with `//` comments and `;` terminators (Godot's ConfigFile can't parse it) | parse → JSON |
| `.tex` | 160 | Decoded (`tools/tex2png.py`) | → PNG |
| `.psys` / `.sndt` | 94 / 64 | `key = value` text | parse → JSON |
| `.bin` | 60 | UI screens (53 in `Data/UI`): name, offset table, embedded image blobs | M1: list the container and extract images. Layout meaning waits for M6 |
| `.eng` | 27 | UTF-16LE `KEY="value"` string tables | parse → JSON |
| `.sgt` | 23 | DirectMusic segments with embedded RIFF WAVs | extract WAVs |
| `.sts`, `.spt`, `.aud`, `.nvo`, `.cdf`, `Path.dat`, `nvlinker.dll` | — | Saves, music script, shaders, fonts, terrain paths | **skip in M1**, listed in the report (handled in M7 / M8 / M6 / M3) |

## Approach
- **Python first for unknown formats.** `tools/` keeps one dependency-free reference decoder per
  format: quick to iterate, and it becomes the **test oracle**.
- **Godot importer in GDScript** (`game/`), ported from the oracles. Each port must produce output
  identical to the oracle (same pixel/vertex/byte hashes).
- **Native code only if measured** (user decision): import time is measured after phase B/C. If a
  full import takes over ~60 s, add a small C++ GDExtension for raw-deflate and LZO1X only (vendored
  miniz + our LZO), and stop to plan per-platform builds.
- Output in `user://import/` mirroring `Data/` paths: PNG, WAV, `.glb` (Godot's `GLTFDocument`
  writes these at runtime, and they also open in Blender for checking), JSON for text formats, plus
  `manifest.json` and `report.json`.

## Phases

**A. Godot skeleton (me)**
- `game/project.godot` (4.7, standard renderer), `game/importer/`, `game/tests/`.
- Test runner with no add-on: `godot --headless --path game -s res://tests/run.gd`. It finds
  `test_*.gd` files, calls their `test_*` methods, exits non-zero on failure, and skips data tests when
  `ST_DATA` is unset.
- Add the Godot run/test commands to `AGENTS.md`. Godot binary:
  `~/.local/share/Steam/steamapps/common/Godot Engine/godot.x11.opt.tools.64`.

**B. Disc access in GDScript (delegate → Gemini Neon via `agy`)**
- `DiscSource`: open a folder (mounted disc or install), an `.iso`, or a `.bin`/`.cue` (2352-byte
  sectors, data at 16/24 by mode byte, as in `tools/bin2iso.py`). A minimal ISO9660 directory reader
  gives `list()` / `read(path)`.
- `CabReader`: port of `tools/isextract.py` (descriptor layout in `docs/formats.md`), verifying every
  file's MD5 with `HashingContext`.
- **Raw-deflate spike first:** Godot has no raw-inflate API. Try `StreamPeerGZIP`
  (`start_decompression(true)`) fed a 2-byte zlib header plus the raw chunk with no trailer. Output
  arrives before the missing checksum would be checked. If that fails or is slow, it's the native-code gate.
- Oracle: the cab's own MD5s (2486/2486) and file list = `isextract.py --list`.

**C. Decoders**
1. `.tex` → Image (delegate → DeepSeek via `opencode-worker`): port LZO1X and the header from
   `tools/tex2png.py`. Oracle: pixel MD5s match the Python output for all 160 files.
2. Text formats (delegate → DeepSeek, one batched ticket): `.ini` (sections, `//` and `;` handling,
   values kept as strings), `.eng` (UTF-16LE), `.psys`, `.sndt` → Dictionaries/JSON, plus a Python
   twin of each so the outputs can be compared. Check: all 179+27+94+64 files parse, and JSON matches
   the Python twin.
3. `.sgt` → WAVs (delegate → DeepSeek): walk the RIFF chunks and pull out each embedded `RIFF…WAVE`
   with its name. Check: every extracted WAV loads with `AudioStreamWAV.load_from_buffer`; count per
   file logged.
4. `.mob` (me: reverse engineering): decode the entry table and blob compression in Python
   (`tools/mob2png.py`), and match textures to mesh material slots. Verified = all 411 decode. Then
   port (delegate → DeepSeek with the oracle).
5. `.mesh` (me: reverse engineering): decode the header, node tree, vertex layout (position / normal /
   UV / lightmap UV), index lists and material references in `tools/mesh2obj.py`. Check visually by
   importing OBJs into Blender (MCP) next to the decoded textures. Verified = all 306 decode with
   strict asserts. Then port (delegate → Gemini Neon) → `ArrayMesh` → `.glb`.
6. UI `.bin` containers (me: RE, kept narrow): entry table and image extraction only.

**D. Importer UI + report (delegate → Gemini Neon, built on my scene stub)**
- First-run scene: pick a source (FileDialog: folder / `.iso` / `.bin`/`.cue`), a progress bar, and
  a background `WorkerThreadPool` so the UI stays responsive. Writes `user://import/…`,
  `manifest.json` (source label, file hashes, versions) and `report.json` (imported, skipped by
  type with reason, errors).
- Re-running is idempotent: skip if the manifest matches.

**E. Docs + close-out (me)**
- `docs/formats.md`: full `.mob`, `.mesh`, `.bin`, `.sgt` specs and verified counts. Tick M1 in `ROADMAP.md`.

## Delegation rules
- Every ticket: exact files to touch, the oracle/command that proves it, and AGENTS.md's hard rules
  (no game data or derived files in git; no disassembly).
- DeepSeek (`opencode-worker` skill): small mechanical ports and parsers. Gemini Neon (`agy -p …`
  run in the repo): medium, well-specified modules (DiscSource/CabReader, mesh port, importer UI).
- I do all reverse engineering, architecture, and review of every diff, and I run the oracles myself
  before committing. Commits go to feature branches, merged to `main` per phase.

## Verification (end of M1)
- `godot --headless --path game -s res://tests/run.gd` with `ST_DATA` set: all tests pass. Each
  decoder test checks the Python oracle's hashes.
- Headless full import from `SchoolV1.bin`, then from the extracted folder: `report.json` shows 0
  errors, and the skip list is exactly the types above. Import time is recorded (native-code gate).
- Spot check: open a building `.glb` with its textures in Blender and in a throwaway Godot scene; play
  a music WAV.
- `git ls-files` contains no game data or derived files.

## Progress log
- **2026-12-09, Phase A done:** `game/` skeleton, test runner (`tests/run.gd`, which fails tests on any
  engine/script error), `RawInflate`.
- **2026-12-09, raw-deflate gate PASSED:** `RawInflate` (StreamPeerGZIP + zlib header, no trailer,
  feed/drain loop) inflated all 2200 compressed cab files of the retail disc with matching MD5s:
  526.6 MB in 4.7 s (113 MB/s) in pure GDScript. No native code needed for cabs. Note for CabReader:
  skip `HashingContext.update()` on empty files (Godot errors on zero-length updates). The LZO speed
  gate is still open (measured once `.tex`/`.mob` are ported).
- **2026-12-09, Phase B done (Gemini):** `DiscSource` (folder / `.iso` / raw `.bin` / `.cue`),
  `CabReader`, `GameFiles`. A full disc read with MD5 checks takes 4.8 s from the ISO, 5.7 s from the BIN.
- **2026-12-09, decoders C1–C3 done (DeepSeek):** `TexDecoder` + `MobReader` (all 5688 textures match the
  `tex2png.py --manifest` oracle; about 20 s for two LZO passes over all of them, so the LZO gate PASSED without native
  code). `TextDecode`/`KvText`/`EngText` (all 364 text files parse; the shipped `.psys` files need a
  stray-`}` / implicit-close rule). `SgtExtract` + `MsAdpcm` (byte-identical to ffmpeg on all 53 waves; 4 M
  samples/s, so music is decoded at play time).
- **2026-12-09, `.mesh` and UI `.bin` reverse-engineered (me):** `tools/mesh2obj.py` parses all 306 meshes
  (1653 sub-meshes) exactly to EOF, with lightmap UVs; checked in Blender. `tools/bin2png.py` decodes 3214 of
  3384 UI images; the rest (the logo animation and two hint boxes) are reported as unsupported. Specs are in
  `docs/formats.md`.
- **2026-12-09, Phase D done (Gemini) — M1 COMPLETE:** `ImportJob` (parallel workers, each with its own
  `GameFiles`; `.glb` export runs sequentially on the job thread because `ImageTexture`/`GLTFDocument` deadlock on
  pool threads while the caller waits), `import_cli.gd`, and the first-run importer scene. Verified:
  - from `SchoolV1.bin`: 2410 files imported, 50 skipped (with reasons), 170 unsupported UI images, **0 errors, 38.8 s**
  - from the extracted folder: 35.9 s
  - so the native-code gate is NOT needed
  - imported `.glb` checked in Blender with back-face culling on; music WAVs probe as MS-ADPCM 44.1 kHz stereo
  - full test suite: 58/58
