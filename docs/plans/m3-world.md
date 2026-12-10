# M3 plan: World

## Context
M2 is done and pushed: every model, sound and particle system can be browsed, and buildings match the
original's build-menu renders. The roadmap's M3 is to load the Beach, City and Farmland scenarios
(terrain, sky, water, ambient sound) with camera controls matching the original.
**Done when:** each scenario's empty map looks like the original's.

What the disc holds (surveyed):
- `Data/Terrain/Levels.ini` lists the 3 levels. `Data/Scenario/{beach,City,FarmLand}.ini` give each one:
  - its terrain meshes: `terrain.mesh`, plus `sounds.mesh` for ambient sound
  - `SkyMesh=data/terrain/sky.mesh`
  - `AuxillaryFolder`: `DataFiles/` holds `terrain_LtMap.mob` and `Path.dat`
  - fog and sky-fog blocks
  - `Min/MaxZoomFOV`: 0.009–0.09; City is 0.008–0.2
- Each `terrain.mesh` is one big mesh (5k–12k triangles) with scene nodes:
  - **1020 xrefs** place other meshes: 141 palms, the wave crests and the Hollywood sign on Beach;
    cars, buildings and trees on City; oaks, bushes and fences on Farmland
  - **50003 `camerabounds`**
  - footprint, unwalkable and spawn nodes (M4/M5 material)
  - `MULTITEXTURE_FLAG` (50001), listing material slots
  - 3 × type 10000, probably cameras or lights
  - 1013, 1014 (polylines) and 1019, not identified yet
- `sounds.mesh`: type-62 `sound` attachments with WAV lists, radius and timing, e.g. beach and city
  ambience, and the farm chickens.
- As imported today, the terrain looks wrong in Blender: beige farmland, checkerboard patches on the
  beach. Two likely causes:
  - the importer only looks for `_LtMap.mob` next to the mesh, not in `DataFiles/`
  - Blender drops the vertex-colour and lightmap multiply
  So the first step is to judge it in Godot.
- **Reference images (your choice):** the disc's own in-game screenshots, i.e. the tutorial
  backgrounds and the loading screens. The camera controls you remember: **rotation snaps to 90°**,
  and **panning by screen edge or arrow keys**. Zoom and rotate are also HUD buttons (the game's help
  text says so).

## Phases

**A. Terrain look: reverse engineering (me, critical path)**
1. Importer: when no lightmap sits next to the mesh, fall back to `<mesh dir>/datafiles/<lib>_ltmap.mob`.
   Re-import the 3 terrains and judge them in the Godot viewer, both shaded and unshaded: baked
   vertex light plus Godot's own lights would double-light them.
2. Only for what still looks wrong: decode the `MULTITEXTURE_FLAG` slots and how the terrain blends its
   textures, with `mesh2obj` as the oracle. Check against the tutorial screenshots.
3. Xref placement: render the beach palms at their 1020 matrices and confirm they stand upright and at
   a plausible size, without assuming the slot convention.
4. Camera from evidence:
   - pitch from the diamond ratio of square plots in the tutorial screenshots
   - whether the 10000 nodes are cameras
   - calibrate the zoom FOV against a building of known footprint
   - pan limits from `camerabounds`
5. Waves: the crest meshes aren't vertex-animated (only the computer lab's fans are). Find how they
   move (node frames or texture scroll); if that isn't found, keep them static.

**B. Scene nodes sidecar (Gemini, after A2–A3 fix the formats; importer v3)**
- `mesh2obj` first: decode node payloads.
  - 1020: target mesh and attach keyword
  - 62: subtype, then the `.psys` path or the sound parameters
  - 50003 / 50000: name and shape
- The importer writes `<name>.nodes.json` beside each `.glb`: id, mesh index, file-space matrix and the
  decoded payload. `IMPORTER_VERSION = 3`. Relabel the `Path.dat` skip reason to M5.
