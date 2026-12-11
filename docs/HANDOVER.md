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
  `ST_DATA=$S/g3 ST_IMPORT=$S/imp_v9` where `S=/home/dw/.local/share/st-neo-data` (the extracted
  disc, a full import and the original's reference shots `uiref/`; kept outside any repo. If lost: re-extract with `tools/` per the README and
  re-import with `"$G" --headless --path game -s res://importer/import_cli.gd -- <disc dir> <out dir>`, ~40 s).
  Both runs must print `0 failed`. At handover: 144 passed without data; ~210 with.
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

## Where M6 (UI and text) stands
Plan: `docs/plans/m6-ui-text.md`. Done and on main:
- **A. Layout:** `game/importer/ui_layout.gd` writes `<import>/ui/<screen>/layout.json` for all 40 screens:
  widgets with frames, layers, states, 800x600 rects (from the `.bin` files or measured: `MEASURED_POSITIONS`),
  repeated instances, and measured text fields (`TEXT_FIELDS`: rect, font, size, colour, alignment). Format in
  `docs/formats.md` ("UI containers", "Fonts (.cdf)").
- **Fonts:** `game/importer/cdf_font.gd` imports both `.cdf` fonts to `<import>/fonts/*.res`.
- **B. Framework:** `game/ui/ui_screen.gd` + `ui_widget.gd` build any screen from its layout: button states,
  toggles, animations, variants, instances, clicks through transparent pixels, text fields (`set_text`).
  Letterboxed screens fit the 800x600 canvas; anchored screens (HUD family, `ANCHORED_SCREENS`) pin each piece
  by its centre to the left/centre/right band and top/bottom half, scaled uniformly, so wide windows show more
  world. **Widescreen (16:9, 21:9) is the real target; 4:3 is only the reference check.**
- `game/tools/compare_ui.gd` renders screens at 800x600 (beside a reference shot), 1920x1080 and 2560x1080.
- The world camera is Hor+ (wider screens see more to the sides).

Also done: the in-game HUD runs on the original's art (`world_view.gd`; some HUD-only fixes sit in
`ui_screen.gd` `_hud_entry` and should move to the world view; the half-star rating crops the gold tray, an
inference not checked against the original), and the shell (`game/scenes/shell/`): main menu, play select,
instant action with map choice into the world view, our credits; Settings, Challenge, Load Game and Tutorial are
shown but disabled. Neither has been looked at in a real window yet: render both at 1920x1080 and fix what's off.

In progress at handover:
- M6 phase D screens are all merged (HUD, build, hire, stats, dialogs, newspaper, finances/graphs, objects/
  landscape/paths, save/options, objectives, full-screen viewport, emoticon bubbles).
- Work is dispatched through the owner's Paperclip board (project ST-Neo): Opus reviewer, two Sonnet builders, a
  Haiku worker, each ticket in its own worktree under `~/Projects/st-neo-board/`. Agents leave changes
  uncommitted; the lead reviews, commits, merges and pushes.
- Next: phase E (banners, ticker, hints in the original's wording and timing; a study of when the original shows
  each banner is in progress), moving HUD-specific code out of `ui_screen.gd`, wider bottom bars on wide windows,
  phase F side-by-side checks.

Next, in order:
1. Review batch 1; look at the HUD and shell in a window. The HUD now swaps in the original's wider bottom bars
   (`bg_center_bot2/3`, 1024 and 1280 px wide; `ScreenFixups.bottom_bar_art`), centred in the gap; the bar's
   buttons stay put (their positions at those widths are unknown, so not yet checked in a window).
2. Shell screens (phase C): splash/intro, main menu, play select, instant action, challenge list, load game,
   options, credits (ours), tutorial, load progress; the main scene should become the shell instead of the
   importer once the import is done.
3. In-game screens (phase D): build menus and cards, hire, stats panels, lists, newspaper (coupons from
   `SchoolOffers`), finances, graphs, banner history, objectives, save dialog, are-you-sure, bankruptcy warning,
   havoc menu, emoticons, full-screen viewport. Each replaces a placeholder panel and keeps its tests.
4. Text in play (phase E): banners and ticker in the original's wording, comments, hints, tutorial text.
5. Close-out (phase F): every screen beside the oracle's; roadmap tick; notification.

Known gaps carried from M5.5 are listed in `ROADMAP.md`.
