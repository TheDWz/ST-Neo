# ST-Neo M5: People

## Context
M4 is done and pushed: you can lay out a school, and the money matches the original. Neon has just
decoded character skeletons, skinning, animation tracks and clips (`tools/mesh2obj.py`,
`tools/skel_preview.py`, `docs/formats.md`); a walk cycle renders correctly.

The roadmap's M5: students and staff, spawning, the class/break day cycle, needs, stats and traits,
pathfinding, thoughts and emotes. Behaviour the INIs don't cover is measured in the original, written up,
then implemented.
**Done when:** a school runs a full day and students' stats move the way they do in the original.

What the data already gives us (surveyed):
- **`simulation.ini`:** BASE_TICK_VARS (knowledge, fitness, obedience and happiness gain and decay per
  tick; eat and wee needs), TEACHER_INFLUENCE (gain per teacher skill point), SPAWN_VARS MinPopulation 12,
  COST_VARS (teacher salary 20 + 70 per skill point), STAR_RATING (score weights and limits, 5–25 points
  per star), `SendToDetentionChance`.
- **People INIs** (already imported to JSON): `students.ini` (9 types: mesh, gender, walk and run
  speed), `studenttraits.ini` (per-type ranges for IQ, Athletic, Friendly, Cute, Clutz, Rowdy),
  `staff.ini` (principal, teachers, maintenance, food, coaches: strictness, skill, fun, salary, range).
- **Action points:** 60 INIs in `Buildings/ACTIONPOINTS` with 18 point types (learn, teach, eat, buy food,
  socialize, wee, fix, have fun, clean…) and animation lists. Buildings place them as `point` nodes in
  their `.nodes.json` (`actionpoint\ninifile=…\nuseposition=…`). Exteriors carry `gridentrance`;
  classroom seats and teacher spots are in the interiors.
- **Character models:** imported as static `.glb` today. The skeleton data is decoded in Python only.
- **`Path.dat`:** 11.5 MB per map, not decoded. A grid search on our own lot grid covers the lot.

## Phases

**A. Oracle survey (me, starts now, runs alongside B–D)**
Under Wine, in Instant Action on Farmland:
- How students arrive: is enrolment driven by classrooms, teachers, stars or MinPopulation? Where do they
  spawn and leave? The cost of hiring.
- What a day looks like: the class/break order, where students go (inside buildings, food, restrooms),
  and how staff behave.
- Record the report card (academics, athletics, discipline, morale, facilities) and money each day for
  a fixed, scripted setup: one classroom, one teacher, one food building, one restroom.
Results go into `docs/plans/m5-people.md` as numbers a headless test can replay, the same as M4.

**B. Animated characters in the importer (→ Neon)**
- Port the skeleton, skin and clip decoding from `tools/mesh2obj.py` into `game/importer/mesh_decoder.gd`.
- `mesh_builder.gd` emits a `Skeleton3D`, a skinned mesh and an `AnimationPlayer` with the named clips,
  so the `.glb` carries them. Bump `IMPORTER_VERSION` to 7.
- Trees and props get their clip poses too, closing an M3 gap (trees show their rest pose).
- Viewer: a clip picker that plays a selected clip.
- Tests: synthetic fixtures for the decoder, plus a data test that checks the walk clip's foot heights
  alternate over the cycle.

**C. People and rules data (→ DS)**
- `game/people/people_catalog.gd`: student types with trait ranges, and staff types, following the
  `BuildingCatalog` pattern.
- `game/people/action_point_def.gd`: the action point INIs (type, animations, decay), and a lookup from a
  building's `.nodes.json` points to their defs.
- `SimRules`: add the BASE_TICK_VARS, TEACHER_INFLUENCE, SPAWN_VARS, COST_VARS and STAR_RATING fields.
- Tests: fixtures plus data.

