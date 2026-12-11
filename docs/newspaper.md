# The School Gazette: how issues are filled

How the original builds each newspaper issue: when issues come out, which stories go in, their order, the
layout, the photo, the coupons and BACK/NEXT. Measured on the player's own copy (code reading plus three issues
seen in play: Days 133, 136 and 160). Texts are the import's `ui/newspaper_text.json`; photo frames are the
newspapermenu layout's `Images` widget. Related: `docs/banners.md` (the "new newspaper" banner).

## 1. When an issue is made
- An issue is made (a) once when the school starts: new game AND every save load, and (b) at the day change into
  every day d with d % 3 == 1 and d != 1 (days 4, 7, 10, ...). The ticker shows "A new newspaper has been released."
  at the same moment.
- Each issue stores: its School Day number (the current day; day 0 is stored as 1) and five story slots.
- Issues are NOT saved. After a load the archive restarts with one issue (made at load). The archive then grows by
  one issue per newspaper day, without limit, for the session.

## 2. The story queue (what happened since the last issue)
The school keeps one queue of pending stories. Adding a story whose type is already in the queue does nothing (each
type at most once per issue). The queue is emptied completely after each issue is made; stories that did not fit are lost.

Stories are added at these moments (type number = photo frame index = text case; headline / article in newspaper_text.json):

| # | Headline | Added when | Photo |
|---|---|---|---|
| 0 | Bankruptcy! | At each day change while money < 0 | BankRupt |
| 1 | Tornado attacks! | A tornado starts (random or Create Havoc) | Tornado |
| 2 | Hurricane hits! | A hurricane starts | Hurricane |
| 3 | Earthquake! | An earthquake starts | EarthQuake |
| 4 | Fire! | A building catches fire | Fire |
| 5 | Strike! | never (text exists, no source) | none |
| 6 | Flu season hits. | Newspaper day: students currently with flu >= students/10 (integer), and > 0 | Sick_flu |
| 7 | Lice infestation! | Same test, students with lice | sick_Lice |
| 8 | Food Poisoning! | Same test, students currently poisoned | SICK_POISONED |
| 9 | Students are getting injured. | Same test, students currently injured | sick_Injured |
| 10 | Students leave school. | Newspaper day: students who left since the last newspaper day L > 0 and L >= (students + L)/10 | students_leave_school |
| 11 | Staff layoffs. | Newspaper day: staff fired since the last newspaper day F > 0 and F >= (staff + F)/10 | staff_was_Fired |
| 12-15 | Students academics / athletics / morale drop, Building conditions decline. | Newspaper day: that daily graph value fell by 10 or more over the last 3 days (today's sample minus the sample 3 days ago <= -10; needs at least 4 daily samples). Discipline is not checked. | LOW_ACADEMICS / Low_Athletics / Low_morale / low_condition |
| 16 | (none) | never; no text, no photo | none |
| 17 | New School starts! | When the school object is created (new game and load), just before that start issue is made | NEW_SCHOOL_STARTS_UP |
| 18 | Millionaire! | Whenever money is added while money >= $1,000,000 (in practice every day change) | MILLIONAIRE |
| 19-22 | 1 year / 9 / 6 / 3 month anniversary! | At the day change into day 365 / 273 / 182 / 90 | SCHOOL_ANNIV_12/9/6/3_MONTHS |
| 23-27 | Upcoming Staff meeting / teachers conference / pep rally / science fair / school dance. | When that event becomes available as a coupon (see 6) | NEWS_STAFF_MEETING / ..._TEACHER_CONFERENCE / ..._PEP_RALLY / ..._SCIENCE_FAIR / ..._SCHOOL_DANCE |
| 28 | Your ranking has changed! | never | none |
| 29-31 | 5 / 4 / 3 star school! | Newspaper day: floor(star rating) is 5 / 4 / 3. Not a change test: queued on EVERY issue while at that level. | ATTAIN_5/4/3_STARS |
| 32-35 | Student population reaches 400 / 300 / 200 / 100. | The moment a student joins and the count becomes exactly 400 / 300 / 200 / 100 | POPULATION_400..100 |
| 36-39 | Students academics / athletics / morale rise, Building conditions increase. | Newspaper day: that graph value rose by 10 or more over the last 3 days | HIGH_ACADEMICS / HIGH_ATHLETICS / HIGH_MORALE / HIGH_CONDITION |
| 40-45 | Filler: Book Sale!, Birthday celebration!, Students rage over new CD., Hot new movie released., Yummy new grub., Top video game released. | When the issue is made, see 3 | generic |
| 46 | Beautiful day today! | never (the filler roll is 40-45 only) | generic |

Order of adding on a newspaper day (matters only for ties, see 4): first everything that happened during the
3 days in the order it happened (disasters, fires, offers, millionaire, bankrupt, population, anniversaries), then at
the day change: stars, layoffs, students leave, injured, lice, flu, poisoning, rises (acad, ath, morale, cond), drops
(acad, ath, morale, cond), then fillers. "Students left" and "staff fired" counters reset to 0 after each newspaper day
(not at load).

## 3. Filler
While the queue has fewer than 5 stories, the game rolls a filler uniformly from 40-45 (6 kinds) and adds it.
Duplicates are refused, so it rolls again until there are 5. Birthday is only possible if the school has at least one
staff member (it also picks a random staff member, but the name is not shown). So every issue has exactly 5 stories.

## 4. Priority and slot order
- Priority key: key = type for types 0-16, key = type - 16 for types 17-46. Lower key = more important.
  Resulting order (key): Bankruptcy 0; Tornado / New School 1; Hurricane / Millionaire 2; Earthquake / 3-month 3;
  Fire / 6-month 4; (Strike) / 9-month 5; Flu / 1-year 6; Lice / Upcoming staff meeting 7; Poisoning / Upcoming teachers
  conference 8; Injured / Upcoming pep rally 9; Students leave / Upcoming science fair 10; Layoffs / Upcoming dance 11;
  Academics drop 12; Athletics drop / 5 stars 13; Morale drop / 4 stars 14; Condition drop / 3 stars 15;
  population 400 / 300 / 200 / 100 = 16 / 17 / 18 / 19; rises (acad, ath, morale, cond) 20-23; fillers 24-30
  (Book Sale 24, Birthday 25, CD 26, Movie 27, Grub 28, Video game 29).
- The queue is sorted by key (exchange sort: on equal keys the order usually stays as added, but it is not guaranteed).
- The first 5 go to slots 0-4. Slot 0 is the lead story. The rest are dropped.

## 5. Layout and photo
| Slot | Place on the page (800x600) | Photo |
|---|---|---|
| 0 (lead) | middle column: headline at the top (302,80), photo 187x187 at (304,111), article under the photo (302,306) | yes |
| 1 | left column, top (83,80) | no |
| 2 | left column, second story (headline about y 188) | no |
| 3 | right column, top (511,80) | no |
| 4 | right column, second story (headline about y 258) | no |
- The photo is always the lead story's picture (the "Images" widget frame = the lead's type number). Types 5, 16 and 28
  have an empty frame (never queued anyway); all fillers show "generic". So every issue has a photo.
