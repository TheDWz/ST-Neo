# The star rating

How the original computes the school's star rating (the HUD stars and their tooltip "x.xx / 5.00", the
`rating` challenge objective, the newspaper's star stories). Measured in the original by reading the tooltip
for 22 schools (the retail challenge saves and three played saves) and 34 copies of them with one input
changed at a time (student stats, staff stats, building condition; students, staff, buildings or decorations
removed). The formula below reproduces all 56 readings to 0.009 stars RMS; the worst three (+0.03 to +0.04)
were schools whose tooltip was still moving after the load.

## The formula

The `[STAR_RATING]` section of the game's INI names every part. Each part is clamped to `[0, limit]`, and a
**limit of 0 makes the part always 0** (not "unlimited").

    stars = (P_students + P_teachers + P_buildings + P_count + P_staff_structure) / PointsForOneStar

With the shipped values (`PointsForOneStar` 5):

- **P_students** = `StudentStatsScaler` (140) × √(n / 100) ×
  (`StudentAcademics` × √(A/100) + `StudentAthletics` × √(At/100) + `StudentObedience` × √(O/100) +
  `StudentHappiness` × √(H/100)), capped at `StudentStatsLimit` (12).
  - n is the number of students; A, At, O, H are the school's **average** academics, athletics, obedience and
    happiness (0-100). Each √(avg/100) is the report card's percentage / 100.
  - Weights shipped: 0.025, 0.025, 0.01, 0.025.
  - The student count enters only here, as √n. The constant 100 is measured; no INI key is known for it.
  - No students: 0.
- **P_teachers** = `TeacherStatsScaler` (2) × Σ (`TeacherStrictness` × strictness + `TeacherFun` × fun +
  `TeacherAbility` × skill) / 10 / (number of staff), capped at `TeacherStatsLimit` (6).
  - The sum runs over **every staff member except the principal**: teachers, coaches, janitors, maintenance,
    lunch staff, nurses, landscapers. The divisor counts all staff, the principal included.
  - The principal's own stats never matter; a school with only a principal gets 0.
- **P_buildings** = `BuildingStatsScaler` (0.9) × Σ `StarRatingBonus` × (condition − 0.15), over every
  structure **and** decoration, clamped to [0, `BuildingStatsLimit` (12)].
  - condition is 1 for new, 0 for ruined. The per-object term is not clamped, so an object below 0.15
    condition **lowers** the rating (a fresh challenge school full of fences at condition 0 rates lower than
    the same school without them). Only the total is floored at 0.
  - The 0.15 is fitted (0.145-0.155 fit equally well); no INI key holds it.
  - Never-wearing decorations (fences, walls) keep their condition: a placed one is 1.0 for good; the retail
    challenge saves store many fences at 0, and the original uses that 0 when it loads them.
  - Duplicate buildings carry no penalty (every `Duplicate*Scalar` is 1.0).
- **P_count** (`NumStudentScaler` 0.05, `NumStudentLimit` 0) and **P_staff_structure**
  (`StaffStructureRatioLimit` 0) are always 0 with the shipped INI.

The highest possible value is (12 + 6 + 12) / 5 = 6.0; the tooltip shows the raw value and challenges compare
it uncapped (see `docs/challenges.md`). About 50 students at ~70% stats, good staff and ~12 points of
buildings in good condition reach 5 stars.

## Examples (measured)

| School | Students | Staff | Rating |
|---|---|---|---|
| Empty, principal only | 0 | 1 | 0.00 |
| e006 | 1 | 1 | 0.40 |
| h004 | 3 | 1 | 0.52 |
| e002 | 13 | 15 | 1.27 |
| e004 | 11 | 22 | 1.59 |
| NewSave (played) | 53 | 9 | 2.01 |
| h001 | 21 | 19 | 2.49 |
| h003 | 124 | 23 | 3.54 |

## Not yet known

- The caps (12 / 6 / 12) are the INI's limits; no measured school reached one (highest parts seen: students
  10.5, staff 5.6, buildings 7.6).
- Right after a load the tooltip of some schools reads low and climbs over 10-15 s to this value (the original
  seems to refresh an input gradually). The formula gives the settled value.
- Tree conditions above 1 (up to 1.25) occur in saves and fit as-is; capping them at 1 fits as well.

## Daily income

Measured over 107 paying days (1-127 students, 0.29-3.81 stars; challenge saves h001, h003, h007, m002, m005,
e006 and Instant Action runs), and checked against the Finance Summary's Total Income:

    income = BaseDailyIncome + n x DailyIncomePerStudent x (0.25 + 0.2 x stars)
           = 2000 + 62.5 n + 50 n stars        (shipped values)

- n is the number of students enrolled at the moment of the day change, before the new morning's arrivals;
  stars is the formula above on that same state. With no students there is **no income at all**, not even the
  base.
- 0.2 is 1 / PointsForOneStar's star (stars / 5); 0.25 is a measured constant. RMS error $11.9; 97% of days
  within $25. A free fit gives 2003.9 / 62.0 / 50.1.
- Running costs are each building's INI operating cost, charged in full even when worn; salaries as hired.
- The INI's comment ("scaled by star_rating + 1.0") does not match the game.
- Not tested: above 3.8 stars, or with a rating part at its cap.

