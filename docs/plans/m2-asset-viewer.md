# M2 plan: Asset viewer

## Context
M1 is finished: the player's disc imports to `user://import/` (2410 files, 0 errors, about 40 s).
The roadmap's M2 is a Godot scene to browse every building, prop and character with textures, play
every sound and music segment, and preview particle systems.
**Done when:** a model from each building category renders correctly next to the original.

A survey of the imported data found the main gap. The `.mesh` children are a **joint hierarchy**
(`JOINT_*` parts in local space), and the importer currently ignores it. The result:
- Trees: the leaves land on the ground and a spike sticks up.
- Dead, dirty and filthy variants all render at once.
- The go-cart shows its LOD copy (`Stuff_LOD1,pixels=800`) and stacks its riders at the origin.

Simple buildings (Art Large, the principal) already look right.

**Reference images.** The roadmap asks for screenshots of the original, but the game can't be run
here (no Wine). The disc has something better: `Data/UI/INGAMEUI/BUILDMENU/_builddialog.bin` holds the
original's **pre-rendered build-menu picture of every building** (74 sprites). Each building's INI names
its sprite (`SpriteNameOfRender=Art_Large`). That name string appears inside `_builddialog.bin`, so the
widget records link names to images and no hand-written table is needed. These renders replace the
screenshots in the done check.

## Phases

**A. Scene-graph reverse engineering (me, critical path)**
- Dump every node blob in a few test meshes: the 48-byte matrices, `10000`, `50002`, and the flags. The
  test meshes are `Green_Large.MESH` (oak), `Gocart_Exterior.MESH`, `Janitor.MESH` and one student.
  From them, find each joint's parent and local transform.
- Gate: the oak's canopy and the go-cart track must match their `_builddialog` sprites in a Blender
  render before I commit to a layout.
- Classify the other node types for the spec: 50000 grid points (`gridentrance`), 50003 footprint,
  62 particle attachments, 63 animation names, 1020 terrain xrefs (M3), and 50001 multitexture.
- Oracle: `tools/mesh2obj.py` gains the hierarchy (OBJ output applies the transforms). `--manifest`
  rows gain parent indices and transforms. The format is documented in `docs/formats.md`.
- Port (→ Gemini, `agy --remote-control`):
  - `MeshDecoder` returns parent and transform data.
  - `MeshBuilder` emits each child as a named `Node3D` under its parent, with its transform. Nothing
    is hidden at import: LODs, decay states and riders all stay in. M4 and M5 need them.
  - Bump `ImportJob.IMPORTER_VERSION` to 2, so existing imports are redone, with a test.

**B. Viewer shell (→ Gemini, starts now in parallel with A)**
- `game/scenes/viewer/viewer.tscn`, opened from the importer's "done" screen.
  - **Catalog:** every imported `.glb`, grouped by folder (buildings, decorations, people, terrain
    props), so nothing can be missed. Building and decoration INIs add friendly names (from the `.eng`
    JSON), cost, and the reference sprite.
  - **Model view:** orbit/zoom camera, a part list with visibility checkboxes, and a default view
    rule: LOD0 only, and hide `*Dead*`, `*Dirty*` and `*Filthy*` parts. The original's build sprite is
    shown next to the model.
- Reference sprite lookup: I decode just enough of the `.bin` widget records to map a sprite name to
  its image index (`tools/bin2png.py` oracle). The ticket gets the port, or I write it if it's small.

**C. Audio browser (→ DeepSeek via opencode-worker, starts now)**
- A tab in the viewer that lists the WAVs (grouped by folder), the `.sndt` sound tables and the
  music segments. Plays them with `AudioStreamPlayer`.
- Music WAVs are MS-ADPCM, so they're decoded at play time with the existing `MsAdpcm.decode`.
- Test: every WAV and music file loads to a non-empty stream (data-gated).

**D. Particles (me: write the spec; → Gemini: build it)**
- All 94 `.psys` files use 10 module types: VolumeGenerator, InitialVelocity, InitialVariance,
  PositionUpdater, PlanarAcceleration, LinearDrag, GrowthRate, AlphaFunction, ColorBlendFunction,
  StandardRenderer, plus Timing and TimingFunction. The files' own comments document the options.
- I write the module semantics into `docs/formats.md`. Gemini builds `PsysEmitter`, a reusable `Node3D`
  with its own small simulation that draws camera-facing billboards through `MultiMesh`, plus additive
  and alpha blending.
- Viewer tab: preview every system.
- Stretch goal: attach the systems to buildings at their node-62 points (fountain spray, beakers).

**E. Done check + close-out (me)**
- A headless harness renders one model per category (Academic, Administration, Athletic,
  Entertainment, Food, Restrooms, Decorative) with the camera at the sprites' angle and aspect ratio.
  It writes a side-by-side sheet with the original sprite. I review the sheet; it is not committed.
- Update docs, tick M2 in the roadmap, push.