- One generic attachment pass at runtime turns 1020 into instanced `.glb`s, 62/particle into a
  `PsysEmitter` and 62/sound into ambient players. It serves terrain, `sounds.mesh` and buildings, so
  M2's stretch goal of particles on buildings comes with it.

**C. World loader + camera (→ Gemini, starts now)**
- `game/world/`: a `World` scene built from `Levels.ini` and the scenario JSON. It loads the terrain
  meshes, the sky mesh (following the camera), the fog settings and the ambient pass from B.
- `GameCamera`:
  - a narrow-FOV perspective view
  - zoom between the scenario's Min/MaxZoomFOV, with mouse wheel and buttons
  - rotation in 90° steps
  - panning with arrow keys, screen edges and drag, clamped to `camerabounds`
  - pitch, distance and FOV scale are parameters, filled in from A4
- A scenario picker in the viewer (or a "World" scene reached from it).

**D. Ambient sound (→ DeepSeek, starts now)**
- `AmbientSound`: builds `AudioStreamPlayer3D` loops and random one-shots (the chickens) from a
  type-62 sound payload, written against a hand-made fixture with the field layout I give it.
  Scenario music waits for M8 (DirectMusic).

**E. Done check + close-out (me)**
- Extend `game/tools/compare_renders.gd`: each scenario at the default camera, next to the disc's
  in-game screenshots. Review the sheet, update the docs, tick M3, push.

## Out of scope (stated in the roadmap at close-out)
- Pathing and placement data: `Path.dat`, footprints, unwalkable areas, spawn points and grid
  entrances go to M4/M5.
- The scenario music (`DM_beach_music`, DirectMusic) goes to M8.
- City cars and the 1014 polylines stay static.

## Delegation and order
- C and D start immediately in worktrees. Every agy run uses `--remote-control`.
- I do A while they run, check on them myself, and review and merge each part.
- B follows A, because it needs the decoded payloads.

## Verification
- Run all tests, with and without data.
- `mesh2obj --check` still reports 306/306; the nodes sidecar matches the oracle.
- A re-import from `SchoolV1.bin` has 0 errors.
- Each scenario loads in the World scene with no engine errors.
- The camera zooms, rotates and pans within bounds.
- Ambient loops play near their sources.
- The comparison sheet matches the disc screenshots in camera angle, ground look and the placement of
  trees and props.
- `git ls-files`: no game data.

## Risk and ETA
- Unknowns: terrain texture blending (A2) and the wave animation (A5). If the lightmap fallback fixes
  the look, A shrinks a lot.
- Rough ETA: **5–9 hours**.
- The plan is also committed as `docs/plans/m3-world.md`.

## Progress log
- **A done** (`4b90bdb`, `660d359`):
  - The lightmap fallback was needed, but the beige farmland had a different cause: the terrain detail
    maps are multiply layers. Texture header byte `0x4C` marks multiply and additive textures.
  - glTF cannot store multiply/additive blending, so `MeshBuilder.load_glb` restores it from the
    material name.
  - Lightmapped faces ignore the corner colour (the Beach terrain and `Art_Small_Exterior` were black).
    The building sheet is unchanged.
  - `MULTITEXTURE_FLAG` turned out to be the animated flag, not terrain blending.
  - Camera: pitch 30° from the tutorial screenshots (ground axes slope ~0.52). Node 10000 is a light,
    not a camera. `camerabounds` is a box over the ~200 m school lot. The distance (2500 m) is an
    estimate.
    Pitch 30° checked by rendering the portable social studies next to `screen_teacher_Placement`:
    same flatness. Default yaw is open: that screenshot and the portable's build sprite match yaw 315,
    while the M2 sprites (art, arcade, burger…) match yaw 45, so 45 stays.
    Settled by the user's memory of the game: on spawn the view is isometric, looking at the school
    gate, with the entrance at the south and the back of the school at the north. Yaw 315 puts the
    Farmland and City gates at the lot's near corner (`724d23a` and the following commit).
  - Xref (1020) matrices hold only Z rotations on palms, so the palms stand upright.
  - Waves: the crest meshes are static; the texture headers carry UV-scroll key tracks
    (docs/formats.md). Track 0 (v scroll) is decoded; the fade track is not. Playback is deferred to M5.
