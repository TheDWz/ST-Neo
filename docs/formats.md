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

## Textures `.tex` — verified (160/160), `tools/tex2png.py`

| Offset | Meaning |
|---|---|
| `0x00` | 6 bytes, `07 10 00 00 00 00` in every file |
| `0x06` | source file name (e.g. `studentshadow.tga`), NUL-padded |
| `0x76` | u32 width |
| `0x7A` | u32 height |
| `0x7E` | u32 bytes per pixel (4) |
| `0x9E` | u32 mip level count *n* |
| `0xA2` | u32 uncompressed size of mip 0 |
| `0xA6` | u32 uncompressed size of all mips |
| `0xAA` | u32[*n*] cumulative end offset of each mip's compressed data |
| `0xAA + 4n` | compressed data |

- Each mip is LZO1X-compressed (the exe links LZO 1.04). Pixels are BGRA. Mip 0 is verified; the
  smaller mips are assumed to follow the same pattern.
- Unknown: the fields between `0x26` and `0x76`, and `0x82`–`0x9E` (they look like channel masks).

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
| `.mob` | 411 | Materials/objects. Contains texture slot names like `Texture0.map` |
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
