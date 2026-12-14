# Settings

Stored by `game/util/user_settings.gd` in `user://settings.cfg` (a ConfigFile); applied at startup by the importer
scene and again whenever a settings screen changes one. A missing or bad value falls back to its default.

| Section / key | Default | What it does |
|---|---|---|
| `display/mode` | 0 | 0 windowed, 1 fullscreen (exclusive), 2 borderless (a window covering the desktop) |
| `display/width`, `height` | unset | Windowed size; any size of at least 320x240 (e.g. 2560x1080). Unset keeps the window's size. The original's three "Screen Size" radios (800x600, 1024x768, 1280x960) set it. Dragging the window's edge does not store a size |
| `display/detail` | 2 | The original's Detail radios (Low, Medium, High): the sun's shadow map size, 1024 / 2048 / 4096 |
| `display/shadows` | true | "Shadow Maps" (true) or "Vertex Lighting" (false) |
| `volume/sound_effects`, `music`, `ambient` | 1.0, 0.5, 0.7 (the original's) | The volume sliders, 0..1. Stored only; M8 connects the audio buses |
| `ui/original_size` | false | UI scale: true never enlarges the original UI (more world shows); false scales it up to fit the window |
| `ui/sharp_scaling` | false | With scale up: whole-number scales only, with nearest-neighbour filtering |
| `ui/theme` | original | `original`, `glass`, `aero`, `chunky` or `notebook` (docs/modern_ui.md); the ST-Neo page's Interface row cycles through them, a school opened afterwards uses it |
| `intro/play_original` | false | Play the original's intro before the main menu |
| `mods/enabled` | empty | Ids of the mods turned on (Settings → Mods); applies at the next start |
| `mods/order` | empty | Load order of the mods found, by id; mods not in it go after, by id |
| `mods/trusted` | empty | Code mods the player agreed to run, as `id:sha256` of the mod's code file: a new or changed code file turns the mod off until the player agrees again (wiki: Modding-Guide) |

The original's Color Depth radios have nothing to control (every display is true colour) and stay disabled. The
in-game options menu only has Save and Exit; its `settings` widget is unused in the original.

The settings screen's second page (ST-Neo's own settings) is `game/scenes/shell/neo_settings.gd`, built from the
options screen's art; its text and layout are ours, not measured.
