# ST-Neo M5.5: Interiors and events

## Context
M5 is done and pushed: a school runs whole days in the world view, its stats and money following the
original's saves. M5.5 on the roadmap: the 3D interiors of buildings with students in them, rides, and
disasters and events. **Done when:** every building with an interior opens it, and each disaster or
event plays out and affects the school the way it does in the original.

M5's roadmap entry also deferred to M5.5 the jobs of janitors, landscapers, nurses and food staff
(trash, plants, injuries, cafeterias). Those come in here too.

What we have (surveyed):
- **Interiors:** 47 imported `*_interior.glb` with lightmaps (the importer already applies `_ltmap.mob`)
  and 482 action points (seats, teacher spots, gym spots, cafeteria workers, ride seats). None has a
  camera node, so the interior camera has to come from the original and the gameplay videos
  (B 2:20 math class and 3:00 gym; A 0:20:30–1:26:00 a dozen more).
- **Rides and entertainment:** Arcade, RollerCoaster, HalfPipe (two sizes), Minigolf, Gocart, each with
  an interior or track model, `EntertainmentBonus` and HAVE_FUN points. M5 never measured their
  happiness effect.
- **Disasters:** the original's staff menu has **Create Havoc** with Tornado, Earthquake and Hurricane;
  `simulation.ini [DISASTERS]` gives TornadoDamage 3.7, HurricaneDamage 0.022, EarthquakeDamage 0.022
  and CharacterPathDamage 0.002. Models: `OBJECTS/TORNADO`, `HURRICANE`, `EARTHQUAKE`, `WIND`,
  `WRENCH`. Particles: building fire and smoke, earthquake dust, hurricane rain, flu, injured,
  JanitorDust, froth, chemical spray.
- **Random events** (not player-triggered): fire, flu, food poisoning and injuries; challenge INIs carry
  `DisasterScalar`, `HealthScalar` and `HealthSpreadScalar`.
- **Oracle:** working again after the Wine 11.22 update (direct launch now; the virtual desktop no
  longer starts). A tornado was created and is being recorded at the time of writing.

## Phases

**A. Oracle measurements (me, start now, alongside B–C)**
Saves before and after each event, condition read from `[STRUCTURE_ENTRY]` +0x59, stats from
`[STUDENT_ENTRY]`, plus screenshots of each step:
- Tornado, earthquake, hurricane: path and duration, damage per building, effects on students,
  whether staff respond (maintenance repairs, fire).
- Fire, flu, food poisoning, injuries: how they start (random rate, or triggered by low condition,
  filthiness, clutz trait), what they cost, what nurses, janitors and food staff do about them.
- Trash and janitors, plants and landscapers (CharacterPathDamage 0.002).
- Entertainment buildings: happiness per day with an arcade, against the M5 baseline.
- M5's unexplained 12-point happiness drops: test the detention hypothesis (`SendToDetentionChance`
  30, the GET_WHIPPED point, detention buildings).
- Random frequencies need long unattended runs. I'll state a tolerance up front, not chase exact rates.
Results go into `docs/plans/m55-interiors-events.md` as numbers a test can replay.

**B. Interior view (→ Neon, two tickets, each committing as it goes)**
1. **The view:** clicking a building with an interior opens it in a camera framed to the room, matched
   to the videos (fixed or orbiting, to be found out first). Back to the map with Escape or a button.
   All 47 interiors load with their lightmaps.
2. **People inside:** the building's current occupants (`SchoolSim.classroom_of`, seat order) sit at
   its action points and play the points' clips (learn, teach, gym, eat, ride). Rides animate their
   cars or tracks if the meshes carry clips.
Tests: every interior opens without errors (data test), with occupants at points in one classroom
and one gym; screenshots next to the videos' frames.

**C. Data plumbing (→ DS)**
- `SimRules`: the `[DISASTERS]` fields and the `[OTHER]` SendToDetentionChance.
- A challenge-modifier struct read from `Data/CHALLENGES/*.ini` (`DisasterModifiers`,
  `HealthModifiers`, `ChallengeSpawnModifiers`), defaulting to 1.0 for Instant Action. The full
  challenge mode stays M7.
- Load the `OBJECTS` models (tornado, hurricane, earthquake, wind, wrench, bus) through the importer.

