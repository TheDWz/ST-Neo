# File formats and engine facts

What we know about the original game's files and executable. Written as specs, never as copied
code or disassembly (see AGENTS.md). All integers are little-endian. "Verified" means checked
against every file of that type on the retail disc.

## Disc

- One track, `MODE2/2352` (raw 2352-byte sectors, Mode 2 Form 1). User data is bytes 24..2071 of
  each sector (Mode 1 would be 16..2063). Volume label at ISO offset `0x8028`: `SchoolV1`.
- Root: `Setup.exe` (InstallShield 7, 32-bit), `data1.hdr`, `data1.cab`, `data2.cab`, the DirectX 9.0c
  redistributable, a PDF manual, a Mall Tycoon 2 demo.

## InstallShield cabinets (v6 layout) — verified, `tools/isextract.py`

- Common header (20 bytes): signature `ISc(` (`0x28635349`), version `0x0100600C` (major 6),
  volume info, cab-descriptor offset, cab-descriptor size.
- `data1.hdr` holds the descriptor. From the descriptor: `+0x0C` file-table offset, `+0x1C` directory
  count, `+0x28` file count, `+0x2C` file-descriptor offset (relative to the file table).
- The file table begins with `u32` offsets to directory names. File descriptors are `0x57` bytes:
  `+0` flags (`1` split, `2` obfuscated, `4` compressed, `8` invalid), `+2` u64 size, `+10` u64
  compressed size, `+18` u64 data offset, `+26` MD5, `+58` name offset, `+62` u16 directory index,
  `+76` link-previous, `+84` link flags, `+85` u16 volume (`dataN.cab`).
- Compressed data is a sequence of chunks: `u16 length` + raw deflate (zlib, window bits -15),
  each chunk inflated on its own.
- Entries with data offset 0 are placeholders for setup files that live on the disc root.
- Result: 2486 files, all MD5-verified. Game files live under `Data/`.

## Textures `.tex` and `.mob` — verified, `tools/tex2png.py`

One texture blob format is used both for the 160 loose `.tex` files and inside `.mob` containers
(5528 textures in 411 files). All 5688 decode.

### Texture blob

| Offset | Meaning |
|---|---|
| `0x00` | signature `07 10 00 00 00 00` |
| `0x06` | source file name (e.g. `barnFront.tga`), NUL-terminated |
| `0x4B` | render state byte (interpreted, not proven): bit `0x10` no depth write / blended (water, decals, glows), `0x20` depth write, `0x08` alpha test |
| `0x4C` | blend byte: bit `0x20` multiply (only the 4 terrain detail maps `bumpmap*Inverse*`, `DetailMapInvertb`), bit `0x10` additive (light beams, glows, lasers, `add.tga`); verified visually on the farmland lot against the tutorial screenshot |
| `0x72` | marker `01 00 00 30` |
| `0x76` | u32 width |
| `0x7A` | u32 height |
| `0x7E` | u32 bytes per pixel of the stored data: 4 (BGRA) or 1 (DXT3 / palette index) |
| `0x82` | u32[4] channel masks for 4-byte data (R `00ff0000`, G `0000ff00`, B `000000ff`, A `ff000000`), else 0 |
| `0x92` | u32 flags: `0x1000` DXT3, `0x2000` 8-bit paletted; low bits (`0x33`/`0x37`/`0x3b`/`0x3f`, `0x0400`) not yet understood (`0x08` is set on textures with alpha) |
| `0x9E` | u32 mip level count *n* (DXT3 stops at 4×4) |
| `0xA2` | u32 uncompressed size of mip 0 |
| `0xA6` | u32 uncompressed size of all mips |
| `0xAA` | paletted only: u32 palette count *p* (256, once 4), then *p* × 4 bytes BGRA |
| next | u32[*n*] cumulative end offset of each mip's compressed data |
| next | compressed data, starting at `blob size − last end` (used as a layout check) |

- Each mip is LZO1X-compressed separately (the exe links LZO 1.04).
- Mip 0 decodes to: BGRA (4 bytes/px), or **DXT3/BC2** blocks (w×h bytes; Godot loads them directly
  as `Image.FORMAT_DXT3`), or palette indices (the `_LtMap.mob` lightmaps).
- 22 animated textures (clouds, wave crests) insert extra data (a "No Node" name, then floats) before
  the marker, shifting every field after it. The decoder finds the marker and accepts a position only
  if the layout check passes. The inserted data is not decoded yet (needed for M3).

### `.mob` container

`u32 version` (always 1), `u32 count`, then *count* entries of 76 bytes: `TextureN.map` name
(NUL-terminated, the rest of the 60 bytes is leftover memory), u32 junk, then u32 index, u32 offset,
u32 size. The blobs follow the table back to back and end exactly at the end of the file. Each mesh has
a `*_materials.mob` (its textures) and a `*_LtMap.mob` (its lightmap atlases).

## Meshes `.mesh` — verified, `tools/mesh2obj.py`

All 306 files parse exactly to the end with strict checks. Checked visually in Blender (buildings,
interiors, a person, terrain). Little-endian; positions are **Z-up**. A file is **one or more meshes
back to back** (1653 in all) forming a **joint hierarchy** (below): the first is the scene root; the rest are LODs and
parts (names such as `stuff_LOD1,pixels=300`, `JOINT_WHEEL`), which use the first mesh's material library.

**Header** (240 bytes; the data starts at `0xF0`). Offsets are relative to the start of the mesh.

| Offset | Field |
|---|---|
| `0x00` | version: 52, 53 or 55 |
| `0x04` / `0x08` | triangle count *T* / vertex count *V* |
| `0x10` | non-zero: face normals present |
| `0x20` / `0x2C` / `0x38` / `0x48` | center, bbox min, bbox max (3 f32 each), radius (f32) |
| `0x4C` | flags (see below) |
| `0x50` | node name, NUL-terminated (`Scene Root` for the first mesh) |
| `0x74` | UV count *U* |
| `0x7C` | smooth-normal count *S* |
| `0x8C` / `0x90` | non-zero: lightmap patches present / per-triangle u32 present (values are stale pointers) |
| `0x94` | scene node count *N* |
| `0xB0` | child count *C* |
| `0xC4` | frame count *F* (1, or 101 for the one vertex-animated mesh) |
| `0xE8` | count of the flag-`0x2000` u32 table |

**Data, in order** (optional parts skipped when absent):

1. Indices: *T* × 3 u16.
2. Positions: *V* × *F* × 3 f32 (frame-major).
3. Triangles: *T* × 40 bytes (front faces wind **clockwise**: the stored face normal is (c−a)×(b−a)). Each is a u32 material followed by 3 corners of (u32 UV index, u32 smooth-normal
   index, u32 ARGB colour: baked vertex lighting on buildings, white elsewhere). The material is an entry index into the mesh's `_materials.mob`, or
   `0xFFFFFFFF` for none.
4. UVs: *U* × 2 f32.
5. Face normals (if `0x10`): *T* × *F* × 3 f32.
6. Smooth normals (if *S*; layout needs flag `0x400`, which every file has): *S* × (u32 vertex, u32 first,
   u32 end) ranges into the next list, then *T* × 3 u32 corner references (`triangle << 2 | corner`),
   then *S* × *F* u16 packed normals (not decoded; normals can be rebuilt from the face normals).
7. Lightmap patches (if `0x8C`): u32 *T*, u32 *P*, *T* × u32 triangle→patch, *P* × u32 triangle counts,
   then the triangles of each patch (sum of the counts × u32).
8. Per-triangle u32 (if `0x90`): *T* × u32 (probably smoothing groups).
9. Scene nodes: *N* × (3×4 f32 matrix, u32 type id, u32 length, *length* bytes of type data); then
   *N* × u32 "animated" flags; then, for each flagged node, *F* × 48-byte matrices.
10. Child slots: *C* × u32 node indices (see the hierarchy below).
11. Flag `0x20000` (all first meshes): 64-byte NUL-terminated material library name, `<name>_materials.mob`.
    The lightmap atlas is `<name>_LtMap.mob` next to it.
12. Flag `0x1000`: *V* × *F* × u16 (present on 1591 static and skinned meshes alike; not skinning, likely packed per-vertex normals). Flag `0x2000`: `0xE8` × u32.
13. Flag `0x8000`, keyframe animation tracks (verified on 1040 meshes, 1701 tracks: both people and animated building/tree/prop joints): u32 `1`, u32 track count *n*, then *n* tracks. Each track has a 76-byte header (64-byte NUL-terminated bone/joint name, f32 duration in s, f32 track fps — 10–30, f32 `1/fps`) followed by four keyframe arrays, each a u32 count then records:
    - Position delta (20 B): `f32 t, f32 inv_dt, 3 × f32 pos`
    - Rotation delta (24 B): `f32 t, f32 inv_dt, 4 × f32 quat (x, y, z, w)` (unit quaternions; 211,082 checked)
    - Scale/stretch delta (44 B): `f32 t, f32 inv_dt, 3×3 f32 matrix` (trees/props; unused on character rigs)
    - Visibility/opacity (16 B): `f32 t, f32 inv_dt, f32 v0, f32 v1` (piecewise-linear segment `v0 → v1`, toggling props/foliage between 0 and 1)
    Every keyframe interval stores `inv_dt = 1 / (t_next − t)` for linear/slerp interpolation `u = (t − t_i) · inv_dt`.
14. Flag `0x10000`, skeleton and vertex skinning (verified on all 90 skinned meshes — 25 root people/tornado meshes, their LODs, and 2 skinned parts; 46,464 influences): u32 *B*. If *B* is `100` it is a layout tag (all 90 meshes on the disc use it): read the real bone count *B* next, and influences are 32 bytes (an untagged 20-byte layout without bone-local normals never occurs on the disc and is unverified). Then u32 `max_influences` (exact max influences per vertex across the mesh), u32 `V` (equals the mesh vertex count), u32 `K` (total influences), then:
    - *B* × 116-byte bones: `3×4 f32` row-vector local bind transform (same convention as scene nodes), `i32` parent bone index (`−1` for `Scene Root`), 60-byte NUL-terminated bone name, `u32` stale pointer.
    - (*V* + 1) × u16 CSR offset table: vertex *v* is skinned by influences `offsets[v] .. offsets[v + 1]` (`offsets[0] == 0`, `offsets[V] == K`).
    - *K* × 32-byte skinning influences: `u16 bone_index`, `u16 pad` (uninitialized), `3 × f32` unit normal in bone-local space, `3 × f32` position in bone-local space, `f32 weight` (weights per vertex sum to 1.0 across all 90 meshes). Because positions and normals are pre-stored in each bone's local space, skinning needs no inverse bind matrix: `P(v) = Σ w_i · (pos_i · M_world[bone_i])` (reconstructs rest-pose `positions` to `< 1e−6` on root meshes, except a few unskinned/zeroed authoring vertices in `Normal_Male` etc.; LOD meshes store a shifted `Scene Root` bone translation and inherit mesh 0's animated skeleton).
