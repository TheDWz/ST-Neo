# M6 — UI and text

**Done when** every screen in the original has a working counterpart (ROADMAP).

## What we have
- The original's UI is one `.bin` per screen: 10 shell screens (`Data/UI/SHELL`: splash, main, play select,
  instant action, challenge, load game, load progress, options, credits, tutorial) and 29 in-game ones
  (`Data/UI/INGAMEUI`: HUD and its nav box, build menu, paths, objects, building list, all buildings, all
  staff, all students, hire, staff/student/building/decoration stats, command student, spawn student, havoc,
  newspaper, event description, finances, graphs and graph dialog, banner history, objectives, options, save
  dialog, are-you-sure, bankruptcy warning, emoticons, full-screen viewport).
- The importer (M1) decodes 3,214 of the 3,384 images and all 638 widget records. A widget record holds the
  images of each state, but most rects are `(-1, -1, -1, -1)`: where things sit on screen is not decoded yet.
- Text: every `.eng` table is parsed to JSON (`ui/*.json`), loaded through `StringTable`.
- Our screens so far are functional Godot panels (build panel, staff panel, report card, Create Havoc and
  Events menus, HUD bar, info panel with the interior preview).
- The oracle (the original under Wine, local only) can show and screenshot every screen.
- AlphaYellow's MIT-licensed Widescreen & FOV Fix (`alphayellow1/AlphaYellowWidescreenFixes`) patches the
  original's aspect ratio and camera FOV (Hor+) only; it leaves the UI as the engine draws it. Its source
  confirmed the original's FOV is horizontal at 4:3; the world camera widens it for wider screens (Hor+).
  Credited in the README.

## Phases
**A. Where the layout lives (reverse engineering).** Find each widget's screen position and behaviour: the
remaining fields of the widget records, layer offsets, anything in the `.bin` beyond the images, and the
original's on-screen positions measured from oracle screenshots by matching each widget image against them.
Output: a per-screen layout (widget, position, size, states, text field id, action) that the importer writes
from the player's disc, plus measured positions only where the data has none.

**B. Screen framework.** A Godot loader that builds a screen from its layout: images per state (normal, hover,
pressed, disabled) as `TextureButton`s and `TextureRect`s, text from `StringTable` in the original fonts
(`Data/FONTS`) or a close substitute, tooltips from the popup text tables, and a signal per widget action. The
UI is laid out on the original's 800×600 canvas and scaled to the window; HUD pieces anchor to their screen
corners so widescreen shows more of the world, not stretched panels.

**C. Shell screens.** Splash and intro (the M1 leftovers: the intro cartoon's playback speed, the developer
logo), main menu, play select, instant action, challenge list, load game, options, credits, tutorial, load
progress. Wired to what exists; challenge starts come with M7.
**Intro decision (owner, 2026-12-11):** follow OpenRCT2. ST-Neo starts at its own main menu. A setting
(off by default for now) plays the original's startup sequence from the player's disc exactly as the original
did: publisher and developer logos, then the intro cartoon. It is presented as the original game's intro, never
as ST-Neo branding.
Built as `OriginalIntro` (setting `[intro] play_original` in `user://settings.cfg`). The step order still needs
checking against the original: the reference capture (`uiref/index.md`, shell/splash) caught the cartoon *before*
the publisher and developer logos, but it missed the first seconds after launch.
Our credits screen lists ST-Neo's own contributors and the README's Credits (AlphaYellow first), not the
original's staff.

**D. In-game screens.** The HUD (money, stars, day, students, speed, report card, nav box), build menus, hire
and staff screens, stats panels for students, staff, buildings and decorations, the newspaper with its
coupons, finances and graphs, banner history, objectives, options, save dialog, are-you-sure, bankruptcy
warning, havoc menu, emoticons, the full-screen viewport. They replace the functional panels and keep their
tests.

**E. Text in play.** Banners and the ticker in the original's wording (advice, teacher comments, leaving
reasons, unlocks, newspaper releases), student and staff comments (emoticons and thought text), hints and the
tutorial text.

**F. Close-out.** Each screen beside an oracle screenshot of the same screen; tests that every screen opens and
every button does something; docs; roadmap tick.

## Status and remaining work (1 PM, 2026-12-11)
Phases A–E are merged; phase F's side-by-side pass compared 41 screen states with about 75 of the original's
reference shots (12 matched, 12 cosmetic, 6 fixed, findings outside the repo). The work it turned up, all on the
Paperclip board:
- **Newspaper stories** (blank after Day 0): a study of how the original picks stories and photos is running;
  then a build ticket.
- **THE-117** students get names; Student Thoughts page.
- **THE-118** text weight (the original's small text is bold) and sizes.
- **THE-119** the loading screen's HINT bar; a test-exit leak warning.
- **THE-116** the optional original intro (owner's decision above).
Then a last side-by-side on the fixed screens, the roadmap tick and the notification.
Known and accepted for M6: lawn/landscaper comments wait on the ground tile groups; hover/tooltip states were
checked by tests, not by eye; small end gaps beside the widest bottom bar at 21:9.

## Delegation
- Oracle captures of every screen and its states: a subagent driving the original.
- Layout reverse engineering (A): Neon, with Sol as backup while Neon's quota is out.
- Framework (B): me, since every screen depends on it.
- Screens (C, D): DS and Sol, a few screens per ticket, each with a side-by-side screenshot.

## Risks
- The layout may live in the executable rather than the `.bin` files. Positions then come from measuring the
  oracle's screens, written into the repo as our own numbers.
- Fonts: the original's bitmap fonts may need decoding; until then a close free font.

## Closed (2026-12-11, about 5:15 PM)
All phases are merged. After phase F: newspaper stories (`docs/newspaper.md`), student names and Student
Thoughts, the original's bold small text, truncated report card, loading HINT bar (row opcodes 04/05), optional
original intro, and staff remarks with the Comment History tab (`docs/staff_comments.md`). A final side-by-side
pass found the remaining differences cosmetic; they are listed under M9 in `ROADMAP.md` ("Small-text fidelity").
