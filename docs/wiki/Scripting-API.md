# Scripting API (code mods)

A code mod's `res://mods/<id>/main.gd` extends `StNeoMod` (`game/mods/st_neo_mod.gd`). The game makes one at start,
adds it as a child of the `Mods` autoload and calls its hooks. See [Making a Mod](Making-a-Mod) to build one.

## StNeoMod

| Member | When / what |
|---|---|
| `mod_id`, `mod_dir` | The mod's id and its folder (absolute path) for loading its files. |
| `_mod_loaded()` | Once at start, before the main menu. |
| `_level_loaded(game: ModGame)` | A school opened: a new level, or a save (then `_load_state` follows). |
| `_day_ended(game: ModGame)` | Each school day ended (`game.session.clock.day`). |
| `_save_state() -> Dictionary` | When the game saves: what to keep (JSON types; whole numbers come back as floats). |
| `_load_state(state: Dictionary)` | When a save is loaded: what `_save_state` returned then, or `{}`. |
| `setting(key) -> Variant` | The player's value for one of the mod's settings ([Mod Format](Mod-Format#settings)), or null for a key `mod.json` doesn't declare. Numbers come back as floats. |
| `_setting_changed(key, value)` | The player changed a setting in the Mods list, at once (no restart). |

As a Node it also gets `_process`, `_input` and the rest, all game long.

## ModGame

`game/mods/mod_game.gd`. Everything the game itself uses is reachable from it:

| Member | What |
|---|---|
| `view` | The WorldView running the school (`game/scenes/world/world_view.gd`). |
| `session` | `BuildSession`: placing (`place`, `check`, the `placed`/`removed` signals), money (`session.ledger`), the calendar (`session.clock`, `day_ended`). |
| `sim` | `SchoolSim`: `students`, `staff`, stats, events (`sim.events.start("tornado")`), the newspaper, signals `enrolled`, `left`, `hired`, `fired`. |
| `catalog` | `BuildingCatalog`: every building by id (`get_def`, `all`). |
| `people` | `PeopleCatalog`: every student and staff type. |
| `hud()` | The modern HUD, or null in the Original UI. |
| `post_ticker(text)` | Shows a line on the ticker. |
| `open_window(window: ModernWindow)` | Opens a window over the school in either UI (in the Original UI it uses the player's modern theme, Chunky when none). Build it with the `ModernWindow` kit (`label`, `button`, `primary`, `body`...). |
| `add_rail_button(id, label, icon, on_pressed)` | A button on the modern rail before Paths; kept for this school, so it appears if the player switches to a modern theme. `icon`: a `ModernIcons` name such as `star`. |

[How the game works](Home) explains these classes. The example in `mods/examples/example-code` uses most of them.

## Good manners

- Keep your state in `_save_state`; don't write files outside your mod folder.
- Connect to signals in `_level_loaded`; the school and its objects are new for every level.
- A script error in a mod is printed to the log and may stop that function; it does not stop the game, but the mod
  may misbehave. Run the game from the editor or a terminal to see the errors.
