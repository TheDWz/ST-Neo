# Modern UI

ST-Neo's own interface, an alternative to the original's 800x600 bitmap UI. The player picks it in the settings;
the original UI stays the default. It covers every screen the original has, uses the same game logic, and carries
no original art or branding. Everything is drawn (panels, rounded corners, gradients, blur), so it stays sharp at
any resolution and scales with the window.

## Themes (owner's decision, 2026-12-11)

One layout, four themes the player chooses between: **Glass**, **Aero**, **Chunky**, **Notebook**.
The setting is a single choice: Original (default) / Glass / Aero / Chunky / Notebook. Each theme also
offers its three accent colours (the first is the default).

Mockups (owner's design canvas): https://claude.ai/artifact/89kWdjZNNZtbd5kUKB7rPt, boards F (Aero),
G (Glass; first drafted as "Liquid glass"), C (Chunky), E (Notebook). Boards A, B and D were rejected.

## Layout (in-game, all themes)

- **Top bar** across the top, 16 px in from the edges, 64 px tall: the school block, a button, with the school's
  name and its star rating under it (a click, or R, opens the school report: the five report-card stats with their
  grades and the total grade); Money (with today's change), Day, Students (current / capacity); then, on the right,
  the speed controls (pause, 1x, 2x, 3x in one group) and round buttons for School (L), the newspaper, finances,
  objectives and options.
- **Build rail** down the left, 84 px wide: nine icon-over-label buttons (Academic, Admin, Athletic, Fun, Food,
  Restrooms, Grounds, Paths, Staff); the open one is filled with the accent. Paths opens the paths card, Staff the
  hire window, the others a building card.
- **Card** on the right, 330 px wide: the category label and a close button; the building's name; size choice
  (Small / Medium / Large); a 3D preview; a 2x2 grid of stat cells (Cost, Upkeep, Seats, Needs); the
  description; a full-width "Place building" button in the accent.
- **Ticker**: a pill centred at the bottom with an info icon and the current message. While the message is about a
  building, a pin button on the pill centres the view there (F does the same). While painting, the **paint bar**
  sits above the ticker: the stroke's tiles and cost, and a Done button.
- Sizes are for a 1280x720 window; they scale with the window's height (a UI scale factor), never stretched.
- Icons are simple stroke icons drawn for ST-Neo (24 px grid, 2 px stroke).

## Windows (all screens other than the HUD)

Mockups of four of them, each in the four themes, are on the canvas (round 4): student panel, finances, newspaper,
settings. Every other screen (objectives, save and load, hire menu, report card, pop-ups and dialogs) uses the same
window kit; no new component without a reason.

- **Window:** a themed panel (the theme's panel style), padding 20 px top, 22 px sides and bottom, 14 px between
  blocks. Header row: a kicker (12 px, bold, muted, letter-spaced 0.06 em, upper case: STUDENT, SCHOOL REPORT,
  NEWSPAPER, OPTIONS) over the title (22 px, heading font), and a 34 px close button on the right. Modal windows
  are centred near the top (96 px down) and dim the world behind (black, 28 %); the student and staff panels
  aren't modal: they sit on the right, where the build card is (they replace it), so the world stays usable.
- **Segmented tabs:** one rounded track in the chip colour holding the tabs; the selected tab is filled
  (`onbg`/`onfg`). Used for the finances pages, the settings pages and any choice of a few values (UI theme,
  UI scale, detail).
- **Stat bar:** label (96 px column), a 12 px rounded track in the cell colour filled with the accent, the value
  right-aligned. Used for academics, athletics, obedience and happiness (students), staff skills, ratings.
- **Trait slider (read-only):** a 8 px track with a 14 px dot, the two ends labelled above (Shy / Outgoing).
- **Rows:** label left, value right in bold, a 1 px divider in the cell colour; money gains in the theme's
  `good` colour; a bold total row below (finances summary, report card).
- **Chart:** the accent as a 3 px line over a 18 % accent fill, faint horizontal grid lines, three day labels
  under it.
- **Quote / event box:** a cell-coloured box with rounded corners (student thoughts, newspaper events with their
  buttons inside).
- **Buttons:** 44 px tall; secondary in the chip colour, the one primary action per window in the accent
  (with the theme's button extra: Aero gloss, Chunky bottom edge). Buttons sit at the bottom of the window,
  primary last.
- **Toggle:** 52x30 px switch, accent when on. **Slider:** 8 px track, accent fill, 20 px knob, value on the right.
- Window widths at 1280x720: student 440, report 440, paths 380, settings 640, newspaper 700, finances 820, school 900;
  scale with the window height like the HUD.

## Building it in Godot

- One set of Control scenes for the modern UI; each theme is a Godot `Theme` resource (StyleBoxFlat for
  panels and controls: fill, border, corner radius, shadow) plus a few theme-specific extras:
  - **Glass themes (Glass, Aero):** a panel shader that blurs and tints what is behind it (screen texture,
    `blur` and `saturate` as below), plus the gradient sheen and the 1 px light rim.
  - **Aero gel buttons:** the gloss is a second layer: white fading from 75 % to 25 % over the top half, a
    hard edge at the middle, clear below.
  - **Chunky:** a 3 px dark outline and a solid 6 px drop shadow straight down; buttons have a darker inner
    bottom edge (pressed-in look).
  - **Notebook:** ruled lines every 28 px, a 6 px red margin line down the left of each panel, a hard 2x3 px
    offset shadow; the ticker is a yellow sticky note; headings in a handwriting font.
- Fonts are bundled (all SIL Open Font License): Inter, Noto Sans, Fredoka, Kalam, Nunito.
- The values below are given as CSS (from the mockups); translate them to the Godot equivalents.

## Theme tokens

### Glass

Fonts: Inter:wght@400;500;600;700

| Token | Value |
|---|---|
| Body font | `Inter, system-ui, sans-serif` |
| Heading font | `Inter, system-ui, sans-serif` |
| Text | `#ffffff` |
| Muted text | `#e1eaf2` |
| Body copy | `#f0f5f9` |
| Panel fill | `rgba(16,30,46,0.30)` |
| Panel extras (CSS) | `background-image: linear-gradient(140deg, rgba(255,255,255,0.28) 0%, rgba(255,255,255,0.06) 45%, rgba(255,255,255,0.14) 100%); backdrop-filter: blur(24px) saturate(190%) brightness(0.9); border: 1px solid rgba(255,255,255,0.45); box-shadow: inset 1px 1px 0 rgba(255,255,255,0.7), inset -1px -1px 0 rgba(255,255,255,0.2), 0 16px 40px rgba(0,20,40,0.35)` |
| Panel corner radius (px) | `30` |
| Control corner radius (px) | `999` |
| Control fill | `rgba(255,255,255,0.16)` |
| Stat cell fill | `rgba(255,255,255,0.12)` |
| Selected control fill | `rgba(255,255,255,0.92)` |
| Selected control text | `#10202e` |
| Accent (default) | `#8ff0e0` |
| Accent alternatives | `#8ff0e0, #ffd479, #b9a8ff` |
| Text on accent | `#06283a` |
| Button extras (CSS) | `box-shadow: inset 0 1px 0 rgba(255,255,255,0.8), 0 4px 14px rgba(0,0,0,0.25)` |
| Ticker (CSS) | `background: rgba(16,30,46,0.35); backdrop-filter: blur(24px) saturate(190%); border: 1px solid rgba(255,255,255,0.45); box-shadow: inset 1px 1px 0 rgba(255,255,255,0.7); color: #ffffff; border-radius: 999px` |
| Bold weight | `600` |
| Title size (px) | `24` |

### Aero

Fonts: Noto+Sans:wght@400;600;700

| Token | Value |
|---|---|
| Body font | `'Noto Sans', 'Segoe UI', system-ui, sans-serif` |
| Heading font | `'Noto Sans', 'Segoe UI', system-ui, sans-serif` |
| Text | `#0b2a45` |
| Muted text | `#2f5574` |
| Body copy | `#173a58` |
| Panel fill | `rgba(235,248,255,0.42)` |
| Panel extras (CSS) | `background-image: linear-gradient(180deg, rgba(255,255,255,0.62) 0%, rgba(255,255,255,0.22) 100%); backdrop-filter: blur(18px) saturate(170%); border: 1px solid rgba(255,255,255,0.8); box-shadow: inset 0 1px 0 rgba(255,255,255,0.95), inset 0 -10px 20px rgba(120,200,255,0.18), 0 12px 32px rgba(0,50,100,0.28)` |
| Panel corner radius (px) | `22` |
| Control corner radius (px) | `14` |
| Control fill | `rgba(255,255,255,0.45)` |
| Stat cell fill | `rgba(255,255,255,0.4)` |
| Selected control fill | `#1593d8` |
| Selected control text | `#ffffff` |
| Accent (default) | `#1aa3e8` |
| Accent alternatives | `#1aa3e8, #3cbf5a, #f2a12e` |
| Text on accent | `#ffffff` |
| Button extras (CSS) | `background-image: linear-gradient(180deg, rgba(255,255,255,0.75) 0%, rgba(255,255,255,0.25) 48%, rgba(255,255,255,0) 52%, rgba(255,255,255,0.18) 100%); box-shadow: inset 0 0 0 1px rgba(255,255,255,0.6), 0 2px 6px rgba(0,60,110,0.3)` |
| Ticker (CSS) | `background: #1593d8; background-image: linear-gradient(180deg, rgba(255,255,255,0.75) 0%, rgba(255,255,255,0.25) 48%, rgba(255,255,255,0) 52%, rgba(255,255,255,0.18) 100%); box-shadow: inset 0 0 0 1px rgba(255,255,255,0.6), 0 2px 6px rgba(0,60,110,0.3); color: #ffffff; border-radius: 999px` |
| Bold weight | `700` |
| Title size (px) | `24` |

### Chunky

Fonts: Fredoka:wght@500;600;700

| Token | Value |
|---|---|
| Body font | `Fredoka, system-ui, sans-serif` |
| Heading font | `Fredoka, system-ui, sans-serif` |
| Text | `#1f2340` |
| Muted text | `#5a5f80` |
| Body copy | `#3a3f60` |
| Panel fill | `#fff8ec` |
| Panel extras (CSS) | `border: 3px solid #1f2340; box-shadow: 0 6px 0 #1f2340` |
| Panel corner radius (px) | `20` |
| Control corner radius (px) | `12` |
| Control fill | `#efe4cf` |
| Stat cell fill | `#f4ead6` |
| Selected control fill | `#1f2340` |
| Selected control text | `#ffffff` |
| Accent (default) | `#ffc53d` |
| Accent alternatives | `#ffc53d, #5cc8ff, #ff7a59` |
| Text on accent | `#1f2340` |
| Button extras (CSS) | `box-shadow: inset 0 -4px 0 rgba(0,0,0,0.18)` |
| Ticker (CSS) | `background: #1f2340; color: #fff8ec; border-radius: 999px; border: 3px solid #fff8ec` |
| Bold weight | `700` |
| Title size (px) | `26` |

### Notebook

Fonts: Kalam:wght@700&family=Nunito:wght@500;700;800

| Token | Value |
|---|---|
| Body font | `Nunito, system-ui, sans-serif` |
| Heading font | `Kalam, Nunito, cursive` |
| Text | `#22305a` |
| Muted text | `#56618a` |
| Body copy | `#34406a` |
| Panel fill | `#fdfcf7` |
| Panel extras (CSS) | `border-left: 6px solid #e56b6f; background-image: repeating-linear-gradient(180deg, transparent 0 27px, rgba(80,120,200,0.16) 27px 28px); box-shadow: 2px 3px 0 rgba(34,48,90,0.25)` |
| Panel corner radius (px) | `6` |
| Control corner radius (px) | `6` |
| Control fill | `#eef0f7` |
| Stat cell fill | `#f3f4f9` |
| Selected control fill | `#22305a` |
| Selected control text | `#ffffff` |
| Accent (default) | `#ffd84d` |
| Accent alternatives | `#ffd84d, #8ad1c2, #f4a5b0` |
| Text on accent | `#22305a` |
| Button extras (CSS) | `` |
| Ticker (CSS) | `background: #fff3a8; color: #22305a; border-radius: 4px; box-shadow: 2px 3px 0 rgba(34,48,90,0.25)` |
| Bold weight | `800` |
| Title size (px) | `28` |


## Status (THE-137: foundation and in-game HUD)

Code is in `game/ui/modern/`: `ModernTheme` (the token tables above as Godot Themes, at a UI scale),
`ModernPanel` + `glass_panel.gdshader` (the glass panels), `ModernStyle` (Aero's gel gloss, Chunky's bottom edge),
`ModernIcons` (stroke icons, drawn as SVG at the size asked for), `ModernHud` and `ModernBuildModel` (the HUD and
what its rail and card show), `BuildingPreview` (the card's 3D preview). Fonts and their licences are in `fonts/`.

- **Switching:** `WorldView.set_ui_theme(id, accent)`; at start it reads `ui/theme` (`original`, `glass`,
  `aero`, `chunky`, `notebook`; also "Glass") and `ui/accent` (0-2) from the user settings. `original` is the
  original HUD, untouched. A modern theme hides the original HUD, which stays loaded under it, so the original's
  menus keep working; only the HUD changes, never the school.
- **Wired:** money, today's change, day, students / capacity, star rating, ticker, speed and pause, the build rail and
  card (cost, upkeep, seats, needs, sizes, locked buildings, Place building -> `begin_placement`), and the round
  buttons: School (L, THE-166), newspaper, finances (graphs), objectives, options, and the rail's Staff (hire menu);
  the school report (the top bar's school block, or R).
- **Original screens still under a modern theme:** the options, save, hire and pop-up windows are modern now (see
  "Status (THE-147)"), and so are the newspaper, finances, objectives and message history (THE-146). Any other
  in-game dialog has not been checked one by one, so it may still open as the original's screen.
- **Not mapped yet:**
  zoom and rotate buttons (the doc's layout has none; keys and the mouse still work), the
  full-screen interior button, the pause overlay text, a real school name (the HUD shows the level's name).
- **Additions to the layout:** the card has a row of the category's buildings (a scrolling list) above the name, since
  a category holds many; "Grounds" lists the decorations (trees, statues, fountains, signs, fences, bushes).
- **Paths card** (`ModernPathsWindow`, rail "Paths"; P opens it on Paths, T on Lawns, D still opens Grounds): a
  Paths | Lawns | Clear Area row. Paths is the 16 swatches of the import's `walkway_NN.png` ("Paths, $N each"), Lawns
  is grass and flowers, Clear Area starts erasing. A swatch starts `begin_paint` and stays highlighted until painting
  ends. Swatches use the `SwatchButton` / `SwatchSelectedButton` variations (corner radius at most 6) with the picture
  inset past the border, so no curved button background shows round the square picture. All nine rail buttons fit
  at 1920x1080 and 1920x1200 (tall rail buttons have 4 px vertical padding, the rail 4 px gaps). A side panel the
  ticker pill would cover (a phone) ends above the pill and scrolls inside that space. While painting, the **paint bar** (`ModernPaintBar`, above the ticker, mouse or touch) shows the stroke's line
  ("Path: 12 tiles, $60", or why it was refused) and a Done button; Esc, a right click and a long press also end it.
  The same bar shows while **hiring** or **moving** a person or a building: "Tap free ground to place <name>" ("Click" with a
  mouse) and a **Cancel** button (Esc, a right click and a long press also cancel), or why the drop was refused ("Can't place staff
  there"). It goes when the hire or move succeeds or is cancelled. The hire ghost starts under the view's centre. A building's
  move on a finger keeps its own touch bar instead.
- **Ticker pin:** a small pin button on the ticker pill while the message points at a building; it is the focus arrow
  (F does the same).
- **Approximations:** blur is a 13-tap mip-sampled blur, not a Gaussian; the CSS "inset" highlights are 1 px bands of
  the shape; Notebook's and Chunky's hard shadows are a StyleBoxFlat shadow of size 1.

## Status (THE-145: the window kit and the selection windows)

- **Kit** (`ModernWindow`, `ModernTheme`): the window (kicker, title, close, body; padding 20/22/22; width at
  scale 1; `ModernHud.open_window(win, modal)` puts it 96 px down with the world dimmed 28 %, or at the right in the
  build card's place), and its pieces: `StatRow`, `TraitRow` (read-only slider), `ValueRow` (with `total`), `Tabs`
  (segmented), `Quote`, `Toggle`, `SliderRow`, `button` / `primary`. The theme types they use are listed at the top of
  `ModernTheme`. Tokens added: `good` (gain colour).
- **Selection windows** (`ModernPersonWindow` for students and staff, `ModernBuildingWindow` for buildings and
  decorations): they take a plain state dictionary and report `action_requested(id)`. The state comes from
  `StatsPanels.window_state()`, so the modern and original panels read the same code: status, the four commands
  (`student_commands` / `run_command`), the occupants lists, the staff comment history. Under a modern theme the
  original's panels stay hidden but keep their state; the windows' buttons call `StatsPanels.perform_action` /
  `run_command`, the same as the original's widgets and keys (Fire and Sell still ask first).
- **Left out:** a student's grade (the original has none), and Follow (the original has no follow camera: only the
  preview card, which the interior view replaces). "Goof Off" is listed but never enabled, as in the original.
  "Where" is the building the student is in or heading to, else what they are doing. A student's thought is their
  latest remark (the 14 school comments), shown while it is under a day old.
- **Sounds:** a kit button, tab or toggle may name its original counterpart `[screen key, widget name]` and then plays
  that widget's `UiSounds` hover and click; without one it is silent. The HUD: speed lamps are `radial` (the lamp
  that is on is silent), pause is `pause`, the round buttons are `newspaper`, `GraphsButton`, `ObjectivesButton` and
  `SaveButton`, the rail's categories are the build menu's `*_button` (Grounds is `ObjectsButton`, Staff is
  `HireStaffButton`), the card's close and Place building are `close` and `build_button`. Windows: close, the tabs,
  Fire (`staffstats`) and Sell / Move on decorations (`decorationstats`) have counterparts; the student commands and
  a building's Move / Sell don't, so they are silent.

## Status (THE-146: finances, newspaper, objectives, message history)

- **Windows** (all modal, 96 px down with the world dimmed; `ModernHud.open_window(win, true)`): `ModernFinancesWindow`
  (820 wide: tabs Summary, History, Academics, Athletics, Morale, Discipline, Condition; the summary's two expense
  columns and totals; a `ModernWindow.Chart` of the 24-day window with a Balance row), `ModernNewspaperWindow` (700:
  masthead line, lead story, four stories in two columns, the event box with a Purchase button per coupon, Earlier /
  Later issue), `ModernObjectivesWindow` (520: the goal and the time strip; on a challenge result the pass or fail
  panel with Play and Quit and no close button; the original's result screen is hidden meanwhile and comes back on
  `ui/theme = original` or while an interior hides the modern HUD), `ModernHistoryWindow` (560: a scrolling list, newest first). Each
  takes a state dictionary (`set_state`), and reports its buttons as `action_requested(id)`.
- **Same data and actions as the original screens:** the state comes from `GraphsMenu.window_state()`,
  `NewspaperView.stories_of()` / `coupons()` and `ObjectivesDialog.panel_state()` (the original screens read the same
  functions), and the message history from the ticker's history. Purchase is `WorldView.buy_event`, Play and Quit are
  `ObjectivesDialog.press_continue()` / `press_quit()`, opening the paper pauses and closing it resumes, as before.
  Escape closes a report (not a result panel); the O and H keys toggle objectives and history under a modern theme too.
- **Opened from:** the HUD's newspaper, finances and objectives buttons; the message history by a click on the ticker
  (or H). The original screens stay closed under a modern theme and open as before with `ui/theme = original`.
- **Left out:** the finances' loan cell (the game has no loans), the paper's picture frames (original art), and a
  separate "select, then Purchase" step for a coupon (one Purchase button per coupon does both).
- **Sounds:** the newspaper's Earlier / Later issue are `Prev` / `Next` and a coupon's button is `EventButton` (its
  slot) of `newspapermenu`; the finances' tabs are the Graphs column's own buttons (`Summary`, `History`,
  `academic_button`, ...); the objectives' and message history's close and buttons name their
  originals too, though the original plays nothing for them.

## Status (THE-147: settings, save, hire and the pop-ups)

- **Windows** (`game/ui/modern/`): `ModernSettingsWindow` (tabs Game, Display, Sound, ST-Neo, Mods), `ModernSaveWindow`,
  `ModernHireWindow` and `ModernPopupWindow` (are you sure, bankruptcy). They are modal and go in `ModernHud`'s
  dialog slot (`open_dialog` / `dialog` / `close_dialog`), separate from the selection window, which the HUD refreshes
  and would otherwise close.
- **HUD buttons:** with a modern theme, Options opens the Settings window and Staff opens the hire window (not the
  original screens). Newspaper, Finances and Objectives open the report windows (THE-146). The hire window's Create
  student and Havoc buttons close it and open the original hire menu on that page (`HireMenu.open_on`).
- **Settings:** Game has the original's Options menu (Save Game, Exit Game). Display: screen size, window mode, detail,
  shadows. Sound: the three volumes (live while dragging, stored on release). ST-Neo: Interface (Original and the four
  modern themes; switches live, the window stays open), UI scale, sharp scaling, the original intro, and Re-import
  (after an Are You Sure, as it closes the school). Each option goes through `UserSettings` and `apply_display` /
  `apply_window` / `apply_volume`, as the shell's options screen does.
- **Shared logic:** the hire menu's job list (`HireMenu.ROLES`, `ROLE_BUTTONS`), its stat rule (`shows_stats`), the
  bankruptcy text (`BankruptcyDialog.message`), `StaffPanel.select_candidate` / `current_type`. The modern windows call
  the same functions the original screens do (`begin_hire`, `save_game`, `_on_bankruptcy_continued` / `_quit`,
  `request_fire_staff`'s confirm path).
- **Are You Sure** under a modern theme is a modern pop-up for every question (fire, sell, Exit). The original's
  dialog is still used with the original theme.
- **Sounds:** each button, tab and toggle with an original counterpart names it: Options' Save and Exit (`optionsmenu`),
  the settings radios and Done (`optionsmenu` on the shell), the save window's Save and Back (`savedialog`), the hire
  tabs, Hire, close, Create student and Havoc (`hiremenu`), Yes and No (`areyousurescreen`). Tabs and toggles without one are silent.
- **Left out:** Load and Delete in the save window (the original's in-game Save Game screen has neither; Load is on
  the main menu's Load Game screen). The message history and objectives are THE-146's report windows. Keyboard shortcuts are not blocked while a modern window is open (mouse input is, by
  the dim layer).
- **Text:** the bankruptcy notice's lead-in ("You have N days left") is ST-Neo's own; the original has it as art. The
  "Are You Sure?" question is the import's own text.

## Status (THE-166: the School window)

- **Window** (`ModernSchoolWindow`, 900 wide, kicker SCHOOL, the school's name as title): three tabs, Staff, Students
  and Buildings, each with its own filter row (the original's: Staff All, Principals, Teachers, Coaches, Janitors,
  Lunch, Maintenance, Landscapers; Students All, Personalities, Thoughts; Buildings All, Academic, Athletic, Fun,
  Other) over a scrolling list (the eight Staff filters are sized to their text and wrap onto a second line when they don't fit: `ModernWindow.tabs(..., wrap)`). A staff row shows name, job and happiness, a building row its name and condition, a
  student row the name. Personalities is six `StatRow`s (Athletics, IQ, Friendly, Looks, Rowdy, Clumsy: the averages
  over all students); Thoughts is "remark (count)" lines.
- **Same rules as the original lists:** `StatsLists.rows(sim, column, page)`, `averages(sim)` and `thoughts(sim)` are
  static, and the original's `refresh()` calls them too. WorldView holds the open tab and filters and builds the
  window's state; the window reports `tab:<i>`, `page:<i>` and `row:<i>`. A tap on a row closes the window and does what
  the original's list does (`_on_stats_item_selected`: select, open its window, move the camera). It refreshes four
  times a second while open and keeps its scroll position.
- **Opened from:** a new round button "School (L)" before Newspaper (icon `school`, sounds like the original's
  `StaffStatsButton`), or the L key under a modern theme. Filter buttons sound like the original's list buttons.

## Status (THE-178: pad menus, M12-C)

- **Groups:** `PadMenus` (shared with the original UI) drives the modern HUD. X: the rail's categories (`ModernHud.pad_groups`),
  Y: the top bar's five actions; LB / RB close the open one and open the previous or next, wrapping; X or Y again closes.
  The d-pad or left stick moves the highlight spatially through `ModernHud.pad_items()` (the open dialog, else window,
  else card: buttons, sliders and the name field, the close button last), A presses, B closes (the card, window or
  dialog outright: the modern UI has no sub-level). D-pad down + X cycles Objectives and the message history (the
  ticker, while a message shows), d-pad down + Y the pause and speed buttons and Newspaper; A presses, B drops. A window
  a chord opens takes the pad over as `PadMenus.WINDOW`, so B closes it.
- **Focus:** the highlight is Godot focus. `ModernStyle.set_pad_focus` makes the HUD's buttons (and `pad_press` panels:
  the ticker) `FOCUS_ALL` while `PadGlyphs.active()` and `FOCUS_NONE` otherwise (`ModernHud.sync_pad_focus`, each frame
  and on every node added under the HUD), so mouse and touch never leave a ring.
- **Focus ring:** every theme's `focus` stylebox is `ModernStyle.ring`: the accent between two thin edges (`focus_edge`
  token) so it reads on the panel and on a selected button of the accent's own colour. Buttons, toggles, sliders and the
  ticker pill have it.
- **Badges** (`ModernPadBadges`): the icons as pictures with the theme's drop shadow, `badge_px` per theme: X by the rail's
  top, Y in a slot the top bar keeps while a pad is in use, LB / RB with the open group, A / B at the open card or
  window's left edge by the highlighted item (under or over a chord's highlight).
- **Not done:** selection windows (a clicked student, staff member or building) are still the pointer's; a pad A on
  the world opens them, and the stick reaches their buttons as before.
