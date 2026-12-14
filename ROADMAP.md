# Roadmap

Each milestone ends with something you can run or check. Order matters: later milestones build on
earlier ones. M9 to M11 shipped as private builds numbered 1.0 to 1.2.1; the first public release, **1.0**
(2026-12-13), holds all of them. Format details go in [docs/formats.md](docs/formats.md) as they are decoded.

## M0 — Foundation ✅
Repo, license, research tools (`tools/`), format notes, Windows kit for the original game.

## M1 — Asset pipeline ✅
Turn the player's own disc into assets Godot can load.
- Decode `.mesh` (geometry, with lightmap UVs) and export to glTF, textured from the `.mob` texture containers.
- Port the `.tex`/`.mob` texture decoder (LZO1X; BGRA8, DXT3 and paletted) to the importer.
- Pull the embedded WAVs out of `.sgt` music segments (MS-ADPCM, decoded at play time).
- Parse `.ini`, `.psys`, `.sndt` and `.eng` into JSON.
- Extract the UI images from the `Data/UI` `.bin` containers.
- First-run importer in Godot: the player picks their disc, ISO, BIN/CUE or install folder, and converted
  assets are written to `user://import/` (also available from the command line).

**Done when** every file on the disc imports with no errors and a report lists anything skipped.
Met: all 2410 files import in about 40 s with 0 errors. The report lists 50 skipped files (saves, fonts, DirectMusic
scripts, terrain paths and shaders, each tagged with the milestone that handles it) and 170 unsupported UI images. Left for
later milestones: UI widget layout records (M6), the intro cartoon's playback speed (M6), the developer-logo animation and
two hint-box images in an undecoded variant, and skeleton/animation data inside `.mesh` (decoded in `tools/mesh2obj.py` for M5).

## M2 — Asset viewer ✅
A Godot scene to browse every building, prop and character with textures, play every sound and
music segment, and preview particle systems.

**Done when** a model from each building category renders correctly next to a screenshot of the
original.
Met: `game/scenes/viewer/viewer.tscn` browses all 306 `.glb` models (with `.mesh` joint hierarchy,
per-part visibility toggles hiding LOD1+ and Dead/Dirty/Filthy states by default, and the original's
pre-rendered `_builddialog.bin` sprite beside each building), plays all 1077 imported sounds and
MS-ADPCM music segments, and previews all 94 `.psys` particle systems live. A side-by-side comparison
sheet (`game/tools/compare_renders.gd`) matches the original build-menu renders across all 7 building
categories. Accepted gaps: trees show their rest pose (animation-driven poses are M5), hand-held props
on people need the skeleton (M5), decorative items have no `_builddialog.bin` sprites, particle
emitters are not yet attached to building node-62 points (stretch goal), and particle motion is based
on the `.psys` comments rather than captured footage of the original.

## M3 — World ✅
Load the Beach, City and Farmland scenarios: terrain, sky, water, ambient sound. Camera controls
(pan, rotate, zoom) matching the original.