- **C done** (Gemini, `6a92bcd`): `Scenario`, `World`, `GameCamera` and the World viewer tab.
- **D done** (DeepSeek, `2dc24ed`): `AmbientSound`.
- **B done** (Gemini, `90bb1cb`): `.nodes.json` sidecars (importer v4; 4103 nodes match the Python
  oracle), xrefs, particle emitters, ambient sounds and `camerabounds` in the World.
- **E**: `game/tools/compare_world.gd` makes the sheet. Farmland zoomed in matches the Day 0
  tutorial screenshot.
- **M3 done**: 70 passed without data, 91 with; the comparison sheet matches. See ROADMAP.md.
- **Spawn view** (user feedback plus a gameplay video of the original, Farmland Instant Action at about 1:44):
  the camera looks straight at the school entrance (from the `spawn` point toward the middle of the
  lot, snapped to 45°: yaw 315 on Farmland and City, 0 on Beach). The tilt is 35° (the lot fences
  slope 0.573 on screen) and the starting FOV is 0.018 (the gate courtyard spans ~30% of the
  screen). Our render matches the video frame's framing. Not done: the original flies the camera in
  from that view to the lot, and it places a sign reading "SCHOOL IS COOL! HOMWORK IS FUN!" by the road.
- **Spawn view, corrected** against the same video's Beach (1:21:08) and City (1:26:44) starts: the
  yaw is 315 on every map (Beach's arch is diagonal in the original too), so the per-map facing was
  reverted. Starting zoom by best image match: Farmland 0.018, Beach 0.017, City 0.033 (City has a
  wider zoom range; no rule found to derive it, so it is a per-map value).
- **The FOV is horizontal** (videos B and C are stock 4:3): Farmland's spawn view at 4:3 needs vertical
  FOV 0.0235 against 0.018 at 16:9, which is the same horizontal width. `GameCamera` now uses
  `KEEP_WIDTH`, and the start zooms are horizontal: 0.032 by default, City 0.059.
- **Terrain textures are capped at 256 px** (importer v5). Farmland's 1024 px field texture has 2 px crop
  rows that the original never shows, in all three videos at any zoom. A 256 px downscale reproduces the
  original's flat, mottled fields; 512 doesn't. The cap leaves Beach and City unchanged. The executable
  compresses textures to DXT3 at load and has a low/high "detail level", but that setting only sets
  particle counts and LOD, so the cause is unknown. Buildings and people are not capped: no evidence yet.
- **Shadows (done).** The original, run locally under Wine as a reference only, settled it:
  - Shadows turn with the world when the camera rotates, so the sun is fixed per map.
  - Its compass direction is row 1 of scene node 107's matrix. An 18×5 sweep of sun directions,
    scored against an oracle frame, peaked at 220°; row 1 gives 221.6°.
  - The elevation (45°) was fitted on Farmland; node 107 gives none that matches.
  - The original keeps its baked lighting and only darkens by shadow maps. Shaded materials scored
    worse than no shadows, because they darken terrain facets. So materials stay unshaded, and a
    shadow-only multiply pass (`game/world/shadow_pass.gdshader`) applies node 107's 0.528 (gamma
    space, so 0.528^2.2 in linear).
  - GameCamera keeps the near plane and the shadow range to the visible ground, which keeps the
    shadow map sharp at every zoom. Without that, the 2,500 m camera distance put the shadows out of
    range.
  - Score against the oracle frame: 0.77 with shadows, 0.68 without.
- **No fly-in, no sign on V1.** The original under Wine sits still at spawn for 35 s, and the V1 disc
  has no "SCHOOL IS COOL!" sign; the videos likely show updated copies.
