# Troubleshooting mods

**A mod is in the list but says why it did not load.** The status says what to fix:

| Status | Fix |
|---|---|
| mod.json is not valid JSON | Check commas and quotes (a JSON checker helps). |
| id must be lower-case letters, digits, - and _ | Change `id` in mod.json. |
| needs ST-Neo X or newer | Update ST-Neo, or the mod is for a newer version. |
| needs the mod X / needs the mod X turned on | Install or turn on the mod it depends on. |
| same id as the mod in ... | Two mods share an id: remove one. |
| code.zip could not be mounted | Rebuild it with `tools/make_mod.sh`. |
| res://mods/<id>/main.gd is missing or does not extend StNeoMod | The zip's folder must be `mods/<id>/` with the mod's id; main.gd must start with `extends StNeoMod`. |

**The game turned every mod off.** The last start closed before the main menu. Turn mods on one at a time to find
the one that breaks it.

**My building does not show up.** Check the section is in a group file (`content/buildings/academic.json`...),
that it has `Cost`, an `IconName` and a model, and that the model's path maps to your file (see
[Mod Format](Mod-Format)). Start the game from a terminal: the log names files it could not read.

**People walk to the back of my building.** Add a `<model>.nodes.json` with a `gridentrance` point at the door.

**A save says mods are missing.** Turn those mods back on, or press Start again to load without what they added.

**My changes don't apply.** Mods load at start: restart the game after changing the mod's files or the Mods list.
