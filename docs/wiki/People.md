# People

Students and staff are both `Person` objects. The simulation decides what each person should be doing. The view layer then walks them there and animates them. Keep this split in mind: `SchoolSim` owns goals and stats, while `Crowd` and `PersonView` only act them out. Stat effects of errands, repairs, detention and treatment land instantly in the sim, whether or not the walking has finished. See [Simulation](Simulation) for the stat model.

## Classes

| Class | File | Role |
|---|---|---|
| `Person` | `game/people/person.gd` | Pure data for one student or staff member |
| `PersonType` | `game/people/person_type.gd` | One section of `people/students.json` or `people/staff.json` |
| `PeopleCatalog` | `game/people/people_catalog.gd` | Loads student types, staff types and trait ranges |
| `NavGrid` | `game/people/nav_grid.gd` | `AStarGrid2D` over the lot grid |
| `ActionPointDef` | `game/people/action_point_def.gd` | One action point definition and its animations |
| `Crowd` | `game/people/crowd.gd` | All on-lot `PersonView`s, routing, errands, queues |
| `PersonView` | `game/people/person_view.gd` | One animated character on the lot |
| `InteriorOccupants` | `game/scenes/interior/interior_occupants.gd` | People inside an opened building interior |
| `SoundTriggers` | `game/people/sound_triggers.gd` | Footstep and action sounds tied to animation time |

## Person

Fields (see `Person.to_dict()`):

- `id`, `type` (`PersonType`), `name`, `is_staff`, `appearance` (portrait index for Create Student only; it does not choose the model).
- Students: `traits` (six ints in `Person.TRAITS` order: iq, athletic, friendly, cute, rowdy, clutz), `obedience`, `academics`, `athletics`, `happiness` (0-100), `hunger`, `bladder` (0-1), `illness` (0-4), `goal_building`, `goal_kind` (`"eat"`, `"wee"` or empty), `remarks`, and the remark timers `staff_wait`/`need_wait`.
- Staff: `fun`, `strictness`, `skill` (0-10), `salary` (per day), `history` (staff remarks), `remark_wait`, `path_sum`/`path_count` (janitor).

## Roles

A staff member's job is `PersonType.role`: its `Type` string, or for a mod's new type the built-in job named by its `Role=` key (`StaffRoles.normalize()`; `lunch`, `cook` and `maintenance` are accepted). Every behaviour check reads `role`, and compares the exact strings below, including the original data's spelling `Maintainance`.

| `Type` | `.sts` role id (`StsReader.STAFF_TYPES`) | Where it works | Needs office slot |
|---|---|---|---|
| `Principal` | 11 | Not counted in the star rating's teacher sum | no |
| `Teacher` | 12 | One per working classroom, in placing order | no |
| `Coach` | 13 | One per working gym/field | no |
| `Janitor` | 14 | Sweeps paths, cleans non-plant decorations | `Jantitor*` building |
| `Food` (lunch) | 15 | Food buildings with an interior | no |
| `Maintainance` | 16 | Repairs the most worn building | `Maintainance*` building |
| `Landscaper` | 17 | Sprays trees and bushes | `Landscaping*` building |

`SchoolSim.OFFICE_OF` maps the three office roles to building `UniqueName` prefixes. `office_slots()` is the sum of `MaxStaff` over those buildings minus the staff already hired. `hire()` fails and posts `SchoolBanners.CANNOT_HIRE` when no slot is free.

The imported hire menu (`game/scenes/world/hire_menu.gd`, `ROLES`) and the modern hire window offer six jobs: Teacher, Coach, Food, Maintainance, Janitor, Landscaper (`StaffRoles.HIREABLE`). A mod's new job (a `Type` not among these, with a hireable `Role`; `StaffRoles.extra_jobs()`) gets its own tab after them in the modern hire window. No HUD button hires a principal or a nurse. A principal arrives with a school converted from `.sts`. `SchoolComments` handles a `Nurse` type if one exists. The fallback `StaffPanel` (`game/scenes/world/staff_panel.gd`) lists every `Type` it finds in `staff.json`.

Student types are matched against `people/studenttraits.json` by their `Type`; a mod adds one with a section in `students.json` and its ranges in `studenttraits.json`. The `.sts` student tags are in `StsReader.STUDENT_TYPES`.

## Rolling candidates and students

- **Hiring:** `SchoolSim.candidates(staff_type, count)` picks a random `PersonType` of that `Type` for each slot and calls `Person.roll_staff()`:
  - Teachers and Coaches roll fun, strictness and skill uniformly from 0-10. Salary is `max(100, round(76 × (fun + strictness + skill) − 419))`, a fitted trend line.
  - Other roles keep the INI's attributes, and salary is the INI `Salary` × a random 1.0-1.5.
  - `StaffPanel` shows 5 candidates (`CANDIDATE_COUNT`) and names them with a title plus a surname from `ui/staff_names_text.json`. A hired candidate is replaced with a fresh roll.
  - `hire()` gives the person an id and emits `hired`. The salary is charged at each day end, not at hiring time.
