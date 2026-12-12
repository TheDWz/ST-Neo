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
