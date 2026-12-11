# School comment lines on the ticker

Measured in December 2026 against the original running locally as a reference (play on Farmland and Instant
Action, plus earlier ticker logs). This file describes behaviour only. The texts come from the player's import
(`ui/general_comments_text.json` for the ticker lines, `ui/student_comments_text.json` for the students'
remarks), never from this repo. Ticker rules in general: see `banners.md`.

## The comment strings (general_comments_text.json) and their priority
The game keeps one list of 14 school comments, checked in this fixed order. The first eligible one wins.

| # | Ticker text | Student remark that feeds it (student_comments_text.json bubble group) |
|---|---|---|
| 0 | Your decorations look cool. | NiceObjectStrings |
| 1 | Your classrooms are nice. | NiceClassRoomStrings: **never produced by any code**, so this comment can never appear |
| 2 | Your lawns are well maintained. | NiceLawnsStrings |
| 3 | Your school needs maintenance. | NeedsMaintenanceStrings |
| 4 | Your school needs a landscaper. | NeedsJanitorStrings. The original pairs this litter remark with the landscaper line. NeedsLandscapingStrings is never used. |
| 5 | You have good teachers. | GoodTeachersStrings |
| 6 | You have boring teachers. | BoringTeachersStrings |
| 7 | You have stupid teachers. | StupidTeachersStrings |
| 8 | Your teachers are too strict. | StrictTeachersStrings |
| 9 | There is not enough entertainment. | NotEnoughEntertainmentStrings |
| 10 | There are not enough gym classes. | NotEnoughAtheticsStrings |
| 11 | There are not enough places to get lunch. | NotEnoughFoodStrings |
| 12 | There are not enough bathrooms. | NotEnoughBathroomsStrings |
| 13 | Your students are unhealthy. | StudentSickStrings |

Other tables: staff_comments_text.json (Princ*/Service*/Teach* remarks) and the remaining student remark groups belong
to individual people's speech and Comment History, not to this ticker system. exit_comments.json holds the remarks
people make when they leave. None of them reaches the ticker comment check (its categories are only 0-13).

## Timer
- A school timer of 10 game-seconds. When it runs out, the school runs one comment check and the timer resets to 10 s,
  whether or not a comment was posted. The cadence never changes.
- It counts game time, so it scales with game speed and stops while paused. It runs from game start, Day 0
  included, but at Day 0 there are no students, so nothing can be posted (see "no students" below).
- Loading a save does not restore students' recent remarks (observed: the first comment came 76 s after the load).

## Selection rule (one check)
1. N = number of enrolled students. If N = 0, nothing happens.
2. For each category 0-13, count the students who made a remark of that category within the last LengthOfDay
   (100) game-seconds (age <= 100 s). Each student counts at most once per category, however many times they made it.
3. Go through categories 0 to 13 in order. Skip any already posted today. The first one where count / N > 0.75
   (strictly more than 75% of all students) is posted. It is FORCED, so it replaces whatever is on the ticker. It lives
   10 s and has no location (Focus arrow off). It is marked as posted today and the check ends. So there is at most
   one comment per check.
4. If none qualifies, nothing is posted and the ticker is left as it is.
- There is no randomness in the choice itself. Randomness only comes from the student remarks (below).

## Repeats
- Each of the 14 comments can be posted at most once per game day. The per-comment "posted today" flags are all
  cleared at every day change, and when a school is created or loaded. So within a day there are never back-to-back
  repeats. A day holds at most 10 checks (100 s / 10 s), so at most 10 different comments.
- Across a day boundary the same comment can come again right away. In practice the high-priority comments (good
  teachers, then boring teachers) open every day. Observed: on each of Days 125, 126 and 127, "You have good teachers." came first and "You have boring teachers."
  followed one check (10 s) later. Then there was silence for the rest of the day: both were used up and nothing else
  passed 75%. The earlier Instant Action and Farmland logs (45 comment sightings, Days 3-30 plus Farmland days) show
  the same thing: no comment ever repeated within one day. A school typically gets only 1-2 comments per day, plus
  the occasional other one ("There are not enough gym classes." once, Day 7). The earlier note that comments "fill the
  ticker most of the time" overstates it.

## Message History
- Yes. Comments are forced banners and are recorded in Message History like any other shown banner (newest at top).
  Observed: good/boring pairs for Days 125, 126 and 127 in the history list.

## When students make each remark (what feeds the 75% count)
Each student keeps a list of remarks with timestamps. A student who is leaving makes no new remarks.

