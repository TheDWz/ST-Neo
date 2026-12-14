# Data Files

Most of the game's content is the disc's own `.ini` and `.eng` files, converted to JSON by the importer ([Import Pipeline](Import-Pipeline)). This page lists the files the game runs on, their key fields, and the class that loads each one. Paths are relative to the import directory and always lowercase.

Enabled mods add to these files: every loader reads through `ModContent` (`game/mods/mod_content.gd`), which merges each mod's `content/<same path>` over the import's in load order (a new section is added, keys of an existing section are overridden; a file that is not data is replaced by the last mod's copy). See [Mod Format](Mod-Format).

## The two JSON shapes

**INI-style files** (`.ini`, `.psys`, `.sndt` → `KvText`) become a JSON array of entries. An entry is either `[key, value]` or `[key, [children…]]`, and every value is a string. An INI section becomes `["Section", [["Key", "value"], …]]`. Scenario files also have top-level `[key, value]` rows and `key = { … }` blocks.

```json
[["SectionName", [["Key", "value"], ["Other", "1.5f"]]]]
```

Loaders match section and key names case-insensitively. They read numbers with `BuildingDef.parse_float()` and `parse_int()`, which accept forms such as `.0024`, `5.0f` and `5.0f;`. Most typed classes also keep every pair in a `raw` dictionary with lowercased keys, so a field without a typed property can still be read.

**String tables** (`.eng` → `EngText`) become `{"version": "...", "strings": {key: text}}`. The strings keep their file order, because some code depends on it.

## Building groups: `buildings/<group>.json`

**Loader:** `BuildingCatalog.load_from(import_dir)` in `game/build/building_catalog.gd`. It builds one `BuildingDef` per section (`game/build/building_def.gd`).

- **Building groups:** `academic`, `administration`, `athletic`, `entertainment`, `food`, `restrooms`
- **Decoration groups:** `decorative/trees`, `statues`, `fountains`, `signs`, `other`, `fences`, `bushes`

| Key | `BuildingDef` field |
|---|---|
| section name | `id` |
| `UniqueName` | `unique_name`; prerequisites refer to buildings by this |
| `Type` | `type` |
| `FriendlyName`, `Description` | `friendly_name`, `description`; these are **string-table keys** |
| `Cost`, `OperatingCost` | `cost`, `operating_cost` |
| `AcademicBonus`, `AthleticBonus`, `DisciplineBonus`, `EntertainmentBonus`, `StarRatingBonus` | `bonuses` |
| `DecayRate` (buildings) / `Decay` (decorations) | `decay` |
| `RangeOfInfluence` | `range_of_influence` |
| `Locked`, `LockType`, `LockValue` | `locked`, `lock_type`, `lock_values` (the comma list split) |
| `MaxStaff` | `max_staff` |
| `IconName` / `CategoryIconName`, `ClassificationIconName`, `IconOrder` | `icon`, `classification_icon`, `icon_order` |
| `MeshExterior` (buildings) / `Mesh` (decorations), `MeshInterior` | `mesh_exterior`, `mesh_interior`, as game paths; convert them with `BuildingCatalog.glb_path()` |
| `SpriteNameOfRender` | `sprite_name` |

**Lookups:** `get_def(id)`, `by_unique_name(name)`, `in_group(group)`, `all()`.

**Locks:** `BuildSession.missing_prerequisites()` works out locks of `LockType` `prereq`. See [docs/unlocks.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/unlocks.md).

**Action points:** `buildings/actionpoints/**.json` files are loaded by `ActionPointDef.load_all()` and keyed by their lowercase game path. The `[PointInfo]` section gives `kind` (from `ActionPointType`), `decay_rate` and `animations`. Models refer to these files through `point` nodes in their `.nodes.json`.

## Simulation rules: `simulation.json`, `groundskeeping.json`

**Loader:** `SimRules.load_from(import_dir)` in `game/sim/sim_rules.gd`. It reads both files. Every typed field starts at the original's own value, so a missing file or key changes nothing.

| Section | Examples of what it sets |
|---|---|
| `TIME_VARS` | `class_length`, `break_length`, `day_length` |
| `INCOME_VARS` | `base_daily_income`, `daily_income_per_student`, `building_sales_scalar` |
| `BASE_TICK_VARS` | Per-tick gain, loss and trait scalars, need-to-eat and need-to-wee rates |
| `TEACHER_INFLUENCE` | Stat gain per teacher skill point |
| `SPAWN_VARS` | `min_population` |
| `COST_VARS` | Teacher salary and event costs |
| `STAR_RATING` | Scalers, limits, weights, duplicate penalties, points per star |
| `DISASTERS` | Tornado, hurricane and earthquake damage, path damage |
| `OTHER` | `send_to_detention_chance` |
| `COSTS` (in `groundskeeping.json`) | `path_cost`, `grass_cost`, `flower_cost` |

`get_value(section, key, default)` reads any other number. Challenges change some of these rules through `ChallengeModifiers`. How the star rating uses its section is in [docs/star_rating.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/star_rating.md).

## String tables: `ui/*.json`

**Loader:** `StringTable.load_from(import_dir, rel_paths)` in `game/util/string_table.gd`.

- A string in a later file replaces the same key from an earlier one.
- `lookup(key, fallback)` returns the fallback when the key is missing, or the key itself if there is no fallback. A missing string therefore shows its key instead of failing.
- `keys()` keeps file order.

| Table | Used by |
|---|---|
| `shell_text.json`, `hints.json` | Shell menus; level names and descriptions |
| `building_friendly_name_text.json`, `decoration_friendly_name_text.json`, `building_description_text.json`, `building_popup_text.json` | Build menus, `ModernBuildModel`, viewer `Catalog` |
| `slidedownmenu_popup_text.json`, `random_dialog_pupup_text.json`, `random_text.json` | HUD, menus, dialogs |
| `banner_messages_text.json`, `general_comments_text.json` | Ticker banners and school comments (`SchoolBanners`) |
| `newspaper_text.json`, `events_text.json` | `NewspaperView` |
| `challenge_title_text.json`, `challenge_description_text.json` | `ChallengeRun` |
| `student_names_text.json`, `staff_names_text.json` | `SchoolSim` (its keys are the name list), `StaffPanel` |
| `staff_comments_text.json` | `StatsPanels` |
| `tutorial.json` | `TutorialStages` |

## Levels and scenarios

**`terrain/levels.json`** is read by `Scenario.levels(import_dir)` in `game/world/scenario.gd`. Each section except `General` gives:
- `Name` and `Description`, which the shell looks up in `shell_text.json`
- `UniqueName`
- `ScenarioName`: the game path of the scenario file

The result is `{name, unique_name, description, scenario_path}`.

**`scenario/<map>.json`** is read by `Scenario.load_settings()` and `parse_scenario()`, and used by `World.load_scenario()`:

| Key (case-insensitive) | Setting |
|---|---|
| `scenarioname`, `scenariodescription` | `name`, `description` |
| `numterrainmeshes`, `terrainmesh0…N` | `terrain_meshes` (`.glb` paths) |
| `skymesh` | `sky_mesh` |
| `minzoomfov`, `maxzoomfov` | Camera zoom range |
| `lightmultiplier` | `light_multiplier` |
| `fog { … }` block | `far_clip`, fog elevations, `fog_constant`, zero-visibility distance, inside and outside colours (0–255) |
| `audio { ingamesound }` | `music` (the map's music name) |

## People: `people/*.json`

**Loader:** `PeopleCatalog.load_from(import_dir)` in `game/people/people_catalog.gd`. It builds one `PersonType` per section.

- **`students.json`:** `Name`, `Type`, `Gender`, `Mesh`, `Walkspeed`, `Runspeed`.
- **`staff.json`:** the same keys plus `Strictness`, `Skill`, `Fun`, `Salary`, `RangeOfInfluence`, and `UIFaceID` (a comma list).
- **`studenttraits.json`:** a `StudentTypes` section listing the types, then one section per student `Type` with `trait = "min,max"`. These are stored as `Vector2i` in `PersonType.traits`.

**Lookups:** `students()`, `staff()`, `get_type(id)`, `staff_of_type(type)`, `glb_path()`.

## Challenges

- **`challenges/challenges.json`:** sections `CHALLENGE00`, `CHALLENGE01`, … with `ObjectiveFile` and `GameFile`. `ChallengeRun.list()` walks them in order.
- **Objective files:** `ChallengeRun.load_from()` maps each `ObjectiveFile` to `challenges/<difficulty>/<n>.json`. It reads:
  - `[Friendly]`: `Name`, `Description` (string-table keys), `StartingCash`
  - `[Objectives]`: `Difficulty`, `ObjectiveTimeLimit`, `ObjectiveCount`
  - `[Objective1…N]`: `type`, `value`, `howMany`, `sustain`
- **Modifiers:** `ChallengeModifiers` reads `[DisasterModifiers]`, `[HealthModifiers]` and `[ChallengeSpawnModifiers]` from the same file.
- **Starting schools:** `challenges/games/<GameFile>.stsave`.
- **Best times:** stored in `user://progress.cfg` by `ChallengeProgress`.

Details: [docs/challenges.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/challenges.md).

## Newspaper and comments

**Newspaper.** `SchoolNews` (`game/people/school_news.gd`) queues numbered story types. Each issue takes the five most important stories. `ui/newspaper_text.json` holds a headline and an article for each story type, in file order. `NewspaperView` also reads `ui/random_dialog_pupup_text.json` and `ui/events_text.json`. Details: [docs/newspaper.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/newspaper.md).

**Comments.** `SchoolComments` (`game/people/school_comments.gd`, owned by `SchoolBanners`) has 14 comment categories. Its `KEYS` are the lookup keys of `ui/general_comments_text.json`, in the order of that table. Details: [docs/comments.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/comments.md).

## Saves

`SaveGame` writes `user://saves/<name>.stsave`: gzip-compressed JSON (`format` 1) holding `info` and `state`. The challenge `.stsave` files that the importer makes from the original's `.sts` hold `{"sts": …}` as their state. `WorldView.load_game()` converts that state with `StsReader.to_state()`. See [docs/saves.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/saves.md), and [docs/formats.md](https://github.com/TheDWz/ST-Neo/blob/main/docs/formats.md) for the disc formats.

Back to [Architecture Overview](Architecture-Overview).
