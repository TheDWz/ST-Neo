# AGENTS.md

Instructions for AI coding agents and human contributors working on ST-Neo.

## What this is

ST-Neo is a GPL-3.0 remake of the School Tycoon (2004) engine in **Godot 4.8** (standard build,
not .NET). It loads all game content from the player's own disc. Plan: [ROADMAP.md](ROADMAP.md).
Format knowledge: [docs/formats.md](docs/formats.md).
Making a mod rather than changing the game: read [AGENTS-modding.md](AGENTS-modding.md).

## Hard rules (never break these)

1. **Never commit game data**, or anything derived from it: no files from the disc, and no decoded
   PNGs, WAVs, models, extracted text or screenshots made from them. `.gitignore` blocks the usual
   extensions; check `git status` before each commit anyway. Tests and examples use synthetic data or
   skip when no game data is available.
2. **Never commit disassembly or decompiler output**, and never paste original code into the source.
   Reverse engineering works in two steps: (a) write what the original does as prose, tables or
   pseudocode-level rules in `docs/`, then (b) write new code from that description.
3. **No original branding**: no logos, box art or trademarked names as ST-Neo's own branding. Naming
   the original game to say what ST-Neo is compatible with is fine.
4. Every source file you add is GPL-3.0-or-later. Third-party code must be GPL-3.0-compatible
   (MIT/BSD/zlib/Apache-2.0/LGPL), with its license kept next to it.

## Layout

| Path | What |
|---|---|
| `tools/` | Dependency-free Python 3 research tools (disc → ISO, installer extraction, texture decoding) |
| `docs/` | Format specs and reverse-engineering notes |
| `windows-kit/` | Notes and scripts for running the *original* game on Windows 10/11 |
| `game/` | The Godot 4.8 project: `importer/` (disc → assets), `tests/` |
| `docs/plans/` | Detailed plans for the current milestone |

## Getting dev data

Use your own disc. Then:

```
python3 -I tools/bin2iso.py SchoolV1.bin              # raw .bin rip -> .iso
7z x SchoolV1.iso -odisc
python3 -I tools/isextract.py disc ~/st-data          # must report "0 bad"
export ST_DATA=~/st-data                              # tools/tests find the game files here
```

Keep `ST_DATA` outside the repo.

## Working conventions

- **Smallest change that works.** Match the patterns already in the codebase. No speculative
  abstractions.
- **Godot:** GDScript first, statically typed (`var x: int`). Use C++ GDExtension only for a
  measured hot path, and say in the PR what it measured.
- **Python tools:** standard library only. Run with `python3 -I`. Each tool checks its own output
  (MD5s, exact sizes, end markers). Keep it that way.
- **Decoders must be strict.** Assert on anything unexpected (sizes, magic numbers, offsets) instead
  of guessing silently. A new format is "verified" only when it decodes every file of that type on
  the disc. Say how many in `docs/formats.md`.
- **Docs duty:** when you learn something about a format or behaviour, update `docs/formats.md` (or a
  new `docs/*.md`) in the same change.
- Commit messages: imperative, short subject line; explain *why* in the body when it isn't obvious.

## Verifying changes

- Tools: run them against `$ST_DATA` and confirm their checks pass (e.g. `isextract.py` → `0 bad`;
  `tex2png.py` over every `.tex` with no failures).
- Godot tests (headless; set `GODOT` to your Godot 4.8 binary):
  ```
  "$GODOT" --headless --path game --import          # once, or after adding class_name scripts
  "$GODOT" --headless --path game -s res://tests/run.gd
  ```
  Tests live in `game/tests/test_*.gd`, extend `TestCase`, and use `check()`/`check_eq()`/`skip()`.
  Any engine or script error during a test fails it. A test that deliberately triggers one sets
  `expected_errors`. Tests that need game files call `TestCase.st_data()` and `skip()` when it's empty.
- Lint: `tools/lint.sh` (gdlint, settings in `game/gdlintrc`) reports no problems. Don't add
  `gdlint: ignore`/`disable` comments to quiet it, except `max-file-lines` on a file waiting to be split.
- Before committing: `git status` shows no game-derived files.