| # | Remark made when | Thresholds / timing |
|---|---|---|
| 5-8 (teachers) | The student is inside a building as a user (in class, in the gym, at the cafeteria) and that building's staff slot has a staff member: the teacher, the coach or the cook. Coaches and cooks count as "teachers". The check is per student, on a timer that cycles 10 s -> -2 s; it is evaluated while the timer is in (-2, 0]. After an evaluation the timer is set to 30 s. | Each evaluation rates all three staff stats in a random rotation and records three remarks: Skill < 5 gives "stupid" (7), otherwise "good" (5). Fun < 5 gives "boring" (6), otherwise "good". Strictness > 5 gives "too strict" (8), otherwise "good". Stats are integers 1-10 (staff.ini Skill/Fun/Strictness). So any staff member with at least one acceptable stat produces a "good" remark. |
| 10 gym / 9 entertainment | Same "using a building" state, own timer (also 10 -> -2 s cycle, set to 30 s after a remark). Up to two random picks (with replacement) between the two checks. | Gym: the student's athletics/fitness stat < 30 (stats are on a 0-100 scale). Entertainment: the student's happiness < 30. The first pick that passes records the remark. |
| 11 lunch / 12 bathrooms / 13 unhealthy | The student wants food / a bathroom / the nurse (building types 9 or 19 / 14 / 13) and no usable building of that kind is found. Own cooldown: initial random 0-29 s, 10 s cycle, 30 s after a check. | Bathroom and food: also happiness -10. Then a 1-in-20 (bathroom) or 1-in-10 (food, sick) chance that the student leaves (No bathroom / No food / Too sick). |
| 0 decorations / 3 maintenance | Every 2-3 game-s (2 s + random 0-1 s), each decoration affects students who are within its radius (type value) and walking or standing (not inside a building). Each one is affected with a 10% chance. | Decoration condition > 0.66: happiness + the type's happiness value and remark 0. Condition < 0.33 (strictly): happiness - that value and remark 3 ("needs maintenance"). In between: nothing. Exception: decoration types with the "wears" flag (statues, trees; see the banner study) always count as positive, whatever their condition. |
| 2 lawns / 4 landscaper | A walking student keeps a running "ground mood" built from the condition of the ground tile under them. Each update adds ((1 - condition) x 0.5 - 0.15) x 0.125, or +0.03 off the ground grid. It is floored at -1. | Above +1: a remark only if the tile is in ground group 0-15, giving 4 ("needs a landscaper"). Reaching -1: a remark only if the tile is in group 16-23, giving 2 ("lawns well maintained"). Each also changes happiness. Per-student cooldown 30 s. So tiles with condition < 0.7 push toward complaints and tiles with condition > 0.7 push toward praise. Which terrain types form groups 0-15 and 16-23 (grass vs path) was not mapped. |
| 1 classrooms | Never. | Nothing ever records a remark of this category. |

Consequences a remake should keep:
- "Your school needs maintenance." (3) is driven only by decorations, never by building condition, despite its wording.
  Decorations with the wear flag are always treated as positive, and the banner study found that types without the flag
  keep full condition. So in practice it is close to unreachable, except perhaps after disaster damage. This is inferred
  from code only (low confidence); it was never seen in play.
- The ground-mood increment has no time factor: it is added once per call. Its rate per game-second therefore depends
  on how often that per-student function runs, which was not measured.

## Confidence
- Timer (10 s, game time), the 75% rule, the 100 s window, the fixed priority, once per day per comment, and forced +
  history: high (code, plus Days 125-127 observed: good, then boring 10 s later, then nothing, every day).
- Teacher remark thresholds (Skill/Fun < 5, Strictness > 5): high (code; stat offsets traced to the staff.ini keys).
- Gym/entertainment (< 30), food/bathroom/sick: medium-high (code). Which internal stats are athletics and happiness is
  inferred: happiness is the one cut by 10 on a missing bathroom or food, and the pairing matches the gym/entertainment
  leave reasons.
- Decoration/lawn remarks: medium (code only, never seen on the ticker). Ground tile groups unidentified.
- "Your classrooms are nice." never shown: high (no code path creates it).

## Not determined
- What makes a bathroom/food/nurse building "not usable" (none built vs full vs broken). The search is a scoring
  function that was not traced.
- Which terrain tile ids are groups 0-15 and 16-23.
- Seen in play: 5 and 6 (many times) and 10 (gym, once, IA1 Day 7). The other categories are code-only.

## How ST-Neo does it
`SchoolComments` (`people/school_comments.gd`, owned by `SchoolBanners`, which times the 10 s check and posts the
text through the ticker as a forced banner). A student keeps only the time of their latest remark per category
(`Person.remarks`), which is all the 75% count needs. Posted-today flags clear at each day change; a new or loaded
school starts with no remarks. Where the sim stands in for the original:

- Teachers (5-8): a student in a taught seat during class (teacher or coach) rates the three stats on the
  10 s / then every 30 s timer. Cooks don't count: nobody eats in the cafeteria in the sim.
- Gym (10) / entertainment (9): same timer, students in a taught seat or on a break errand, up to two random picks.
  A pick that passes records the remark (timer 30 s); with none passing the timer restarts at 10 s.
- Lunch (11), bathrooms (12), unhealthy (13): checked once per break start, when the errands are handed out, for
  each student whose need is 0.5 or more (or who is ill) with no building of that kind placed. Not modelled: the
  initial 0-29 s delay and 30 s cooldown (the sim looks once per break), the happiness cut of 10, and the chance
  of leaving ("No bathroom", "No food", "Too sick"). The sim's own daily leave chance for sick students stays.
- Decorations (0) / maintenance (3): every 2-3 s each decoration with a range affects the students out on the lot
  within it (the world view's students that aren't inside a building), 10% each. Only the remark is made, not the
  happiness change. In practice 3 never happens: a decoration that wears counts as good whatever its condition,
  and one that doesn't never drops below 0.33.
- Lawns (2) / landscaper (4): not implemented. They need the ground tile groups (grass vs path), which are unmapped.
- Classrooms (1): never.
