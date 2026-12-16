# Simulation

This page covers the school simulation: the clock, the money, the stats, events, the newspaper, objectives and the ticker. All of it is plain GDScript and runs on game time. Nothing here draws anything; the views read this state. For people and movement see [People](People). For placement see [Buildings and Grounds](Buildings-and-Grounds). For saving see [Saves](Saves).

## Who owns what

| Class | File | Owns |
|---|---|---|
| `BuildSession` (Node) | `game/build/build_session.gd` | The `Ledger`, the `SchoolClock`, `SimRules`, the lot and placed buildings, operating costs |
| `SchoolClock` | `game/sim/school_clock.gd` | Day counter, time of day, class/break phase, speed |
| `SimRules` | `game/sim/sim_rules.gd` | Numbers from the import's `simulation.json` and `groundskeeping.json` (defaults built in) |
| `Ledger` | `game/sim/ledger.gd` | Money, a log of every change, sale values |
| `SchoolSim` | `game/people/school_sim.gd` | Students, staff, stat model, income, salaries, intake, condition/repairs, star rating, report card, bankruptcy |
| `SchoolEvents` | `game/people/school_events.gd` | Create Havoc disasters (tornado, earthquake, hurricane) and fires |
| `SchoolHealth` | `game/people/school_health.gd` | Illness, food poisoning, nurse cures, "bad days" |
| `SchoolOffers` | `game/people/school_offers.gd` | The five buyable school events (coupons) |
| `GroundsKeeping` | `game/people/grounds_keeping.gd` | Path and decoration wear, janitor/landscaper jobs |
| `SchoolBanners` | `game/people/school_banners.gd` | When each ticker message is posted |
| `BannerTicker` | `game/scenes/world/banner_ticker.gd` | The one-line ticker and its history |
| `SchoolComments` | `game/people/school_comments.gd` | Student remarks ("thoughts") and staff remarks |
| `SchoolNews` | `game/people/school_news.gd` | Newspaper story queue and issues |
| `ChallengeRun`, `ChallengeModifiers`, `ChallengeProgress` | `game/sim/` | Objectives, rule modifiers, best times |

`SchoolSim.setup()` creates and wires up every `School*` helper and `GroundsKeeping`. `SchoolBanners` owns the ticker and `SchoolComments`.

## The loop

`WorldView.step(real_delta)` in `game/scenes/world/world_view.gd` drives everything in lockstep. It turns off processing on the `BuildSession` (`set_process(false)`) so the clock is not advanced twice. Each frame it:

1. calls `SchoolClock.advance(real_delta)`, which scales by `speed` and emits `day_ended(day)` for every finished day;
2. calls `SchoolSim.advance(game_dt)`, which steps banners, events, grounds and repairs, the class/break switch, needs, stat changes and dropouts;
3. calls `Crowd.advance(game_dt)` (see [People](People));
4. calls `ChallengeRun.tick(sim)` when a challenge is running;
5. steps `EventView`/`GroundsView`, then the HUD.

Before the clock starts, `game_dt` is `real_delta * speed`, so banners and decoration wear still run on Day 0.

## Clock, phases and speeds

- `SchoolClock.SPEEDS` is `[1, 2, 4]`, the HUD's speed buttons; speed 0 pauses. Keys 1-3 pick 1x/2x/4x (`WorldView._hotkey`).
- Lengths come from `SimRules` (`TIME_VARS`): `class_length` 70 s, `break_length` 30 s, `day_length` 100 s.
- The calendar waits on Day 0 until `BuildSession.place()` places a non-decoration and calls `clock.start()`. Day 0 then lasts `BUS_SECONDS` for the level (`set_level()`), standing in for the bus trip.
- There is no bell schedule beyond `phase()`. It returns `"class"` for the first `class_length` seconds of the day and `"break"` after that. A `shortcut:` comment says the class-first order is unverified.

## Per-second stat model

`SchoolSim.step_student()` is static and tested on its own:

