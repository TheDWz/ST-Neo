# Handover: leading ST-Neo

For the agent taking over as lead (Neon or Sol). Read `AGENTS.md`, `ROADMAP.md` and the current milestone's
plan in `docs/plans/` first. Last updated 2026-12-11, during M6.

## The owner's standing rules
- The product is a native Godot remake: **no Wine or Proton**, ever, for players. Players bring their own disc
  ("we do not condone piracy"). **Never commit game files or anything derived from them** (images, text, bytes);
  numbers we measure ourselves are fine.
- No disassembly in the repo; no original branding as our own; GPL-compatible code only (see `AGENTS.md`).
- Within an assigned roadmap milestone, work without asking between phases. Ask (and send a notification)
  only for decisions that are the owner's: gameplay quirks to copy or fix, scope, anything outward-facing.
- When the owner asks something, answer **at once**, briefly, before any other tool work.
- Send a notification when a milestone is done. Plan the next milestone when one is done.
- Credits: the README's Credits section (AlphaYellow is credited as a reference for the camera's Hor+ FOV);
  the in-game credits screen (M6) shows that list. Credit only what we actually used.
- Commit trailer used so far: `Co-Authored-By: ...` plus a session line; use your own attribution.

## Layout of the work
- Repo `~/Projects/ST-Neo` (private GitHub `TheDWz/ST-Neo`), branch `main`, push after each merged piece.
- Godot: `G="$HOME/.local/share/Steam/steamapps/common/Godot Engine/godot.x11.opt.tools.64"`.
- Tests: `"$G" --headless --path game -s res://tests/run.gd`, then again with game data:
  `ST_DATA=$S/g3 ST_IMPORT=$S/imp_v18` where `S=/home/dw/.local/share/st-neo-data` (the extracted
  disc, a full import and the original's reference shots `uiref/`; kept outside any repo. If lost: re-extract with `tools/` per the README and
  re-import with `"$G" --headless --path game -s res://importer/import_cli.gd -- <disc dir> <out dir>`, ~40 s).
  Both runs must print `0 failed`. At M6's close: 199 passed without data; 303 with.
- **After merges or new `class_name`s run `"$G" --headless --path game --import`**, or tests fail with
  "does not compile" from a stale class cache.
- Never run two Godot processes on the same project at once (an import hung for 90 minutes next to test runs).
- Workers get a git worktree each: `git worktree add -q ../ST-Neo-wk-<slug> -b wk/<slug>`, then `--import`
  in it. Review the full diff, run both test suites yourself, rebase on main, fast-forward merge, remove the
  worktree. Never loosen a worker's permissions.
- Talking to the lead from a phone: the Codex remote-control daemon runs as **DW-pc**
  (`cd ~/Projects && codex remote-control start`; `~/.codex/config.toml` has `sandbox_mode = "workspace-write"` and
  `[sandbox_workspace_write] writable_roots = ["/home/dw/Projects"]`, so sessions can write there even after the
  daemon auto-updates and restarts in another folder). Sessions started from the phone, or locally with
  `codex exec --remote unix:///home/dw/.codex/app-server-control/app-server-control.sock "<prompt>"`, show up on
  the owner's phone. Attached runs take no sandbox or `-C` flags; `cd` into the worktree in the prompt.
- Delegates: Neon (`agy`, always with `--remote-control`), Sol (`codex exec -s workspace-write`; it cannot write
  git metadata from a worktree, so have it leave changes uncommitted and commit them yourself), DeepSeek via
  `opencode run` (small, well-specified tickets; it misjudges visual density, review renders).

## The reference oracle (local only)
The original runs under Wine in `~/.local/share/st-neo-oracle` **only as a local measuring instrument**, never as
the product. `$O/st.sh click|rclick|key|shot`; on Wayland run `xdotool windowactivate --sync $W` before clicks.
208 labelled screenshots of every screen: `$S/uiref/` with `index.md` (click routes, button positions). Editing
the oracle's own saves is allowed; never in the repo.

