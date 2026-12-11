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
