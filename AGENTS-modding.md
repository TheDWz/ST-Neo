# AGENTS-modding.md

Instructions for AI agents asked to make, fix or review an **ST-Neo mod**. These are rules for mods, not for the
game: if you are changing the game itself, follow [AGENTS.md](AGENTS.md) instead.

The player-facing docs are the source of truth. Read the page for the part you are making before you write it:

| Page | Covers |
|---|---|
| [Mod-Format](docs/wiki/Mod-Format.md) | `mod.json`, merge rules, buildings, classes, staff, students, models |
| [Storylines](docs/wiki/Storylines.md) | `stories/*.json`: triggers, `who`, show, effects |
| [Themes](docs/wiki/Themes.md) | `themes/<id>.json` for the modern UI |
| [Scripting-API](docs/wiki/Scripting-API.md) | Code mods: `StNeoMod` hooks and `ModGame` |
| [Making-a-Mod](docs/wiki/Making-a-Mod.md) | The full workflow, models, `tools/make_mod.sh` |
| [Troubleshooting](docs/wiki/Troubleshooting.md) | What each status in the Mods list means |

Start from the closest of the working examples in `mods/examples/`, not from scratch:
- `example-content`: a building with its own model, a subject, a staff job, a student type, a statue and a story;
- `example-theme`: a modern UI theme;
- `example-code`: a code mod.

## Hard rules

1. **Never put the original game's files in a mod**, or anything made from them. That includes textures, models,
   sounds, text and UI art, even re-encoded or edited. ST-Neo is bring-your-own-disc, and a mod is shared.
   - To reuse an original asset, refer to it by its game path, the way `example-content`'s Guard does with
     `Data\People\Employees\Janitor\Janitor.mesh`. The player's own import supplies the file.
   - Everything a mod ships must be original work, or under a license that lets it be shared. Credit it in the
     description.
2. **Prefer a data mod.** Write code only for what data can't do: a new behaviour, a window or a button. A code
   mod makes the player accept a "runs code" warning, and the warning comes back every time the code changes.
3. **Never replace the game's own `res://` files from a code mod** unless the user asks for exactly that. It breaks
   with every ST-Neo update. Use `ModGame` and data files instead.
4. **Don't touch the player's real mods folder, `settings.cfg` or saves** without asking: test in a copy (see
   below).
   - Never add a code mod to `[mods] trusted` yourself. Only the player accepts the warning.
5. **Settings go in `mod.json`** (`"settings"`, see Mod-Format), never in a mod's own window: the game builds the
   page behind the mod's config wheel, and stories and code read the values.
6. **Code mods are written in Godot 4.8** (standard build, not .NET), with this repository's `game/` project open in
   the editor. The game runs them on the same engine, so don't use features from other Godot versions.
7. A code mod reads and writes files only inside its own `mod_dir`. Keep its state in `_save_state`.

## Layout

```
my-mod/
  mod.json            {"id", "name", "version", "author", "description", "game": "1.2", "depends", "load_after"}
  content/            same paths as the import folder; data files merge, other files replace
  themes/<id>.json
  stories/*.json
  code/mods/<id>/     code mods only: main.gd extends StNeoMod (res://mods/<id>/ in the game)
  source/             optional: .blend and other sources; not packed
```

- **`id`:** lower-case letters, digits, `-` and `_`, at most 64 characters. It must match the folder name under
  `code/mods/`.
- **`game`:** the oldest ST-Neo version the mod works with. Read it from `config/version` in `game/project.godot`,
  and don't set it newer than the features you use.

## Things that trip agents up

- **Merging:** a section whose name is already in the import changes only the keys you list. Copying a whole
  original section just to change one key is wrong, and it ships original data (rule 1).
- **Section names and keys** come from the player's import folder (`buildings/academic.json` and so on). Read them
  there. Don't guess them, and don't paste their values into the mod.
- **Paths inside data are mapped:** lower case, `\` becomes `/`, and `.mesh` becomes `.glb`. So
  `Data\Mods\Foo\lab.mesh` must exist as `content/mods/foo/lab.glb`.
- **Every building `FriendlyName`/`Description` needs a text entry**, in `content/ui/building_friendly_name_text.json`
  and `building_description_text.json` (decorations use `decoration_friendly_name_text.json`).
- **A new student type** needs:
  - its section in `people/students.json`;
  - a line in the `StudentTypes` section of `people/studenttraits.json`;
  - a trait-range section of its own in `studenttraits.json`.
- **A new staff type** needs `Role` set to one of the existing jobs. A wholly new job is code-mod territory.
- **Models:** binary glTF, in metres, +Y up, base at y = 0, centred on the origin, a few thousand triangles.
  - Give a building a `Footprint=w,d`.
  - Add a `<model>.nodes.json` with a `gridentrance` point, or people walk to the middle of the −Z edge.
- **Stories:**
  - Names in `built`, `hired` and `type` aren't checked, so a typo means the step silently never fires. Check them
    against the data by hand.
  - A step with no trigger fires only as a popup choice's `next`.
- **Saved state** from `_save_state` round-trips through JSON: whole numbers come back as floats. Cast them with
  `int()`.
- **Code mod assets:** images and models in `code.zip` aren't imported. Load them at run time from `mod_dir`
  (`Image.load_from_file`, glTF loading), not with `load("res://...png")`.
- **Signals:** connect them in `_level_loaded`. Every school is a new set of objects.

## Checking a mod

Do all of these before calling a mod done, and report which ones you ran.

1. **Every JSON file parses:**
   `for f in $(find my-mod -name '*.json'); do python3 -I -m json.tool "$f" >/dev/null || echo "BAD $f"; done`
2. **Every mapped path exists.** Each `Mesh`/`MeshExterior` path that points into the mod must exist under
   `content/` once it's mapped. Every text key must be in a text file.
3. **Pack it:** `tools/make_mod.sh my-mod my-mod.zip`. Then `unzip -l my-mod.zip` should list no `code/`, no
   `source/` and no game files.
4. **Run it in a scratch copy of the player's data, never the real one** (Linux paths shown):
   ```
   S=$(mktemp -d); mkdir -p "$S/godot/app_userdata"
   cp -r ~/.local/share/godot/app_userdata/ST-Neo "$S/godot/app_userdata/"
   cp -r my-mod "$S/godot/app_userdata/ST-Neo/mods/"
   ```
   - Turn the mod on by putting its id in `[mods] enabled` in the copy's `settings.cfg`, for example
     `enabled=PackedStringArray("my-mod")`.
   - Then start the game with `XDG_DATA_HOME="$S"` from a terminal, using a release build or
     `godot --path game` from the repo.
5. **Read the log:** `$S/godot/app_userdata/ST-Neo/logs/latest.log` and the terminal.
   - Lines starting `Mods:` or `ModContent:` name what was skipped and why.
   - A bad story or theme file is skipped whole, with the reason printed.
6. **Look at it in the game:** the building in the build menu, placed and seating students; the staff job in the
   hire window; the theme in the theme list; the story firing on its day. Then save and load, and check it
   survives.
7. **Code mods:**
   - open the copy's Mods settings and accept the warning yourself in the game (not by editing the trusted list);
   - check `_level_loaded` runs;
   - check the mod's error lines don't appear in the log.

If a step can't run (no import, no display), say so plainly. Don't report the mod as working.

## Sharing

Ship the zip from `tools/make_mod.sh`. Its `description` says what the mod changes and whether it runs code. Mods
are not added to this repository: `mods/examples/` holds only the project's own examples, which double as test
fixtures (`game/tests/test_mod_*.gd`). Change those only together with their tests.