15. Flag `0x40000`: 4 × u32 counts, then that many u32, u32, u32 and u16 (present on 1634 static and skinned meshes alike; count 3 equals `3 × T`, likely draw-batch tables — not skinning).
16. Flag `0x100000`: *N* × u32.
17. Version ≥ 54: lightmap channels. u32 *c*, *c* × u32 "present" flags, then for each present channel a header of 7 u32s: (UV count *L*, *T*, 0, 8, 1.0f, 1.0f, ?). Then *L* × 2 f32 UVs (0–1), then *T* × 4 u16 (atlas page, UV a, UV b, UV c). The page indexes `_LtMap.mob`; terrains keep theirs in the scenario's `DataFiles/` folder. Lightmapped faces ignore the corner colour (`Art_Small_Exterior` and the Beach terrain store near-black colours there).
18. Version ≥ 55: 8 × u32; if the last is non-zero, 88 bytes + *V* × u32.

Flag `0x4000` (another sub-object) never occurs on the disc.

### Hierarchy and scene nodes

Verified on all 306 files, and visually: buildings rebuilt this way match the original's build-menu
renders (`_builddialog.bin`).

- Children follow their parent **depth-first**: mesh 0 is the root, its first child is mesh 1, and that
  child's subtree comes before the root's second child.
- Each child is placed by a **slot**: one of the parent's scene nodes, named by the parent's child-slot
  table. Slots pair with the children in **reverse order**: the last child sits in the first slot.
- The slot's matrix is the child's transform relative to the parent: 3×4 f32, row vectors
  (*p*′ = *p* · R + t, with the rows of R first and t last). World = local · parent's world.
- One file, `OBJECTS/WIND/Wind.mesh`, lists 2 children but holds none.
- `OBJECTS/SelectionBox/SelectionBox.mesh` is one corner of the selection brackets: three 5 m quads in the planes
  through the origin, arms along +X, -Y and -Z (glTF axes), each drawing an L of `GreenLine.tga` (a 128×128 green
  line on two edges, the rest transparent). The game puts it at the 8 corners of a building's box, mirrored, with
  arms of about 2 m (measured, December 2026), green for the selected building or a ghost that fits, red for one
  that doesn't; drawn through the building. ST-Neo: `SelectionBrackets`.
- The rest pose is not always the displayed pose. Placeable decorative trees (`Buildings/Decorative/Trees/`)
  keep their trunk at sapling scale `(1, 1, 1)` with hidden canopy in rest pose; the `Clean` clip (node type 63)
  grows the trunk and fades the canopy in, reaching its full-grown clean pose at the **end** of `Clean` (while
  `Dirty`/`Filthy` swap visibility to dirty/dead/filthy sub-meshes, and `*back` clips reverse with mode `4`).
  Terrain xref trees (`Terrain/FARMLAND/Farmland_TREES_*.mesh`, `Terrain/BEACH/BeachTrees*.mesh`,
  `Terrain/CITY/CityObjects_Tree*.mesh`) are static single-mesh files with no tracks or clips, already baked at
  full height. Track deltas compose **before** the rest transform: `M_local(t) = M_delta(t) · M_rest` (row-vector
  convention, with `q(t)` converted to a row-vector rotation matrix; verified visually on `Normal_Male`, `Janitor`
  and `Principal` walk cycles via `tools/skel_preview.py`, and on prop trajectories such as `JOINT_SOCCERBALL`
  and `JOINT_FOOTBALL`). Track names match bone/joint names (`(name, occurrence)` pairs duplicate
  `INTERNAL_BONE` chains in order). On non-skinned sub-meshes, each mesh's single track drives that mesh directly
  even where the 32-byte header name was truncated relative to the 64-byte track name.

### Godot / glTF animation mapping (`game/importer/mesh_builder.gd`)

