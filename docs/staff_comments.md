# Staff remarks and the Staff Stats "Comment History" tab

Measured in December 2026 against the original running locally as a reference. The rules come from reading the
program, and the main ones were checked in play: a Farmland save, Days 164-167, 1x speed. The texts come from the
player's import (`ui/staff_comments_text.json`, 8 kinds x 3 wordings), never from the repo.

## Spec

### Who says what
Each staff class has its own remark check. Four classes share the same "teacher" check, so the cook and the nurse
use the Teach* lines, not the Service* lines.

| Staff (class) | Kinds they can say |
|---|---|
| Teacher, Coach, Cook (lunch worker), Nurse | TeachRowdyStudents, TeachTooBusy, TeachNoStudents, TeachNoWork |
| Maintenance (handyman), Janitor, Landscaper | ServiceNoWork, ServiceTooBusy |
| Principal | PrincNiceSchool, PrincBadSchool |

### Shared timing (all staff)
- Each staff member has one remark cooldown shared by all kinds. It starts at 30 s when the person is created
  (hired, or rebuilt when a save is loaded) and is set to 60 s after every remark.
- The cooldown counts down by the update's time step, the same game-time step that drives everything else. So it
  scales with game speed and stops while paused (medium confidence: the source of dt was not traced separately).
- While the cooldown is at 0 or below, every update re-tests the conditions. A remark is made as soon as a condition
  holds, and the cooldown goes back to 60 s. Nothing needs to persist over time: every test is a snapshot of that
  moment. So a staff member whose condition stays true makes that remark once every 60 game-seconds.
- Observed: the principal's second remark came about 60 s after the first. Six staff members had histories made of
  a few kinds repeating.

