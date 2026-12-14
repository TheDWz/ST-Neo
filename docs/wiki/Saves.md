# Saves

ST-Neo writes its own save format. The full specification, including how the original's `.sts` files are converted, is in https://github.com/TheDWz/ST-Neo/blob/main/docs/saves.md. This page is a short map of the code and what modders need to watch for. See [Simulation](Simulation), [People](People) and [Buildings and Grounds](Buildings-and-Grounds) for the classes being saved.

## Where saves live

| What | Path | Owner |
|---|---|---|
| Saves | `user://saves/<name>.stsave` | `SaveGame.dir`, `SaveGame.path_of()` |
| Autosave | the save named `autosave` | `WorldView.AUTOSAVE_NAME`, written from Day 2 on |
| Challenge best times | `user://progress.cfg` | `ChallengeProgress.path` |
| Settings | `user://settings.cfg` | `UserSettings.path` |
| Challenge starting schools | `<import>/challenges/games/<GameFile>.stsave` | written by the importer from the disc's `.sts` |

`user://` is Godot's per-user data folder for the project. File names come from the typed name via `String.validate_filename()`. `SaveGame.free_name()` picks `name 2`, `name 3`, … so a default name never overwrites an existing save.

## The file

`SaveGame` (`game/sim/save_game.gd`) owns only the file:

- gzip via `FileAccess.open_compressed`, containing JSON `{"format": 1, "info": {...}, "state": {...}}`;
- `info` = `name`, `saved_at`, `level`, `day`, `money`, `students`, which the Save/Load screens show (`SaveGame.list()`, `info_text()`), and `mods` (`[{id, version}]`, the mods the school was played with; absent with none);
- written to `<path>.tmp` and then renamed over the target, so a failed write keeps the older save;
- every float stored as `{"$float": "<16 hex digits>"}` for exact round-trips, and random-generator seed and state as decimal strings (`rng_to_dict`).

`SaveGame._read()` checks the gzip magic first. It returns `{}` for anything that isn't ours, for any `format` other than `SaveGame.FORMAT`, or when `info` or `state` is missing.

## Entry points

- `WorldView.save_game(name)` builds `state = {session, sim, crowd}`, plus `challenge` during a challenge, `stories` when mod storylines run (`ModStories.to_dict()`) and `mods` (each code mod's `_save_state()`, by mod id), from each holder's `to_dict()`, then calls `SaveGame.save()` with `Mods.loaded_list()`.
- `WorldView.load_game(save, challenge)`:
  1. loads the level named by `info.level`;
  2. converts `{"sts": ...}` states with `StsReader.to_state()`;
  3. applies `BuildSession.from_dict()`, `SchoolSim.from_dict()` and `Crowd.from_dict()` in that order, then the storylines and each code mod's `_load_state()`, then refreshes views, menus and the challenge.
- A save whose `info.mods` names a mod that isn't loaded: the Load screen (`Shell._start_saved_world`) says which and loads it on a second Start. `load_game` then passes `drop_missing` to `BuildSession.from_dict`, so buildings and people whose definitions are gone are left out (`BuildSession.dropped`, `SchoolSim.dropped`) and the ticker says how many.
- `WorldView.start_challenge(run)` loads the challenge's starting school.

Each saved class pairs `to_dict()` with `from_dict()`. When you add state to one of them, add it to both.

| Holder | Saves |
|---|---|
| `BuildSession` | ledger, clock, `sales_scalar`, `quiet_day0_end`, `LotGrid` held cells, `GroundTiles`, each placed object (`id`, `def`, `cell`, `rot`, `built_at`) |
| `SchoolSim` | students and staff (`Person.to_dict()`), next id, phase, repairs, damage, bankruptcy, rng, and `events`, `health`, `offers`, `grounds`, `banners` (ticker, comments), `news` |
| `Crowd` | each person's position, `PersonView.State`, room, wait, and two rngs. Paths, queues and animations are rebuilt |
| `ChallengeRun` | only `{"key": <objective file>}`. Objectives restart unmet and the result is not saved |
| `ModStories` | per story: fired steps and their day, the chosen person, chosen-but-waiting steps; disasters seen today, unlocks, popups waiting for a choice, its rng |
| code mods | whatever `_save_state()` returns (JSON types: whole numbers come back as floats) |

Not saved: the newspaper's issue archive (it restarts at load), `GraphsMenu.history` (the finance and rating graphs), the camera and open menus, and test-only settings such as `detention_rate`, the `SchoolHealth` rates and `GroundsKeeping.enabled`.

## Versioning

There is one format number, `SaveGame.FORMAT = 1`, and readers refuse any other value. Within format 1, fields have been added in a backward-compatible way, and older saves load with defaults:

- `BuildSession.from_dict` reads `quiet_day0_end` with `d.get(..., false)`.
- `BannerTicker.from_dict` reads `location` with a default of 0. Its comment says saves from before 1.2 have none.
- `BuildSession.from_dict` calls `grid.keep_only()` with the held cells to release apron cells that saves before 1.0.1 still held.

If you add a field, read it with `.get()` and a default. Only bump `FORMAT` for a change older readers cannot ignore.

## What references content ids

A save stores ids from the import and from code, not copies of the content. Missing ids fail in different ways:

| Saved value | Resolved by | If missing |
|---|---|---|
| `info.level` (level unique name) | `WorldView.select_level()` against `terrain/levels.json` | load fails |
| placed `def` (`BuildingDef.id`, the section name) | `BuildingCatalog.get_def()` | `BuildSession.from_dict` warns and the load fails; with a missing mod (above) the building is left out |
| `LotGrid` size | must equal the loaded level's grid | load fails |
| `Person.type` (`PersonType.id`) | `PeopleCatalog.get_type()` | the person is left out (`SchoolSim.dropped`) |
| `challenge.key` (objective file) | `ChallengeRun.load_from()` | the game loads as Instant Action |

Some saved integers only mean something in the context of the code:

- `Person.illness` uses the `SchoolHealth` codes.
- `Person.remarks` keys index `SchoolComments.KEYS`.
- `SchoolNews.queue` holds story type ids.
- `SchoolOffers.slots` holds event ids 1-5.
- `PersonView.State` values are enum positions.

Reordering any of these changes what existing saves mean. Text read from the import (banner wording, names) mostly stays in the import: banners are stored as keys. The exception is `BannerTicker.history` and `current`, which store the text as it was shown. That text comes from the player's own import; ST-Neo never ships it.

## Converting `.sts`

`StsReader` (`game/importer/sts_reader.gd`) reads the original's save files strictly.

- `StsReader.save_as()` wraps a parsed `.sts` as `{"sts": ...}` in an `.stsave`. The importer does this for the challenge schools, and Load Game's import button does it for a player's own file.
- At load, `StsReader.to_state()` matches buildings by `UniqueName`, decorations by section, staff by role id (11-17), and students by tag.

For the field-by-field rules, see https://github.com/TheDWz/ST-Neo/blob/main/docs/saves.md and the "Save files (.sts)" section of https://github.com/TheDWz/ST-Neo/blob/main/docs/formats.md.
