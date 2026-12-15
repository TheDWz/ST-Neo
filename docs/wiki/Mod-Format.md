# Mod format

A mod is a folder in the mods folder (see [Modding Guide](Modding-Guide)):

```
my-mod/
  mod.json         required: who the mod is
  content/         data and files merged over the player's import
  themes/*.json    modern UI themes (see Themes)
  stories/*.json   storylines (see Storylines)
  code.zip         optional, code mods only: built by tools/make_mod.sh (Scripting API)
```

## mod.json

```json
{
	"id": "robotics",
	"name": "Robotics Lab",
	"version": "1.0",
	"author": "You",
	"description": "A robotics classroom and a new subject.",
	"game": "1.2",
	"depends": [],
	"load_after": []
}
```

| Key | Meaning |
|---|---|
| `id` | Required. Lower-case letters, digits, `-` and `_`, at most 64. Unique: two mods with one id both fail. |
| `name`, `version`, `author`, `description` | Shown in the Mods list. |
| `game` | The oldest ST-Neo version the mod works with. Older games refuse it ("needs ST-Neo 1.2 or newer"). |
| `depends` | Ids of mods that must be installed and on. The mod is placed after them. |
| `load_after` | Ids of mods to load before this one when they are on (no error when they are not). |
| `settings` | Settings the player can change with the mod's config wheel in the Mods list (see below). |

## Settings

A mod can give the player settings. List them in `mod.json`; the Mods list shows a config wheel next to the mod's
switch, and the game builds the settings page from the list:

```json
"settings": [
	{"key": "weekly_report", "label": "Post a weekly report", "type": "toggle", "default": true},
	{"key": "report_every", "label": "Days between reports", "type": "number", "min": 1, "max": 28, "default": 7},
	{"key": "tone", "label": "Report tone", "type": "choice", "options": ["Plain", "Cheerful"], "default": "Plain"},
	{"key": "club_name", "label": "Club name", "type": "text", "default": "Robot Club", "help": "Shown in stories."}
]
```

| Key | Meaning |
|---|---|
| `key` | Required. Lower-case letters, digits, `-` and `_`; unique in the mod. |
| `label` | Required. What the settings page calls it. |
| `type` | `toggle` (on or off), `choice` (one of `options`), `number` (from `min` to `max` in steps of `step`, default 1) or `text` (up to 100 characters). |
| `default` | The value until the player changes it. A missing or wrong one becomes off, the first option, `min` or empty text. |
| `help` | Optional: a line under the label. |

A setting with a mistake is left out and named under the mod in the Mods list ("Skipped: ..."). The player's values
are kept in ST-Neo's settings file, also while the mod is off, and apply at once: no restart. Stories read them
with the `setting` trigger ([Storylines](Storylines)), code mods with `setting()` ([Scripting API](Scripting-API)).
Data files (`content/`) can't depend on a setting: they are merged once, at start.

## content/: data merged over the import

ST-Neo plays the files its importer made from the player's disc (the import folder; see
[Data Files](Data-Files)). A mod's `content/` uses the **same paths**. For each file the game reads:

- **Data files** (`buildings/*.json`, `people/*.json`, `simulation.json`, levels): a mod's file is merged into the
  import's. A **new section** is added. A section **with the same name** as one in the import changes only the keys
  the mod lists (key names match without case). Mods merge in load order, so a later mod wins.
- **Text** (`ui/*_text.json`): a mod's entries are added and replace the import's entries with the same key.
- **Any other file** (models, textures, sounds, original-UI layouts): the last mod that has the file at that path
  replaces the import's. That is how a mod re-skins a texture or swaps a sound.

Paths inside the data that name game files (`MeshExterior=Data\Buildings\...`) are mapped the way the importer
maps them: lower case, `/`, `.mesh` → `.glb`. So `Data\Mods\Robotics\lab.mesh` is
`content/mods/robotics/lab.glb`.

### Buildings: `content/buildings/<group>.json`

Groups: `academic`, `administration`, `athletic`, `entertainment`, `food`, `restrooms`, and decorations in
`decorative/trees`, `statues`, `fountains`, `signs`, `other`, `fences`, `bushes`. Each file is a list of sections:

```json
[
	["RoboticsLab", [
		["UniqueName", "RoboticsLab"],
		["FriendlyName", "Robotics_Lab_Name"],
		["Description", "Robotics_Lab_Description"],
		["Cost", "2500"],
		["OperatingCost", "40"],
		["IconName", "Robotics"],
		["ClassificationIconName", "standard"],
		["MeshExterior", "Data\\Mods\\Robotics\\robotics_lab.mesh"],
		["Seats", "8"],
		["Footprint", "7,6"],
		["Subject", "Robotics"]
	]]
]
```

The keys are the original game's (see [Buildings and Grounds](Buildings-and-Grounds)) plus these for mods:

| Key | Meaning |
|---|---|
| `Seats=N` | Student seats, for a model without seat points. A classroom with seats teaches. |
| `Footprint=w,d` | The ground it covers in metres, centred on the model's origin, for a model without a footprint. |
| `Subject=Name` | The class taught there; its gains come from `[SUBJECTS]` below. Shown on the building's card and window. |
| `Category=Name` | The modern rail tab it is listed under. A new name adds a tab before Paths. |

`FriendlyName` and `Description` are keys into `ui/building_friendly_name_text.json` and
`ui/building_description_text.json`; add your text there as `[["Robotics_Lab_Name", "Robotics Lab"]]`.

**Models** are binary glTF (`.glb`): metres, +Y up, base at y = 0, centred on the origin.
Plain colours and small textures inside the `.glb` work. A `<model>.nodes.json` beside it may hold a
`gridentrance` point (the door people walk to); without it the door is taken to be the middle of the footprint's
−Z edge. Copy `mods/examples/example-content/content/mods/example/robotics_lab.nodes.json` to start.

### Classes: `content/simulation.json`

```json
[["SUBJECTS", [["Robotics", "academics:0.02,happiness:0.01"]]]]
```

Each second a student spends in class in a room teaching that subject, their stats change by these amounts.
Stats: `academics`, `athletics`, `obedience`, `happiness`.

### Staff jobs: `content/people/staff.json`

A new section adds a staff type. `Type` names it; `Role` says which job's behaviour it uses: `Teacher`, `Coach`,
`Food`, `Maintainance`, `Janitor` or `Landscaper` (also `lunch`, `cook`, `maintenance`). A type whose `Type` is new
gets its own tab in the hire window.

```json
[["Guard", [["Type", "Guard"], ["Role", "Janitor"], ["Mesh", "..."], ["Salary", "180"]]]]
```

### Student types: `content/people/students.json` and `studenttraits.json`

A new section in `students.json` adds a student type; its trait ranges go in `studenttraits.json` like the
original types'. See `mods/examples/example-content` for a complete one.

## Examples

`mods/examples/` in the repository holds working mods to copy:

- `example-content`: the Robotics Lab (an original Blender model, source in `source/`), the Robotics subject, a
  Guard job, a Tinkerer student type, a robot statue and a storyline.
- `example-theme`: a modern UI theme.
- `example-code`: a code mod with a rail button, a window, a weekly ticker line and saved state.