**Done when** each scenario's empty map looks like the original's.
Met: the viewer's **World** tab (`game/world/`, `game/scenes/world/`) loads all three maps from
`Levels.ini` and the scenario files: terrain with its lightmaps and multiply detail layers, the sky
dome, fog, the xref'd palms, trees, props and signs, the particle systems, and the ambient sound
emitters (loops and random one-shots). `GameCamera` zooms between the scenario's FOV limits, rotates in
90° steps and pans by keys, screen edge or drag inside the map's `camerabounds`, starting at the
school gate (the map's `spawn` point) at the same diagonal yaw on every map; its 35° pitch and
each map's starting zoom are matched to a gameplay video of the original (`docs/reference-video.md`). `game/tools/compare_world.gd` sets each map beside the disc's
in-game screenshots: the empty Farmland lot matches the Day 0 screenshot. Accepted gaps: the wave
crests and other animated textures are static (scroll tracks decoded, fade not; playback with the M5
animation work), the camera distance is an estimate, the sun's elevation was fitted on
Farmland only, City cars are static, and the
scenario music (DirectMusic) is M8. Pathing data (`Path.dat`, footprints, spawn points) is M4/M5.

## M4 — Building ✅
Place, rotate and remove buildings, paths, decorations and fences, with costs and rules from
`Data/buildings/*.ini`. Money, calendar and the school day clock.

**Done when** you can lay out a school and the money matches the original for the same actions.

**Done.** Build mode in the world view: buildings, decorations and fences on a 1 m grid from each
model's footprint, with rotation, selling and a bulldozer; paths (auto-joining pieces, 16 styles), grass
and flowers painted by dragging. Money and calendar follow the original: build −cost, sale value
floor10(cost × 0.5 × (1 − decay × age)), Day 0 holds until the first build, 100 s days that charge
operating costs. `test_build_session.gd` replays an action sequence recorded in the original and gets
its numbers. Accepted gaps: starting cash $8,000 is a constant (no INI holds it); buying is refused
without enough money and removing paths refunds nothing (both unchecked in the original); the class and
break order is a guess; the build panel is functional, not the original's layout (M6).
Details: `docs/plans/m4-building.md`.

## M5 — People ✅
Students and staff (teachers, coaches, janitors, landscapers, …): spawning, the class/break day
cycle (`simulation.ini` TIME_VARS), needs, stats and traits, pathfinding, thoughts and emotes.
Behaviour not covered by the INIs gets reverse-engineered, written up in `docs/`, then implemented.

**Done when** a school runs a full day and students' stats move the way they do in the original.

**Done.** Students and staff in the world view, driven by `SchoolSim` (`game/people/`). Characters are
skinned and animated (importer v7). Hiring rolls candidates like the original's dialog; janitors,
maintenance workers and landscapers need office slots. Students arrive by bus the morning after there
are seats and a teacher (classroom LEARN seats plus the active FITNESS spots of coached gyms), walk the
lot on a nav grid, vanish into their classroom or gym in class, and at break walk to food stands and
restrooms (queueing) or wander. Stats follow per-second rules measured in the original from its daily
saves: INI decay, teacher and coach gains (TEACHER_INFLUENCE matched exactly), needs met at break, and
students leave when a stat hits 0. Money: daily income $2,000 + students × $250 × stars, salaries and
operating costs; the star rating comes from teacher, student and building points (`[STAR_RATING]`). Buildings wear at their DecayRate to 0.33 and stop working; maintenance repairs them.
The report card shows 100 × √(average) per stat plus Facilities. `test_school_sim.gd` replays days
recorded in the original. Accepted gaps: the star rating's four combining weights are fitted (all 90 recorded days within
0.007 stars) and ratings above one star are untested; the original's 12-point happiness drops and the
dampened obedience in a 22-student school aren't modelled; students swap classroom and gym by whole
days; janitors, landscapers, nurses and food staff only wander (their jobs come with trash, plants,
injuries and cafeterias in M5.5); repairs don't raise the sale price; support-staff salaries rest on one
sample; panels are functional layouts (M6). Details: `docs/plans/m5-people.md`.

## M5.5 — Interiors and events ✅
The parts of the original beyond the overhead map, seen in gameplay videos (`docs/reference-video.md`):
3D interior views of buildings with students in them (classrooms, cafeteria, gym, labs, arcade, diner and
more), rides such as the roller coaster, and disasters and events (tornado, fire, food poisoning).

**Done when** every building with an interior opens it, and each disaster or event plays out and affects
the school the way it does in the original.

**Done.** Every building with an interior opens it (all 48 and the outdoor rides), from the map or the
info panel's live preview, through the original's own baked cameras (mesh node type 107). Occupants sit,
teach, train, eat and ride at the action points, with the academics and athletics icons rising in class.
Measured in the original and replayed by tests:
- **Disasters** from the Create Havoc menu: earthquake and hurricane damage (0.022/s for 20 s), the
  tornado's short wandering path, shown with the original's models and particles. Maintenance repairs
  damage; a wrench floats over damaged buildings.
- **Fire** mostly takes worn-out buildings (about 4% a day at the 0.33 floor, 0.7% above it); the building
  burns to nothing and is gone the next day.
- **Illness** from the save's per-student code: injuries, flu and lice that spread, food poisoning that
  sends a cafeteria's eaters home, cured only by a nurse's office.
- **Students:** detention restores obedience; Entertainment buildings add happiness at break (the arcade
  +5 a day); happiness in class refitted (fun counts a quarter of M5's figure, the room's condition counts,
  strictness doesn't; random −10 bad days, the M5 "12-point drops").
- **Janitors and landscapers** restore worn paths and plants (cosmetic in the original, plus advice).
- **School events:** the newspaper's five coupons (Staff Meeting, Teacher Conference, Pep Rally, Science
  Fair, School Dance), with the original's offer rules, prices, ×1.3 escalation and effects, including its
  two quirks (the Staff Meeting raises everyone; student events divide by staff).
- The `.sts` save format is mapped end to end in `docs/formats.md`.

