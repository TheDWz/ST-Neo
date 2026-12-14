# ST-Neo's own save files (M7 phase B)

Our own format, not the original's `.sts` (that reader is a separate, later piece).

## The file
`user://saves/<name>.stsave`: one file per save, written with `FileAccess.open_compressed` (gzip), holding JSON:

```
{"format": 1, "info": {name, saved_at, level, day, money, students}, "state": {session, sim, crowd}}
```
- `info` is what the Save and Load screens show: the typed name, the Unix time, the level's unique name, the day,
  the money and the student count. `SaveGame.list()` reads only these (the whole file is parsed; saves are small).
- `format` is 1. A reader refuses any other number, and any file that isn't a Godot compressed file.
- The file is written beside its target and renamed over it, so a failed write never destroys an older save.
- File names come from the typed name through `String.validate_filename()`; `info.name` keeps it as typed.
  Two typed names can map to one file ("Spring:1" and "Spring?1"): SAVE then selects the existing save and
  overwrites it, so its `info.name` stays the first name.
- **Floats are stored as their exact 64 bits** (`{"$float": "<16 hex digits>"}`), not as JSON numbers: Godot's JSON
  reader is wrong in the last digit for about one float in ten, and a reloaded school would then drift from the
  saved one. 64-bit random-generator seeds and states are stored as decimal strings (JSON numbers keep 53 bits).
  Integer-keyed dictionaries are stored with string keys.

## What is saved
Every state holder has `to_dict()` / `from_dict(d)` of plain values:
- `BuildSession`: the ledger (money and entries), the clock (day, time of day, total seconds, speed, started), the lot
  grid's held cells with their ids (blocked cells come from the scenario), the ground tiles and path conditions, the
  sales scalar and each placed building (def id, cell, turns, built-at time). Its building nodes are rebuilt on load.
- `SchoolSim`: students and staff as full `Person` dicts, the id counter, the last phase, repair and damage records, the
  bankruptcy state and its dice, plus `SchoolEvents`, `SchoolHealth`, `SchoolOffers`, `GroundsKeeping` (with the
  janitors' and landscapers' running jobs), `SchoolBanners` (with the ticker and its history, `SchoolComments` and
  their daily history) and `SchoolNews` (queue, counters, the last four graph samples).
- `Crowd`: each person's position, what they were doing and the two random generators. Walking paths, queues and
  animations are not saved: a person is put back in class, on their errand (from where they stand), on their grounds
  job, or idle.

Not saved: the newspaper's issue archive (it restarts at each load, as in the original, `docs/newspaper.md`), the camera,
open menus, and config that tests set (`detention_rate`, `SchoolHealth` rates, `GroundsKeeping.enabled`).

## Loading
`WorldView.load_game(save)` loads the save's level as for a new game (which also starts the banners and the first
newspaper issue), then applies `BuildSession.from_dict`, `SchoolSim.from_dict` and `Crowd.from_dict`, in that order.
The sim's state is applied last, so the saved random generators and timers overwrite what the fresh start used.
A disaster or fire under way at the save is restarted at once (`EventView.advance(0.0)`), not on the next
frame. The Load Game info names a level by its unique name when its display name is missing.

A reloaded school carries on identically (`tests/test_save_game.gd` runs two schools side by side and compares every
`to_dict()`), with one exception: the school's remark pass beside decorations reads where students walk, and the
rebuilt paths put them at slightly different places, so that pass can differ after a reload while decorations with a
range stand on the lot.