- Each slot shows headline + article only; no numbers or names are inserted.

## 6. Coupons (four buttons under the columns)
- The four buttons show the school's four event-offer slots (live, not part of the issue): each shows
  "<Event> = $<price>" or "No Coupon Available." when empty. Price is recomputed each time the page is drawn, so an old
  issue shows today's prices (Day 133 showed Pep Rally $4,080 when first seen and $4,800 when revisited with BACK).
- Offers are checked at each day change; an offer goes into the first empty slot unless already offered:
  Pep Rally / School Dance / Science Fair when that student rating (morale / athletics / academics) is below 50 and more
  than 7 days since the last one; Staff Meeting when the school has 10+ non-teaching staff, Teacher Conference with
  10+ teachers/coaches, each 10+ days since the last. Each new offer also queues its "Upcoming ..." story.
  (Prices and offer rules were matched earlier; the remake's coupons already agree.)
- Clicking a coupon opens the Events dialog (description, Cost, PURCHASE / CANCEL).

## 7. BACK / NEXT / opening
- Opening the paper shows the newest issue.
- BACK = previous (older) issue, stops at the first; NEXT = next (newer) issue, stops at the newest. No wrap, no sound
  or page change at the ends.
- If a new issue comes out while the paper is open, the page jumps to the newest issue once.

## Confidence
- High: 5 stories per issue, slot positions, lead = photo, sort key, dedupe, filler roll, queue cleared per issue,
  BACK/NEXT clamp, coupons live (code + 3 issues: Days 133, 136, 160 all match the sort).
- High (code): all story sources and thresholds above; never-used types 5, 16, 28, 46.
- Medium: the issue made at load shows School Day # 1 and leads with "New School starts!" (code says the school is
  rebuilt at load with day 0 before the save data is applied; not yet seen in game).
- Medium: star stories every issue at 3+ stars (code clear; not seen, Farmland is 1.3 stars).


## Remake notes
- `game/people/school_news.gd` holds the queue and archive; `NewspaperView` shows the issues. Story texts are found in
  `newspaper_text.json` by position (`SchoolNews.text_index`): 46 headline/article pairs in file order. Type 16 has
  no pair, so types after it sit one pair earlier; except that the file lists the anniversaries (3 months first), the
  star ratings (3 first) and the populations (100 first) in the opposite order to their type numbers.
- The side columns' second stories use two fields added at run time (`ScreenFixups`), as the layout has one per column.
- The daily graph samples are SchoolNews' own (the same report-card values the Graphs recorder keeps).
- Food poisoning victims leave at the day end before the issue is made, so a poisoning story only shows if the
  sim's illness pass leaves them in; check against the original.
