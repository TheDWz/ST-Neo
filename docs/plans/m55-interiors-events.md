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
