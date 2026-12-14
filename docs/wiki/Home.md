# ST-Neo wiki

ST-Neo is a GPL-3.0 remake of School Tycoon in Godot 4.8. You bring your own copy of the original game; ST-Neo
imports its files and plays them on Windows, Linux, macOS and Android. This wiki explains how the game is built,
for contributors and modders. Playing the game: see the [README](https://github.com/TheDWz/ST-Neo#readme).

The pages are kept in the repository under [`docs/wiki/`](https://github.com/TheDWz/ST-Neo/tree/main/docs/wiki)
and published here with `tools/publish_wiki.sh`, so fixes go through a normal pull request.

## How the game works

| Page | What it covers |
|---|---|
| [Architecture Overview](Architecture-Overview) | The folders, the autoloads, how the game starts, the two UIs |
| [Import Pipeline](Import-Pipeline) | What the importer reads from your disc and what it writes |
| [Data Files](Data-Files) | The data the game runs on: buildings, rules, people, text, levels, challenges |
| [Simulation](Simulation) | The clock, money, stats, events, the newspaper and the ticker |
| [People](People) | Students and staff: jobs, hiring, goals, walking, models |
| [Buildings and Grounds](Buildings-and-Grounds) | Building definitions, placement, unlocks, paths and lawns |
| [Saves](Saves) | The save format and what it refers to |
| [User Interface](User-Interface) | The Original UI and the modern themes |
| [Input and Platforms](Input-and-Platforms) | Mouse, touch, controllers, Android, settings |
| [Audio](Audio) | Sounds, music and volumes |
| [Testing and Tools](Testing-and-Tools) | Running the tests, the render tools, building releases |

## Modding

Mods add buildings, classes, staff jobs, student types, storylines and UI themes; code mods made in the Godot
editor can change almost anything.

| Page | What it covers |
|---|---|
| [Modding Guide](Modding-Guide) | For players: installing mods, turning them on, saves |
| [Making a Mod](Making-a-Mod) | A first data mod, models, a first code mod, sharing |
| [Mod Format](Mod-Format) | mod.json, how content merges, every key a mod can use |
| [Storylines](Storylines) | Student stories: triggers, choices, effects |
| [Themes](Themes) | Modern UI themes |
| [Scripting API](Scripting-API) | StNeoMod hooks and ModGame |
| [Troubleshooting](Troubleshooting) | When a mod doesn't load |
