# M9 — Desktop release (private build 1.0)

**Done when** a new player with their own disc goes from download to playing in a few minutes on all three platforms
(ROADMAP). The owner's decisions on 2026-12-11: no upscaling of the original art, a UI scale setting, and an optional
modern UI in 1.0. On 2026-12-12 the owner ruled that hands-on checks of Windows, macOS and a physical gamepad don't
hold up 1.0.

## What we had
- The importer as the first screen (disc folder, `.iso`, `.bin` or `.cue`), the shell after it, and the original's
  options screens laid out with most of their controls disabled. No export presets, no CI, no player docs.

## Phases (board tickets, in parallel)
**A. Builds and first run.** THE-135: export presets for Windows x86_64, Linux x86_64 and macOS (universal, unsigned),
`tools/build.sh` (exports all three and smoke-tests the Linux one: it must start and reach the importer), the
importer's `--smoke` and a re-import. CI on Linux, Windows and macOS runners (`.github/workflows/ci.yml`); the owner
has no Actions minutes left, so the workflow is disabled and every check runs locally.

**B. Settings.** THE-136: the original's options screens wired (detail, screen size, window mode, shadows, the
volume sliders) and ST-Neo's own page (UI scale: Scale up / Original size, sharp scaling, the interface, the intro,
re-import), all in `UserSettings`. THE-133 and THE-134: the small-text fidelity found by M6 (letter spacing on bold
labels, importer 16), the finances' rules and colons, and the credits' scroll.

**C. Controller.** THE-143: the `PadCursor` autoload (a gamepad-driven cursor for every screen) and the gamepad
camera (pan, zoom, rotate).

**D. Modern UI.** Designed with the owner (layout A in four themes, `docs/modern_ui.md`), then built:
- THE-137: the themes Glass, Aero, Chunky and Notebook and the in-game HUD.
- THE-145: the window kit (`ModernWindow`) and the student, staff and building windows.
- THE-146: finances, newspaper, objectives (with the challenge result panel) and message history.
- THE-147: settings, save, hire and the pop-ups (Are You Sure, bankruptcy).
Every modern window reads the same state and calls the same actions as the original screen it stands for, so
confirmations still ask; switching the interface at runtime keeps the game and the open selection.

**E. Player docs.** THE-144: `docs/PLAYING.md` (what you need, install per platform, first run, settings, controller,
known differences) and the README's pointer.

## Done
- **Linux, download to playing, measured:** the `tools/build.sh` export with an empty user folder, `SchoolV1.cue`
  picked in the file dialog, import to the main menu in 5 min 10 s (306 meshes) on the desktop GPU.
- **Windows:** the export starts under Proton and reaches the importer (`ST-Neo smoke: importer reached` in its log).
- **Renders:** every modern window in all four themes at 1080p, and the HUD and windows at 4K (sharp, not upscaled).
- Both suites `0 failed` at every merge. `tools/test_parallel.sh` runs them as shards (`run.gd`'s `SHARD=i/n`):
  the data suite in about 8 minutes instead of 15.

## Accepted gaps
- Nobody has yet run the Windows or macOS builds on real machines, nor a physical gamepad (owner: not high priority).
- A headless import run by the Windows build under Proton (`-s res://importer/import_cli.gd`) wrote nothing in 23
  minutes; the normal first-run import with a window wasn't tried on Windows.
- macOS ships unsigned (right-click > Open the first time).
- Modern UI: the newspaper has no picture frames (original art), a coupon is bought in one step, the save window
  has no Load or Delete (as the original's in-game Save Game screen), keyboard shortcuts aren't blocked while a
  modern window is open, a report window and a settings or hire window can be open at once, and the main menu keeps
  the original's look.
- Run in parallel shards, three shards of the data suite report 2 leaked objects at exit (none in one process): a
  test cleans up after another.