**D. Events in the sim (me, with A's numbers)**
- `game/people/events.gd`: disasters on demand (a Create Havoc menu, like the original's) and random
  events at measured rates; damage to building condition, effects on students, fire spreading or not,
  repairs by maintenance.
- Staff jobs: janitors clean trash and dirty buildings, landscapers keep grass and paths, nurses treat
  injured and sick students, food staff run cafeterias.
- Entertainment buildings' happiness effect.
- Headless tests replaying the oracle's recorded events within stated tolerances.

**E. Events on screen (→ Neon, after D)**
The tornado, hurricane and earthquake moving across the map with their models and particles; burning
and smoking buildings; the wrench over damaged buildings; flu and injury particles over students; the
ticker messages ("TORNADO!!!").

**F. Close-out (me):** docs, ROADMAP tick, push, notification.

## Out of scope
- The original's panel layouts (M6); challenges and win/lose conditions (M7); music and sound (M8).

## Delegation
- Neon gets whole sub-problems, split into smaller tickets than in M5 (its last run hit its quota after
  31 minutes). Each ticket writes findings into the worktree and commits step by step.
- DS gets module tickets with tests. Every agy run uses `--remote-control`. I review each diff, run the
  tests myself and merge.
- Notifications: for decisions that are yours, and when M5.5 is done.

## Verification
- All tests pass with and without data; `git ls-files` has no game data.
- Every interior opens; occupants sit and animate at their points.
- Each disaster and event, replayed headless, matches the original's recorded damage and stat changes
  within the stated tolerance, and plays out on screen.

## Risk and ETA
- **Main unknowns:** what starts random events and how often (long oracle runs), and how the interior
  camera behaves.
- **ETA:** 10–14 hours of work, with Neon and DS running alongside me. Interiors (B) should be visible
  within 2–3 hours; the oracle measurements set the pace for D.
- The plan will be committed as `docs/plans/m55-interiors-events.md`.

## Oracle findings

- **Interiors in the original:** selecting a building opens its info panel, and the report card's
  corner (bottom right, about 180×145) becomes a live 3D view of its interior. A button in that view's
  corner opens it full screen (the whole 800×600), Escape returns. The camera is fixed (no orbit or
  zoom); a camera button at the bottom left cycles fixed viewpoints: for Portable Math a raised corner
  facing the blackboard, one behind the teacher's desk facing the class, one from the far side, and back.
  The teacher walks about; students come in at class time and sit at the tables. Buildings without an
  interior (Port-O-Potty) show a "NO PEEKING" card instead. No interior `.nodes.json` holds a camera:
  the viewpoints are either camera nodes the importer skips in the `.mesh`, or placed by code.
- **Create Havoc** (staff menu, last entry): Create Tornado, Create Earthquake, Create Hurricane. The
  camera jumps to the disaster and stays there; the ticker reads "TORNADO!!!". A tornado spawned
  beyond the fields and was gone within 30 s without touching the lot. An earthquake on a worn
  classroom (condition 0.44) was followed by "Fire!!", and by the next day's save the classroom was gone.
- **Earthquake** (supervised: Portable Math, a Fun 3 / Strictness 10 teacher, 10 students): the
  classroom went from 0.894 to 0.405 in the day, 0.44 beyond normal wear, which is EarthquakeDamage
  0.022 for 20 seconds if the value is per second. The ground darkens with dust and cracks and the view
  shakes; morale fell from 93 to 80 while it lasted. Students' happiness fell 19.9 on the day against
  3.5 on the next quiet day: about −16 each from the quake.
- **Hurricane** (same school, the classroom at the 0.33 wear floor): rain over the whole screen and a
  cloud model over the lot; morale fell from 55 to 30. The classroom went to condition 0.000 and stayed
  standing at 0 (disaster damage goes past the wear floor); students fell from 8 to 3.
- **Repair marker:** a red, spinning wrench in a circle (`OBJECTS/WRENCH`) floats over a building at
  the 0.33 wear floor.
- **Strict teachers cost happiness:** the quiet day with a Fun 3 / Strictness 10 teacher lost 3.5
  happiness where the M5 model predicts +4, and the ticker said "Your teachers are too strict". M5 runs
  had strictness 4–8. Not modelled yet.
- **Random happiness drops** appear again: the second quiet day lost 12.9 on average with a wide spread
  (sd 8.3), as in M5's runs. Still unexplained.
- **Fire** (random): in a fresh school (Portable Math, Arcade, a Fun 7 / Strictness 3 / Skill 8 teacher),
  with no disaster triggered, the classroom went from 0.544 to 0.000 between Days 10 and 11 and was gone
  from the next day's save; the arcade beside it was untouched, and the camera had jumped to the map's
  edge as it does for events. After the earlier earthquake, a "Fire!!" ticker preceded the same thing
  (condition 0.40, then gone). So a fire takes one building to 0 and it burns down by the next day.
  Rate: one fire in about 20 building-days here; none in about 110 building-days across the M5 runs.
  The trigger (condition, chance, the arcade) is not known.
- **Arcade:** happiness rose less than the M5 model predicts for a Fun 7 teacher (+9.4, +0.9, +4.6 on
  the first days against +16), so this run can't isolate the arcade's effect; the Fun term may be
  weaker at high Fun. Needs a controlled run.
- **Tornado** (three more, with six Port-O-Potties spread over the lot): each spawned around the lot's
  edge (beside the road by the school, by the barn, over the fields), was gone within about 16 s and hit
  nothing; morale dipped 1–5 points. A direct hit was never seen, so its damage (TornadoDamage 3.7) is
  unmeasured.
- **Long run** (subagent, Days 14–117: two Portable Maths, Classic Cafe, Generic Gym, Small Nurses
  Office, Small Janitors Office, candy and soda machines, Portable Detention; two teachers, a cook, a
  coach, a janitor; no maintenance):
  - **Fires come mostly from worn-out buildings.** Every one of the 16 buildings lost had sat at the
    0.33 floor, then read 0.0 after a "Fire!!" and was gone 1–3 days later. About 4% of floor
    building-days caught fire; none in 146 building-days above it (two fires above the floor in earlier
    runs, ~300 building-days). Modelled as 0.007 a day, six times that at the floor.
  - **Unlocks:** the Classic Cafe is locked until candy machines A and B, soda machines A and B and a
    Portable Detention are built; the ticker announces each unlock ("Unlocked New Building: …"). (M7.)
  - **The Nurses Office needs no staff** ("No Staff Required"); capacity 7.
  - **Detention:** after one was built, many students' obedience jumped to about 100 in a single day.
  - **Food poisoning:** "Food poisoning in the cafeteria!" on Days 28–30; no visible change in the
    four stats, so the illness lives elsewhere in the save.
  - **Leaving reasons** on the ticker: Unhappy, Low academics, Low athletics, No bathroom, Expelled.
  - **Advice messages:** good/boring/stupid/too-strict teachers, a new teacher is required, not enough
    entertainment or bathrooms, needs a landscaper, needs maintenance; "A new newspaper has been
    released" every 3 days; "Science Fair Available", "School Dance Available".
  - Salaries are charged daily (−$3.9k a day with five staff and no students).
- **Bankruptcy, end to end** (for M7): with money below 0 at a day end, a "Bankruptcy Notice" dialog
  pauses the game: "BANKRUPT! 3 days left…" with QUIT and CONTINUE. It returns at each day end
  (2 days, 1 day left) while money stays negative; on the fourth it reads "BANKRUPT! Sorry, you
  failed. Sorry, you lost the game. Press Quit to return to the main menu and play again", with QUIT
  only. Recovering above 0 within the 3 days was not tried.
- **Illness** (each student's illness code from the save, [STUDENT_ENTRY] name end + 0x33: 1 injured,
  2 flu, 3 lice, 4 food poisoning; tallied over every series of daily saves):
  - Lice: 2 onsets in ~530 healthy student-days with nobody infested; 5 in 111 with about 2 infested
    (gym run), 4 in 90 (arcade run). Flu: 11 onsets in 201 healthy student-days with 4–5 sick, and
    the odd case from nowhere. Both spread.
  - Injuries: about 5% a day in the gym run (11 in 201); 3 of 10 students the day after an
    earthquake. Clutz and Athletic barely differ between the injured and the rest.
  - No cure without a nurse's office (1 in ~290 sick student-days); 6 cures in 26 sick student-days
    with a Small Nurses Office (it needs no staff).
  - Sick students leave at 2.5% (injured), 5% (flu) and 3% (lice) a day; their stats mostly just decay.
  - Food poisoning: one outbreak in ~45 cafeteria-days, with the Classic Cafe at condition 0.37–0.42
    and a skill-10 cook: 14 of 27 students at once, and every one of them was gone the next day.
- **Groundskeeping — paths, decorations, janitors and landscapers** (fitted from `events/saves/`
  Days 15–117, `saves/`, `saves2/`, `saves3/`, `saves4/`, `arcade/`, and the 27 retail challenge saves):
  - **Path tile wear (`[PATH_DATA]`):** each step onto a path tile deducts `CharacterPathDamage = 0.002`
    down to `0.0`, driven almost entirely by students (zero-student days average `0.3` steps/day in
    `events/saves`, `0.0` in `saves3`). Before heavily-walked tiles saturate at `0.0`, total campus
    path wear per student per day (100 s) is: `saves` (Days 2–14, 46 tiles) `37.0` steps/student/day
    (median `24.2`); `saves3` (Days 2–12, 50 tiles) `23.8` (median `23.7`); `saves4` (Days 3–12,
    142 tiles) `68.2` (median `68.4`); `arcade` (Days 2–10, 108 tiles) `80.3` (median `82.9`);
    `events/saves` (Days 15–19, pre-janitor) `54.6` (median `55.8`). Fitted rate: **55 steps/student/day**
    (`0.11` total path-condition loss per student per day, `0.55` steps/student/s), spread across active
    tiles (~40–65% of tiles hit per day; fires also scorch nearby perimeter tiles).
  - **Decoration wear (`[DECORATION_ENTRY]`):** decays linearly with age at each INI's `Decay` rate per
    second down to `0.0` (no `0.33` wear floor). Trees (`trees.ini`, bucket 18 `LANDSCAPER_POINT`):
    `0.0007/s` (`0.07/day`; verified in no-landscaper saves `h004.sts` `Tree5f` `age=475.8 s → cond=0.670`
    vs `0.667`, `h007.sts` `Tree5` `age=594.5 s → 0.587` vs `0.584`). Bushes (`bushes.ini`, bucket 18)
    and non-plant decorations (`fountains.ini`, `statues.ini`, `other.ini`, `Fences.ini`, `Signs.ini`,
    bucket 17 `CLEAN_POINT`): `0.001/s` (`0.10/day`; verified on `e007.sts` `Fountain2` `age=12.8 s → 0.989`
    vs `0.987`, reaching `0.0` in `e005.sts`/`h005.sts`).
  - **Janitor restoration (`events/saves/` Days 20–72, one janitor `Mr. Cushman`):** while `JantitorSmall`
    stood (Days 21–60, 40 days), one janitor reset **264 path tiles** back to `1.0` = **6.6 tiles/day**
    mean (11.5 tiles/day across the 23 active days, max 27; `0` on days spent walking between lots).
    After `JantitorSmall` burned on Day 61, the already-hired janitor stayed on staff and reset 4 more
    tiles on Days 67 and 72 (the office slot gates hiring, not working). Challenge saves (`e002`, `e0011`,
    `h003`) confirm janitors also clean bucket-17 (`CLEAN_POINT`) decorations (statues, fountains, trash
    cans, benches/tables, signs, fences). Fitted rate: **1 restoration every 15 s** (~`6.67` tiles or
    decorations/day per janitor).
  - **Landscaper:** no landscaper was ever hired in any autosave run (`events/saves/`, `saves*`, `arcade/`,
    `havoc*`, `tornado/`, `bankrupt/`). Challenge saves (`e002`, `e003`, `e004`, `e007`, `e0011`, `m005`)
    confirm landscapers (`Landscaper1`, needing a `Landscaping` office slot) target bucket-18
    (`LANDSCAPER_POINT`) plants (trees and bushes) and play `Spray_High` to restore condition to `1.0`.
    Modelled on the janitor at **1 plant every 15 s** (~`6.67`/day; shortcut — unmeasured in live runs).
  - **School effects (none measured — cosmetic plus advice messages):**
    - *Student happiness:* in `saves4` (Days 3–39, constant ~22 students, buildings kept at ~`0.97` by
      maintenance, no janitor, `path_mean` falling `0.974 → 0.670` and `0 → 36` tiles at `0.0`),
      `r(path_mean, Δhappiness) = +0.052`, `r(tiles==0, Δhappiness) = -0.098`; median per-student
      `Δhappiness` was `-2.88` early (Days 4–13) vs `-2.98` late (Days 20–39).
    - *Report card Facilities:* unaffected by paths. Verified on `events/full/` screenshots for Days
      19/20 (`83%`), 32 (`55%`), and 58 (`57%`): exact match to `round(100 * sqrt(mean_building_condition))`
      (`83`, `55`, `57`), not including path tiles.
    - *Star rating (`[STAR_RATING]`):* unaffected by paths. Implied star rating from daily income across
      `saves4` Days 4–37 and `saves2` Days 3–41 stays within `±0.004` stars of `SchoolSim.stars_for()`
      with no drift as paths wear (`saves4` early residual `+0.0004`, late `-0.0019`).
    - *Leaving:* no dirty-path leaving reason exists across 163 leavers in `saves4` and `events/saves`.
    - *Advice messages:* `"Your school needs a landscaper."` appeared on Day 32 of `events/saves` when
      worn (`< 0.5`) path tiles jumped `30 → 76` and `== 0.0` tiles jumped `3 → 21` with no landscaper
      hired (zero decorations placed). `Banner_Messages_Text.eng` / `Student_Comments_Text.eng` also hold
      janitor/landscaper reminders (`"These paths are filthy."`, `"You need to hire a janitor to fix your
      decorations."`, `"You need to hire a landscaper to fix your decorations."`).
- **Entertainment** (controlled: the same school and students, Portable Math, Port-O-Potty, a teacher
  Fun 4 / Strictness 5; six days without, then six with an Arcade): happiness went from −0.9 a day
  (Days 3–9) to +4.2 a day (Days 10–15), so the arcade (EntertainmentBonus 0.5) adds about +5 a day.
  The Port-O-Potty's EntertainmentBonus of 4.0 added nothing, so only Entertainment buildings count.
  Modelled as 0.33 × the summed bonus per second of break, for every student.
- **Teacher influence on happiness, refitted** (Neon's fit over every daily-save series: 218 clean
  student-days in a full classroom, six teachers with Fun 0–6 and Strictness 2–10):
  - Gross happiness a day = +0.27 + 0.75 × fun + 2.86 × the classroom's condition (R² 0.90, RMSE 0.44);
    strictness adds nothing (±0.02 a point, no threshold from 5 to 8 helps). The M5 constant
    (0.043/s per fun point) fitted its one Fun 1 run but overstated a Fun 4 teacher fourfold.
  - The "strict teacher costs happiness" day above was a random bad day: 12% of student-days lose a
    flat ~10 happiness (9.9–11.5), unrelated to traits, stats, needs or the teacher. Modelled as a
    daily 12% roll; the cause is unknown.
  - Obedience gains 0.023/s per strictness point (the INI's 0.025) plus a term in the classroom's
    condition.
- **Teacher messages are student comments** ("You have good teachers.", "Your teachers are too strict.",
  "You have boring teachers.", "You have stupid teachers." are the `GeneralStudentComments` entries of the
  text tables): shown in the ticker, not advice rules with clean thresholds. One run's timeline cannot pin
  when they are chosen. Deferred to M6 (text, banners and hints) with "A new teacher is required.",
  which matched "fewer teachers than working classrooms" on all 103 days.
- **School events** (subagent run, Days 22–113, paired saves around each purchase): coupons in the
  newspaper (button left of the day counter; four slots). Offers are checked each day start and after a
  hire; an event already listed isn't re-offered, a new one takes the first free slot, and an unbought
  coupon stays.
  - Staff Meeting: offered with 10+ non-teaching staff (the principal counts), 10 days after the last
    one; costs $1,000 × those staff. Raises *every* staff member's skill by 1 (cap 10, salary
    unchanged), the principal and teachers included, though its text names support staff only.
  - Teacher Conference: 10+ teachers and coaches, 10-day cooldown; $1,000 × teachers and coaches;
    teachers and coaches +1 skill.
  - Both rates rise ×1.3 (truncated) with each purchase: $10,000, then $13,000 for the same staff.
    The original keeps that in memory only, so it resets on loading a game.
  - Pep Rally, Science Fair, School Dance: +10 happiness, academics or athletics to every student
    (medians +9.7 to +10.0), at once; $120 × students at the moment of buying. Offered when the
    stat's sum over students divided by the number of *staff* is below 25 (offered at 9.5–21.5, not at
    26.5–44), 7 days after the last.
