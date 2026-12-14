# Making a mod

This walks through a small data mod, then a code mod. The finished examples are in
[`mods/examples/`](https://github.com/TheDWz/ST-Neo/tree/main/mods/examples).

## A data mod in five minutes

1. In the mods folder (see [Modding Guide](Modding-Guide)) make a folder `my-first-mod` with this `mod.json`:

   ```json
   {"id": "my-first-mod", "name": "My first mod", "version": "1.0", "author": "You", "game": "1.2"}
   ```

2. Make the Math portable cheaper: `content/buildings/academic.json` with only the keys to change:

   ```json
   [["Math_Small", [["Cost", "500"]]]]
   ```

   Section names are the import's: look in your import folder's `buildings/academic.json` (the importer writes it
   when you first start ST-Neo; see [Import Pipeline](Import-Pipeline)).

3. Start ST-Neo, open Settings → Mods, turn **My first mod** on and restart. The portable now costs $500.

From here, [Mod Format](Mod-Format) lists everything a data mod can add: buildings with your own models, classes,
staff jobs, student types and text; [Storylines](Storylines) and [Themes](Themes) cover the rest.

## Making models

Any 3D tool that exports binary glTF works; the example lab was made in Blender and its `.blend` is in
`mods/examples/example-content/source/`. Use metres, +Y up, the base at y = 0 and the model centred on the origin.
Keep it light (a few thousand triangles): the camera is far away. Set `Footprint=w,d` to the ground it covers.

## A code mod

Code mods are made in the Godot editor, with the same project the game is built from.

1. Install Godot 4.8 and clone the repository. Open `game/project.godot`.
2. Make your mod folder with a `mod.json`, and in it `code/mods/<id>/main.gd`:

   ```gdscript
   extends StNeoMod

   func _level_loaded(game: ModGame) -> void:
       game.post_ticker("Hello from my mod!")
   ```

   `code/mods/<id>/` is `res://mods/<id>/` when the game runs: put scenes, scripts and resources there and load
   them with that path. While you work, you can link that folder into `game/mods/<id>` to edit it in the editor.
3. Build it: `tools/make_mod.sh path/to/my-mod my-mod.zip`. That packs `code/` into `code.zip` inside the mod and
   zips the mod for sharing (without `code/` and `source/`).
4. Install the zip and turn the mod on. The [Scripting API](Scripting-API) lists what `game` gives you.

Scripts and text resources (`.gd`, `.tscn`, `.tres`, `.json`) work from `code.zip` as they are. Images and models
should be loaded at run time from your mod's folder (`mod_dir`), for example with `Image.load_from_file`, because
the editor's imported copies are not in the zip.

A code mod's `code.zip` can also contain files at the game's own `res://` paths, which replace the game's files.
That can change anything, but it breaks easily when ST-Neo updates: prefer the API and data files.

## Sharing

Share the zip from `tools/make_mod.sh`. Say in your description what the mod changes and whether it runs code.