- Skinned meshes (25 files, 90 skinned sub-meshes, max 6 influences per vertex) export as one `Skeleton3D`
  (from mesh 0's bones; duplicate `INTERNAL_BONE` / `JOINT_Dummy01` names disambiguated with `_<n>`), skinned
  `MeshInstance3D`s sharing a `Skin` with inverse bind poses (`ARRAY_FLAG_USE_8_BONE_WEIGHTS` when
  `max_influences > 4`), and `BoneAttachment3D` nodes for props attached to non-root bones.
- Clip segment types: type `1` (skeletal/joint keyframes) exports as Godot `Animation` tracks (`TYPE_POSITION_3D`,
  `TYPE_ROTATION_3D`, `TYPE_SCALE_3D`, and `TYPE_VALUE` on `:visible` with `INTERPOLATION_NEAREST` via glTF
  `KHR_animation_pointer`); type `2` (multitexture swaps) and type `3` (unverified tree tag) do not survive glTF
  and are skipped during track generation.
- Clip modes: `0` → `LOOP_NONE`, `1` → `LOOP_LINEAR`, `2`/`3` → `LOOP_PINGPONG`, `4` → `LOOP_NONE` with
  keyframes reversed in time. Because glTF 2.0 does not store loop modes, `MeshBuilder.build()` records them in
  root `extras.st_clip_loops` and `MeshBuilder.load_glb()` restores them (and fixes Godot 4.7's glTF importer
  writing bone-attached `:visible` paths through bone names instead of `Skeleton3D/<bone>/...`). Godot's glTF
  importer also drops a clip's transform track whose keys all equal the node's rest, which leaves that bone in the
  previous clip's pose (every person model has such tracks; Teacher_Male01 walked bent over after his `Idle`), so
  `load_glb()` gives each clip a rest key for every transform track another clip of the model animates.
- Asymmetric 3×3 scale matrices in tree tracks (1835 of 3055 scale keys have shear) are composed with rotation and
  rest matrices and decomposed to glTF TRS (`position`, orthonormal `rotation`, `scale`), since glTF animations
  have no shear channel.

Scene node types (the u32 id; the matrix is the node's placement in its mesh's space):

| Id | Data | Meaning |
|---|---|---|
| 0, 64 B | name of the bone or joint the slot hangs from | child slot. People attach props to bones (`Bip01 R Hand`), which needs the skeleton |
| 0, 4 B | f32 | child slot of an LOD mesh; the float is its pixel threshold (also in the child's name) |
| 0, 0 B | — | sound attach point (matches the `.sndt` `m_AttachPosition`) |
| 50002 | 16 B | the mesh's unique id (GUID) |
| 50000 | `key=value` text | gameplay point, e.g. `actionpoint.inifile=…`, `gridentrance` |
| 50003 | 6 × f32 (min xyz, max xyz) + name | box area in the node's space, add the matrix translation: `footprint`, `unwalkable`, `camerabounds` (the ~200 m school lot of each map) |
| 62 | u32 1000, u32 1, u32, subtype text at byte 12 | attachment; subtype `particlesystem` (+ `.psys` path) or `sound` (below) |
| 63 | u16 *n*, u16 flag (0/1), *n* × 100 B records | animation clip table (verified on all 156 blobs; `tools/mesh2obj.py --skeleton`): each 100 B record is 64 B name, u32 0, u32 type, u32 mode, u32 start_frame, u32 frame_count, f32 playback_fps, f32 duration, f32 `1/duration`, u32 arg. Type `4` is a named clip group followed by `arg` child segments: type `1` skeletal/joint range `[start_frame, start_frame + frame_count)` at `playback_fps` (maps to flag-`0x8000` time `t = frame / track_fps`), type `2` multitexture sequence (`arg` = material/table index), type `3` (unverified; appears on trees with `arg` 101–179). Mode: `0` once, `1` loop, `4` reverse (`Cleanback`, `Computer_Goof1Out`); `2`/`3` inferred (unverified, likely ping-pong / variant) |
| 1020 | u32 0x10, 0, 0x10, *len*; `<file>.mesh\0attach=xrefnode,<name>\n\n\0` | instance of another mesh in the same folder, placed by the node matrix (palms, wave crests, the Hollywood sign) |
| 107 | u32 camera id, f32 horizontal FOV (radians, 4:3), f32 near, f32 far | baked camera: the fixed viewpoints the original cycles in its interior view (1–4 per interior; ids 101–105 on outdoor rides and fields). Matrix row 0 forward, row 1 −right, row 2 up, translation the eye. The importer still writes it to the sidecar as kind `sun` (found by Neon, M5.5) |
| 10000 | 120 B | light: colour (f32 ×3), matrix copy, range, bounds; the one with ±100000 bounds is an ambient term. Baking only |
| 1013, 1014, 1019 | — | not decoded |
| 50001 | `MULTITEXTURE_FLAG` + u32 *n* + material list | not terrain blending: the frames of the animated flag texture (`AFlag01`…; Farmland materials 32, 39–47) |

Sound payload (type 62, subtype `sound`), offsets from the payload start; string offsets count from byte 18:

| Offset | Meaning |
|---|---|
| 18 | u32 1001, then constants |
| 54, 58 | f32 max and min distance; 0, 0 = not positional (heard everywhere) |
| 62, 66 | f32 360, 360: cone angles |
| 80 | u32 *n* entries |
| 84 | u8 mode: 0 loop the first entry, 1 play entries at random |
| 85 | f32 sum of the weights |
| 89 + 12k | entry: u32 string offset, f32 weight, f32 mean delay in seconds (birds 25–45, chickens 30/45, city 25) |
| after the entries | NUL-terminated WAV paths (`data\sounds\general\…`) |

Interpreted from the 5 terrain sound nodes; the delay meaning is inferred from the values.

The wave-crest meshes are static (`Idle` clip, 11.1 s): the waves move through their **texture animation**.
Animated textures (clouds, crests, `WaterMoving`, the janitor's conveyor `Convier`, `tornado`) insert *t* bytes at
`0x72`, before the header tail (`tools/tex2png.py` skips them):

- 52 zero bytes, then f32 duration (crest 3.667 s, conveyor 40 s), f32 30 (fps), f32 1/30.
- Key tracks: u32 *n*, then *n* keys of 5 × f32 (time, 1/(next time − time), ?, value, ?).
- Track 0 is a v-offset scroll: the crest slides 0 → 0.69 over 3.67 s and eases out; the conveyor runs
  0 → −4.0 over 8.6 s. The later tracks (9 keys on `CrestE`, values 0–1, likely the fade) and the bytes after
  them are not decoded. Playback is deferred to the animation work in M5.

## UI containers `Data/UI/**/*.bin` — byte-exact container layout and widget records verified, `tools/bin2png.py`

3214 of 3384 images and all 638 widget records (53 UI `.bin` files, plus `Data/main.bin` with 6 more)
decode; checked visually (menus, HUD icons, cursors with soft alpha edges, intro frames, build-menu
renders). Every byte from `0` to `EOF` is accounted for with **0 gaps and 0 overlaps** across all 53
non-`catsplash` containers (including `Data/main.bin`), and across `catsplash.bin`'s entire
widget/frame/layer tail (`9,830,229..9,841,345`). **No hidden layout tables, text-field IDs, tooltip IDs,
or action IDs exist anywhere in the `.bin` files** (nor in any other file under `Data/`, except
`Data/UI/SHELL/TUTORIAL/Tutorial.ini` for tutorial stage placement). Container layout:

- **Header (88 bytes).** `u32 version` (`100`, or `0` in `emoticons.bin` and `RPSplash.bin`), `2 × u32`
  (always `0, 0` across all 54 files), 64-byte NUL-terminated container name at `0x0C`, `u32` (always `0`)
  at `0x4C`, `u32 n` images at `0x50`, `u32 r` widget records at `0x54`.
- **Offset tables.** At `0x58`: *r* × `u32` record offsets, then *n* × `u32` image offsets, followed
  immediately by 8 zero bytes (`2 × u32 = 0, 0` in all 54 files). Several image entries can share one
  offset (repeated images, and repeated frames in `tmovie.bin`).
- **Section order.** Image entries, then 28-byte layers, then variable-length frames, then widget records
  ending at `EOF`.
- **Image entry.** A 64-byte NUL-terminated name, then an image blob whose own size field gives its extent.
- **Widget records** (`tools/bin2png.py --widgets`, `UiBin.widgets`):
  - Record header: 64-byte NUL-terminated name, `u32` frame count *f*, then *f* × `u32` frame offsets
    (from file start).
  - **Frame** (variable length, **`28 + 4 × L` bytes**):
    - `4 × i32 rect` (**inclusive** `(x0, y0, x1, y1)` hit/bounds box, width `x1 − x0 + 1`, height
      `y1 − y0 + 1`; or `(-1, -1, -1, -1)` when no hit rect is set — backgrounds, strips, or dynamically
      placed icons).
    - `f32 duration` in ms (`66.0` / `66.67` ≈ 15 fps; `200`/`400`/`500` for blink/cursor animations;
      `4000`/`6000` for splash holds).
    - `u32 L` layer count (`0..17`; up to 17 composited layers in `_pathsmenu.bin` `PathBackground` and
      up to 5 in `progress.bin` `LOADING_PROGRESS`).
    - `u32 0` (always `0` across every frame in all 54 files).
    - *L* × `u32` layer file offsets (absent when `L == 0`; when `L > 1`, the offsets point to consecutive
      28-byte layer structs in all retail files).
  - **Layer** (28 bytes): `4 × i32` **inclusive** source crop rect `(x0, y0, x1, y1)` in the image
    (normally `(0, 0, w−1, h−1)`, occasionally a sub-rect such as `LoadGame` in `PlaySelect.bin`
    `[0, 14, 380, 105]`, `reportcard` in `hud.bin` `[12, 15, 185, 144]`, or `CommandStudentMenu.bin`
    slicing `StudentCommandPopup` into two vertical strips), `2 × i32` destination top-left `(x, y)`,
    `u32` file offset of the image entry (matches the image offset table; shared offsets resolve to the
    first entry).
- **Widget conventions and coordinate spaces:**
  - 3-frame buttons store `[normal, hover, pressed]` (frame 0 often has `L = 0` when the idle button art
    is baked into the parent background). Known exceptions: `tab1`–`tab3` in `buildingstats.bin`,
    `staffstats.bin`, `studentstats.bin` store `[down, hover, up]`; `flowers` in `objectsmenu.bin` swaps
    frames 1 and 2.
  - **Full-screen 800×600 shell screens and full-screen in-game overlays** (`Main.bin`, `PlaySelect.bin`,
    `LoadGame.bin`, `Challenge.bin`, `InstantAction.bin`, `CreditsScreen.bin`,
    `SHELL/OPTIONSMENU/optionsmenu.bin`, `progress.bin`, `tutorial.bin`, `SPLASH/*.bin`, `SaveDialog.bin`,
    `FULLSCREENVIEWPORT/viewport.bin`): `frame.rect` and `layer.dst` are **exact 800×600 screen coordinates**
    for static chrome and buttons (confirmed pixel-for-pixel across all 208 800×600 reference screenshots).
    Sub-widgets stored at `(0, 0)` in those containers are placed in code and measured in `UiMeasurements.POSITIONS`:
    - `InstantAction.bin`: reuses the `hilite` frame at (399, 154) for the three map rows, 36 px apart.
    - `Challenge.bin` / `LoadGame.bin`: scrollbar `nub` at `(773, 212)`; `hilite` steps `+36 px`/row from `(399, 154)`; `Challenge.bin:Check` is placed beside completed rows at run time.
    - `SHELL/OPTIONSMENU/optionsmenu.bin`: 10 `radial` radio circles at `(36, 108), (123, 108), (208, 108)` (Detail), `(589, 108), (702, 108)` (Colour depth), `(387, 201), (387, 295), (387, 388)` (Resolution), `(645, 326), (645, 424)` (Shadows); alpha-blended volume fills (`SoundColorSlide`, `alpha = 164`) at `x = 35, y = 299 / 370 / 441` and handles at `y = 291 / 362 / 432`.
    - `progress.bin`: `hint` (`500×85`) centered at `(150, 486)`; `LOADING_PROGRESS` dots at `(574/596/617/638, 326)`.
    - `SPLASH/*.bin`: logos centered on 800×600 — `globalsplash` `(249, 172)`, `catsplash` `(0, 129)`, `RPSplash` `(202, 207)`.
    - `tutorial.bin`: the initial menu backdrop is frame 2 of `background` (zero-based). `Tutorial.ini`
      places `dialog` per stage (default `(253, 358)` with `next`/`prev`/`quit` at `dialog + dst`) and
      also positions `arrow` and `hint` (stage `[002]` arrow `(26, 99)`, stage `[005]` hint `(523, 346)`).
    - `SaveDialog.bin`: `nub` at `(773, 232)`, `cursor` starts at `(401, 118)`, `hilite` steps `+36 px`/row from `(399, 190)`.
    - `viewport.bin` (`FULLSCREENVIEWPORT`): `800x600` frame at `(0, 0)`, `camera` toggle at `(6, 543)`, `expand` shrink button at `(780, 580)`.
  - **Floating dialogs and HUD sub-panels** (`bankrupcywarning.bin`, `_hiredialog.bin`, `_builddialog.bin`,
    `all*menu.bin`, `buildinglistmenu.bin`, `*stats.bin`, `CommandStudentMenu.bin`, `SpawnStudentMenu.bin`,
    `graphsmenu.bin`, `graphsdialog.bin`, `financesmenu.bin`, `NewspaperMenu.bin`, `objectives.bin`,
    `EventDescription.bin`, `BannerHistoryMenu.bin`, `_pathsmenu.bin`, `nav_box.bin`,
    `AreYouSureScreen.bin`, and `hud.bin` bottom-bar/report-card children): child widgets store
    **panel-relative** coordinates in `frame.rect` and `layer.dst`, while the top-level panel/bar screen
    origins and dynamically positioned grids live in the executable and are measured in `UiMeasurements.POSITIONS`
    (90%–100% opaque pixels within RGB555 rounding `≤ 8`):
    - **HUD (`hud.bin`, `nav_box.bin`):**
      top bars `bg_left (0, 0)`, `bg_center (323, 0)` (centered), `bg_right (545, 0)`; top-left 5 buttons
      (`40×40` at `y = 5`) at `x = 7, 56, 105, 155, 204`; top-right 5 buttons (`40×40` at `y = 5`) at
      `x = 556, 605, 654, 704, 753`; `startray`/`stars` at `(346, 39)`; bottom corners
      `bg_left_bot`/`nav_box (0, 487)`, `bg_center_bot (137, 528)`, `bg_right_bot (611, 449)`;
      speed radio circles (`13×13`, inner `9×9` at `dst=(2, 2)`) at `(147, 580)` (1×), `(163, 580)` (2×),
      `(179, 580)` (4×), `pause` at `(198, 567)`, and centered `pause_overlay` (`287×123`) at `(256, 238)`
      (`ff0`–`ff2` and `bg_center_bot2`/`3` for 1024/1280 are unused on 800×600; ST-Neo uses the narrowest bar that covers
      the gap between the side pieces in a wider window, its extra wood tucked under them);
      `bg_center_bot` children (`newspaper`, `ObjectivesButton`, `HistoryButton`, `Focus*`) sit at
      `(137, 528) + dst`; `bg_right_bot` children sit at `(611, 449) + dst` (`reportcard (623, 464)`,
      `expand (780, 580)`, `ReportCardGreen`/`Red` at `x = 697`); `trash (698, 347)`.
      The `stars` and `startray` sequences alternate highlighted red and normal pale artwork. Each
      `stars` frame has five gold stars, while each `startray` frame has five empty stars. The runtime
      layers the normal trays and crops the gold layer to the rating in half-star steps. The nav-box
      `background` frames are idle globe art for zoom levels 0–2, from largest to smallest. The
      `rotate_*_over` frames are highlights, and the zoom hover and press art uses the matching
      `ZoomIn` or `ZoomOut` image family at each level. HUD button tooltips use the imported
      `slidedownmenu_popup_text.json` table with a 1.5-second delay.
    - **Top-bar dropdown menus (all 10 buttons):**
      every dropdown column hangs at `x = parent_button_x − 2` (`5, 54, 103, 153, 202, 554, 603, 652, 702, 751`),
      stacking `42×41` buttons at `y = 49 + 41 × row` with a `46×5` bottom cap at `(col_x − 2, 49 + 41 × n)`.
      - **Build menu (`_buildmenu.bin`, `icons.bin`, `_buildslideout.bin`, `_builddrop.bin`, `_builddialog.bin`):**
        6 group rows (`y = 49..254`); icons (`42×35`) run horizontally at `x = 46 + 42 × col, y = row_y + 3`
        (Academic 10, Admin 6, Athletic 6, Entertainment 5, Food 5, Restrooms 3), backed by `slidebutton` at
        `(icon_x − 1, row_y)` and capped by `slidetab` at `(46 + 42 × n, row_y)`. Size dropdowns (`_builddrop.bin`)
        drop at `(icon_x, row_y + 42 + 36 × i)` with `dropbutton_*` frames at `(icon_x − 1, row_y + 41 + 36 × i)`.
        Building cards (`_builddialog.bin`, `296×153`) open at `(icon_x + 43, row_y + 41)` beside multi-size
        dropdowns or `(icon_x, row_y + 41)` directly below single-size icons (verified on all 6 groups).
        The catalog joins each building to its menu icon by `CategoryIconName` and to its size badge by
        `ClassificationIconName`. Candy and soda each have two portable variants that share the same
        badge art. A card previews on hover and pins on click. Its picture is the Build target. The UI
        uses padlock art for missing prerequisites on the current lot. Persistent unlock state and
        unlock banners belong to M7.
      - **Objects & Landscape (`objectsmenu.bin`, `_objectsslideout.bin`, `_plantsslideout.bin`):**
        Objects column at `x = 54` (5 groups: Fences 8, Fountains 6, Statues 6, Other 10, Editable Signs 3;
        icons at `x = 97 + 42 × col, y = 51 + 41 × g`); Landscape column at `x = 103` (2 groups: Trees 9 at `y = 51`,
        Bushes 6 at `y = 92`, starting at `x = 146 + 42 × col`, with size/variant dropdowns dropping at
        `y = row_y + 42 + 36 × k` inside `dropbutton_*` frames). A landscape row shows one icon per family:
        the decorations whose `IconName` widgets share a measured column `x`, with the topmost one in the row
        (its `decoration_popup_text` entry, such as `OakGreenMed` "Green Oak", is the family tooltip). Hovering
        it drops the whole family in catalog order at `row_y + 42 + 36 × k`; icons repeat when two sizes
        share art (`OakGreenLrg` for Huge and Large). This matches every measured dropdown position. Objects
        have one icon per decoration and show its price as the tooltip; landscape items show their names.
      - **Paths & Terrain (`_pathsmenu.bin`):** `PathBackground` opens at `(195, 49)` with `4×4` `Path1` grid
        starting at `(208, 82)` (`38 px` pitch) and brush buttons at `y = 232`; `LawnBackground` opens at
        `(195, 85)` with `Path1` starting at `(208, 118)` and brush buttons at `y = 192`. Path swatch `i`
        is `walkway_%02d` (style `i`). The eight lawn swatches are `grass1`, `flowers1`, `flowers01`, then
        `flowers01a`–`e`; ST-Neo paints only `grass1` (grass) and `flowers01` (flowers) so far.
      - **Staff / Create Student / Havoc (`_hiremenu.bin`, `_hiredialog.bin`, `SpawnStudentMenu.bin`, `HavokSlideOutMenu.bin`):**
        column at `x = 202` (8 buttons, `y = 49..336`, `principal_button` unused); `_hiredialog.bin` and
        `SpawnStudentMenu.bin` both open at `(243, 90)` (`_hiredialog` `faces (261, 121)`, `hire (294, 331)`;
        `SpawnStudentMenu` `faces (281, 153)` and 6 personality bars at `x = 353, y = 140 + 38 × i`);
        `HavokSlideOutMenu.bin` slides right from `Havok_Button` at `x = 245, 287, 329, y = 338` (caddies at
        `x = 244, 286, 328, y = 336`, `nubright (370, 336)`). Staff `UIFaceID` values index the
        `faces` record's frame order. The referenced image indices run in reverse order. The two
        `nub` records belong to different containers, one for the column end and one for candidate
        position. Create Student groups its face frames by body type, with five pairs of images per type.
      - **Right-side list menus (`allstaffmenu.bin`, `allstudentsmenu.bin`, `buildinglistmenu.bin`, `allbuildingsmenu.bin`):**
        each `189×263` spiral notepad docks flush left of its dropdown column (`(365, 49)` Staff, `(414, 49)`
        Students, `(463, 49)` Buildings), with `up`/`down`/`close`/`label` at `origin + dst`, `highlight` at
        `origin + (37, 42)` (`+17 px` per row), and `allstudentsmenu` `AveragePersonality` bars at
        `x = 518, y = 90 + 38 × i`. Selecting a name opens its stats notebook and focuses the map
        camera on the item. The category column and list can stay open alongside the stats.
      - **Graphs & Finances (`graphsmenu.bin`, `graphsdialog.bin`, `financesmenu.bin`):**
        dropdown at `x = 702` (7 buttons, `y = 49..295`, cap `(700, 336)`); all `350×218` summary/history/rating
        graph panels dock flush left at `(352, 49)` with `close` at `(671, 55)`. `graphsmenu.bin` also embeds
        finance panels (`Summary_Background`, `Time_Background`) whose art is older than the original's screen
        (a smaller profit box at the far right); `financesmenu.bin`'s `IncomeExpense` art matches the reference,
        with its profit figure starting at `x = 552`. The summary shows one day's figures: in the reference
        the six staff and six building lines add up to Total Expenses, and Total Income minus that is the
        Profit Total (`7,448 − 5,486 = 1,962` on Day 135).
      - **In-game Options (`INGAMEUI/OPTIONSMENU/optionsmenu.bin`):** `save (751, 49)`, `exit (751, 90)`,
        `nub (749, 131)` (`settings` is unused in-game).
    - **Right-edge stats panels (`staffstats.bin`, `buildingstats.bin`, `studentstats.bin`, `decorationstats.bin`):**
      all four (`189×308`) dock flush above `bg_right_bot` at `(611, 141)`, with tabs at `x = 645, 696, 747, y = 141`,
      `tabstrip (624, 176)`, buttons at `(611, 141) + dst`, and `BarGraphFull` (`82×18`) meters at `x = 715`
      (`38 px` vertical pitch: staff `y = 227/265/303`; building & decoration condition `y = 303`; student tab 1
      `y = 227/284/322/360` and tab 2 `y = 227..417`). The first tab uses the report-card space for a
      live preview. The building's occupants tab has separate boxes for staff (with salaries) and students.
      `CommandStudentMenu.bin` opens beside StudentStats at `(440, 203)` with four command buttons
      at `x = 582, y = 234/255/276/297`, and separate art for available and unavailable commands.
    - **Centered modal dialogs:** centered on 800×600 at `(floor((800 − W)/2), floor((600 − H)/2))` —
      `bankrupcywarning.bin (252, 184)`, `EventDescription.bin (252, 193)`, `AreYouSureScreen.bin (252, 236)`,
      `objectives.bin` challenge `(252, 187)` and Instant Action `(252, 212)` (plus HUD toggle button `(472, 567)`),
      `BannerHistoryMenu.bin (225, 88)` (plus `nub (549, 136)` and HUD toggle button `(530, 567)`),
      `NewspaperMenu.bin (59, 12)` (`Images (304, 111)`, 4 `EventButton`s at `(149/468, 455/498)`), and all
      child buttons at `origin + dst`.
    - **Newspaper, event description and report card text:** the paper's `school_day` field holds only
      the day number ("SCHOOL DAY #" is baked into the page art). `event_button_1..4` hold an offered
      coupon's `events_text` name and price ("Pep Rally = $4,080") or "No Coupon Available.";
      `headline_col1..3` and `article_col1..3` hold the issue's stories (14 px headlines over 12 px
      bodies, wrapping and top-aligned in their columns). `EventDescription.bin`'s `description` holds
      up to three 14 px lines of the event's `events_text` description and `cost` holds "Cost: $4,920"
      (`DIALOG_COST` plus the price, with thousands commas). The original pauses the game while the
      paper is open. The HUD report card's five boxes (Academics, Athletics, Discipline, Morale,
      Facilities) are 18 px apart from `y = 488`; its percent and grade labels start at `y = 483` and
      need an 18 px line pitch over five lines (90 px) to fill the last row.
    - **Runtime-only widgets (`position_source = "bin_relative"`):** only 6 of 638 widgets have no fixed
      800×600 origin: `global/mousecursor.bin:mousecursor` (tracks OS cursor; `dst` is hotspot offset),
      `ingameui/emoticons/emoticons.bin` (`happy`, `learning`, `training`, `behaving` — 3D-to-2D billboards
      drawn above people in world space), and `shell/challenge/challenge.bin:Check` (placed beside completed
      challenge rows at run time). Unused cut/alt-res widgets in retail `.bin` files are tagged `"unused"`.
    - **Emoticons:** the four `emoticons.bin` icons are stat icons (Athletics, Happyness, Learning, Obedience),
      not mood icons. What triggers them is not known yet, so ST-Neo does not draw them. The thought bubbles
      over people (sad, food, restroom, illnesses) use the `Data/Textures/Emoticon/emoticon_*.tex` images;
      ST-Neo shows sad (happiness below 25), food and restroom (a pending eat or wee errand).
    - **Save and Objectives:** the in-game Options button drops down Save Game and Exit Game
      (`optionsmenu.bin`); the Instant Action objectives panel holds one fixed sentence in
      `random_dialog_pupup_text`. The full-screen viewport (`viewport.bin`) is a frame drawn over the interior
      with a camera button (cycles the room's cameras) and a shrink button. The art is 800x600, but ST-Neo
      draws it as a nine-patch (margins 74/19/8/63 px, measured) over the whole window, so the frame follows a wide
      window's edges and the buttons sit in its corners.
    - **Dynamic text fields (`UiMeasurements.TEXT_FIELDS` → `layout.json` `"texts"`):** all runtime dynamic UI text
      across all 208 reference screenshots (HUD cash/ticker/day/students/report card/pause subtitle/tooltips,
      build cards, hire stats, stats panels, list rows, finances/graphs, newspaper, events, objectives, history,
      save/load/challenge/instant-action/credits/loading-hint/tutorial) uses `ComixHeavy_1.cdf`
      (`fonts/comixheavy_1.res`, sans-serif with distinct lowercase); decorative headlines and buttons are baked
      into `.bin` bitmaps rather than drawn with `ComixHeavy.cdf`. Every screen's `layout.json` emits its
      measured `"texts": [{name, rect, font, size, color, align}]`.

**Image** (all little-endian, 33-byte header):

| Offset | Field |
|---|---|
| 0 | `CD` |
| 2 | u32 size of the whole image, header included |
| 6 / 8 | u16 width / height |
| 10 | 0 = unpacked, 1 = run-length rows |
| 11 | palette entry count *p* (≤ 255) |
| 12–16 | `00 0F <delta> <pad> 03`: byte 13 is `15` (RGB555 depth); byte 14 is `1` exclusively on the 168 compressed/delta frames of `catsplash.bin` and `0` on all 3,216 other images; byte 15 varies (uninitialized pad); byte 16 is always `3` |
| 17 | 4 × u32 tight non-transparent (`alpha > 0`) inclusive bounding box `(x0, y0, x1, y1)` — verified exact on 1,322/1,322 unique decoded images (0 mismatches) |
| 33 | *p* × u16 RGB555 palette (bits 10–14 red, 5–9 green, 0–4 blue) |

- **Unpacked:** *w*×*h* palette indices follow; the image is opaque.
- **Run-length:** *h* × u32 row start offsets (from the `CD`), then the rows. Each row is a sequence of
  operations; pixels not written are transparent:
  - `00`: end of row
  - `01 u16 n`: skip n pixels
  - `02 u16 n`: n × (index, alpha 0–31) pairs
  - `04 u16 n`: n black pixels, each followed by its own alpha byte (0–31)
  - `05 u16 n`: n black pixels sharing the one alpha byte that follows
  - `80+n`: n copies of the next index
  - `C0+n`: n literal indices

  `04` and `05` carry no colour; they are the soft drop shadow under the green "Hint" bar, the only image
  that uses them (it is stored twice: `LOADPROGRESS/progress.bin` and `TUTORIAL/tutorial.bin`, 500×85 and
  248×85). Their alphas run 1–11. Black is inferred: it matches the dark shadow edge under the bar in
  `uiref/shell/loadprogress_loading.png`. With these two opcodes both images decode exactly to the end
  of every row.
- **Not decoded:** the 168 frames of the developer-logo animation in `SPLASH/catsplash.bin`. What is known about the catsplash frames (header byte 14 = `1`):
  - The header's size field at offset 2 is **not** the stored size. The stored blob ends where the next container entry
    begins, so reading by the size field overlaps the next entry. The field is probably the size of the decoded
    run-length image (header, palette, row table and rows): frame `intro0000` gives 3,186, about right for 19
    non-empty rows of 71 pixels.
  - After the palette, a `u32` gives the length in bits of the bitstream that follows. On all 168 frames the stored
    blob is exactly `33 + 2p + 4 + ceil(bits / 8)` bytes.
  - The bitstream is read least-significant bit first. Its output includes the ordinary row table. Row 0's offset
    (`33 + 2p + 4h`) shows up as a plain 16-bit field after a preamble of 1,088 to 3,112 bits, longer for larger
    palettes (probably a code table; on `intro0000` it ends in 680 zero bits). In `intro0000` each following empty-row
    entry then takes 28 bits: its low 16 bits as they are, plus a 12-bit code that stands for the two zero high bytes.
    That suggests an LZ-style coder with 16-bit literals. The match codes vary from frame to frame and with position.
    The preamble and the match codes are not worked out.
  - They do not use the row opcodes directly: after the palette comes a u32 (probably the unpacked length, e.g.
    22,155 for the 39-colour first frame), then the bitstream.
  - Without the frames the developer logo can't be shown: `Background` (800x341, decoded) is only the empty stage the
    letters animate onto. ST-Neo's optional intro leaves this step out until the frames decode.
- `SPLASH/tmovie.bin` is the 1890-frame (571 distinct images) 800×600 intro cartoon: it decodes, but at
  play time rather than import (about 1 GB as RGBA). `IntroMovie` decodes each picture on a worker thread
  just ahead of the playhead (about 80 ms a picture in GDScript; the picture changes at most every other frame).
- **Playback rate of the splash sequences.** Every `tmovie.bin` frame stores `66.67` ms, which would make the cartoon
  126 s long. Its soundtrack `Sounds/Other/intro_movie.ogg` lasts 63.15 s, so the frames play at **30 a second**
  (1890 / 63.15 = 29.9). `catsplash.bin` agrees: 164 frames of `66.67` plus four `1500` ms holds take 11.47 s at
  1/30 s a short frame, against 11.50 s for `splash_catdaddy.wav`; at the stored 66.67 ms they would take 16.9 s. ST-Neo
  plays frames stored with the default `66.67` ms for 1/30 s and longer holds (`1500`, `4000`, `6000`) as stored
  (`OriginalIntro.frame_ms`).

Other `.bin` files: `CatCore/DX8/compiled_pc/VShader*.bin` (6) are compiled Direct3D vertex shaders and are not used.
`Data/main.bin` is a UI container with the same layout.

## Fonts (.cdf)

Verified both of the disc's two files in `Data/FONTS`. All fields are little-endian.
The original's loader reads a u16 version (0), a NUL-terminated face name, and
then the following 14 bytes. Offsets here start immediately after the NUL.

| Offset | Type | Field and confirmation |
|---|---|---|
| 0 | u32 | Windows character set. Both store 1 (`DEFAULT_CHARSET`), the value passed to `CreateFontA` when generating a cache. The shipped slot order is Windows-1252, including the euro, curly quotes and em dash at their CP1252 positions. |
| 4, 5 | u8 each | Bold and italic request flags. The generator uses them for the GDI weight and italic arguments. Both flags are zero in both files. |
| 6 | f32 | Raster line height. The generator stores `GetTextMetricsA`'s height from the 4× rasterization divided by four. It also supplies the denominator for the normalized horizontal metrics. |
| 10 | f32 | Nominal raster size. This comes from the magnitude of the requested GDI height divided by four. |

The records start at byte 27 in these files. There are always 256 slots, indexed
by the unsigned byte value in the original text. Each slot has a 32-byte header
followed immediately by its own kerning entries.

| Record offset | Type | Field and confirmation |
|---|---|---|
| 0, 4, 8, 12 | f32 each | Left, top, right and bottom UV of the glyph's cell in the atlas. Multiplying by the atlas dimensions isolates the expected glyph for each byte. The space and control slots have zero UVs. |
| 16, 20, 24 | f32 each | Left side bearing (A), ink width (B) and right side bearing (C), in units of line height. The generator takes these from `GetCharABCWidthsFloatA`, and the renderer positions the ink at pen + A and advances by A + B + C. Spaces advance without drawing. |
| 28 | u32 | Number of following 8-byte kerning entries for this slot. Each entry is a u16 next byte, two padding bytes, and an f32 adjustment in units of line height. The renderer checks the next byte and adds the matching adjustment to the pen. For example, `AV` in `_1` tightens by 2.75 px at its raster line height. |

The UV cell includes about one pixel of padding on each edge. For every nonempty
cell in both files, its width in texels is B × line height + 2 and its height is
line height + 2. All cells share a row-relative top and baseline, so descenders
are placed by the bitmap. There is no per-glyph vertical bearing or stored
baseline. Round the UV edges to texels when extracting integer rectangles.
The right edge of `«` in `_1` is 512.125 and rounds to 512.

The atlas starts immediately after slot 255 and ends at EOF. Both atlases use
the standard texture blob described above, with 512×512 BGRA8 mip 0 and ten
LZO1X-compressed mip levels. The high byte is 8-bit coverage. The RGB channels
also carry shading in the stylized face. The texture signature, mip lengths,
decoded byte count and visible glyphs all match the texture decoder.

| File | Bytes | Atlas source name | Line height / nominal size | Kerning | Appearance |
|---|---:|---|---|---:|---|
| `ComixHeavy.cdf` | 317,886 | `ComixNewB.tga` | 38.25 / 33.75 px | 0 pairs | Heavy comic lettering with capital-shaped lowercase glyphs |
| `ComixHeavy_1.cdf` | 164,088 | `ComixHeavy` | 40 / 35.75 px | 120 pairs across 23 slots | Sans serif with distinct lowercase glyphs |

Both headers say `ComixHeavy`. A software render of the second atlas at
14 px line height advances 70.35 px for the hire card's salary line, compared
with 70 px of ink in the reference capture. Its lowercase forms also match the
bankruptcy dialog body. The main-menu lettering and the bankruptcy headline
have different shapes and styling from either atlas.

## Music `.sgt` / `.spt` / `.aud` — partly understood

- `.sgt` are DirectMusic segments (`RIFF`/`DMSG`) whose wave tracks **embed whole RIFF WAVE files**
  (e.g. `FF_beach.sgt` contains `beach_FF_1.wav`…`beach_FF_3.wav`). No MIDI/DLS synthesis needed.
- `SchoolTycoon.spt` is a DirectMusic script that drives the transitions (intro/menu/in-game/
  transition segments per scenario). `SchoolTycoon.aud` is an audiopath config.
- The importer writes each embedded WAV to `sounds/music/<segment>.sgt/<wav name>.wav` (all 53 from the 23
  segments; the waves are 44.1 kHz stereo MS-ADPCM). From importer 17 it also writes `<wav name>.res`, the same
  sound decoded and stored as a Godot `AudioStreamWAV` in QOA: the music director plays these, since decoding
  MS-ADPCM in GDScript takes over a second per minute of music and a QOA resource loads in about a millisecond.
- Segment timing (length, markers, tempo) and the script's rules are in `docs/audio.md` section 2. The marker track
  is a `DMTK` with track header id `MARK`: `LIST MARK` chunks each holding a `play` chunk of a u32 item size (4)
  then one u32 tick time per marker (768 ticks a beat).

## Plain-text formats

- `.ini`: game rules and content. Examples: `Data/simulation.ini` (day cycle: `LengthOfClasses`,
  `LengthOfBreaks`, `LengthOfDay`; stat rates), `Data/buildings/*.ini`, `Data/people/*.ini`,
  `Data/scenario/{Beach,City,Farmland}.ini`, `Data/terrain/Levels.ini`.
- `.psys`: particle systems, `key = value` with a `/**** ... ****/` header.
- `.sndt`: sound triggers (`SOUND_TRIGGER_VERSION=1.4`, `NumTriggers`, `m_WavFilename=…`).
- `.eng`: English string tables (named `*_Text.eng`), not inspected yet.

## Particle systems `.psys` — interpreted from the files' own comments

94 files in `Data/Particles`, imported as KvText JSON. Every file starts from the same commented
template, so the comments document each option. The meaning below comes from those comments and has not
been checked against the original game in motion. Space is the mesh space: **Z-up, metres**. Particles
spawn at a particle-system node (type 62) on a mesh.

**Top level**
- `SourceArt`: the texture path. It resolves under the import as `particles/<name>.tga`, so use the
  extension given, even where a decoded `.png` of the same name exists. `Lice*.tga` (with
  `AnimateTextures`) is a numbered frame sequence.
- `DefaultParticleSize` (m), `DefaultLifespan` (s), `Range` (m, the maximum distance from the source).
- `MaxParticlesHighDetail` / `MaxParticlesLowDetail`: particle caps.
- `EmitScalarReference`: reference size for scaling the system to an object, e.g. `4.0f`.
- `MinPixels` / `MaxPixels`: screen-size clamps.
- `DragConstant`: also appears at the top level in 17 files (leftover body line after commenting out
  `//LinearDrag = {`, so parsers ignore it).
- Flags, enabled when present: `AdditiveTextures` (additive blend; otherwise alpha blend),
  `AnimateTextures`, `VisCheckOnCreation`, `LightOnCreation`.

**Modules** (a `Name = { ... }` block each; any of them may be absent or commented out):

| Module | Keys | Meaning |
|---|---|---|
| VolumeGenerator | `ParticlesPerSecond`, `EmitCount`, `EmitOffset` (x,y,z), `EmitDimensions` (x,y,z), `BoundaryVariance`, `GeometryType`, `Timing` | emits `EmitCount` particles `ParticlesPerSecond` times a second, at a random point of the shape fitted to the box from `EmitOffset` (its lower corner) of size `EmitDimensions`, plus a random offset of up to `BoundaryVariance` m. Shapes on the disc: point, box, sphere (case varies) |
| InitialVelocity | `BoundaryOffset`, `BoundaryDimensions`, `BoundaryVariance`, `GeometryType`, flags `RelativeEmitDirection`, `RelativeEmitVelocity` | the starting velocity is a random point of the same kind of shape, in m/s |
| InitialVariance | `SizeVariance`, `LifeVariance` (max fraction), `Color1`, `Color2` (RGBA 0–255) | the size and life vary by up to ± that fraction; the colour is random between Color1 and Color2 |
| PositionUpdater | `GlobalVelocity` (x,y,z) | velocity added to every particle (wind, rise) |
| PlanarAcceleration | `Direction` (x,y,z), `TimingFunction`, flags `RelativeToEmitter`, `FunctionTimingToLife` | constant acceleration (gravity: `0, 0, -3.3`), scaled by the timing function |
| LinearDrag | `DragConstant` | below 0 slows the particle, weighted by its speed |
| 2DRotation | `Min/MaxInitialRotationalVelocity` (rad/s), `RotationalVelocityPerSpeed` | billboard spin |
| GrowthRate | a function | growth in fraction of the current size per second (1.0 doubles each second) |
| AlphaFunction | a function | alpha, 0–255 |
| ColorBlendFunction | `DestColor1`, `DestColor2`, `Timing`, flag `BlendOverParticleLife` | fades the colour towards a random colour between the two destinations |
| StandardRenderer | — | camera-facing quads |

**Functions** are written `function( type=(v0, v1, …, vn) )`. Each is a curve over the particle's life,
0 to 1: the values are evenly spaced keys, linearly interpolated. A single value is a constant.
KvText splits them into key `function( type` and value `(v0, …))`; strip the brackets to get the
numbers. Timing functions such as `{ (function( type=(1, 1), P, period=3, amp=1, phase=0 ) }` add a
periodic part. Treat `P` as a sine of that period, amplitude and phase multiplying the curve. `{1}` or
`{ 1 }` means a constant 1.

## Not decoded yet

| Ext | Count | Notes |
|---|---|---|
| `.sts` | 27 | Saved simulation state (challenges in `Data/CHALLENGES/GAMES`): the layout below is complete; `game/importer/sts_reader.gd` reads all 27 with no leftover bytes (save versions 7 and 8, person records 7, 10 and 11), and 29 version-9 autosaves of challenge runs. Some fields are still unexplained. What ST-Neo keeps: `docs/saves.md`, "From .sts" |
| `.nvo` | 7 | Shader fragments for the NVIDIA `nvlinker.dll` (skinning) |

### Save files (`.sts`)

Verified byte-exact from byte `0` to `EOF` across all 27 retail challenge saves (`Data/CHALLENGES/GAMES/*.sts`) and 293 autosaves from the original executable (320/320 files). Little-endian throughout.

**Framing and strings.** Every string — including section tags — is length-prefixed: `u32 len` (counting the trailing NUL) followed by `len` bytes (`latin1`, NUL-terminated).

**Top-level layout:**
1. Header: `u32` (1), `u8` (0), `lstr` scenario path (e.g. `data/Scenario/FarmLand.ini`).
2. `lstr "[BEGIN_SIM_SAVE]"`: `u32` (`1`), `u32 save_ver` (`7`, `8`, or `9`), then 8 bytes (`save_ver < 9`, 16 B total in all 27 challenge saves) or 76 bytes (`save_ver == 9`, 84 B total in all retail autosaves: `+0x50` u32 `next_obj_id`, growing `160 → 413` across Days 15–117; `+0x3C/+0x40/+0x44` step `0→3/4/5` on Days 31–33 as school events unlock; `+0x4C` flips `0→1` on Day 117 on bankruptcy).
3. `lstr "[SIM_VARS]"`: 28 bytes (`+0x00` u32, `+0x04` f32, `+0x08` i32 `money`, `+0x0C` f32 `sim_time` in seconds at 100 s/day, `+0x10` f32, `+0x14` f32, `+0x18` u32 `day`), followed by `+0x1C` `lstr challenge_ini` (`""` in sandbox saves, e.g. `"data/challenges/easy/002.ini"` in challenge saves).
4. `lstr "[STRUCTURE_LIST]"`, `u32 count`, then `count` × `[STRUCTURE_ENTRY]`.
5. `lstr "[STAFF_LIST]"`, `u32 count`, then `count` × (`[STAFF_ENTRY]` + `[PATH]`).
6. `lstr "[STUDENT_LIST]"`, `u32 count`, then `count` × (`u32 archetype_tag` + `[STUDENT_ENTRY]` + `[PATH]` + 17-byte tail).
7. `lstr "[DECORATIONS_LIST]"`, `u32 count`, then `count` × `[DECORATION_ENTRY]`.
8. `lstr "[PATH_DATA]"` (201×201 campus tile grid; when `save_ver == 7` in 12 older challenge saves, `[PATH_DATA]` v1 appears between `[BEGIN_SIM_SAVE]` and `[SIM_VARS]` instead).
9. `lstr "[END_SIM_SAVE]"` (EOF immediately after the NUL).

#### `[STUDENT_ENTRY]`

Preceded in `[STUDENT_LIST]` by a `u32` student-type tag (`1, 2, 4, 5, 6, 7, 8, 9`, pairing 1-to-1 with `post+0x16` below). By trait ranges over the 676 students of the 27 challenge schools, the tag is the student type: `1` MaleNormal, `2` FemaleNormal, `4` MaleNerd (Rowdy 1–3), `5` Jock (Friendly 3–7, Clutz 1–2), `6` Cheerleader (Friendly up to 10), `7` Rocker, `8` Snob (Friendly 1), `9` Bully. Tag `3` never occurs. The names agree with the models' genders except tag `5`: its students all have female first names, though `students.ini` makes the Jock male. After `lstr "[STUDENT_ENTRY]"`:

**Pre-name block** (offsets from the byte after `"[STUDENT_ENTRY]\0"`):

| Offset | Type | Meaning & evidence |
|---|---|---|
| `0x00` | `u32` | Always `1` (2234/2234 v11 records). |
| `0x04` | `u32` | Always `2` (entity class id: student). |
| `0x08` | `f32` | Student age / time since spawn in seconds (`+100.0` per day across consecutive saves; e.g. `id=156` goes `8.0 → 92.9 → 192.9 → … → 1593.1` Days 15–31). |
| `0x0C` | `12 × f32` | 3×4 row-vector world transform matrix (same convention as `.mesh`); translation `(x, y, z)` at `0x30..0x3B` is the student's world position (Z-up, metres). |
| `0x3C` | `u32` | Unique `obj_id` (shared namespace with structures, action points, and staff; persists across days). |
| `0x40` | `u32` | Always `1`. |
| `0x44` | `u32` | Record format version: `11` in all retail gameplay autosaves; `10` in 15 challenge saves (omits the v11 string at `post+0x37`); `7` in `h003.sts` and `m006.sts` (single animation string and 9 fewer bytes in the post-animation block). |
| `0x48..0x5B` | `5 × u32` | Constants `1, 1, 0, 1, 1` across all 2234 v11 records. |
| `0x5C` | `lstr`, `i32`, `lstr` | `"OLDFOOD"`, `-1`, `"OLDFOOD"` in every inspected save (legacy placeholder). |
| next | `lstr` | Student full name (e.g. `"Chris Johnson"`). |

**Post-name block** (offsets from the byte immediately after the name's NUL):

| Offset | Type | Meaning & evidence |
|---|---|---|
| `0x00..0x0F` | `4 × u32` | Constants `1, 2, 1, 1` (all 2234 v11 records). |
| `0x10..0x15` | `6 × u8` | Static traits: `IQ`, `Athletic`, `Friendly`, `Cute`, `Rowdy`, `Clutz` (0–10: a few students of the retail `e008`, `h007`, `m004` and `m005` have one trait at `0`). Confirmed against `Data/People/studenttraits.ini` ranges per archetype: `MaleNerd` (`pre=4`) has `[4]` in 1–3 (`Rowdy`) and `[5]` in 1–5 (`Clutz`); `Rocker` (`pre=7`) has `[4]` in 5–10; `Bully` (`pre=9`) has `[4]` in 7–10; `Jock`/`Cheerleader` (`pre=5,6`) have `[5]` in 1–2 (`Clutz`). |
| `0x16` | `u8` | Student archetype id (`1, 2, 3, 5, 6, 7, 8, 9`), paired 1-to-1 with the `pre_u32` before `[STUDENT_ENTRY]` across all autosaves and all 27 challenge saves: `(1,1)` MaleNormal, `(2,2)` FemaleNormal, `(4,5)` MaleNerd, `(5,3)` female athletic (Jock/Cheerleader trait range), `(6,6)` Cheerleader, `(7,7)` Rocker, `(8,8)` Snob, `(9,9)` Bully. |
| `0x17..0x19` | `3 × u8` | Always `0, 0, 0`. |
| `0x1A..0x29` | `4 × f32` | Dynamic stats `0..100`: `obedience`, `academics`, `athletics`, `happiness`. |
| `0x2A` | `u8` | Always `0`. |
| `0x2B` | `f32` | **Hunger** (`NeedToEat`, `0.0` = just ate, `1.0` = hungry). Rises at `+0.005/s` (`+0.50/day`, matching `BaseNeedToEatTickFactor` in `Data/simulation.ini`). Confirmed: stays `1.0` in `saves3/` (which has `Port_o_potty` + `SodaMachineA`, no cafeteria), and drops near `0.0` immediately on visiting `Classic` cafeteria in `events/saves/` (e.g. `id=185` `0.14 → 0.64 → 1.00` Days 28–30; `id=156` `1.00 → 0.11 → 0.61 → 1.00` Days 28–31). |
| `0x2F` | `f32` | **Bladder** (`NeedToWee`, `0.0` = relieved, `1.0` = desperate). Rises at `+0.005/s` (`+0.50/day`, matching `BaseNeedToWeeTickFactor`). Confirmed: in `saves3/` (has `Port_o_potty`, no cafeteria), drops to `0.139..0.395` while `hunger` stays `1.0` (e.g. `id=144` `0.139 → 0.639` Days 14–15, `8.6 m` from `Port_o_potty`; `id=112` `0.306 → 0.806` Days 8–9). |
| `0x33` | `u32` | **Illness / injury state**: `0` = healthy, `1` = injured, `2` = flu, `3` = lice, `4` = food poisoning. Confirmed: `1` jumps from `0 → 3` students across the earthquake (`havoc3/eq_before.sts → eq_after.sts`) and appears in `GenericGym` (Days 20–21); `2` appears with `anim1="Sit_Flu"` (`id=307`, Day 20 in `NursesOfficeSmall`) and persists 4 days without a nurse (`id=401`, Days 56–59); `3` spreads contagiously (`arcade/` Days 2–15: `1 → 2 → 3 → 4` students; `events/saves/` Day 15→16: `1 → 2`) and is cured at `NursesOfficeSmall` (Day 20→21); `4` appears exclusively on Days 30 (14 students) and 31 (3 students) after `"Food poisoning in the cafeteria!"` on Days 28–30 (`events/saves/`). Each non-zero value pairs 1-to-1 with a persistent emoticon (`aa+0x38`: `1→6`, `2→7`, `3→4`, `4→3` with duration `-1.0`). All 17 food-poisoned students have `aa+0x0A = 1` (leaving immediately), suffer normal 1-day stat decay (`Δob ≈ -5, Δac ≈ -7.5, Δat ≈ -7, Δha ≈ -5.5..-6.4`, no class gains), and vanish by the next day's save. |
| `0x37` | `lstr` | Present only when `ver >= 11`: a second animation name, `""` (bytes `1, 0`) in all 2234 v11 records above, but `"Run"` in 48 of 2376 student records in 15 of 29 autosaves of challenge runs (from `h001`, `h003`, `m002` and a few others). `anim1` is then `Run`, `Walk`, `Cafe_Idle`, `Sit_Learn` or other clips. Readers that skipped 5 fixed bytes here broke on those files with "file ends early". |
| next | `lstr` | `anim1`: current animation clip name (e.g. `Walk`, `Sit_Learn`, `Sit_Flu`, `Eat_Cafe`, `Bad_Action`, `SchoolMap`). |
| next | `3×u32, f32` | Present when `ver >= 10` (values typically `1, 16, 4096, <f32 phase/speed>`). |
| next | `lstr` | `anim2` (present when `ver >= 10`): movement/fallback clip name (`Walk`, or `Pizza_Walk` in `h001.sts`). |

**Post-animation block** (122 bytes = `0x7A` when `ver >= 10`, 113 bytes when `ver == 7`; offsets from byte after `anim2`'s NUL):

| Offset | Type | Meaning & evidence |
|---|---|---|
| `0x00` | `u8` | Always `0`. |
| `0x01` | `u8` | Boolean (`0`/`1`): `1` for almost all students in `MathSmall` (108/108), `Arcade` (61/61), `GenericGym` (106/110), `0` for `Classic` (85/89), `NursesOfficeSmall` (2/2), `NONE` (299/323). Guess: enrolled/attending scheduled class flag. |
| `0x02` | `i32` | Interaction target `obj_id` (`-1` if none). Matches another student's `obj_id` during social interactions (`u14=9`, e.g. Day 49 `id=367 ↔ id=370` `Bad_Action`/`Bad_ReAction`) or a building action-point `obj_id` (e.g. `144..146` in `MathSmall`, `212..213` in `DetentionCenterSmall` with `SchoolMap`). |
| `0x06` | `i32` | Interaction target kind: `-1` none, `0` self/idle (`Standing_Goof1`), `1` student (`u14=9`), `2` decoration/landscaper (observed once on `e003.sts` `Landscaper1`), `3` building action-point, `4` `[PATH_DATA]` tile (janitor sweeping). |
| `0x0A` | `u8` | **Leaving school flag** (`0` = normal, `1` = leaving campus). Confirmed across all 138 occurrences in `events/saves/`: every `aa+0x0A = 1` student is walking (`u14=2`) to the campus exit (`wp[0] = (8.5, 6.0)`, `aa+0x5D = 126`) and disappears by the next day's save (e.g. 16/16 Day 30 leavers and 5/5 Day 31 leavers match `analysis.txt`). **No separate leaving-reason enum is stored**: byte-level diff across students leaving for Unhappy, Low academics, and Low athletics shows all non-kinematic/non-timer fields identical; non-food-poisoning leavers display permanent `emoticon_sad` (`u38 = 8`, `f48 = 9999.0`), while food-poisoning leavers have `u33 = 4` and `u38 = 3` (`f48 = -1.0`). |
| `0x0B` | `f32` | Individual walk speed in m/s (`1.355..2.250`, centered on `Walkspeed = 1.8` in `Data/People/students.ini`; invariant across all days for all 121 tracked students). |
| `0x0F` | `i32` | Secondary copy of interaction target `obj_id` (equals `aa+0x02` across all 2234 records). |
| `0x13` | `u8` | Always `0`. |
| `0x14` | `u32` | Activity/AI state enum: `0` idle/transition in building, `1` starting walk, `2` walking (`Walk`, has `[PATH]` waypoints), `5` using building / seated (`Sit_Learn`, `Gym1`, `Eat_Cafe`, `Arcade`, etc.), `9` social interaction with another student (`Good_Action`/`Bad_Action`/`*ReAction`), `10` standing goof (`Standing_Goof1`). |
| `0x18` | `3 × f32` | Unit facing/heading vector `(dx, dy, dz)`. |
| `0x24` | `3 × f32` | Navigation / current grid-cell position `(x, y, z)` (identical to `aa+0x61`, within `≤ 4.4 m` of render position `0x30`). |
| `0x30` | `f32` | Action / step timer (seconds, `-13.1..2.0`). |
| `0x34` | `i32` | Always `-3` (absent in `ver == 7`). |
| `0x38` | `i32` | Active thought-bubble / emoticon id (`-1` none, `0..22`, matching `Data/Textures/Emoticon/emoticon_*.tex`: `3` food poisoning, `4` lice, `6` injured, `7` flu, `8` sad/leaving). |
| `0x3C` | `i32` | Queued or previous emoticon id (`0..26`; usually equals `aa+0x38`, differs in 62/2234 records during transitions). |
| `0x40..0x4B` | `3 × f32` | Emoticon timers: remaining display time (`0x40`), remaining fade/secondary time (`0x44`), total duration (`0x48`: `3.0` s, `10.0` s, `9999.0` s while leaving, `-1.0` for persistent illness icons). |
| `0x4C..0x4F` | `4 × u8` | Emoticon state flags: `(1,0,0,0)` active (`f44 > 0`), `(0,0,0,0)` fading (`f44 ≤ 0, f40 > 0`), `(0,0,1,0)` inactive (`f40 ≤ 0`). |
| `0x50` | `f32` | Emoticon height/bob (`1.00..1.50`; `1.00` on persistent illness icons, `~1.46..1.49` on normal bubbles). |
| `0x54` | `f32` | Emoticon scale (`0.65` normally; `0.10` for lice/food poisoning). |
| `0x58` | `f32` | Emoticon alpha (`0.0..255.0`). |
| `0x5C` | `u8` | Boolean (`0`/`1`), varies day-to-day (meaning not yet confirmed). |
| `0x5D` | `i32` | Target/assigned **action-point `obj_id`** (`-1` if none; matches an entry inside a structure's or decoration's `[ActionPoints]` table, or `126` for the campus-exit point on leaving students). |
| `0x61` | `3 × f32` | Duplicate of `aa+0x24` navigation position (`0.00 m` delta on 387/387 checked records). |
| `0x6D` | `i32` | **Building occupancy state**: `0` = none (`aa+0x71 == -1`, 617/617), `1` = entering / walking into building (9/9 have `[PATH]` waypoints into `Classic` or `DetentionCenterSmall`), `2` = inside / assigned to building (1608/1608). |
| `0x71` | `i32` | **Building `obj_id`** the student is in or entering (`-1` if none; matches `[STRUCTURE_ENTRY]` `obj_id` for `MathSmall`, `GenericGym`, `Classic`, `Arcade`, `DetentionCenterSmall`, `NursesOfficeSmall`). Being in detention is `aa+0x71 == <DetentionCenterSmall obj_id>` (13/13 observed occurrences). |
| `0x75` | `u32` | Seat / action-point slot index inside the building (`0..9`). |
| `0x79` | `u8` | Always `0`. |

**`[PATH]` and 17-byte tail** (follows `aa+0x7A`):
- `lstr "[PATH]"`, `u32 n_wp`, then `n_wp` × 20-byte waypoints `(f32 x, f32 y, f32 z, u32 node_type, i32 target_struct_id)` stored in **goal-first (reverse) order**: `wp[0]` is the final destination (e.g. `(8.5, 6.0, 0.1)` for campus exit, or inside target structure `target_struct_id` when heading to a building), and `wp[n_wp - 1]` is the student's current position. Followed by `lstr "[/PATH]"`.
- **17-byte tail** after `"[/PATH]\0"`: `u32` (always `1`), `u32` (always `2`), **`u32 detention_count`** (`+0x08`, range `0..3`), `u32` (always `1`), `u8` (always `0`). Confirmed: `detention_count` starts at `0` for every student before `DetentionCenterSmall` exists (Days 15–18), never decreases, increments exclusively on detention visits (when `obedience` jumps to ~100 or the student is inside `DetentionCenterSmall`), and caps at `3`; both observed `"Expelled"` departures (`events/saves/` Day 21 `Lori Davis`, Day 26 `Adam Grant`) occurred on students with `detention_count == 3`.

#### `[STRUCTURE_ENTRY]`

Verified across 1160 structure records in 307 saves (all 27 challenge saves + all autosave series) with zero leftover bytes. Offsets are from the byte after `"[STRUCTURE_ENTRY]\0"`:

| Offset | Type | Meaning & evidence |
|---|---|---|
| `0x00` | `u32` | Always `1` (1160/1160). |
| `0x04` | `u32` | Always `2` (1160/1160). |
| `0x08` | `f32` | Building age in seconds since placed (`+100.0` per day). |
| `0x0C` | `12 × f32` | 3×4 row-vector world transform matrix; translation `(x, y, z)` at `0x30..0x3B`. |
| `0x3C` | `u32` | Unique `obj_id` (referenced by students' `aa+0x71` and `[PATH]` waypoints). |
| `0x40` | `u32` | Always `1` (1160/1160). |
| `0x44` | `u32` | Record version (always `5`). |
| `0x48` | `f32` | **Burn-down health / progress (`1.0 → 0.0`)**: `1.0` in all 1145 non-burning records (`u4c ∈ {1, 2}`); drops below `1.0` exclusively when `u4c == 3` (on fire) right before the building vanishes — e.g. `events/saves/` Day 32 `MathSmall` (`0.4314`, gone Day 33), Day 60 `CandyMachineB` (`0.9110`, gone Day 61), `saves3/` Day 19 `SodaMachineA` (`0.3619`, gone Day 20). |
| `0x4C` | `u32` | **Condition / fire state**: `1` = normal (`cond > 0.33`, 686/686 records, min `0.3307`), `2` = worn or disaster-damaged (`0.0 ≤ cond ≤ 0.33`, 459/459 records), `3` = **on fire / burning down** (`cond == 0.0` in 15/15 records; every `u4c == 3` building in a multi-day series vanishes by the next day's save). Multi-day `cond == 0.0` survival occurs with `u4c == 2`, not `3`: tornado on Day 53 drops `Classic` and `GenericGym` to `cond = 0.0, u4c = 2` (Days 54–55/56) until fire later sets `u4c = 3` (Days 56/57), and hurricane in `havoc3/hu_before → hu_after → hu_after2` drops `MathSmall` to `cond = 0.0, u4c = 2` without burning. |
| `0x50` | `u32` | **Resale value** in dollars: `floor(cost × 0.5 × cond / 10) × 10` (`0` when `cond == 0.0`; confirmed across all buildings in `events/saves/` and `arcade/`, e.g. `MathSmall` cost `$1500`, `cond=0.9775 → $730`, `cond=0.33 → $240`; `Classic` cost `$4000`, `cond=0.973 → $1940`). In the two oldest challenge saves (`h003.sts`, `m006.sts`, which also have 26 action-point buckets and v7 students), this slot stores an `f32` instead (e.g. `150.0`, `400.0`, `2000.0`). |
| `0x54` | `u32` | Always `0` (1160/1160). |
| `0x58` | `u8` | Always `0` (1160/1160). |
| `0x59` | `f32` | **Condition** (`0.0..1.0`; decays at `0.05/day` down to a `0.33` floor unless pushed to `0.0` by disaster or fire; three challenge saves have values slightly above `1.0`, up to `1.693`). |
| `0x5D` | `lstr` | Building `UniqueName` (e.g. `MathSmall`, `Classic`, `Port_o_potty`, `JantitorSmall`). |
| next | `lstr` + table | `lstr "[ActionPoints]"`, `u32 n_buckets` (`27`, or `26` in `h003.sts`/`m006.sts`), then `n_buckets` × (`u32 count`, `count × u32 action_point_obj_id`). The bucket table is static for the lifetime of the building (0 changes across all 103 days of `events/saves/`); action-point ids occupy the gap between consecutive structure `obj_id`s and are referenced by students' `aa+0x02`/`aa+0x0F`. |

**Not in `[STRUCTURE_ENTRY]`:** neither building dirt/filth nor current occupant lists appear in `[STRUCTURE_ENTRY]` (all 1160 records end immediately after `[ActionPoints]`, and `0x54`/`0x58` remain `0` even with no janitor after Day 61 and on `Classic` during food poisoning Days 28–30). Occupancy is stored on each person's record (`aa+0x6D`/`aa+0x71`/`aa+0x75`).

**Building placement and aprons** (measured on the 27 challenge saves; `BuildSession.plan()` / `apron_cells()`):
- Every structure's origin is on a grid point (whole metres, 338/338), and every structure and decoration stands
  0.1 m above the lot's ground (2,738/2,738; one at 0.0999). Decorations sit on cell centres or cell edges instead.
  A model's own lawn, curbs and built-in path (the ramp's walk on the portables) lie up to 5 mm below its origin, so
  at ground height the terrain shows through them.
- Round each building the save holds walkway tiles on exactly the footprint cells (cell centre inside a
  `footprint` box) that no `unwalkable*` box overlaps (any overlap counts, unlike the footprint): 337 of 338
  buildings, in walkway style 0 or a style the school's author painted over it (286 keep style 0). The odd one, a
  Large Bathroom in m002, has no tiles under its apron at all. Area names match by prefix: the Large Detention
  Center's fourth body box is `unwalkable02`. The model's built-in path runs through its body to that walkway.

#### `[DECORATION_ENTRY]` and `[PATH_DATA]` (litter/trash and lawn/plant state)

**No separate trash/litter entity list exists in `.sts`.** Every byte of the file is accounted for by the sections above (0 bytes after `[END_SIM_SAVE]`; `[DECORATIONS_LIST]` has `count = 0` in all 293 non-challenge autosaves including `events/saves/`, `arcade/`, `havoc*`, `saves*` even without a janitor). Instead, path litter/wear and plant/decoration state are stored in `[PATH_DATA]` and `[DECORATION_ENTRY]`:

**`[PATH_DATA]`** (verified strictly across all 27 challenge saves and all autosaves):
- Header (16 bytes): `u32` (`1`), `u32 ver` (`1` or `2`), `u32 width` (`201`), `u32 height` (`201`).
- **v2** (15 challenge saves and all retail autosaves; `202,021` bytes total = `16 + 201 × 201 × 5`): `40,401` cells indexed by `idx = y × 201 + x` (1 m/cell matching world `(x, y)` coordinates — confirmed against Day 15 `Port_o_potty` at `(17, 46)` with cells `(18, 46), (19, 46)` and `MathSmall` at `(37, 11)` with cells `(37, 11..24)`). Each cell is `u8 tile_type` + `f32 cleanliness_or_condition`:
  - `tile_type = 0xFF`: unpainted terrain/grass (`condition = 1.0`, except 16 worn grass cells `0.93..0.996` in `e008.sts`).
  - `tile_type` `0x00..0x0F` (all but `0x01`, `0x02`, `0x0C`, `0x0F` occur in the 27 challenge schools; `0x07` in e0010 and e0011) are the paths menu's walkway styles `walkway_00..15`; `0x10` (4,766 tiles in e002, e004, e005) is the first lawn swatch, `grass1`. The lawns follow the walkways in the menu's order, the ground groups 16–23 of `docs/comments.md`. This is inferred from that order; no other lawn type occurs.
  - `tile_type ∈ {0x00, 0x03..0x06, 0x08..0x0B, 0x0D, 0x0E, 0x10}`: painted path tiles (`0x00` is also auto-placed around buildings and cleared back to `0xFF, 1.0` when a building burns down — e.g. `events/saves/` Day 107→108 removes the last 2 tiles when `SodaMachineB` vanishes).
  - **Wear & litter (Janitor):** `condition` starts at `1.0` and drops in steps of `0.002` (`CharacterPathDamage` in `Data/simulation.ini`, e.g. `0.996, 0.994, 0.936, 0.736`) as characters walk over tiles (and drops sharply on tornadoes, e.g. `max Δ = 0.930` on Day 32). As tile `condition` falls, the game overlays trash/dirt decals (`Data/Textures/Trash_textures/trash_03..010*.tex`). **The janitor resets `[PATH_DATA]` tiles back to `1.0`**: confirmed in `events/saves/` — `0` tile increases on Days 15–20 before janitor `Mr. Cushman` is hired on Day 20, then `268` tile resets back to `1.0` across Days 21–72 while `Mr. Cushman` is on staff (e.g. Day 21→22 `(44..48, 56)` jump `0.936..0.964 → 1.0`; Day 22→23 `(45..47, 11..15)` jump `0.736..0.742 → 1.0`).
  - **Landscaper advice trigger:** on Day 32 of `events/saves/` (`"Your school needs a landscaper."`), `[DECORATIONS_LIST]` is empty (`0` plants), while worn `[PATH_DATA]` tiles jump from `3 → 21` at `0.0` (`30 → 76` below `0.5`).
- **v1** (12 older challenge saves; `40,417` bytes total = `16 + 201 × 201 × 1`): `u8 tile_type` only (no per-tile `f32`).

**`[DECORATION_ENTRY]`** (verified strictly across all 2,400 records in the 14 challenge saves that contain decorations):
- Common prefix (72 bytes, same base header as `[STRUCTURE_ENTRY]`): `u32 1`, `u32 2`, `f32 age`, `12 × f32` transform matrix (`pos` at `+0x30`), `u32 obj_id`, `u32 1`, `u32 ver` (`6` in 2,363 records; `5` in 37 records in `h003.sts`/`m006.sts`).
- If `ver >= 6`: `lstr display_name` (e.g. `"Wall1"`, `"small"`, `"SmallAspen"`, `"Trash1"`, `"Quad Fountain"`).
- `lstr "[ActionPoints]"`, `u32 n_buckets` (`27`, or `26` for `ver == 5`), `n_buckets` × (`u32 count`, `count × u32 action_point_obj_id`), `lstr "[/ActionPoints]"` (decorations only: a structure's table has no closing tag). Bucket `17` is `CLEAN_POINT` (Janitor: fences, tables, statues, signs, trash cans `Trash1`/`Trash2`); bucket `18` is `LANDSCAPER_POINT` (`GenericLandscaperPoint.ini` `Spray_High`: all trees `Tree1..Tree5*`).
- **`f32 condition`** (`0.0..1.0`): **plant / decoration cleanliness/health** tracked for the landscaper/janitor (e.g. `Tree1 = 0.985`, `Tree4 = 0.834`, `Tree3h = 0.787`, `Fountain4 = 0.034`, `Statue3 = 0.425`, `Trash1 = 0.763`; static walls/fences/signs store `0.0`).
- `lstr unique_name` (e.g. `"Tree3h"`, `"Fence6"`, `"Trash1"`, `"Fountain4"`).

#### `[STAFF_ENTRY]`

Verified strictly across all 1,241 staff records in 307 saves (all 27 challenge saves + all autosaves). Staff inherit the same `Person` base layout as `[STUDENT_ENTRY]`, replacing student traits/needs/illness with staff stats and a role-specific post-`[/PATH]` tail:

1. `u32 role_id`: `11` Principal, `12` Teacher (`Teacher`, `Teacher2..5`), `13` Coach (`Coach1..4`), `14` Janitor (`Janitor1`), `15` Lunch Lady (`Lunch Lady1..2`), `16` Maintenance (`Maintainance`), `17` Landscaper (`Landscaper1`).
2. `lstr staff_type` (e.g. `"Principal"`, `"Janitor1"`, `"Maintainance"`, `"Landscaper1"`).
3. Same `0x7C`-byte pre-name block as `[STUDENT_ENTRY]` (`u32 1`, `u32 2`, `f32 age`, `12 × f32` transform matrix with position at `+0x30`, `u32 obj_id` at `+0x3C`, `u32 1`, `u32 ver` ∈ `{7, 10, 11}`, `5 × u32`, `"OLDFOOD"`, `-1`, `"OLDFOOD"`, `lstr name`).
4. **Staff post-name block** (from byte after name's NUL):
   - `+0x00`: `u32 1`, `+0x04`: `u32 1`.
   - `+0x08..+0x0A`: `3 × u8` (`skill`, `fun`, `strict`; `0, 0, 0` on Janitor/Maintenance/Landscaper/Lunch Lady).
   - `+0x0B`: `f32 salary` (`0.0` on Principal).
   - `+0x0F`: (when `ver >= 11`) the same `lstr` as `[STUDENT_ENTRY]` `post+0x37`; always `""` for staff so far.
   - `lstr anim1`, then (when `ver >= 10`) 16-byte anim state + `lstr anim2` (`"Walk"`).
   - Same **post-animation block** (`aa`) as `[STUDENT_ENTRY]` (`122` bytes when `ver >= 10`; `113` bytes when `ver == 7`, omitting `aa+0x34..0x3B` and `aa+0x5C`).
5. `[PATH]` (`u32 n_wp`, `n_wp × 20 B` goal-first waypoints, `lstr "[/PATH]"`).
6. **Role-specific tail after `"[/PATH]\0"`** (all constants across all 1,241 records — no job state lives here):
   - Principal (`11`): `0` bytes (307/307).
   - Teacher (`12`), Coach (`13`): `12` bytes, always `u32 1, u32 1, u32 0` (633/633).
   - Janitor (`14`), Lunch Lady (`15`), Maintenance (`16`), Landscaper (`17`): `8` bytes, always `u32 1, u32 1` (301/301).

**How worker jobs and targets are encoded** (all inside the shared `aa` block, `anim1`, and `[PATH]`):
- **Maintenance (`role_id = 16`)**: `aa+0x5D` holds the target building's bucket-`15` (`FIX_POINT`) action-point `obj_id`, and while walking (`anim1="Walk"`, `aa+0x14=2`), `wp[0].target_struct_id` holds the target `[STRUCTURE_ENTRY]` `obj_id`. While actively repairing, `anim1="Fix"`, `aa+0x14=5`, `n_wp=0`, and `aa+0x71` equals the building's `obj_id` (confirmed across `saves4/` Days 3–22 and challenge saves `e0010`, `e0011`, `e002`, `e004`, `h001`, `h003`, `h007`, `m001`, `m002`, `m005`; e.g. `saves4/` Day 15 `MathSmall(103)` `i5d=122`, Day 5/8 `MaintenanceSmall(164)` `i5d=170`, `e004.sts` `LibrarySmall(62)` `i5d=81`). Note that while leaving building A en route to building B, `aa+0x71` still holds A until exiting A's bounds while `aa+0x5D` and `wp[0]` already point to B (e.g. `saves4/` Day 11 `i71=164`, `i5d=161 → GenericGym(128)`).
- **Janitor (`role_id = 14`)**: two job modes:
  - *Sweeping a `[PATH_DATA]` tile*: `aa+0x06 = 4`, `aa+0x5D = -1`, `aa+0x71 = -1`. While walking to the tile (`events/saves/` Day 26 `i06=4`, `wp[0]=(38.5, 11.5)`), `anim1="Walk"`, `aa+0x14=2`; while sweeping (`events/saves/` Days 35–38, 43, 47–49; `m001.sts`), `anim1="Sweep"`, `aa+0x14=5`, `n_wp=0`, positioned directly on the `t=0x00` tile being reset to `1.0` (e.g. Day 35 `(39.5, 79.5)` on tile `(39, 79)` `0.988 → 1.000` by Day 36; Day 37 `(47.5, 56.5)` on `(47, 56)` `0.994 → 1.000` by Day 38).
  - *Cleaning a decoration*: `aa+0x5D` holds the decoration's bucket-`17` (`CLEAN_POINT`) action-point `obj_id` (e.g. `e0011.sts` `i5d=814 → Statue3(799)`, `e002.sts` `i5d=1200 → Statue2(775)`, `h003.sts` `i5d=869 → Statue3(867)`).
- **Landscaper (`role_id = 17`)**: `aa+0x5D` holds the target tree's bucket-`18` (`LANDSCAPER_POINT`) action-point `obj_id` (100% of active landscapers in `e0011`, `e002`, `e003`, `e004`, `e007`, `m005`; e.g. `m005.sts` `Tree4c(892)` `i5d=894/896`), `anim1="Walk"` (`aa+0x14=2`) en route and `anim1="Spray_High"` (`aa+0x14=5`, `n_wp=0`) while tending.

## Executable `SchoolTycoon.exe`

- 32-bit PE, MSVC. Imports `d3d8`, `DDRAW`, `ole32` (DirectSound/DirectMusic via COM), `WINMM`,
  `WS2_32` (sockets), `AVIFIL32`/`MSVFW32` (AVI video). Links LZO 1.04 and Ogg Vorbis.
- The socket code is the engine's: a client/server session manager whose messages name vehicles, teams, radar
  and victory, none of which School Tycoon has. No menu reaches it (the shell offers Play, Tutorial, Instant Action,
  Challenge, Load Game, Settings, Update, Credits and Quit) and the readme names no network play: the game is
  single-player.
- No SafeDisc/SecuROM. Disc check: walks `GetLogicalDriveStrings` (skipping `a:\` and `b:\`) and
  compares each volume label with `SCHOOLV1`; on failure shows "Insert School Tycoon CD".
- At startup it changes to its own folder (from the command line) and writes that folder to
  `HKCU\Software\CatDaddyGames\SchoolTycoon\InstallDirectory` (REG_SZ, no trailing backslash).
- Saves go to `<install>\data\saved_games\`. Display modes offered: 800×600 and 1024×768, windowed or
  fullscreen.
- `School.exe` (launcher) runs `SchoolUpdater.exe`, which contacts the defunct `update.catdaddy.com`.