- **Enrolment:** at each day end, while `students.size() < capacity()` and at least one classroom has a teacher, `_enrol()` adds `Person.roll_student()` with a random student type:
  - Traits are rolled within that type's ranges. Starting stats are fitted linear functions of traits plus noise, and happiness starts at 55.
  - A challenge's `ChallengeModifiers` spawn multipliers then scale the stats.
  - Names come from `ui/student_names_text.json` and are split by gender using fixed counts (`MALE_FIRST_NAMES`, `FEMALE_FIRST_NAMES`, `SURNAMES`).
- **Create Student:** `SchoolSim.create_student(type, name, traits, appearance)` uses the player's chosen traits.

## Where people go (goals)

The sim decides the goal:

- `classroom_of(p)` returns the assigned room. Classrooms fill in placing order: each teacher takes a room, and students take seats in order across classrooms, then coached gyms. Coached gyms only fill once every classroom has its teacher. The student list rotates by the gym seat count each day, so students take turns between class and gym.
- At the start of a break, `_send_on_errands()` sets `goal_building`/`goal_kind` for students with a pressing need. It picks a random restroom or food building; there is no nearest-building choice and no capacity limit.
- `GroundsKeeping` assigns janitor and landscaper jobs: `{kind: "sweep"|"clean"|"spray", cell|building_id, time_left}`.

`Crowd` turns these into walking. It listens to `enrolled`, `left`, `hired`, `fired`, the `job_*` signals and the `BuildSession` placement signals. On each phase change (`_on_phase_changed`), class sends people to their room's door. During a break, people with a goal run their errand and everyone else wanders. `PersonView.State` tracks `IDLE`, `WALKING_TO_CLASS`, `IN_CLASS`, `WANDERING`, `LEAVING`, `WALKING_TO_ERRAND`, `QUEUING_ERRAND`, `USING_ERRAND` and `IN_ERRAND`.

- **Arrival and leaving:** people enter and leave through a gate cell (`LotRoutes.gate_cell`) next to `World.start_point()`.
- **Errand targets:** the targets are action points on the building's exterior mesh: PISS for restrooms; BUY_FOOD or type 19 (vending) for food, then EAT. Each point takes one person and the rest queue behind it, `ErrandTargets.QUEUE_SPACING` apart. Buildings without such points use their door as an entrance target, and the person hides inside for a few seconds. `ErrandTargets` (`people/errand_targets.gd`) holds the targets and their queues; `Crowd` moves the people.
- **Wandering:** picks a reachable cell within a radius of a random building door (`LotRoutes.wander_cell`). Teachers keep walking instead of idling.

## Navigation

`NavGrid` builds an `AStarGrid2D` over `LotGrid`:

- A cell is walkable when it is free, or when it is a placed building's door cell (`entrance_cell()`). The door comes from the mesh's `gridentrance` node, or from the middle of the footprint's front edge when the mesh has none.
- Painted path and building aprons weigh 0.5 (`PATH_WEIGHT_SCALE`), so routes prefer them.
- Diagonal steps are allowed only when no obstacle is in the way.
- `refresh()` runs on placed/removed/relocated. Painting emits no signal, so callers use `refresh_cell()`.

Useful entry points: `route(from, to)`, `nearest_walkable(cell)`, `entrance_cell(id)`.

## Action points

Building meshes carry `.nodes.json` sidecars. Their `actionpoint` nodes reference an INI path, which `ActionPointDef.load_all()` resolves to definitions loaded from `buildings/actionpoints/**.json`. Each definition has a `kind` (`ActionPointDef.Kind`: LEARN, TEACHER_TEACH, TEACHER_IDLE, COACH_TRAIN, COACH_IDLE, CAFETERIA_WORKER, …, EAT, BUY_FOOD, HEAL, PISS, FIX, HAVE_FUN, CLEAN; values 18-26 stay plain numbers, for example 18 landscaper, 19 vending, 20 fitness) and weighted `animations`.

The sim uses action points to count seats. `SchoolSim.seats(def)` counts LEARN points in the interior; for athletic buildings it counts standing FITNESS (20) points inside and out. `InteriorOccupants` puts students and staff at interior points by phase.

## Models and animations

- **Model:** chosen per `PersonType`. `PeopleCatalog.glb_path()` maps the type's `Mesh` to the imported `.glb`, and `Crowd` keeps one template per path and duplicates it for each person. Which type a person gets was decided at roll time.
- **Clips:** `PersonView._resolve_clips()` finds `Walk` and `Idle`, case-insensitively, falling back to any `idle*` clip. Teachers use the walk clip as idle outdoors.
  - Walk playback speed scales with `PersonType.walk_speed`.
  - Errand and grounds clips come from the action point's weighted list (`Crowd._pick_weighted_animation`), or from fallbacks such as `Sweep`, `Clean` and `Spray_High`/`Spray_Low`.
  - Interiors use `InteriorOccupants._pick_clip()`, which tries point animations first, then seat clips (`sit_*`), then idle.
- **Over-head icons:**
  - `PersonView.current_emoticon()` shows sad below 25 happiness (`UNHAPPY_THRESHOLD`), otherwise food or restroom while an errand is pending. The icons come from `textures/emoticon/`.
  - Illness particle systems come from `ILLNESS_STEMS`.
- **Sound:** `SoundTriggers.for_mesh()` reads the model's `.sndt` and fires its sounds as clips play.
