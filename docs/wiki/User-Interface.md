# User interface

ST-Neo has two interfaces. Both call the same game logic in `WorldView` (`game/scenes/world/world_view.gd`).

- **Original UI** (the default on desktop) rebuilds the original's 800x600 bitmap screens from the player's own import.
- **Modern UI** is ST-Neo's own drawn interface. It comes in four themes and contains no original art.

The player picks one with the `ui/theme` setting (see [Input and Platforms](Input-and-Platforms)). Design notes are in [docs/modern_ui.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/modern_ui.md).

## Original UI

### UiScreen and UiWidget
- The importer (`UiLayout`, `game/importer/ui_layout.gd`) writes `<import>/ui/<area>/<screen>/layout.json`.
- `UiScreen.load_screen(import_root, key, container := "")` (`game/ui/ui_screen.gd`) reads that file and builds one `UiWidget` per widget, and one per instance of a repeated widget.
- Signals: `widget_pressed(widget_name, instance)` and `widget_hovered(...)`.
- Lookup and text helpers: `widget(name, i)`, `set_text(field, value)`, `text_label(field)`, `offset_widget()`, `offset_text()`.
- Every screen joins the group `ui_screens`. `UiScreen.relayout_all()` re-places all of them when the scale settings change.
- `UiWidget` (`game/ui/ui_widget.gd`) draws the layers of the current frame. Its `kind` is one of `button`, `toggle`, `variants`, `animation`, `image` or `region`.
  - Buttons show normal, hover and pressed art.
  - `selected`, `disabled`, `pad_focused`, `fill_fraction` and `nine_margins` change how it draws.
  - Hits use the layout's `hit_rect`, or else any non-transparent pixel.

### Scaling
`UiScreen` has two static flags, set by `UserSettings.apply_display()`:

| Flag | Setting | Effect |
|---|---|---|
| `original_size` | `ui/original_size` | Never scales the canvas above 1:1 |
| `whole_numbers` | `ui/sharp_scaling` | Whole-number scales only, with nearest-neighbour filtering |

### ScreenFixups
`ScreenFixups` (`game/ui/screen_fixups.gd`) holds everything that is specific to one screen, so `UiScreen` never names a screen.

- `anchor(key)` returns one of `LETTERBOX`, `TOP_LEFT`, `TOP_RIGHT`, `BOTTOM_RIGHT` or `BANDS`.
  - Letterboxed screens scale the whole canvas into the window.
  - Anchored screens (the HUD and its menus) pin each piece to an edge, so a wide window shows more world.
  - `ANCHOR_BANDS` sets where the HUD splits into its left, centre and right pieces.
- Hooks called by `UiScreen`: `fix_entry`, `fix_text`, `style_text`, `after_build`, `before_place`, `keep_unused`, `letterboxed`, `fills_window`.
- `before_place` chooses the widest HUD bottom bar the window needs (`bottom_bar_art`). It also nine-slices the full-screen interior frame.
- `PAD_ITEMS` and `pad_items(screen)` list the widgets a controller highlight moves through.

### Shell screens (`game/scenes/shell`)
- `shell.gd` runs the front end. `_ROUTES` maps a button on each `shell/*` screen to the next screen.
- It fills in Instant Action, Challenge, Load Game (`SaveList`), Tutorial (`TutorialStages`) and Credits.
- It wires the options screen's radio buttons and volume sliders to `UserSettings`.
- The main menu's Run Updater spot shows an "ST-Neo" title (`ShellTitle`, drawn at run time from the player's font) that opens ST-Neo's own settings page (`NeoSettingsPage`).
- It adds a few buttons of its own (`_add_shell_button`) on Load Game: "Import save..." (`.sts`, `.stsave` or an Export saves zip) and "Export saves". These use a modern theme (Chunky when the UI is Original) at `UiMetrics.scale_for()`.
- `OriginalIntro` and `IntroMovie` play the original intro from the import when `intro/play_original` is on.
- **`NeoSettingsPage`** (`neo_settings.gd`) is the second page of the options screen. It is built as a `UiScreen` from the options screen's background, radio button and font, plus generated panel images. Its **Mods...** button (over the page, bottom right) opens `ModernModsList` in a small modern window (Chunky with the original interface).
  - Rows: UI size, window mode, interface theme (cycles Original → Glass → Aero → Chunky → Notebook, then any mod themes), intro, controller icons, re-import.
  - On Android the window rows and the controller-icon row are dropped, and a note is shown in their place.

## Modern UI (`game/ui/modern`)

`WorldView.set_ui_theme(id, accent)` creates the `ModernHud` the first time it is needed. After that it shows or hides it, and the original HUD screens, to match the theme.

