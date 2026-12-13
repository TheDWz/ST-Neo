# M12 — Controller support (ST-Neo 1.1)

**Done when** the game plays start to finish with an Xbox pad or on a Steam Deck, the original interface included, with no
mouse. The owner chose the button layout (X and Y open menu groups, the bumpers switch menus, d-pad down plus X or Y
cycles the bottom buttons) and asked for a popup of the pad's controls whenever the game is paused.

## What we had
- `PadCursor` (M9): the left stick moved a fake mouse pointer, A / B clicked, Start was Esc.
- `GameCamera`: the right stick and d-pad panned, the bumpers turned the view, the triggers zoomed.
- No button icons anywhere, and every modern button had focus switched off (`FOCUS_NONE`).

## What was built (board tickets)
- **A. Icons, setting and credit.** `util/pad_glyphs.gd`: `PadGlyphs.texture(button)`, `of_button(JOY_BUTTON_*)`,
  `family()` and `active()`. The icons are Xelu's CC0 prompts (Xbox Series and Steam Deck sets, 100x100 PNG) in
  `game/assets/pad_prompts/{xbox,deck}/`, with the credit in that folder's README and in the main README. Setting
  **Button prompts** (Auto / Xbox / Steam Deck) in `UserSettings.pad_prompts()`, a cycling row in `neo_settings.gd` and
  a tabs row in `modern_settings_window.gd`. Auto picks Steam Deck when the `SteamDeck` environment variable is `1` or
  a pad's name contains "Steam Deck"; everything else (PlayStation, Switch) gets Xbox icons.
  `PadGlyphs.active()` is `PadCursor.active`: true from the first pad input until the mouse moves.
- **B. Pad menus, original UI (THE-176).** `scenes/world/pad_menus.gd` (a child of `WorldView`), `pad_badges.gd` (the
  X / Y, LB / RB and A / B icons on the HUD), `UiWidget.pad_focused` (the highlight draws like hover and shows the
  widget's tooltip), and `ScreenFixups.PAD_ITEMS` (which widgets of each screen the highlight may rest on, so it skips
  decorative art). Groups: **X** Buildings, Objects, Landscape, Paths, Hire Staff; **Y** Staff, Students, Buildings
  list, Graphs, Options. Chords: **d-pad down + X** Objectives, History, Full Screen; **d-pad down + Y** Pause, 1x, 2x,
  4x, Newspaper. The d-pad or left stick picks the nearest enabled widget in that direction by canvas rect and repeats
  while held; **A** emits the widget's `pressed` (so sound and behaviour are a click's); **B** closes a drop-down, then
  the menu.
- **C. Pad menus, modern UI (THE-178).** `PadMenus` takes any `Control`. `ModernHud.pad_groups` / `pad_chords` /
  `pad_items` / `pad_is_open` / `pad_scope` plug the modern HUD in: **X** the rail's categories, **Y** the top bar's five
  actions, the open dialog, else window, else card as the items' scope (buttons, sliders, the name field, the close
  button last). The highlight is Godot focus: `ModernStyle.set_pad_focus` makes buttons (and `pad_press` panels, the
  ticker) `FOCUS_ALL` only while `PadGlyphs.active()` (`ModernHud.sync_pad_focus`), so mouse and touch never leave a
  ring. Every theme's `focus` stylebox is `ModernStyle.ring` (accent between two `focus_edge` lines). A window a
  chord opens takes the pad as `PadMenus.WINDOW`. `ui/modern/modern_pad_badges.gd` draws X / Y, LB / RB and A / B
  with each theme's drop shadow (`badge_px` token). **B** closes the card, window or dialog outright: the modern UI
  has no sub-level. Details: [modern_ui.md](../modern_ui.md).
- **D. Placing and the pause popup (THE-177).**
  - **Placing:** `WorldView._pad_follow_centre` makes the ghost, hire ghost or paint brush follow the ground point at the
    view's centre, with `scenes/world/pad_reticle.gd` marking it. `_pad_button`: **A** places, hires, drops or sells;
    holding **A** paints; **B** cancels or ends painting; **Y** turns the building; **X** places and keeps placing.
    The left stick pans the view while a tool is on (`GameCamera.pad_left_stick_pans`) and `PadCursor.suspended`
    stops it clicking.
  - **Pause popup:** while paused with a pad connected, `scenes/world/pad_controls_panel.gd` (original look: dark
    green box and comixheavy text like the ticker) or `ui/modern/modern_pad_controls_window.gd` (a `ModernWindow`
    through `open_dialog`) lists `PadControlsPanel.ROWS` with the pad's icons. **B** hides it until the next pause;
    resuming closes it. The banner's subtitle shows the View icon.
  - **Save names:** `util/steam_keyboard.gd`. With a pad in use, the Save Game name starts as `SaveGame.free_name`
    (the next free "NewSave" number), so **A** saves. The name field opens Steam's keyboard
    (`steam://open/keyboard`) when `SteamAppId`, `SteamGameId` or `SteamDeck` is set, or Android's keyboard on a phone
    (Android wins over Steam). Both type ordinary key events. Without Steam or Android nothing opens.