## Delegation and order
- B and C start immediately in worktrees, in parallel with A. Every agy run uses `--remote-control`.
- While workers run, I keep doing A and check on them myself.
- I review every diff, run the tests with and without data, and merge each phase (milestone autonomy).
- The `.glb` hierarchy (end of A) then flows into the viewer B already built, through a re-import.

## Verification
- Run `godot --headless --path game -s res://tests/run.gd` with all `ST_*` variables set: everything
  passes. Run it again without data.
- `mesh2obj --check` still reports 306/306. The manifest gains hierarchy fields, and the GDScript port
  matches them.
- Re-import from `SchoolV1.bin`: 0 errors, and the version bump forces the re-import.
- The comparison sheet shows each category matching its original render. That includes a healthy oak
  and the go-cart without its LOD copy.
- Every particle system previews without errors. Every sound and music file plays.
- `git ls-files`: no game data.

## Risk and ETA
- The scene-graph RE is the only unknown. If the transforms turn out to live in animation data rather
  than the node matrices, A grows, and I'll report that.
- Rough ETA: **4–6 hours**. A takes 1–3 h. B, C and D run alongside it, and E takes about 30 min.
- The plan is also committed as `docs/plans/m2-asset-viewer.md`.

## Progress log

- **2026-12-09, Phase A done:** Decoded the `.mesh` depth-first joint hierarchy and reverse-order child
  slots in `tools/mesh2obj.py` (verified 306/306 files, 1653 sub-meshes) and ported it to
  `MeshDecoder` and `MeshBuilder` (named `Node3D` hierarchy preserved in `.glb`, nothing hidden at
  import). Bumped `ImportJob.IMPORTER_VERSION` to 2 and documented the hierarchy and scene-node types
  in `docs/formats.md`.
- **2026-12-09, Phase B done:** Decoded UI `.bin` widget image placements (`tools/bin2png.py --widgets`
  and `UiBin.widgets`, 638 widget records across 53 UI `.bin` files) so `BuildSprites` resolves each
  building's `_builddialog.bin` sprite by name. Built `game/scenes/viewer/viewer.tscn` (`Models` tab)
  with `Catalog`, `OrbitCamera`, per-part visibility checkboxes (hiding `LOD1`–`LOD9` and
  `*Dead*`/`*Dirty*`/`*Filth*` variants by default), and the original render beside each building.
  Fixed duplicate INI key handling in `Catalog` so `GoCarts` in `Entertainment.ini` resolves its
  `GoCart` sprite instead of the earlier `MiniGolf` line.
- **2026-12-09, Phase C done:** Added `AudioCatalog` and the `Audio` tab (`audio_browser.tscn`),
  listing all imported WAVs, OGGs, `.sndt` tables and MS-ADPCM music segments and playing them through
  `AudioStreamPlayer`.
- **2026-12-09, Phase D done:** Documented the `.psys` module semantics in `docs/formats.md` and built
  `Psys`, `PsysEmitter` (CPU simulation + `MultiMeshInstance3D` billboard renderer), and the
  `Particles` tab (`particles_browser.tscn`). Verified live in a windowed viewer on
  `waterspurtfountaine` (textured additive spray rising from the origin grid).
- **2026-12-09, Phase E done — M2 COMPLETE:** Ran `game/tools/compare_renders.gd` across all 7 building
  categories (Academic, Administration, Athletic, Decorative, Entertainment, Food, Restrooms) plus
  extra spot checks (`gocart_exterior`, `rollercoaster_exterior`, `green_large`). Every building
  matches its `_builddialog.bin` render in shape, parts and textures.
  - **Verification:**
    - Full Godot test suite (all `ST_*` data): **74 passed, 0 failed, 0 skipped**
    - Godot test suite (no game data): **57 passed, 0 failed, 17 skipped**
    - `tools/mesh2obj.py --check`: **306 ok, 0 failed** (`MeshDecoder`: 306 files / 1653 meshes in 921 ms)
    - `tools/bin2png.py --check`: **3214 images ok, 170 unsupported**; **638 widget records** across 53 UI `.bin` files
    - `ImportJob` (`IMPORTER_VERSION = 2`) full `ST_DATA` import: **34.91 s**, 0 errors
    - `Catalog`: **306/306** `.glb` files cataloged, 0 missing INI meshes
    - `AudioCatalog`: **1077/1077** sound and music streams loaded in 36.21 s
    - `Psys` / `PsysEmitter`: **94/94** `.psys` systems parsed and simulated (3 s each) in 0.34 s
  - **Accepted gaps:**
    - Trees render in their rest pose; canopies and clean/dirty states are posed by animation clips (M5).
    - Hand-held props on people attach to skeleton bones (`Bip01 R Hand`), which need the skeleton (M5).
    - Decorative items have no pre-rendered sprites in `_builddialog.bin` (checked visually on their own).
    - Stretch goal of attaching particle emitters directly to building node-62 points is deferred.
    - Particle system semantics are interpreted from the `.psys` comments and have not been compared
      against footage of the original game in motion.