### ModernTheme
`ModernTheme.make(id, accent, scale)` (`modern_theme.gd`) turns a token table into a Godot `Theme`. All pixel values are for a 720 px high window. The same value is stored as `theme.set_meta("modern", {id, scale, accent})`, and `info_of(node)` reads it back.

- `IDS` starts as `BUILT_IN = ["glass", "aero", "chunky", "notebook"]`; mod themes are added after them. `ORIGINAL = "original"`.
- `normalize()` maps any value it does not recognise to `original`. That includes a saved mod theme whose mod is not loaded.
- `setting()` reads `ui/theme`. When the key is unset it returns `original`, except on Android, where it returns `chunky`.
- Each theme has three `accents`. `accent_setting()` reads `ui/accent` (0–2, default 0). No settings screen writes `ui/accent`; to change it, edit `settings.cfg` by hand.

| Theme | Fonts | Look |
|---|---|---|
| glass | Inter | Blurred, tinted panels (`glass`, `blur`, `saturate`), sheen and rim |
| aero | Noto Sans | Glass plus gel gloss on buttons (`gel`) |
| chunky | Fredoka | Dark outline (`outline`), solid drop shadow, darker bottom edge on buttons (`bottom_edge`) |
| notebook | Nunito, Kalam headings | Red margin line, ruled lines (`ruled`), sticky-note ticker |

- On touch devices, `_touch_tokens` makes the Glass and Aero panels more opaque.
- `ModernPanel` draws the glass blur (`glass_panel.gdshader`) or the ruled lines in a layer behind its content.
- `ModernStyle` draws the gel gloss, the bottom edge and the controller focus ring.
- `ModernIcons` draws ST-Neo's own SVG stroke icons at whatever size is asked for.
- Theme types: Label variations `HeadingLabel`, `BoldLabel`, `MutedLabel`, `BodyLabel`, `ValueLabel`, `AccentLabel`, `NegativeLabel`, `GoodLabel`, `KickerLabel`, `TickerLabel`. Button variations `SelectedButton`, `AccentButton`, `RoundButton`, `RailButton`, `RailSelectedButton`, `SwatchButton`, `TabButton`. Panels `ModernPanel`, `ModernTicker`, `StatCell`, `TabTrack`, `QuoteBox`, `StatBar`.

#### Theme mods
A mod can add themes: one file per theme, `themes/<id>.json` in the mod's folder. The file name is the theme id (lower-case letters, digits and `_`, not starting with a digit; not a built-in id). Example: `mods/examples/example-theme`.

```json
{"name": "Sunset", "base": "glass", "tokens": {"text": "#fff8f0", "panel_fill": "#3a1846a8", "accents": ["#ff9a4d", "#ff6f91", "#ffd166"]}}
```

- At start, `ModLoader` registers each enabled mod's themes with `ModernTheme.register(id, name, tokens, base, dir)`. The theme gets `base`'s token table (default `glass`) with `tokens` merged over it, so list only what changes.
- Only tokens the base has are accepted; see the tables in `modern_theme.gd`. Pick the base whose look flags you want.
- Values are converted to the base token's type:
  - colours: `"#rrggbb"`, `"#rrggbbaa"`, or `[r, g, b]` / `[r, g, b, a]` from 0 to 1;
  - colour lists (`accents`, `sheen`): as many colours as the base has;
  - offsets (`shadow_off`, `hi1_off`): `[x, y]`;
  - numbers;
  - look flags (`glass`, `gel`): `false` turns the flag off.
- `body_font` and `heading_font` name a built-in font (`Inter.ttf`, `NotoSans.ttf`, `Fredoka.ttf`, `Nunito.ttf`, `Kalam-Bold.ttf`) or a `.ttf` / `.otf` path inside the mod's folder.
- A bad theme file is skipped. The rest of the mod still loads. The reason goes in the mod's `warnings` list (`Mods.mods`) and the log.
- The touch overrides above apply to the built-in Glass and Aero only.
- The new theme appears in the settings' interface list under its `name`.

### ModernHud layout (`modern_hud.gd`)
`ModernHud` only displays what it is given (`show_state(dict)`, `set_model(ModernBuildModel)`) and reports input through signals: `speed_requested`, `pause_requested`, `action_requested`, `paint_requested`, `place_requested`, `window_action`, `window_closed`.

- **Top bar**: 16 px margin, 64 px tall.
  - School button: name plus `StarRow`; opens the report (R).
  - Money with today's change, Day, Students.
  - Pause and 1x/2x/3x buttons.
  - Round buttons: School (L), Newspaper, Finances, Objectives (O), Options (Esc).
  - On touch screens the money change and the star number are hidden.
