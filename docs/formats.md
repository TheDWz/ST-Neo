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

## Music `.sgt` / `.spt` / `.aud` — partly understood

- `.sgt` are DirectMusic segments (`RIFF`/`DMSG`) whose wave tracks **embed whole RIFF WAVE files**
  (e.g. `FF_beach.sgt` contains `beach_FF_1.wav`…`beach_FF_3.wav`). No MIDI/DLS synthesis needed.
- `SchoolTycoon.spt` is a DirectMusic script that drives the transitions (intro/menu/in-game/
  transition segments per scenario). `SchoolTycoon.aud` is an audiopath config.
- To do: pull out the WAVs, and work out the script's transition rules.

## Plain-text formats

- `.ini`: game rules and content. Examples: `Data/simulation.ini` (day cycle: `LengthOfClasses`,
  `LengthOfBreaks`, `LengthOfDay`; stat rates), `Data/buildings/*.ini`, `Data/people/*.ini`,
  `Data/scenario/{Beach,City,Farmland}.ini`, `Data/terrain/Levels.ini`.
- `.psys`: particle systems, `key = value` with a `/**** ... ****/` header.
- `.sndt`: sound triggers (`SOUND_TRIGGER_VERSION=1.4`, `NumTriggers`, `m_WavFilename=…`).
- `.eng`: English string tables (named `*_Text.eng`), not inspected yet.

## Not decoded yet

| Ext | Count | Notes |
|---|---|---|
| `.mesh` | 306 | Binary geometry. Starts with small u32 counts, then floats |
| `.bin` | 60 | UI layouts (53 under `Data/UI/`), e.g. `main.bin` starts with u32 100 then the name `main` |
| `.sts` | 27 | Saved simulation state (challenges in `Data/CHALLENGES/GAMES`): scenario path, then `[BEGIN_SIM_SAVE]` |
| `.nvo` | 7 | Shader fragments for the NVIDIA `nvlinker.dll` (skinning) |
| `.cdf` | 2 | Fonts (`ComixHeavy`) |

## Executable `SchoolTycoon.exe`

- 32-bit PE, MSVC. Imports `d3d8`, `DDRAW`, `ole32` (DirectSound/DirectMusic via COM), `WINMM`,
  `WS2_32` (LAN multiplayer), `AVIFIL32`/`MSVFW32` (AVI video). Links LZO 1.04 and Ogg Vorbis.
- No SafeDisc/SecuROM. Disc check: walks `GetLogicalDriveStrings` (skipping `a:\` and `b:\`) and
  compares each volume label with `SCHOOLV1`; on failure shows "Insert School Tycoon CD".
- At startup it changes to its own folder (from the command line) and writes that folder to
  `HKCU\Software\CatDaddyGames\SchoolTycoon\InstallDirectory` (REG_SZ, no trailing backslash).
- Saves go to `<install>\data\saved_games\`. Display modes offered: 800×600 and 1024×768, windowed or
  fullscreen.
- `School.exe` (launcher) runs `SchoolUpdater.exe`, which contacts the defunct `update.catdaddy.com`.