**D. Navigation (→ DS, after C)**
- `game/people/nav_grid.gd`: `AStarGrid2D` over `LotGrid`. Building cells are blocked except their
  `gridentrance` cell. Path cells cost less, so people prefer paths. Paths run to the gate.
  A building's white walkway (the apron: footprint outside its "unwalkable" body) is walkable and costs as much as a
  path (`BuildSession.walkable` / `is_walkway`); only the body is solid. 1.0.1: a door behind the walkway was once
  sealed in, `route()` came back empty and the crowd's straight-line fallback walked through buildings.
  Also 1.0.1: a building holds only its body (`BuildSession.held_cells`); its walkway is open ground, so decorations
  stand on it (people walk round them) and two buildings' walkways may share cells, as in the original. A body may not
  go on any walkway. Saves that held the walkway let it go on load.
- Rebuild when the lot changes (BuildSession's `placed`/`removed` signals and painting).
- Tests: routes around a building, prefer a path, reach an entrance.
- shortcut: off-lot walking uses a straight line from the gate; decode `Path.dat` only if the oracle shows
  people using the area outside the lot.

**E. Simulation core (me, the critical path; needs A's numbers)**
- `game/people/person.gd` (data, no nodes): type, traits, stats (academics, athletics, obedience,
  happiness), needs (hunger, bladder), current goal, path.
- `game/people/school_sim.gd`: driven by `SchoolClock`.
  - Enrolment and arrival per A.
  - Schedule: class → go to a classroom's entrance and enter (people vanish inside, since interiors are
    M5.5); break → choose an action point by need (food, restroom, fun, socialize), walk, use, return.
  - Stat ticks from BASE_TICK_VARS, teacher influence while in class, decay otherwise.
  - Star rating and report card from STAR_RATING.
  - Ledger: daily income with students, teacher salaries.
- Hiring: `hire(staff_type)`, `fire(id)`.
- Headless test `test_school_day_oracle.gd`: replays A's scripted setup and matches the original's
  report card and money within a stated tolerance.

**F. People on screen and the panels (→ Neon, once B and E land)**
- Agents rendered with their animated `.glb`s, walking along nav paths (Walk/Idle and action-point clips).
- Panels: hire staff, report card, student count in the HUD. Functional layouts; the originals are M6.
- Thoughts and emotes: a simple bubble icon from the decoded UI art when a need is high.
- A screenshot of a running school, plus a data test that one sim day runs with people visible.

**G. Close-out (me):** docs, ROADMAP tick, push, notification.

## Out of scope
- Interiors and what happens inside them (M5.5): people vanish into buildings.
- Disasters and events (M5.5), challenges (M7), the original's panel layouts (M6), music (M8).
- Sound triggers (`.sndt`) unless they come for free with the clips.

## Delegation and order
- A, B and C start together. D follows C.
- E starts with C's data and A's first numbers. F follows B and E.
- Neon gets whole sub-problems (as with the skeleton work). DS gets module-sized tickets with tests.
- Every agy run uses `--remote-control`. I review each diff, run the tests myself, and merge.
- Notifications: for decisions that are yours, and when M5 is done.

## Verification
- All tests pass with and without data.
- `test_school_day_oracle.gd` reproduces the original's report card and money for the scripted setup.
- In the world view: build a classroom, a food place and a restroom; hire a teacher. Students arrive,
  walk animated along paths, go to class, use the food place and restroom at break, and the report
  card moves.
- `git ls-files`: no game data.

## Risk and ETA
- **The main unknowns:** enrolment rules and the exact stat formulas. Both come from the oracle, by
  measuring rather than reading code, so expect tolerances rather than exact matches where the
  original is random (trait rolls, choices).
- **Oracle cost:** each measured day is 100 s of real time per run. Scripted setups keep it repeatable.
- **ETA:** 10–16 hours.
- The plan is also committed as `docs/plans/m5-people.md`.

## Oracle findings (Instant Action, Farmland)

- **Hiring:** eight staff types in the Hire Staff menu. Each candidate has rolled Fun, Strictness and Skill
  (not the `staff.ini` values) and a salary that roughly follows their sum: five teachers gave
  (2,9,9) $1,000, (2,4,4) $403, (6,10,5) $1,283, (8,7,3) $798, (8,7,7) $1,353. No exact formula fits, so
  there is probably a random part; ≈ $76 × (fun + strictness + skill) − $419 is the least-squares fit.
  Hiring costs nothing up front: the hire is dropped on the lot like a building.
- **Salaries are daily:** each day end charges every staff member's salary with the operating costs
  (Day 59: −$403 teacher − $30 portable classroom = −$433).
- **Enrolment:** with a classroom and a teacher, students arrive at the start of the next day, within a
  few seconds, up to the classrooms' total capacity. A classroom's capacity is its interior's student
  seats (Portable Math: 10 `LearnSitting` points, capacity 10). Nothing enrols without a classroom and a
  teacher, whatever the money or day.
- **Income:** `BaseDailyIncome` ($2,000) + students × `DailyIncomePerStudent` ($250) × star rating, paid at
  day end; nothing at all on days with no students. (An earlier reading, students × $250 × (stars + 1),
  agreed only at 10 students: with 2 students the original paid $2,161, with 22 $4,639–4,792.)
- **Star rating** (Neon, from 90 paying days in four runs; each day's rating is
  (income − $2,000) / ($250 × students)): four parts, each from `[STAR_RATING]` as scaler × value capped
  at its limit (limit 0: none):
  teachers = TeacherStatsScaler × the mean of strictness + fun + skill over teachers, coaches and the
  principal (cap 6); count = NumStudentScaler × students; students = StudentStatsScaler × the
  StudentAcademics/Athletics/Obedience/Happiness-weighted average stats as fractions (cap 12);
  buildings = BuildingStatsScaler × the summed StarRatingBonus (cap 12). Stars =
  (0.24 teachers + 0.50 count + 0.047 students + 0.25 buildings) / PointsForOneStar. The four weights are
  fitted (no INI holds them); every day is within 0.007 stars. A lone Portable Math with 10 students
  sits near 0.42. Open: whether the weights hide a cleaner rule, and how ratings above one star behave
  (no run got there).
- **Saves** (`Data/saved_games/*.sts`): tagged sections (`[BEGIN_SIM_SAVE]`, `[SIM_VARS]`…); money is
  an i32 in `[SIM_VARS]` and the day follows it. Usable for setting up oracle runs; not decoded further.
- **Students' stats** (from the save's `[STUDENT_ENTRY]` records): each student has six trait bytes
  (IQ, Athletic, Friendly, Cute, Clutz, Rowdy, within `studenttraits.ini`'s ranges) and four stats on a
  0–100 scale: obedience, academics, athletics, happiness. They arrive by school bus with stats already
  set from their traits (athletics ≈ 12.4 × Athletic − 21 on arrival).
- **Report card:** each row is about 100 × √(class average / 100) (average 33.6 → 57–58, 73.7 → 85–86).
  Facilities falls about 3 points a day as buildings wear.
- **Daily change** with one skill-10, strictness-2 teacher and no other buildings:
  - academics rises fast enough to reach 100 for everyone by Day 3 (report card 52 → 100);
  - athletics falls a steady 4.5 a day (≈ `BaseAthleticsDegredationFactor` 0.07 × 64);
  - obedience rises 3–5 a day;
  - happiness falls 2–3 a day, with occasional 12-point drops (no food or fun on the lot).
- **Dropping out:** a student leaves when a stat reaches 0. All three who left on Day 7 had athletics 0.0.
- **Fitted per-second model** (second run: 4× speed, a skill-3, strictness-8, fun-1 teacher, 34 days of
  daily saves; first run: skill 10):
  - Every game second, every student loses the `*Degredation*` factors: obedience 0.05,
    academics 0.075, athletics 0.07, happiness 0.05. Measured exactly (−5.00, −7.50, −7.00 a day) on
    days with no teaching.
  - In class with a teacher: academics + (0.40 + `AcademicTickPerSkillPoint` × skill) per second;
    obedience + (≈0.08 + `ObedienceTickPerSkillPoint` × strictness); happiness +
    `HappinessTickPerSkillPoint` × fun. Net academics ≈ +30 a day at skill 3, ≈ +52–56 at skill 10.
  - Athletics loses ≈ 5.4 a day net (a small gain of ≈ 1.6 a day offsets the decay; source unknown).
  - Happiness falls ≈ 2 a day with the teacher and ≈ 18.7 a day without, so unmet needs (no food or
    restroom on the lot) drain ≈ 0.14 per second. Not separated further.
  - Per-student noise of up to ±20 a day (a student who skips class): tests need tolerances.
- **Wear:** a building's resale value falls at its `DecayRate` (Portable Math: $740 on Day 1, $30–40 a
  day) until it reaches a third of new ($240 of $750) on Day 14, then stays there. The save's
  `[STRUCTURE_ENTRY]` stores the condition (f32 at +0x59): exactly 1 − 0.0005 × seconds since built,
  stopping at 0.330; the condition bar
  bottoms out at the same time. From then on the classroom teaches nothing: students only decay, drop out
  within days and are replaced. Measured with no maintenance staff; repairs are untested.