- **Rail**: 84 px wide, one button per `ModernBuildModel.CATEGORIES` entry. Staff asks for the hire window. Paths opens the paths card.
- **Build card**: 330 px wide. Contains a family chip list (`TouchScroll`), a size row, a `BuildingPreview` (a 3D `.glb` in its own World3D), Cost/Upkeep/Seats/Needs cells, the description, and a pinned "Place building" `AccentButton`.
- **Paths card**: `ModernPathsWindow` (Paths / Lawns / Clear Area, plus mode tabs).
- **Ticker**: a pill at the bottom centre. Clicking it opens the history. Its pin button focuses the camera. `ModernPaintBar` sits above it while painting.
- **Windows**: `open_window(win, modal)`.
  - Report windows open modal: centred near the top, over the world dimmed at 28 %.
  - Selection windows (`show_selection`) open non-modal on the right, in place of the card.
- **Dialogs**: `open_dialog(win)` has its own slot, so the selection window can refresh without touching it.
- **Compact layout**: applies when the safe height divided by the scale is below `SHORT_SCREEN_PX` (520).
  - The card puts its list and its details side by side (640 px wide) and drops the preview.
  - Windows and dialogs open over the top bar and call `set_compact(true)`, which drops the kicker and tightens the padding.
- A window wider than the safe area gets a smaller theme of its own (`_fit_window`). Panels that the ticker would cover stop above it.

### The ModernWindow kit (`modern_window.gd`)
A `ModernWindow` is a `ModernPanel` with a kicker, a title, a Close button, a `header` (`pin_top`), a scrolling `body` and a `footer` (`pin`). Its size is `width_px` multiplied by the UI scale.

| Piece | What it is |
|---|---|
| `label(variation, text)` | Themed Label |
| `button()` / `primary()` | 44 px button; `primary` is the accent button |
| `tabs(labels, ...)` → `Tabs` | Segmented tabs; signal `selected(i)`; `wrap` lets tabs flow onto more lines |
| `toggle()` → `Toggle` | 52x30 switch |
| `StatRow` | Caption, bar and value |
| `TraitRow` | Read-only slider between two named ends |
| `ValueRow` | Caption, bold value and divider; optional total row |
| `Quote` | Box of wrapped text |
| `Chart` | Line chart (finances) |
| `SliderRow` | `HSlider` with a formatted value |
| `sized`, `hbox`, `vbox`, `grid`, `icon` | Sizes and spacing that are rescaled when the theme changes |
| `hook_sound(...)` | Plays the hover/click sounds of the matching original widget (see [Audio](Audio)) |

### Window scripts

| Class | Width | Opened as |
|---|---|---|
| `ModernPersonWindow` | 440 | Selection (student or staff) |
| `ModernBuildingWindow` | 440 | Selection |
| `ModernReportWindow` | 440 | Modal report |
| `ModernFinancesWindow` | 820 | Modal report |
| `ModernNewspaperWindow` | 700 | Modal report |
| `ModernObjectivesWindow` | 520 | Modal report |
| `ModernHistoryWindow` | 560 | Modal report |
| `ModernSchoolWindow` | 900 | Modal report |
| `ModernSettingsWindow` | 640 | Dialog: Game / Display / Sound / ST-Neo / Mods tabs (Mods is `ModernModsList`) |
| `ModernSaveWindow` | 440 | Dialog |
| `ModernHireWindow` | 860 | Dialog |
| `ModernPopupWindow` | 360 | Dialog (are you sure, bankruptcy) |

**Mod windows.** `WorldView.open_mod_window(win)` opens a `ModernWindow` in either interface: as the modern HUD's dialog, or over the Original UI in a dimmed overlay in the player's modern theme (Chunky when none). A mod storyline's choice (`WorldView._on_story_popup`) is one: its choices stacked, no close button. Code mods use it through `ModGame.open_window`, and `ModGame.add_rail_button` adds rail buttons before Paths (`ModernHud.add_custom_rail_button`, re-added by `ModGame.sync_hud()` when the HUD comes after the school).
| `ModernPadControlsWindow` | 400 | Dialog (shown while paused with a controller) |
| `ModernPathsWindow` | 380 (480 compact) | Paths card |

Use `TouchScroll` (`touch_scroll.gd`) for every scroll area. It lets a finger drag from on top of a button.

## UiMetrics (`game/util/ui_metrics.gd`)

- `scale_for(height, usable)`:
  - Desktop: `height / 720`.
  - Touch device: raised until a 32 px button is 9 mm tall, but capped so the top bar still fits (932 x 240 logical px).
- `safe_rect(size)`: on touch devices only, the display's safe area clipped to the window. On a desktop the "safe area" leaves out the taskbar, so the whole window is used instead.
- `mm_to_px`, `SLOP_MM` (1.5 mm).
- Overrides for tools and tests: `dpi_override`, `touch_override`, `safe_override`.