## Challenges and autosave
- A save made during a challenge adds `state.challenge = {"key": <objective file as challenges.ini writes it>}`
  (`ChallengeRun.to_dict()`). Loading it reloads that file's objectives, modifiers and best time from the import and
  starts every objective unmet again; the day, sim time and money come from the save (docs/challenges.md, "Time limit,
  starting money, and starting the game"). The result (passed or failed) is not saved.
- Starting a challenge from the Challenge screen loads the school `<import>/challenges/games/<GameFile>.stsave` with
  `StsReader.to_state(..., cash)`: day 0, sim time 0 (buildings keep their ages), money = StartingCash.
- Best times live in `user://progress.cfg` (`ChallengeProgress`), one section per objective file, key `time`.
- **Autosave:** a world started from the shell writes the save named `autosave` at every day change from Day 2 on
  (not Day 0 -> 1), one shared slot for Instant Action and challenges, as the original does. It is a normal save and
  shows in Load Game.

## From .sts
The original's saves are read by `game/importer/sts_reader.gd` (layout: `docs/formats.md`, "Save files (.sts)").
`StsReader.read()` walks every byte as the spec lays it out and refuses the whole file on anything unexpected; it keeps
only the fields below. The bytes the spec leaves unexplained, and the animations, walking paths, action points and
emoticons, are skipped.

**Where they come from.** The importer (version 14) converts every `.sts` on the disc (the 27 challenge schools) into
`<import>/challenges/games/<name>.stsave`. Load Game's **Import save...** button (ours, under the list) takes our own `.stsave`, a zip from **Export saves**, or converts a
player's own `.sts` into `user://saves/<file name>.stsave`, or `<file name> (2)` and so on beside an existing save. Such
a save has the usual `info` (the level from the scenario path, the day, the money, the student count) but its `state`
is `{"sts": <the reader's lists>}`. The lot's cells and the buildings' footprints only exist once a level is loaded,
so `WorldView.load_game()` loads the level and then turns those lists into `{session, sim, crowd}` with
`StsReader.to_state()`. Everything below that the `.sts` doesn't give keeps the value the freshly loaded level has.

**The level.** The scenario path's file name (`data/Scenario/FarmLand.ini`) picks the level whose `ScenarioName` has
the same file name.

**Money and calendar.** `money` is the ledger's money (no entries). The clock's `day` is the save's day, `total_seconds`
its sim time, `time_of_day` the sim time modulo the day length, and it is started once the day is past 0 or anything is
built. Speed is 1. Not every retail school keeps the sim time inside its day (`docs/challenges.md`); the modulo makes
any of them a valid time of day.

**Buildings and decorations** (structures first, then decorations, in file order, taking lot ids 1, 2, ...):
- The def is the catalog entry whose `UniqueName` is the saved name, or for decorations (which have none) whose section
  is.
- The quarter turn is read from the transform's heading, and the cell is the one where `BuildSession.plan()` puts the
  model's origin nearest the saved one. Every building then lands exactly on its saved spot, since both put a
  building's origin on a grid point (docs/formats.md, "Building placement and aprons"); decorations land within 0.5 m.
- Each object holds only the lot cells under it that are still free. The original sets fences and lamps on cell edges,
  where neighbours share cells, and on Beach (m002) a lounge reaches past our lot's bounds. Those cells stay with the
  first holder or the map, so such an object can't be picked on them.
- `built_at` is the sim time minus the saved age. A building's saved condition becomes `repaired_at` and disaster
  `damage`, so `SchoolSim.condition()` gives it back (conditions above 1.0 in three retail schools count as 1.0). A
  decoration's condition goes to `GroundsKeeping`, also for those that never wear: the retail schools store many
  fences and walls at 0, and the original loads them so (docs/star_rating.md).

**Ground.** `[PATH_DATA]` tiles 0-15 are path tiles of that style with their condition (v1 data has none: 1.0), also in
`GroundsKeeping`'s path conditions. Tile 16 is grass and 17-23 show as flowers (we paint one flower swatch; only 16 occurs
in the retail schools). Path tiles under an object are dropped (the original lays path under every building; ours keep
buildings off paths). Lawns stay under trees. Tiles on cells the map blocks are dropped.

**People.** Each gets our own id (1, 2, ... staff first) and stands where the save had them, idle. The crowd then sends
them on as after any load.
- Students: the type from the tag before the record (1 MaleNormal, 2 FemaleNormal, 4 MaleNerd, 5 Jock1,
  6 Cheerleader1, 7 Rocker1, 8 Snob1, 9 Bully1), the name, the six traits, obedience, academics, athletics and
  happiness, hunger, bladder and illness.
- Staff: the type from the role (11 Principal, 12 Teacher, 13 Coach, 14 Janitor, 15 Food, 16 Maintainance,
  17 Landscaper). The saved type's trailing number picks among several (`Teacher3`, `Lunch Lady2`). Also the name,
  skill, fun, strictness and salary (rounded). The principal is on the staff list like the others.
- What a freshly hired or enrolled person has (a new `Person`): appearance 0, no errand, no remarks or remark history,
  comment timers 10 s, remark cooldown 30 s, no janitor path record. Detention counts, emoticons, what someone was
  doing and where they were walking are not carried over.

**Not carried over:** the save's object ids (ours are renumbered), the challenge objective path (`challenge_ini`, kept in
the lists for the challenge work), ledger history, event, health, offer, banner and newspaper state, and the dice.
These are a fresh level's.
