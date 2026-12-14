# Input and platforms

ST-Neo plays with mouse and keyboard, touch, or a gamepad, on Windows, Linux, macOS and Android. Three autoloads in `game/project.godot` handle input: `PadCursor`, `TouchInput` and `GameLog`. The UI side is covered in [[User Interface|User-Interface]].

Repo docs: [touch.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/touch.md), [android.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/android.md), [settings.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/settings.md).

## Mouse and keyboard

`GameCamera` (`game/world/game_camera.gd`) moves the camera:

| Input | Action |
|---|---|
| Mouse wheel | Zoom in / out |
| Middle drag | Pan |
| Arrow keys, screen edge (10 px) | Pan |
| Q / E | Rotate 90° |

Edge pan is switched off while the last input was touch or a pad (`WorldView`: `edge_pan_active = not TouchInput.active and not PadGlyphs.active()`).

`WorldView.handle_key_input()` and `_hotkey()`:

| Key | Action |
|---|---|
| Space | Pause / resume |
| Esc | Closes the topmost dialog, menu, placement or selection; with nothing open, opens Options |
| 1 / 2 / 3 | Game speed |
| B, D, T, P, S | Build, Objects/Grounds, Landscape, Paths, Hire Staff. In the modern UI, P and T open the Paths card on Paths or on Lawns |
| H / O | Message history / objectives |
| L / R | Modern UI only: School window / school report |
| F | Centre the view on the building the ticker message is about |
| M / Backspace | Move or pick up / sell or fire the selected item |
| Q / E (interior) | Previous / next interior camera |

While placing a building:
- Left click places it. Shift-click places it and keeps the ghost for another (`confirm_placement(mb.shift_pressed)`).
- Right click rotates the ghost, cancels a hire, or ends a paint stroke.

## Touch (`game/util/touch_input.gd`, autoload `TouchInput`)

Godot turns the first finger into the left mouse button, so every button already works with a finger. `TouchInput` adds the rest:

- `active` is true while the last input was touch. A real mouse event clears it.
- `is_tap()`: a gesture that stayed inside the slop (`UiMetrics.SLOP_MM`, 1.5 mm), was not a long press, and used one finger. `UiWidget` and the world view act on lift, and only for taps.
- Signals:

| Signal | Fires when |
|---|---|
| `pan(relative, fingers)` | One finger leaves the slop, or two fingers move (reports their midpoint) |
| `pinch(factor)` | Two fingers move apart or together |
| `twist(direction)` | Two fingers turn past 30°, once per gesture |
| `long_pressed(pos)` | A finger is held for 0.5 s. A right click is synthesised first |
| `ended` | The last finger lifts |

- `WorldView` sends `pan`, `pinch` and `twist` to `GameCamera.drag_pan`, `touch_pinch` and `touch_twist`. While painting, one finger paints and two fingers pan.
- `OrbitCamera` (viewer) and `InteriorView` subscribe to these signals too.
- `TouchBuildBar` (`game/ui/touch_build_bar.gd`) shows Rotate, Place, Cancel and "Keep placing" while placing by touch. A tap only moves the ghost.
- To try touch on a desktop, set `input_devices/pointing/emulate_touch_from_mouse` in a local project override. Do not commit it.

## Controllers

- **`PadCursor`** (`game/util/pad_cursor.gd`, autoload):
  - The left stick moves the mouse pointer. Speed grows with the square of the tilt and scales with window height.
  - A sends a left click, B a right click, Start sends Escape.
  - Android's Back button is also Escape (this needs `quit_on_go_back=false`).
  - It goes idle as soon as the real mouse moves.
  - `suspended` is set while a pad tool owns A, B and the stick. `claims` lets `PadMenus` take events instead.
- **`PadMenus`** (`game/scenes/world/pad_menus.gd`):
  - X and Y open their group's first menu. LB and RB move to the previous or next menu in the group.
  - The d-pad or stick moves a highlight. A presses, B goes back.
  - D-pad down + X or Y cycles a "chord" of buttons.
  - Each UI supplies its own `groups`, `chords` and `items`: `ScreenFixups.PAD_ITEMS` for the original UI, `ModernHud.pad_groups()`, `pad_chords()` and `pad_items()` for the modern one.