- **Churn from athletics:** with no gym, athletics runs out first, so students start dropping out from
  about Day 6 and new ones arrive the next morning to refill the seats.
- **Days with no students** pay no income but still charge salaries and running costs.
- **A worn-out classroom also stops enrolment:** left running to Day 151, the school had 0 students from
  some point on while salaries kept going, until money went negative.
- **Bankruptcy:** at negative money the game shows "Bankrupt! 3 days left until you lose your school",
  advising to fire staff or sell buildings. What happens after the 3 days is not observed yet (M7).
- **Food and restrooms** (third run: Port-O-Potty, soda machine, a fun-0 teacher): happiness fell about
  2.2 a day against 4.7 without them, and no penalty showed for unmet needs over these days. Modelled as
  hunger and bladder rising at the INI's 0.005/s; at break a student with a need of 0.5 or more visits a
  food or restroom building; each need met adds 2.5 happiness (one errand per daily break). Occasional
  12-point drops appear in every run: some other event, not yet identified.
- **Gym and coach** (fourth run: Portable Math, Generic Gym, a teacher F0/St5/Sk9, a coach F0/St7/Sk4,
  a Small Maintenance office and one maintenance worker). Students swap between classroom and gym:
  full gym days give athletics +30.5, obedience +15.4, academics −2.0, happiness −0.2. With 70 s of
  class that is athletics 0.536/s and obedience 0.291/s gross; less the INI's TEACHER_INFLUENCE parts
  (0.02 × skill, 0.025 × strictness) leaves bases of 0.456 and 0.116. The roster held at 22: the
  classroom's 10 seats plus the gym's 12 jumping-jack spots. Its 8 seated (Sit_Clap) FITNESS spots are
  bleachers and take no student; every gym and field has such seated spots.
  Open question: class-day obedience in this run was 0.135/s gross against 0.211 modelled for
  strictness 5, while runs 2 (strictness 8: 0.267 vs 0.286) and 3 (strictness 4: 0.186 vs 0.186) fit.
  Something in the bigger school (22 students, the gym) dampens obedience; not modelled yet.
- **Maintenance:** workers need office slots (MaxStaff: Small 2, Medium 5); the hire dialog refuses
  without one ("You must build more Maintenance buildings…"), and maintenance candidates have no stats
  (salary $295). One worker kept three buildings between 0.95 and 1.0 condition: about one repair per
  33 s. Janitor and landscaper offices work the same way (the game spells them "Jantitor").
- **Teacher influence:** the INI's AcademicTickPerSkillPoint 0.045 and ObedienceTickPerSkillPoint
  0.025 are exactly the per-point gains measured for teachers.
- **Teachers outdoors** (December 2026, Instant Action, Farmland; and every teacher record in the oracle's and the
  challenges' saves): a teacher never plays its `idle` clip outdoors. That clip is the desk animation (seated, with a
  book; the `.sndt` hangs `put_down`/`pick_up`/`write` on it) and belongs to the room's TEACHER_IDLE point, where a
  teacher spends the break (see [staff_comments.md](../staff_comments.md)). A hired teacher with no free classroom
  walked the lot without stopping; saved teachers outside with no path have `walk` as their clip. ST-Neo keeps
  teachers in their room through the break, lets a roomless teacher keep walking, and uses `walk` wherever a
  teacher stands outdoors.