## Where things stand (1.2.1 released, 2026-12-13)
M6 (UI and text), M7 (content and saves), M8 (audio) and M9 (release 1.0) are done: see their paragraphs in
`ROADMAP.md` and `docs/plans/m6-ui-text.md`, `m7-content-saves.md`, `m8-audio.md`, `m9-release.md`. The UI is built
from the player's import by `game/importer/ui_layout.gd` and `game/ui/ui_screen.gd`. The importer is at version 18
(14 converts the challenge schools' `.sts`; 15 keeps their fences' stored condition; 16 adds `spacing` to text fields;
17 writes QOA copies of the music; 18 writes the `.glb` meshes without the GPU, see below): any change to layouts,
text tables or converted files needs a version bump and a re-import into a new folder (`imp_v19`, ...).

Meshes are imported without the GPU (`CpuMesh`, `CpuTexture` in `game/importer/`): `MeshBuilder.build(..., true)` fills
CPU-only resources, so every worker goes from `.mesh` to `.glb` alone and the import is not tied to the renderer (on a
phone the old read-back from the GPU took 10+ minutes). Version 18's `.glb` differs from 17's only in the mesh arrays:
vertices, normals and weights are the exact decoded values instead of GPU-quantised ones, and the unused TANGENT is
gone. The game's `MeshBuilder.load_glb` is unchanged.

**M8 (audio)** is specified in `docs/audio.md`; the music director is the `Music` autoload
(`game/audio/music_director.gd`), world sounds are `WorldSounds` and `SoundTriggers`, interface sounds `UiSounds`.
**The modern UI** is `game/ui/modern/` (`ModernHud`, the `ModernWindow` kit and one window per screen), specified in
`docs/modern_ui.md`; `WorldView` opens the modern window instead of the original screen when a modern theme is on.

1.1 (M10, Android and touch) is done: `ROADMAP.md`, `docs/plans/m10-android-touch.md`, `docs/android.md`,
`docs/touch.md`. Android release signing uses ST-Neo's own key, kept outside git in `~/.config/st-neo/` (never commit
it).

1.2 (M11, modern UI parity) is done: `docs/plans/m11-modern-parity.md`. The modern HUD now has the Paths card and
paint bar (`ModernPathsWindow`, `ModernPaintBar`), the School window (`ModernSchoolWindow`, list rules shared with the
original's lists in `StatsLists.rows`), the School report (`ModernReportWindow`) and the ticker pin. A modern list
that scrolls must be a `TouchScroll` (or come from `ModernWindow.scroll_content`): a plain `ScrollContainer` will
not drag under a finger that lands on a button. 1.2.1 fixes two things the emulator showed after the 1.2 tag: the
original's radio buttons kept their hover art under a finger, so the last tapped one looked on, and the Options
page's "ST-Neo settings..." button went back to the bottom-left. Next on the board: THE-157 (shared textures, building lightmaps), on hold.

Tag `v1.2.1` is the latest release (`v1.2`, `v1.1.1`, `v1.1` and `v1.0` before it). Builds: `GODOT=... tools/build.sh [out_dir]` (exports all three, smoke-tests Linux).
Tests: `GODOT=... tools/test_parallel.sh [shards]` (with `ST_DATA` / `ST_IMPORT` for the data suite), or `run.gd`
in one process. **CI is disabled**: the owner has no GitHub Actions minutes; never start a run or re-enable it.
Open checks: Windows and macOS on real machines, a physical gamepad, a normal windowed import under Proton (a
headless `import_cli` run by the Windows build wrote nothing in 23 minutes).

The importer runs its workers on threads of its own, not `WorkerThreadPool`: with a pool of 1-2 threads (2-core
machines, CI runners) the pool version deadlocked.

Work goes through the owner's Paperclip board (project ST-Neo): an Opus reviewer, two Sonnet builders and a
Haiku worker, each ticket in its own worktree under `~/Projects/st-neo-board/`. Agents leave changes
uncommitted and never copy files from main; the lead reviews, renders, commits, rebases, merges and pushes.
Watch the board for tickets stuck in review with no run, and wake the agent with the ticket in the payload.

Known gaps carried from M5.5 are listed in `ROADMAP.md`.