- Every second, all four stats (obedience, academics, athletics, happiness) decay by the `BASE_TICK_VARS` degradation factors.
- In class with a teacher, gains combine fitted constants with `TEACHER_INFLUENCE` × teacher skill/strictness/fun, plus room condition for happiness. A Coach uses the gym constants instead.
- On days with no teacher at all, an extra happiness drain (`HAPPINESS_IDLE_DRAIN`) applies.
- Hunger and bladder rise each second. At a break, students with a need ≥ 0.5 get a `goal_building` (restroom or food). At the end of the break the need resets and they gain `NEED_MET_HAPPINESS`.
- During breaks, working `entertainment` buildings add happiness through `entertainment()`.
- A student whose stat reaches 0 leaves (`Person.wants_to_leave()` → `expel()`).

## Money

`Ledger.spend()` refuses when funds are short (purchases). `charge()` can go negative (running costs). `earn()` adds. Each entry is `{amount, kind, note}`:

| kind | Source |
|---|---|
| `build` | `BuildSession.place()` (note = def id) |
| `sell` | `BuildSession.remove()` |
| `grounds` | `BuildSession.paint()` |
| `operating` | `BuildSession._on_day_ended` (sum of `OperatingCost`) |
| `income` | `SchoolSim._on_day_ended` |
| `salary` | `SchoolSim._on_day_ended`, per staff member |
| `event` | `SchoolOffers.buy()` |

The opening balance is `Ledger.INSTANT_ACTION_CASH`; challenges use their `StartingCash`. Daily income is `BaseDailyIncome + n × DailyIncomePerStudent × (0.25 + stars / PointsForOneStar)`, where n is the student count before new arrivals, and nothing is paid at 0 students. `Ledger.sale_value()` is half the cost (`BuildingSalesScalar`) × condition, rounded down to $10. If money ends a day negative, a 3-day countdown starts (`bankruptcy_changed`); reaching 0 sets `bankrupt`. `GraphsMenu._record()` builds the finance graphs from ledger entries at each day end.

## Day-end order

Several classes connect to `SchoolClock.day_ended`, and connection order decides the order they run in. `SchoolNews` connects last on purpose.

1. `BuildSession`: operating costs. Day 1 is skipped when `quiet_day0_end` is set.
2. `SchoolSim`: income, salaries, bankruptcy check, detention roll, class/gym rotation, enrolment up to `capacity()` (only with at least one working classroom teacher).
3. `SchoolEvents`: buildings burnt the previous day are removed without a sale, then each building rolls for a fire.
4. `SchoolHealth`: bad days, food-poisoned students leave, new illnesses (injury, flu, lice), nurse cures or sick students leaving.
5. `SchoolOffers`: new coupons.
6. `SchoolBanners`: newspaper notice, money messages, the detention hint.
7. `SchoolNews`: graph sample, money and anniversary stories, and an issue every 3rd day.
8. `WorldView._on_day_ended`: autosave from Day 2 on.

## Star rating and report card

`star_rating()` is (students + teachers + buildings points) / `PointsForOneStar`. It is not capped at 5. `star_parts()` returns the three parts, each clamped to its `STAR_RATING` limit. Buildings add `StarRatingBonus × (condition − 0.15)`. See https://github.com/TheDWz/ST-Neo/blob/main/docs/star_rating.md.

`report_card()` returns academics, athletics, obedience and happiness as `int(100 × sqrt(mean / 100))` via `stat_percent()`, plus `facilities()` (100 × sqrt of mean building/decoration condition). `ReportCardPanel.grade_for()` turns percentages into letters. Its thresholds carry a `shortcut:` note saying they are unverified.

Building condition is `SchoolSim.condition(id)`. It wears at `DecayRate` down to `Ledger.WORN_OUT` (0.33), and disaster damage can take it lower. Each maintenance worker repairs the most worn building every `REPAIR_INTERVAL` seconds. The repair is instant (a shortcut).

## Events

