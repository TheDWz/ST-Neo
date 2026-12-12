# Challenges: how the original runs them

Measured in December 2026 against the original running locally as a reference. Sources: a read of
the program's challenge code, the retail challenge files, and two challenge games played under Wine
(Cheapskate Challenge, run into bankruptcy; Get Rich Quick!!, run past its time limit). This file
describes behaviour only. Names and descriptions come from the player's import
(`ui/challenge_title_text.json`, `ui/challenge_description_text.json`); the result messages come from
`ui/random_dialog_pupup_text.json`.

A day is `LengthOfDay` = 100 game-seconds (`simulation.ini`). The fastest speed lamp (labelled 4x) runs
at about 8x, so a day lasts about 12.5 real seconds.

## Data

- `Data/CHALLENGES/challenges.ini` lists sections `[CHALLENGE00]` … `[CHALLENGE23]`. Each has
  `ObjectiveFile` and `GameFile`, the starting school (`.sts`). The challenge screen lists them in file
  order. Each goes in the tab named by its objective file's `[Objectives] Difficulty`: 0 is Beginner
  (1-8), 1 is Intermediate (9-16), 2 is Advanced (17-24).
- Objective file keys:
  - `[Friendly]`: `Name` (default "nameless objectives"), `Description` (default "failed to load
    objectives"; the retail files hold a lookup key such as `e001`), `StartingCash` (default 0).
  - `[Objectives]`: `ObjectiveCount`, `ObjectiveTimeLimit` (days; default 100000), `Difficulty`.
  - `[ObjectiveN]`, for N = 1 … `ObjectiveCount`: `type`, `value`, `howMany` (default 1), `sustain`
    (default 0; any non-zero value means on).
  - `[ChallengeSpawnModifiers]`: `Knowledge`, `Fitness`, `Obedience`, `Happiness`.
  - `[HealthModifiers]`: `HealthScalar`, `HealthSpreadScalar`.
  - `[DisasterModifiers]`: `DisasterScalar`.
  - All modifiers default to 1.0.
- Only `ObjectiveCount` sections are read. An extra `[ObjectiveN]` beyond the count is ignored.
- Unused files in the folder: `easy/009.ini`, `easy/0010.ini`, `easy/011.ini`, `win.ini`, `lose.ini`,
  `games/e009.sts`, `e0010.sts`, `e0011.sts`. No challenge points to them.

## Objective types

The type string is matched exactly and is case-sensitive. Every objective is evaluated as "measured value
≥ target". The comparison is on the unrounded number, except for condition, which is truncated first.

| `type` | Measured value | Target | Notes |
|---|---|---|---|
| `enrollment` | Number of enrolled students (the HUD "N Students"). | `value` | |
| `rating` | The star rating as a raw float: the number the star tooltip shows, but not capped at 5.00. | `value` | No rounding. 1.99 does not meet 2. |
| `cash` | Money, in whole dollars. | `value` | Negative money never meets it. |
| `academic` | 100 × √(mean student academics / 100). | `value` | The report card's Academics formula. The card shows it truncated, so an integer target is met exactly when the card shows ≥ target. False when there are no students. |
| `athletic` | The same, from athletics (the card's Athletics). | `value` | As above. |
| `happiness` | The same, from happiness (the card's Morale). | `value` | As above. |
| `obedience` | The same, from obedience (the card's Discipline). | `value` | As above. |
| `condition` | The card's Facilities value: truncate(100 × √(mean condition)). The mean runs over every placed building plus every decoration that wears; see "Condition" below. | `value` | Compared after truncation. |
| `teacherCount` | Hired teachers plus hired coaches. Other staff don't count. | `value` | |
| `build` | Placed buildings of the named type, plus placed buildings of a larger size in the same family; see "Build counting" below. `value` is the building's `UniqueName`. | `howMany` | An unknown name never counts as met. |
| `buildDecorations` | Placed objects of class CSchoolDecorationObject. Objects still being placed (the ghost) don't count. | `howMany` | `value` is ignored. Not used by any listed challenge; only the unused easy/0010.ini has it. Which menu items have this class (trees? fences?) is not established. |
| `health` | Average student health × 100. | `value` | Not used by any retail challenge. |
| `allBuildings` | Met when every building type has at least one placed instance of its own exact type. | none | Not used by any retail challenge. |
| `event` | Met when any of the school's 4 event slots holds the number `value`. | `value` | Not used by any retail challenge. |
| anything else | Always met, from the first tick. | | See "Aliases" below. |

### Condition

Each building and each decoration has a condition from 0 to 1. The value is the square root of the mean over
all of them, times 100, truncated. Two groups are pooled before taking the root:

- every placed building;
- every placed decoration whose definition has a flag set (byte `+0xe0`). It is inferred, not proven,
  that this flag means "this kind wears".

banners.md lists which kinds wear: statues and trees do, fences and fountains don't. A wearing
decoration's condition is clamped to at most 1.0 before it is added.

The HUD's Facilities row uses this same value. If the remake's `facilities()` averages buildings only, it
does not match the original. The original also truncates where the remake rounds. The same applies to the
other four rows: the HUD shows them truncated, not rounded.

### Build counting

Building types fall into families: types that share both `Type` and `CategoryIconName`. Examples:

- Biology small, medium and large;
- the three Tennis courts;
- CandyMachineA and CandyMachineB (both Food_Candy).

Each type also has a size rank from `ClassificationIconName`: portable < standard < deluxe.

When a building is placed, every type in its family whose rank is less than or equal to the new building's
rank gets +1 on its "built" count. Selling or destroying the building takes the +1 back off.

So:

- `build TennisCourtLarge ×3` needs three large courts. A small court doesn't help.
- `build MaintenanceSmall ×1` is met by a small or a medium Maintenance building.
- A family's members of equal rank count each other. Placing CandyMachineA also counts as a CandyMachineB.

The same counter drives building unlocks (unlocks.md).

## Sustain, ticking off, and the win

Each objective has a state: **unmet**, **met** or **lapsed**. All start unmet. The check runs on **every
simulation tick**, not at day change. On each tick, objectives are visited in order:

| Objective state | What happens |
|---|---|
| unmet or lapsed | Test it. If it passes, it becomes met. If it fails, it stays as it was and the challenge is not won this tick. |
| met, `sustain=0` | Not tested again. Once reached, it stays met for the rest of the game, even if the value falls back. |
| met, `sustain=1` | Test it again. If it fails, it becomes lapsed. That tick still counts it as met (a one-tick grace). From the next tick it counts as unmet until it passes again. |

- **Win:** on a tick where every objective is met, the challenge is passed.
  - `sustain=0` objectives can be ticked off at different times.
  - `sustain=1` objectives must all hold at the same moment as the rest.
  - There is no "hold for N days" rule.
- **Lose:** checked only if the tick did not win. The challenge fails when the sim clock > `ObjectiveTimeLimit` × 100 game-seconds (strictly greater). The displayed elapsed time runs one day ahead of this clock; see "Time limit" below.
- Win and fail are final. After either, objectives are never checked again: no late win after a fail, and
  no un-win.

### Aliases and oddities in the retail files

- **`academics` / `athletics`** (Spread Thin, medium/002): these strings are not types. They fall into the
  "anything else" row and count as met from the first tick. Spread Thin is therefore passed by happiness
  ≥ 80 alone, within 21 days. The description promises 80% academics and athletics, but they are not
  checked.
- **hard/005 (Fault Line)**: `ObjectiveCount=1`, so only Objective1 (enrollment ≥ 60) is read. The
  `rating 2` in `[Objective2]` is ignored, although the description asks for both.
- easy/001 `rating value=1.0` is met by any star rating ≥ 1.0.
- The game shows each challenge's Name through the title table, which fixes typos: "Moral Crisses" shows
  as "Moral Crisis".

## Time limit, starting money, and starting the game

Starting a challenge from the Challenge screen loads `GameFile` and then overrides four things:

- **day = 0**, whatever day the `.sts` holds (they range from 0 to 53);
- **sim time = 0**;
- **money = `StartingCash`**, replacing the save's money (Cheapskate: the `.sts` holds $1,341, the game
  shows $1,000);
- the objectives, the modifiers, and the best time for this challenge are loaded, from the
  `ObjectiveFile` in challenges.ini. Any objective path stored inside the `.sts` is ignored. Example:
  e004.sts embeds `easy/007.ini` (Brainiac), yet Cheapskate's own objectives and 14-day limit were loaded.

Loading a saved challenge game from Load Game does **not** reset the day, time or money. The save records
its objective file, and the objectives are reloaded from it. Objective states are not saved, so after a
load every objective starts unmet again.

**The clock waits for the first building.** This is the same rule as in Instant Action. On a challenge
whose school has no buildings, Day 0 lasts until the first building is placed, and the time limit does not
run until then. Get Rich Quick!! sat at "Time Left 21.00" until a Port-O-Potty was placed.

**Elapsed time.** Elapsed = day + (whole seconds into the current day) / 100. At each day change the sim
time is set to (new day − 1) × 100. So Day 1 runs from sim time 0, Day 2 from 100, and so on.

**Fail moment.**

- The sim clock at Day N (N ≥ 1) runs from (N − 1) × 100 to N × 100. The challenge fails on the first tick
  where the clock passes limit × 100. That is the **end of Day `limit`** as the HUD shows it, the moment
  Day limit + 1 would begin.
- The displayed elapsed time (day + fraction) is one day ahead of the clock. So Time Left reaches 0.00 at
  the start of Day `limit`, and then runs negative (to −0.99) through that last day before the fail fires.
- Day 0, before the first building, is free time.
- The retail `.sts` files support this clock. In e001, e003, e004, e006, e0011, h004, h005, h007 and m005,
  (day − 1) × 100 ≤ sim time < day × 100.
- Measured in Get Rich Quick!! (limit 21):
  - Day 19 showed 1.25 left and Day 20 showed 0.04 left.
  - Day 21 began (autosave written). About one day later (≈12.5 s at the top speed) the fail panel opened
    with the HUD still on Day 21 and Your Time 21.00.

**Objectives panel during a challenge.** This is the View Objectives (O) panel, ObjectivesA art. It holds:

- the description;
- three fields:
  - **Time Limit**: the limit in whole days.
  - **Time Left**: limit − elapsed, with two decimals. It can go negative on the last day before the fail
    fires.
  - **Best Time**: the stored best for this challenge, two decimals; blank if none.

The panel does not pause the game; the clock keeps running while it is open.

## Day 0

Day 0 ends when the **first school bus reaches the school**, and the bus is sent when the first **building** is
placed (a decoration, path tiles or hiring don't send it). The trip takes a per-map time: 11 game-seconds on
Farmland, 21 on Beach and City, whenever the building is placed. Day 1 is then a full 100 game-seconds.
The change from Day 0 to Day 1 is an ordinary day end: salaries and running costs are charged, no income is paid
(there are no students yet), then the students arrive (1, then the rest a moment later). It writes no
autosave and no newspaper. **A challenge school that starts built is different:** its Day 0 -> 1 change moves no
money at all. Cheapskate (22 staff, 11 students, 61 buildings) kept exactly $1,000 into Day 1, then fell to
-$14,739 at Day 1 -> 2, about one day of an 11-student school (ST-Neo's model: -$17,436), so that change enrols no
one either. ST-Neo skips the whole day end there (`BuildSession.quiet_day0_end`). Not measured: why (a fresh school
built during Day 0 is charged), and a building placed during a built school's Day 0 (placing failed in the test). In a challenge, Time Left starts counting at Day 1 (Get Rich Quick!!: 21.00, then
19.99 one second into Day 1). Not tested: a building far from the bus stop, a second building during the trip,
and Time Left during the trip.

## Pass and fail screens

On pass or fail, the game forces the objectives panel open in its result form:

| Result | Art | Fields | Buttons |
|---|---|---|---|
| Pass | "CONGRATULATIONS!! YOU PASSED!" (ObjectivesB) | Best Time, Your Time (elapsed at the win, two decimals) | QUIT, PLAY |
| Fail (time) | "SORRY!! YOU FAILED!" (ObjectivesC) | Best Time, Your Time | QUIT, PLAY |

- The panel opens on its own, and the game stays paused until a button is pressed.
- PLAY closes the panel and play continues. The challenge stays passed or failed, and the school can be
  played as long as you like.
- QUIT leaves to the Challenge screen.
- Opening Objectives again later shows the same result panel.
- The code also stores these texts as the objectives description. They match the two result arts:
  - "Challenge Passed!  Well Done.  Continue playing as long as you like, or exit and try another
    challenge!"
  - "Challenge Failed.  Time has expired.  You may continue playing or exit and try again."

Observed for a time-limit fail:

- The result panel opens by itself and the game is paused while it is up: the day did not advance and no
  autosave was written.
- The ticker shows nothing; the "Challenge Failed…" sentence is never displayed.
- PLAY closes the panel and the clock runs again (Day 21 → Day 23 within 15 s).
- Opening Objectives later shows the FAILED panel again. Its Your Time field is **live** (23.34 on Day 23),
  not the time of the fail. Best Time stays blank.
- QUIT on the panel goes straight to the Challenge screen, with no "are you sure", and the first row
  selected.

## Bankruptcy in a challenge

Bankruptcy works exactly as in Instant Action; the challenge adds nothing to it.

- At each day change while money is negative, the Bankruptcy Notice pauses the game:
  "BANKRUPT! 3 DAYS LEFT....", then 2, then 1, with QUIT and CONTINUE.
- When the count runs out: "BANKRUPT! SORRY, YOU FAILED". The body reads "Sorry, you lost the game.
  Press Quit to return to the main menu and play again!" and only QUIT is offered.
- In a challenge, QUIT goes to the Challenge screen (not the main menu), with the first row selected.
- Observed in Cheapskate: money went from $1,000 to −$14,751 by Day 2. Notices showed on Days 2, 3 and 4,
  and the loss came on Day 5.
- The challenge's own fail state is not set, so the objectives panel never shows "Failed" for a
  bankruptcy. No best time is written.

## Modifiers

All of them apply only in challenges.

| Key | Effect |
|---|---|
| `Knowledge`, `Fitness`, `Obedience`, `Happiness` | Multiply each newly created student's starting academics, athletics, obedience and happiness. The result is capped at 100. Students already in the `.sts` are not changed. |
| `HealthScalar` | Replaces simulation.ini's `HealthScalar` (the chance of falling ill). |
| `HealthSpreadScalar` | Replaces simulation.ini's `HealthSpreadScalar` (the chance of passing illness on). |
| `DisasterScalar` | Divides the random-disaster rate. From Day 7 on, each tick rolls 1 in trunc(3000 × scalar / tick length), about one disaster per 30 × scalar days. Smaller means more disasters: Tornado Season! 0.1 gives about 10× as many, Fault Line 0.2 about 5×, Roller Coaster 0.4 about 2.5×. Cheapskate and What A Mess use 3, so about ⅓ as many. |

## Challenge screen

- Three tabs: 1-8 BEGINNER, 9-16 INTERMEDIATE, 17-24 ADVANCED. There are eight rows per tab. Selecting a
  row shows its description in the green box.
- **Check mark:** a row gets the `check` icon when a best time exists for that challenge. Every challenge
  passed at least once has one.
- **Best time:** when a row has one, the description box adds a blank line and then "Best time:  N.NN".
- **No unlock sequence.** All 24 challenges can be started at any time. The only gate is in the demo
  build: a challenge whose GameFile is missing shows the not-in-demo message.
- START loads the selected challenge. BACK goes to the play-select screen.

### What "best time" measures and where it lives

- The value is the elapsed time at the moment of passing (day + fraction, two decimals). Lower is better.
- On a pass, it is written if no best exists yet, or if **the whole day number** at the pass is less than
  the stored best. The fraction is ignored in the comparison but written to the file.
  - Example: with a best of 5.30, a pass at 5.80 still counts as better (5 < 5.30) and overwrites it with
    a worse time.
- Storage: a Windows INI file, `Data\Challenges\BestTimes.his`, read and written through the profile API.
  - Section: the objective file path as written in challenges.ini, for example
    `[data/challenges/easy/001.ini]`.
  - Key: `Time`. Value: the "%.2f" text.
- The path is relative. Under Wine it resolves to the game's install folder (`Data/CHALLENGES/`). On real
  Windows, a relative profile path may resolve to the Windows directory instead; see "Not yet known".
- The file does not exist until the first pass. The registry holds only the install path
  (`HKCU\Software\CatDaddyGames\SchoolTycoon\InstallDirectory`), so there are no challenge records there.

## Saves and autosave

- Saves go to `<game folder>\data\saved_games\<name>.sts`. Load Game lists `*.sts` from there.
- **Autosave:** at every day change except Day 0 → Day 1, the game writes `data\saved_games\autosave.sts`.
  It is one shared slot for Instant Action and challenges. A challenge autosave records its objective
  file, so loading it resumes the challenge with the day, time and money it had (objective states reset,
  as above).
- Observed: autosave.sts was rewritten at the start of Days 2, 3, 4 and 5 in Cheapskate, and at Day 2 in
  Get Rich Quick!!, not at Day 1.

## Measured

| Run | What happened |
|---|---|
| Cheapskate Challenge (limit 14 days, StartingCash 1000) | Day 0 with $1,000 (the `.sts` holds $1,341, Day 9). Day 1: Time Left 12.72, still $1,000 (re-measured: the Day 0 -> 1 change charged nothing). Debt of −$14,751 on Day 2. Bankruptcy notices on Days 2, 3 and 4, the loss on Day 5. QUIT went to the Challenge screen. Autosave at each day change from Day 2. |
| Get Rich Quick!! (limit 21, cash ≥ $50,000, StartingCash 10000, empty school) | Day 0, Time Left 21.00 until a Port-O-Potty was placed; Day 1 began when the school bus arrived (about 1.4 s at top speed, so it looked immediate; see "Day 0" below). A day took about 12.5 s at the top speed. Day 20 showed 0.04 left. The fail came at the end of Day 21, with Your Time 21.00, and the game paused. PLAY resumed the game; Your Time on reopening was live. QUIT went to the Challenge screen. No `BestTimes.his` was created. |

Shots, in `~/.local/share/st-neo-oracle/shots/`:

- `m7_03_cheapskate_selected.png`, `m7_04_start.png`, `m7_05_obj_day0.png`;
- `m7w_*` (bankruptcy notices; overwritten by the second run);
- `m7_07_bankrupt_failed_challenge.png`, `m7_08_after_quit.png`;
- `m7_10_grq_start.png`, `m7_15_obj_day1.png`, `m7_16_time_expired_failed.png`;
- `m7_17_after_play.png`, `m7_18_reopen_obj.png`, `m7_19_after_panel_quit.png`.

## Not yet known

- Which object kinds are CSchoolDecorationObject, for `buildDecorations` and the condition pool.

- Where a real Windows install puts `BestTimes.his`. It is a relative path given to the profile API; Wine
  resolves it against the working folder.
- A pass was not played live. The pass panel and best-time write are from the code and the panel art.

## How ST-Neo does it (`game/sim/challenge_run.gd`, `challenge_progress.gd`)

- The check runs on every `WorldView.step` that advances game time, after the sim and crowd. Day 0 before the first
  building is free: `clock_time = max(day - 1, 0) * 100 + time of day`, failing when it is strictly greater than
  limit x 100.
- The fail panel's Your Time reads the limit (21.00 for 21 days) until PLAY is pressed, then goes live, as observed.
  The pass panel keeps the time of the win.
- Spawn multipliers act in `SchoolSim._enrol` (day-end intake and Create Student); health and disaster scalars replace
  `SimRules` values. The sim rolls no random disasters yet, so `disaster_scalar` has nothing to scale.
- Unknown: where the Challenge screen draws its check mark (ST-Neo puts it at the right end of the row); which
  decorations the `buildDecorations` goal counts (all of them here); `health` uses the share of students with no
  illness.
- The star rating follows `docs/star_rating.md` (`SchoolSim.star_rating()`). Day-end income follows its "Daily income"
  section. A loaded `.sts` school's fences, walls and signs sit at
  condition 1 (the saves hold 0, which counts negatively in the original), so e002 rates 1.74 here against 1.27 there.
- Day 0 is a timer, `SchoolClock.BUS_SECONDS` per map (no bus is drawn yet), started by the first building only;
  `WorldView` sets it from the level's name. Elapsed time is still `day + seconds / 100`, so Time Left reads the limit
  on Day 0 and 19.99 (limit 21) one second into Day 1; during the trip it ticks down a little, which is untested in the
  original. A loaded school that already has buildings runs its Day 0 for the same trip.
