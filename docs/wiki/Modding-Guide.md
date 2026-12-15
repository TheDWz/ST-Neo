# Mods: installing and using them

From ST-Neo 1.2, mods can add buildings, classes, staff jobs, student types, storylines and UI themes, and code mods
can change almost anything. Mods are made by players, not by the ST-Neo project: only turn on mods you trust.

## Installing a mod

A mod is a folder, or a `.zip` of one, holding a `mod.json`.

- **In the game:** open the Mods list (**ST-Neo** → **Mods...** on the main menu, or the Settings window's **Mods**
  tab in a school), press **Install from file…** and pick the `.zip`.
- **By hand:** put the `.zip` (or the unpacked folder) in the mods folder. A `.zip` is unpacked the next time
  the game starts.

| System | Mods folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\ST-Neo\mods` |
| Linux | `~/.local/share/godot/app_userdata/ST-Neo/mods` |
| macOS | `~/Library/Application Support/Godot/app_userdata/ST-Neo/mods` |
| Android | use **Install from file…** |

On desktop, **Open mods folder** in the Mods settings opens it for you.

## Turning mods on and off

The Mods list (**ST-Neo** → **Mods...** on the main menu, or the Settings window's **Mods** tab in a school) shows
every mod found, with its version, author and status. Use the switch to turn a mod on or off and the arrows to change
the load order: a mod lower in the list wins when two mods change the same thing. A mod with settings has a config
wheel next to its switch: its settings are saved as you change them and apply at once.

Changes apply when the game starts again. On desktop press **Restart now**; on Android close the game and open it
again.

**Mods that run code** are marked "Runs code". The first time you turn one on, the game warns you: such a mod can do
anything the game can, including reading and writing your files. If the mod's code changes later (an update, or the
file replaced), the game turns the mod off at the next start, says so at the top of the list, and warns you again when
you turn it back on. (Thanks to u/FoodAltruistic215 on Reddit for the idea.)

## Saves

A save remembers which mods it was played with. If you load a save whose mods are off or gone, the game says which
ones and asks you to press Start again to load it anyway; the buildings and people those mods added are left out.

## If the game will not start

If the game closes before reaching the main menu, the next start turns every mod off and tells you which ones were
on. Turn them back on one at a time to find the one that broke. See [Troubleshooting](Troubleshooting).