- **Disasters:** `SchoolEvents.start(kind)` with `"tornado"`, `"earthquake"` or `"hurricane"`. Only the Create Havoc menu calls it (`WorldView`); the sim rolls no random disasters (`SimRules.disaster_scalar` is parsed but unused). Signals: `started`, `ended`, `fire_started`.
- **Fires:** the only random daily event. The chance is per building and is ×6 when the building is worn out.
- **Illness:** `Person.illness` uses the codes 0 healthy, 1 injured, 2 flu, 3 lice, 4 food poisoning. `SchoolHealth.after_meals()` rolls food poisoning at the end of a break (`food_poisoning` signal). `treat()` with a nurse's office and `SchoolSim.detain()` with a detention center act instantly.
- **School events:** `SchoolOffers` fills 4 coupon slots with event ids 1-5 (Staff Meeting, Teacher Conference, Pep Rally, Science Fair, School Dance) when each event's conditions and cooldown allow. `buy(slot)` charges and applies the effect. Signals: `offered`, `bought`.

See https://github.com/TheDWz/ST-Neo/blob/main/docs/newspaper.md for stories. `SchoolNews` queues story type ids from signals and makes an issue of the five most important (`issued` signal). A mod storyline's newspaper story (`SchoolNews.add_text(headline, article)`) takes one of the four non-lead slots of the next issue (`issue.texts`), in place of a filler.

## Mod storylines

`ModStories` (`game/mods/mod_stories.gd`) runs the enabled mods' `stories/*.json`. WorldView starts it with each school and attaches it to `SchoolClock.day_ended` and the `SchoolEvents` signals: at each day end every story's steps are checked in file order. Popups go to `WorldView._on_story_popup`, newspaper stories to `SchoolNews.add_text`, unlocks to `BuildSession.unlocked_names`. Its own rng is saved. Format: [Storylines](Storylines).

## Ticker and thoughts

`SchoolBanners.post(key, forced, suffix, at)` looks up the key in the imported banner table and shows the result on `BannerTicker`. A forced message replaces the current one; a droppable one is dropped while another is showing. Each message shows for 10 game seconds (`LIFETIME`). `popup` asks the UI for a sound. Keys are the `SchoolBanners` constants (for example `NEED_TEACHER`, `SCHOOL_FULL`). See https://github.com/TheDWz/ST-Neo/blob/main/docs/banners.md.

"Thoughts" are two separate systems:

- **Remarks** (`SchoolComments`): students record remark categories (index into `SchoolComments.KEYS`) in `Person.remarks`. Every 10 s the school posts the first category that more than 75% of students made in the last 100 s, at most once per day. The student window shows a student's `latest_remark()`, and the Recent Thoughts list (`StatsLists.thoughts`) counts students per category. Staff remarks go into `Person.history`. See https://github.com/TheDWz/ST-Neo/blob/main/docs/comments.md and https://github.com/TheDWz/ST-Neo/blob/main/docs/staff_comments.md.
- **Emoticons** over heads: `PersonView.current_emoticon()` (see [People](People)).

## Objectives and challenges

`ChallengeRun.list(import_dir)` lists the import's challenges. `WorldView.start_challenge(run)` loads its starting school, and `apply_to(sim)` sets the health/disaster scalars and spawn multipliers from `ChallengeModifiers`. `tick(sim)` runs every sim step and checks each objective type: `enrollment`, `rating`, `cash`, `academic`, `athletic`, `happiness`, `obedience`, `condition`, `teacherCount`, `build`, `buildDecorations`, `health`, `allBuildings`, `event`. Objectives marked `sustain` can lapse after being met. The challenge passes when every objective is met, and fails past `ObjectiveTimeLimit` days counted from Day 1. `ChallengeProgress` stores best times in `user://progress.cfg`. See https://github.com/TheDWz/ST-Neo/blob/main/docs/challenges.md.

## Main signals

| Signal | Emitted by |
|---|---|
| `day_ended(day)` | `SchoolClock` |
| `changed(money)` | `Ledger` |
| `placed(id)`, `removed(id, refund)`, `relocated(id)` | `BuildSession` |
| `enrolled`, `left`, `hired`, `fired`, `bankruptcy_changed` | `SchoolSim` |
| `started`, `ended`, `fire_started` | `SchoolEvents` |
| `food_poisoning` | `SchoolHealth` |
| `offered`, `bought` | `SchoolOffers` |
| `issued` | `SchoolNews` |
| `popup` / `changed(text)` | `SchoolBanners` / `BannerTicker` |
| `paths_updated`, `decoration_changed`, `decoration_worn`, `job_started`, `job_finished` | `GroundsKeeping` |