- **E. Docs (THE-179).** `docs/PLAYING.md` Controller section, this file, the roadmap.

## Input routing
Every pad event reaches `WorldView._input` and `handle_pad_input`, in this order:
1. **A pad tool** (`_pad_button`): placing, hiring, painting, moving or the bulldozer own **A**, **B**, **X** and **Y**
   while one is on and no dialog is open. **B** also hides the pause popup here.
2. **The menus** (`PadMenus.handle`): **X**, **Y**, the bumpers, the d-pad, **A**, **B** and the left stick, only while
   `_pad_menus_usable()` (no save, are-you-sure, bankruptcy or forced objectives dialog, no newspaper). **View** pauses
   as Space does.
3. **The camera and `PadCursor`:** `GameCamera` always records the pad's state and acts on it only when
   `_pad_camera_active()` (not while a pad menu is open or highlighted, not in an interior, not with a text field
   focused). `PadCursor` handles what is left: the left stick moves the pointer, **A** / **B** click, **Menu** is Esc.
   It asks `PadMenus.claims` first, and `suspended` is true while a pad tool owns the stick.

Moving the mouse releases the menus (`PadMenus.release`) and the pad's highlight and icons go away.

## Tests
- `tests/test_gamepad.gd`: the camera's stick, bumpers and triggers; `PadCursor` with a `sink`; the icon sets (Steam
  Deck by environment, by pad name, by setting; every button has an icon in both sets); the menus (X opens
  Buildings and RB goes on to Objects, the d-pad moves the highlight, A builds, B closes, Y's lists, the chords, a
  disabled widget being skipped, the hand-off from `PadCursor`, the stick repeating).
- `tests/test_pad_placement.gd`: the Steam and Android keyboard rules and the next free save name; the original save
  dialog; placing, turning, keeping on and cancelling; hiring; moving and bulldozing; painting a stroke while **A** is
  held; the popup in both UIs (showing, **B** hiding it, coming back at the next pause); a suspended `PadCursor`; X
  and Y going to a pad tool rather than the menus.
- `tests/test_pad_only_play.gd` (THE-180): a whole game with only synthesized pad input through `world_view._input`
  (build a portable, hire a teacher, paint a path, pause, save), in the original UI and Chunky, at 1920x1080 and
  1280x800. It led to the original Save Game dialog joining the Options group's pad menu (A saves, B cancels), a
  swatch picked with the pad closing the Paths menu, Down from Chunky's hire tabs reaching the candidates, and mouse
  edge-pan staying off while the pad is in use.
- `tests/test_modern_pad.gd`: X / Y open the rail and top bar groups and the bumpers step through them (Chunky and
  Glass), the d-pad moves focus and A presses, buttons are focusable only while a pad is in use, every theme draws a
  focus ring, the focus helper, and the first pad press waking the pad.
- Pad events are synthesized `InputEventJoypadButton` / `InputEventJoypadMotion`, as in `test_gamepad.gd`.

## Render tools
Dev tools in `game/tools/`, each needs a window; run them on a `kwin_wayland --virtual` display, never on the owner's.
- `shot_pad.gd` (`<import_dir> <out_dir> <width> <height> <theme> <xbox|deck>`): the placing view with the reticle and
  the paused view with the popup, in a given UI and icon set.
- `shot_pad_menus.gd` (`<import_dir> <out_dir> <width> <height> <theme> <xbox|deck>`, body in `shot_pad_menus_body.gd`):
  the modern HUD with badges, an open rail card with focus, a top bar window, and a chord highlight.
- `shot_original_ui.gd`: the original HUD. A step `pad=<button>` or `chord=x|y` taps a pad button; with `SHOT_PAD_SET=xbox`
  or `deck` the shot shows a pad player's icons and highlight tooltip.
- Sizes: 1920x1080 and 1280x800 (Steam Deck).

## Accepted gaps
- **Modern selection windows.** A clicked student, staff member or building window is still the pointer's: **A** on
  the world opens it and the left stick reaches its buttons.
- **No real hardware.** Nobody has run this with a real Xbox pad or a Steam Deck. Input is synthesized and the Deck's
  1280x800 is a render. The Steam keyboard's URL is not checked against Steam. The owner's own play is the hardware
  check.
- **Android pads** are the same joypad events, but no phone with a pad has been tried.
- PlayStation and Switch pads work but show Xbox icons.
