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
  `ST_DATA=$S/g3 ST_IMPORT=$S/imp_v17` where `S=/home/dw/.local/share/st-neo-data` (the extracted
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

## Where things stand (M7 and M8 done; M9 under way, 2026-12-12)
M6 (UI and text), M7 (content and saves) and M8 (audio) are done: see their paragraphs in `ROADMAP.md` and
`docs/plans/m6-ui-text.md`, `m7-content-saves.md`, `m8-audio.md`. The UI is built from the player's import by
`game/importer/ui_layout.gd` and `game/ui/ui_screen.gd`. The importer is at version 17 (14 converts the challenge
schools' `.sts`; 15 keeps their fences' stored condition; 16 adds `spacing` to text fields; 17 writes QOA copies of the music): any change to layouts, text tables or converted files
needs a version bump and a re-import into a new folder (`imp_v18`, ...).

**M8 (audio)** is specified in `docs/audio.md`; the music director is the `Music` autoload
(`game/audio/music_director.gd`), world sounds are `WorldSounds` and `SoundTriggers`, interface sounds `UiSounds`.

**M9 (release 1.0)**: plan approved (phases A-F). On main: exports for Windows, Linux and macOS with
`tools/build.sh` and CI (`.github/workflows/ci.yml`, green; artifacts and smoke runs only on tags and manual runs,
because artifact storage is small), settings (the original's options wired plus an ST-Neo page, THE-136), and the
modern UI foundation (four themes, Glass / Aero / Chunky / Notebook, and the in-game HUD, THE-137;
`docs/modern_ui.md`, which also specifies the window kit for the remaining screens). Also on main: small text (THE-133),
controller support (THE-143), player docs (`docs/PLAYING.md`, THE-144). Also the modern window kit with the student, staff and building
windows (THE-145). On the board: THE-146 (reports) and THE-147 (settings and dialogs). Left after those: the close-out
(download-to-playing on Windows and macOS, every screen in both UIs at 1080p and 4K, tag `v1.0`).

Download-to-playing on Linux, measured 2026-12-12: the `tools/build.sh` export started with an empty user folder,
`SchoolV1.cue` was chosen in the file dialog, and the import took 5 min 10 s to the main menu (306 meshes) on the
desktop GPU. On a software-rendered nested display the mesh pass is about 15 times slower, so time it on a real GPU.
CI: tests pass on all three OSes (the macOS editor download is per architecture since 4.8). The `export` job's
upload fails while the owner's account-wide artifact storage is full, which other repositories fill; not ours to delete.

The importer runs its workers on threads of its own, not `WorkerThreadPool`: with a pool of 1-2 threads (2-core
machines, CI runners) the pool version deadlocked.

Work goes through the owner's Paperclip board (project ST-Neo): an Opus reviewer, two Sonnet builders and a
Haiku worker, each ticket in its own worktree under `~/Projects/st-neo-board/`. Agents leave changes
uncommitted and never copy files from main; the lead reviews, renders, commits, rebases, merges and pushes.
Watch the board for tickets stuck in review with no run, and wake the agent with the ticket in the payload.

Known gaps carried from M5.5 are listed in `ROADMAP.md`.