Accepted gaps: no tornado was ever seen hitting a building, so its damage is the INI's TornadoDamage,
unmeasured; fire, illness and food-poisoning rates rest on few events and their triggers are inferred; the
bad days' cause is unknown; the landscaper is modelled on the janitor (never hired in a recorded run);
detention counts and expulsion aren't modelled; entertainment ignores building capacity; the teacher
comments, advice messages and newspaper layout are M6, building unlocks M7. Details:
`docs/plans/m55-interiors-events.md`.

## M6 — UI and text ✅
Main menu, options and in-game panels rebuilt from the `.bin` layouts, strings from `.eng`.
Tooltips, info panels, banners and hints.

**Done when** every screen in the original has a working counterpart.

**Done.** Every screen is rebuilt from the player's own disc: `ui_layout.gd` turns each `.bin` into a layout
(widgets, states, measured text fields), `UiScreen` builds it, and the HUD family pins to the screen's bands so
16:9 and 21:9 show more world rather than stretched panels (wider bottom bars swap in). The shell (main menu,
play select, Instant Action, our own credits, loading screen with the original's hints) and the in-game screens
(HUD, build menus and cards, hire, stats panels and lists, newspaper, finances and graphs, objects/landscape/
paths, banner history, objectives, save dialog, havoc, emoticons, full-screen viewport) all run on the original's
art and wording. Measured in the original and specified in `docs/`:
- **Banners** (`docs/banners.md`): all 38 messages, one at a time for 10 game-seconds, forced vs droppable.
- **School comments** (`docs/comments.md`): the 75%-of-students rule, once a day, in priority order; Student
  Thoughts lists them with counts.
- **Newspaper** (`docs/newspaper.md`): the story queue, priorities, fillers, the lead photo, BACK/NEXT.
- **Staff remarks** (`docs/staff_comments.md`): each role's triggers and the Comment History tab.
- Students named from the disc's name table; the original's bold small text and truncated report card.
- An optional original intro (the logos and the 63 s cartoon at 30 fps from the disc), off by default; the
  owner chose OpenRCT2's way: ST-Neo opens at its own menu.
Each screen was compared beside the original's (phase F and a final pass).

Accepted gaps: small-text letter spacing and a few panel fields (moved to M9); lawn/landscaper comments wait on
the ground tile groups; tooltips and hovers checked by tests, not by eye; small gaps beside the widest bottom bar
at 21:9; the developer-logo animation (catsplash) isn't decoded and the intro has no in-game toggle until M9's
settings; Challenge, Load Game and Tutorial are M7. Details: `docs/plans/m6-ui-text.md`.

## M7 — Content and saves ✅
Scenarios and challenges (`Data/CHALLENGES`), win/lose conditions, sandbox. Our own save format;
optional import of original `.sts` saves.

**Done when** every challenge in the original can be started and completed.

**Done.** All 24 challenges start from the Challenge screen and can be passed (a test runs each one's objectives to
the win on the player's import), with the original's objectives, sustain rule, time limit and Time Left, pass, fail
and bankruptcy panels, modifiers and best times (`docs/challenges.md`). Our own save format keeps every part of a
school and reloads it identically (`docs/saves.md`); Load Game also imports the original's `.sts` saves, and the
importer converts the 24 challenge schools from the player's disc. Building unlocks (`docs/unlocks.md`), the
tutorial (`docs/tutorial.md`), the star rating and daily income as measured (`docs/star_rating.md`), and Day 0 as
the bus's trip. Accepted gaps: challenges open at the map's start zoom (the original a step or two closer), no bus is
drawn on Day 0, and the unknowns listed in the docs. Details: `docs/plans/m7-content-saves.md`.

## M8 — Audio ✅
Music transitions following the DirectMusic script (`SchoolTycoon.spt`), using Godot's
`AudioStreamInteractive`. Positional sound triggers from `.sndt`, voices, UI sounds.

**Done when** the music changes the way it does in the original, and buildings and people make the
right sounds.

**Done.** The music director plays the menu, tutorial, load and map music from the player's import, with the
original's day fades (Day 1 shifted), ducking and the emergency theme, as the original's script calls were logged
(`docs/audio.md` section 2). Interface sounds for every screen, people's `.sndt` triggers at the measured distance
and zoom levels, voices, building clicks and interior loops, disasters and fires, and buses with live volume sliders
and the Detail setting. Each measured rule has a test, and a recording of ST-Neo's own output has sound throughout.
It plays its own director, not `AudioStreamInteractive`. Accepted gaps: nobody has yet listened to the music beside
the original, a few radii and volumes are guesses, and the open questions in `docs/audio.md`. Details:
`docs/plans/m8-audio.md`.

## M9 — Desktop release ✅
64-bit exports for Windows, Linux and macOS. Any resolution and widescreen, settings menu,
controller-friendly camera. Player documentation.

UI size on large screens (owner's decision, 2026-12-11: no upscaling of the original art). The original's UI is
800x600 bitmaps. A UI scale setting offers:
- **Scale up**: the original UI enlarged to fit the window (soft on 1440p/4K, as today);
- **Original size**: the original UI kept at its own pixel size (never enlarged), with more world showing
  around it.
Whole-number scaling with sharp filtering when scaling up is a cheap extra.

A modern UI (owner's decision, 2026-12-11), part of M9: ST-Neo's own interface, drawn to scale cleanly to any
resolution, that the player can switch on in the settings instead of the original's. The original UI stays the
default. It covers every screen the original has, works with the same game logic, and carries no original
art or branding. One layout with four themes the player picks from: Glass, Aero, Chunky and Notebook
(owner's pick from the mockups, 2026-12-11); see docs/modern_ui.md.

Small-text fidelity (found by M6's final side-by-side). Wherever the original's small text is bold, its
letters also sit about 1 px further apart, so ST-Neo's fields use larger sizes to compensate and wrap at
different words (newspaper, Student Thoughts, objectives, build card description). Fix: letter spacing on
bold labels (a FontVariation in UiScreen) with the smaller measured sizes. Also: stats panels' name and value
fields are bold in the original and sit about 4 px higher; finances lacks its dashed rules and its labels
have no colons; the credits don't scroll; settings show no selected radio until there are settings behind them. The tutorial's text box shows it: our wider text pushes the last word of page 5 ("Button") past the box.

**Done when** a new player with their own disc goes from download to playing in a few minutes on
all three platforms.

**Done.** Exports for Windows, Linux and macOS (`tools/build.sh`), the settings (the original's options wired and
ST-Neo's page: UI scale, interface, intro, re-import), gamepad support, player docs (`docs/PLAYING.md`), the
small-text fidelity, and the modern UI: four themes (Glass, Aero, Chunky, Notebook) over every in-game screen and
window, sharing the original screens' logic and switchable at runtime. On Linux a fresh start imports the disc image
and reaches the main menu in 5 min 10 s; the Windows export starts under Proton and reaches the importer. Accepted
gaps (owner, 2026-12-12: not high priority): no hands-on run on Windows or macOS or with a physical gamepad, macOS
unsigned, the main menu stays in the original's look. Details: `docs/plans/m9-release.md`.

## M10 — Android and touch ✅
Android phones and tablets (a sideloaded APK, signed with ST-Neo's own key) and touch input everywhere, including
Windows and Linux touchscreens. The player imports their own disc image on the device, as on a PC.

**Done when** a player can install the APK, import their disc image (or a `.zip` of it) on the phone and play a
school by touch.

**Done.**
- **Android build:** arm64 and x86_64, landscape, ST-Neo's own icon, release-signed. `tools/build.sh` adds the APK
  when the SDK is present.
- **Importing on the device:** the importer asks for All files access, opens in Download, imports from a `.zip` of
  the disc image or of an installed copy (also on desktop), keeps the screen on, and re-imports cleanly after an
  interruption. Back acts as Escape.
- **Touch:** pan, pinch, twist, long press as right click, and tap to move a building with a Place bar.
- **Phone and tablet layout:** the Chunky theme by default on Android, scaled from the screen's DPI, inside the safe
  area, with the main buttons pinned in view.
- **Fixes from play:** the building preview sits inside the report card on wide windows, and characters no longer
  keep the previous animation's pose (a teacher walked bent over).
- **Faster import:** the mesh pass no longer goes through the GPU (importer 18). On the Android emulator the import
  went from 20 minutes to 90 seconds; on the desktop, 41 s to 30 s.

**Accepted gaps:**
- Only the emulator has been used: no real phone yet, and no real two-finger gestures.
- Phones reach about 5-8 mm buttons, not 9 mm, because the top bar's width caps the scale.
- The building lightmaps are missing from every `.glb` (an old gap found here; THE-157).

Details: `docs/plans/m10-android-touch.md`.

## M11 — Modern UI parity ✅
Everything the original HUD can do is reachable from the modern HUD by touch, so Chunky on a phone is a complete
game. The original UI is unchanged.

**Done when** a school can be played start to finish in a modern theme on a phone.

**Done.**
- **Paths:** a Paths rail button opens Paths, Lawns and Clear Area. Swatches come from the player's import, and a
  paint bar shows the stroke's tiles and cost with a Done button. P and T open it.
- **School window:** the top bar's School button (or L) lists staff, students and buildings with the original's
  filters, Personalities and Thoughts. A tapped row selects it and moves the camera there.
- **School report:** the school's name and stars (or R) open the five report-card grades and the total.
- **Ticker pin:** a pin on the ticker (or F) moves the camera to the place the message is about.
- **Touch fixes from the emulator:** lists scroll by dragging over their buttons, refusals are readable, hiring and
  moving show a prompt with Cancel, windows keep their full height when a message shows, and the ST-Neo settings page
  fits a phone.

**Accepted gaps:**
- Still only the emulator: no real phone yet.
- The default camera leaves much of the lot under the top bar on a phone; one pan reaches it.

Details: `docs/plans/m11-modern-parity.md`.

## Public release 1.0 ✅
The repository goes public with its first release (2026-12-13): M0 to M11, plus two fixes from play on Beach.
Buildings, people and painted ground stand on the lot's own ground (they stood at the road's height, 0.6 m up on
Beach and 0.3 m on City), and every building stands on the original's white walkway apron. Builds for Windows,
Linux, macOS and Android (signed APK) are on the GitHub release.

## M12 — Controller support (1.1)
The game plays with an Xbox pad or on a Steam Deck, the original interface included. The owner chose the layout:
**X** opens the top-left buttons' menus and **Y** the top-right ones, the bumpers switch menus in a group, the d-pad
or left stick moves a highlight, d-pad down + **X** / **Y** cycles the bottom buttons, and the paused game lists the
pad's controls.

**Done when** a school can be played start to finish with a pad and no mouse, in both interfaces.

- [x] **A. Icons:** Xbox and Steam Deck button icons (Xelu's CC0 prompts, credited), `PadGlyphs`, and the Controller
  icons setting (Auto / Xbox / Steam Deck) on both settings pages.
- [x] **B. Pad menus, original UI:** `PadMenus`: X / Y groups, bumpers, d-pad highlight with tooltip, the two d-pad-down
  chords, View pauses, icon badges on the HUD.
- [x] **C. Pad menus, modern UI:** the same groups through Godot focus, with a focus ring per theme and icon badges.
- [x] **D. Placing, hiring and painting at the view's centre** (A place, B cancel, Y turn, X keep placing, hold A to
  paint); the controls popup while paused; Steam's and Android's on-screen keyboards for save names.
- [x] **E. Docs:** PLAYING's Controller section and `docs/plans/m12-controller.md`.
- [x] **No-mouse play-through:** `test_pad_only_play` builds, hires, paints, pauses and saves with only pad input,
  in the original UI and Chunky, at 1920x1080 and 1280x800.
- [x] **1.1 release:** version 1.1 (Android code 7), tag `v1.1`, builds and signed APKs on the GitHub release (2026-12-13).

**Accepted gaps:** no real Xbox pad or Steam Deck has been tried; input is synthesized and the Deck is a 1280x800
render.

Details: `docs/plans/m12-controller.md`.

## M13 — Mod support (1.2) ✅
Mods from a mods folder or "Install from file", turned on and ordered in Settings → Mods in both interfaces, applied
at the next start. The owner chose both data and code mods, with a warning the first time a code mod is turned on.

**Done when** the example mods (a building with its own model, a class, a staff job, a student type, a storyline, a
theme and a code mod) install, run, save and load, and the wiki explains how to make them.

- [x] **A. Loader:** `ModLoader` (autoload `Mods`), `ModContent` merging mods' `content/` over the import, safe start.
- [x] **B. Data-driven lists:** staff roles (`StaffRoles`, `Role=`), new building keys (Seats, Footprint, Subject,
  Category), subjects in the sim, mod jobs in the hire window, the example content mod.
- [x] **C. Themes:** `ModernTheme.register`, `themes/*.json`, the example theme.
- [x] **D. Storylines:** `ModStories`, `stories/*.json`, the example story.
- [x] **E. Code mods:** `StNeoMod` hooks, `ModGame`, `tools/make_mod.sh`, the example code mod.
- [x] **F. Settings → Mods** in both interfaces: switches, order, install from file, restart, the code warning.
- [x] **G. Saves:** the mods a save used; a save whose mods are gone loads without what they added.
- [x] **H. Docs and release:** the wiki's modding pages, README, 1.2 builds.
- [x] **1.2 release:** version 1.2 (Android code 8), tag `v1.2`, builds and signed APKs on the GitHub release (2026-12-14).

**Accepted gaps:** "Install from file" has not been tried on a real phone; GDScript cannot catch a code mod's
errors, so a broken code mod can misbehave (safe start covers a crash at start).

## Later
- Quality-of-life features the original lacked