### Wording
When the entry is created the game draws rand() % 3 + 1 and stores it with the entry. The text shown is
<Kind><n> from the string table. All three wordings are equally likely. An entry keeps its wording, and repeats of
the same kind usually show different wordings (observed: "I can't fix the school by myself!" / "Hire someone to help
me!" / "I can't keep things in good enough shape!" mixed in one history).

### Teacher / Coach / Cook / Nurse
The test depends on the type of the action point the staff member is currently using (or heading to):

| Current point | Tests run (in this order, all in the same update) |
|---|---|
| TEACHER_TEACH (1), COACH_TRAIN (3), CAFETERIA_WORKER (5), NURSE_POINT (22) | Rowdy, then TooBusy, otherwise NoStudents |
| TEACHER_IDLE (2) | NoStudents only |
| any other point | nothing |
| no point at all | NoWork |

Definitions, for the building the staff member is assigned to ("their room"):
- Present = the people standing on any action point of that room who belong to it (the staff member included, plus
  the students using it). Staff standing in it count too.
- Seats = the room's capacity: the largest number of action points of any single student-use type in the building
  (LEARN, EAT, BUY_FOOD, HEAL, PISS, HAVE_FUN, FITNESS, SOCCER, etc.).

1. TeachRowdyStudents: only if Present > 1. The average obedience of the students present (sum over the students
   divided by Present - 1; obedience is the 0-100 dynamic stat) is <= 30 -> remark, and the cooldown is set to 60.
2. TeachTooBusy: Present >= Seats + 1 (the staff member included), so every seat is taken. This is a "full", not an
   "over-full" test. It is tested even if step 1 just fired, so a full, unruly class gives Rowdy and TooBusy in the
   same update (two entries at once).
3. TeachNoStudents: if step 2 did not fire, and Present <= 1 (nobody but the staff member) -> remark.
   On TEACHER_IDLE only this test runs, and it still counts the assigned room. A teacher idling during a break,
   while the room is empty, says "Where are the students?" every 60 s. This explains the long runs of NoStudents
   seen in play.
4. TeachNoWork: the staff member has no current point and no target point (no class or room to work in) and the
   cooldown is <= 0 -> remark. Seen in play: the coach, with no gym, said only "You should build another class for
   me." / "I can't find work!".
Rowdy and TooBusy cannot both occur together with NoStudents (Present > 1 vs <= 1). NoWork cannot occur in the same
update as the others, because they need a point.

### Maintenance (handyman) and Landscaper: trend against the last 4 days
At every day change the school records the day's value of two school-wide numbers (x100) in its daily history:
- Maintenance: sqrt(sum of building condition / N). Building condition is 0..1 (clamped to 1). N is the size of a
  school object list, very probably the buildings.
- Grounds (Landscaper): the average condition of the decorations that wear (the "wears" flag: trees, statues, etc.).
The live value (recomputed every tick) is compared with the average of the last 4 daily values (/100):
- trend = live - avg(last 4 days)
- trend > +0.05 -> ServiceNoWork ("Everything seems to be in order."): things are getting better.
- trend < -0.05 -> ServiceTooBusy ("Hire someone to help me!"): things are getting worse.
- In between: nothing, and the cooldown stays at 0, so it re-tests every update.
- With no history yet (Day 0) the average is 0, so they say NoWork. Quirk: with 2-4 recorded days the code adds up
  all of them but divides by one fewer, so the "past" is too high and TooBusy is likely in the first days. With 5 or
  more days it is a true mean of the last 4. A remake can keep the quirk or use the plain mean.

### Janitor: lifetime average of the ground under his feet
- On every update where the janitor stands on a ground tile of group 0-15 (the litter/paving group: the same group
  that drives the students' "needs a janitor" remark), he adds that tile's condition (0..1) to a running sum and 1 to
  a count. The sum and count start at 0 when he is created and are never reset, so this is the average over his
  whole working life, sampled once per update.
- The check only runs on those updates (when he is standing on a group 0-15 tile) and when the cooldown is <= 0:
  average >= 0.95 -> ServiceNoWork; average <= 0.70 -> ServiceTooBusy.
- Seen in play: the Farmland janitor said "Hire someone to help me!" twice.

### Principal: school score trend (biased toward "nice")
- Inputs: the daily histories of Academics, Athletics, Morale and Discipline (each the school's 0-100 value), plus
  the Maintenance history.
- Past score = the mean, over the 4 days before the latest one, of
  0.2 x (maint/100 + academics + athletics + morale + discipline). Same quirk as above when fewer than 4 days exist;
  with only one day recorded the past is 0.
- Latest score = 0.25 x (same 5 terms) of the latest recorded day. Note the 0.25 instead of 0.2.
- trend = latest - past. trend > +5 -> PrincNiceSchool. trend < -5 -> PrincBadSchool. In between: nothing.
- Consequences (keep them for faithfulness, or "fix" them knowingly):
  - The maintenance term is effectively ignored (it enters as 0..1 next to four 0..100 terms).
  - Because of 0.25 vs 0.2, with flat stats the principal says "nice" whenever the four stats add up to more than
    ~100, which is almost always. "Bad" needs the latest day's sum to fall below 0.8 x the past sum - 20.
  - The inputs only change at day change, so within a day the same verdict repeats every 60 s.
- Seen in play: a 1-star "C" school (Day 164) got "What a beautiful school." and then, 60 s later, "This school is
  going to be the best!".

### The history list
- Each person (staff and students alike) has one list of remark entries: {kind, a building id (teachers only, unused
  by the display), time made, wording roll}.
- Kept: every entry is appended. There is no cap, no deduplication, no pruning. Duplicates repeat freely.
  Observed: "Where are the students?" four times in five lines.
- Cleared: only when the person leaves or is fired. The whole list is erased, then the exit remark is added (that
  matters for students; a fired staff member's panel closes anyway).
- Shown: the tab shows the 5 newest entries, newest at the top, one entry per item, wrapped to the panel width. No
  day or time is shown, even though the entry stores its time. Up/Down only scroll the wrapped text. They do not
  page to older entries (observed: Down did nothing on a full five-entry list). The tab refreshes live while open.
- Empty: a blank page under the "Comment History" title. There is no placeholder text.
- Saved: no. No save or load code touches the list, so after a load every history starts empty and the 30 s initial
  cooldown applies again. This is code-based. The earlier ticker study saw the same for students' remarks after a
  load. No save/load round trip was done in this study.

### Anywhere else?
No. Adding a remark only appends to the list: it makes no speech bubble, emoticon, sound or banner. The text lookup
that turns kinds into strings is called only from the Staff Stats and Student Stats menus' Comment History lists.
The school ticker check only looks at kinds 0-13 (student remarks), and staff kinds are 14-21. So staff remarks
appear only in Comment History. (The "!" marks over people's heads in the shots are a separate system.)

### Kind indices (shared remark table)
0-13 student remarks (see comments.md), 14 TeachRowdyStudents, 15 TeachNoStudents, 16 TeachTooBusy, 17 TeachNoWork,
18 ServiceNoWork, 19 ServiceTooBusy, 20 PrincNiceSchool, 21 PrincBadSchool, 22 ExitFired, 23 ExitExpelled, then the
other exit remarks.

## Confidence
- Who says what, cooldown 30/60, wording roll, 5 newest shown newest first, no cap, cleared on leaving: high (code,
  and consistent with 7 staff histories in play).
- Teacher conditions (obedience <= 30, full = seats taken, empty = nobody else present, no point = NoWork): high for
  the code reading. Rowdy was never seen. TooBusy, NoStudents and NoWork were seen.
- Service/principal thresholds (+-0.05, 0.95/0.70, +-5, the 0.2/0.25 mix): high (code constants). What exactly the
  maintenance N counts, and the grass-vs-path identity of tile groups 0-15/16-23: medium.
- Not saved: medium-high (code only).

## Not determined
- Whether the update step (dt) is exactly game time in every case (assumed, same path as other per-person timers).
- What list N in the maintenance metric counts (most likely all buildings).
- Cook, nurse and landscaper remarks were not seen in play (none hired in the save). Rowdy, PrincBadSchool and
  ServiceNoWork were not seen either.