- **Camera on a pad**:
  - Right stick and d-pad pan. LT and RT zoom out and in, repeating every 0.18 s while held.
  - LB and RB rotate the view, but only while no pad menu is open (`_pad_camera_active()`). When a menu is open they switch menus.
  - View pauses the game, like Space.
- **Prompts**:
  - `PadGlyphs` (`game/util/pad_glyphs.gd`) chooses the icon set: `auto`, `xbox` or `deck`. Auto picks `deck` when `SteamDeck=1` or a pad's name contains "steam deck".
  - The icons are Xelu's CC0 set in `game/assets/pad_prompts/`.
  - Badges are drawn by `pad_badges.gd` (original UI) and `ModernPadBadges` (modern UI).
  - While paused with a pad, the controls list (`PadControlsPanel.ROWS`) is shown in the original UI's panel or in `ModernPadControlsWindow`.
  - `PadReticle` marks the centre of the view while a pad places.
- **`SteamKeyboard`** (`game/util/steam_keyboard.gd`) opens Steam's on-screen keyboard, or Android's, for typing a save name with a pad.

## Android

| Area | What the code does |
|---|---|
| Export preset (`game/export_presets.cfg`) | `screen/immersive_mode=true`, `screen/edge_to_edge=true`, `MANAGE_EXTERNAL_STORAGE`, arm64-v8a and x86_64, package `org.stneo.game`, no Gradle build |
| Window | `UserSettings.apply_window()` always uses `MODE_FULLSCREEN` on Android; the window-mode setting is ignored there |
| Renderer | `project.godot` sets no renderer, so Godot's Mobile renderer is used on Android. ST-Neo's only change for it is `World._mobile`, which doubles the colour of multiply layers |
| Textures | `import_etc2_astc=true` |
| Importer | Asks for All files access, keeps the screen on during an import, and sets `content_scale_factor` to dpi/160 (clamped to 1–4) |
| UI | Modern Chunky is the default theme; `UiMetrics` touch scaling and safe area apply |

## Window and display settings

`UserSettings.apply(window)` runs `apply_display()`, sets the three volumes, then runs `apply_window()`. The importer scene calls it first, so the player's settings hold from startup.

- `apply_display()` sets the UI scale flags, relays out every screen, and sets the shadow atlas to 1024, 2048 or 4096 (from Detail).
- `apply_window()`:
  - Fullscreen → `MODE_EXCLUSIVE_FULLSCREEN`.
  - Borderless → `MODE_FULLSCREEN`.
  - Windowed → `MODE_WINDOWED`, and uses the stored size if there is one.

## UserSettings (`game/util/user_settings.gd`)

`UserSettings` stores settings in a `ConfigFile` at `user://settings.cfg`. Tests point `UserSettings.path` at a scratch file. Every getter falls back to its default when a value is missing or of the wrong type.

| Section / key | Default | Getter |
|---|---|---|
| `display/mode` | 0 (windowed; 1 fullscreen, 2 borderless) | `window_mode()` |
| `display/width`, `height` | unset (at least 320x240) | `window_size()` |
| `display/detail` | 2 | `detail()`, `audio_detail()` |
| `display/shadows` | true | `shadows()` |
| `volume/sound_effects`, `music`, `ambient` | 1.0, 0.5, 0.7 | `volume(channel)` |
| `ui/original_size` | false | `ui_original_size()` |
| `ui/sharp_scaling` | false | `ui_sharp_scaling()` |
| `ui/theme` | `original` (Android: `chunky`) | `ui_theme()` → `ModernTheme.setting()` |
| `ui/accent` | 0 | `ModernTheme.accent_setting()` (no screen writes it) |
| `intro/play_original` | false | `original_intro()` |
| `input/prompts` | `auto` | `pad_prompts()` |

docs/settings.md does not yet list `ui/accent` or `input/prompts`, and it still says the volumes are only stored. In the code, `apply_volume` drives the audio buses (see [[Audio|Audio]]).
