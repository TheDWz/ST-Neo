# Banner ticker: when the original shows each message

Measured in December 2026 against the original running locally as a reference: controlled Instant Action
games on Farmland plus a loaded save, with the ticker and Message History watched and timed. This file
describes behaviour only. The message texts themselves come from the player's import
(`ui/banner_messages_text.json`), never from this repo.

Times are game time. A day lasts 100 game-seconds: class for the first 70, break for the last 30. At 1x a
game-second is a real second; the fastest speed lamp (labelled 4x) runs at about 8x.

## Ticker rules

1. **One banner at a time.** Each banner stays up for 10 game-seconds, then the ticker goes blank. Pause
   freezes it.
2. **Forced and droppable messages.**
   - A forced message replaces whatever is showing.
   - A droppable message is thrown away if a banner is still up. It is not shown, not added to the history,
     and, where the message has a one-shot latch, the latch is still used up.
   - Droppable: build a classroom, school full, bankrupt, teacher/coach/cook needed, nurse/detention needed,
     janitor/landscaper needed, maintenance needed.
   - Forced: everything else, including the comment lines below.
3. **Comment lines.** Every 10 game-seconds the school checks whether to post a forced comment ("You have good
   teachers.", "There are not enough gym classes." and so on). Each comment comes at most once a day, so a school
   gets only a few a day; how they are chosen is in [comments.md](comments.md).
4. **Message History.** Lists every banner that was shown, newest first, for this session only. Loading a
   save starts an empty list. Dropped messages never appear.
5. **Focus.** Teacher, coach and cook messages point at their building, and so does "Food poisoning in the
   cafeteria!" (seen lit twice). The Focus arrow lights while the latest banner has a location and stays lit on a
   blank ticker until the next banner; a banner without one (the comment lines, "You're a millionaire!!",
   "TORNADO!!!") puts it out. Lit, it blinks: the lit art alternates with the bar's own darker button every
   200 ms (the layout's `FocusNormal` animation); its tooltip is "Focus (F)". A click or **F** centres the
   camera on the building at once. Whether "Fire!!" has a location is not checked.
6. **The clock waits for the first building.** Until the first building is placed, the game stays at Day 0:
   no day changes, no student intake, no day-boundary messages. Decorations still wear during that time.

## Messages

| Message | When | Repeats | Confidence |
|---|---|---|---|
| A detention center needs to be built. | Droppable. A student has to go to detention and none exists. Sources: the player's "send to detention" command; a teacher catching a misbehaving student (chance 1 in `SendToDetentionChance`, 30 by default, per check); a misbehaving student sending themselves. | Each failed trip. In a school of 20–30 students with no detention center it came every 10–90 s. | high |
| A new teacher is required. / A new coach is required. / A new cook is required. | Droppable. For each student in a classroom / athletic building / cafeteria whose staff place is empty, checked in the last 2 s of the student's 12 s update cycle. Hiring alone doesn't stop it; it stops once the new staff member reaches the room. | About every 12 game-seconds while it holds. | high (cook: same rule, not seen) |
| A new newspaper has been released. | Forced. At game start and on load, and at the start of days 4, 7, 10, 13 … (day mod 3 = 1, except day 1). | Every 3 days. | high |
| A nurses office needs to be built. | Droppable. A student has to go to the nurse (sent by the player, or sick) and none exists. | Each failed trip. | high |
| Build a classroom to attract students. | Droppable. Tried every 10 game-seconds while no building exists. Any building ends it (decorations don't). | Because every other try lands while the last copy is still up, it shows 10 s on, 10 s off. | high |
| Cannot hire staff without its corresponding building. | Forced. Hire clicked for a janitor, maintenance worker or landscaper without enough of their buildings. Teachers, coaches and cooks are never refused. | Each refused click. | high |
| EARTHQUAKE!!! / HURRICANE!!! / TORNADO!!! | Forced. When the disaster starts (random or Create Havoc). | Per disaster. | high |
| Employee leaves school:  Fired. | Forced. A staff member is fired. | Per firing. | high |
| Fire!! | Forced. A building catches fire. It breaks at the same moment, so its maintenance message is attempted and immediately covered. | Per fire. | high |
| Food poisoning in the cafeteria! | Forced. The food event. The building then breaks, with its maintenance message covered as for fire. | Per event. | high |
| Pep Rally / School Dance / Science Fair / Staff Meeting / Teacher's Conference Available. | Forced. When the event offer becomes available. | Per offer. | high |
| Placing the … | Never shown: the original doesn't use this text. | – | high |
| RING!!! Class Break! / RING!!! Class In Session! | Never shown in normal play (a hidden debug mode only). The bell sound still plays. | – | high |
| Student leaves school:  <reason> | Forced. When a student leaves: Expelled, Low academics, Low athletics, No bathroom, No detention center (a required detention trip failed), No food, Too sick (a required nurse trip failed), Unhappy. | Per student. | high |
| You need to hire maintenance to fix your buildings. | Droppable. A building's condition starts at 1.0 and falls by its `DecayRate` per game-second (0.0005 for nearly all buildings) plus damage. When it reaches 0.33 the building breaks (red wrench) and the message is attempted once. Shown even if maintenance staff exist. | Once each time a building breaks. Standard wear: 1340 game-seconds after placing. | high |
| You need to hire a janitor / a landscaper to fix your decorations. | Droppable. Only decorations that wear do this: statues and trees do, fences and fountains never lose condition despite the `Decay` values in their files. At 0.33 the message is attempted once (the latch resets if condition rises above 0.33). Janitor for fences, fountains, statues and other objects; landscaper for trees and bushes. | Once per wear cycle per decoration. Statue: 670 game-seconds (0.001/s); tree: about 957 (0.0007/s). | high (statues, trees); bushes and other objects untested |
| The school is full, build more classrooms. | Droppable. At the daily intake, if students plus today's arrivals reach total classroom capacity and capacity has changed since the last such check, the message is attempted 10 game-seconds later. The chance is used up even if it was dropped. | At most once per capacity value. | medium (one sighting; rule fits three misses) |
| Unlocked New Building: <name> | Forced, in Instant Action too. When a building type's unlock requirement is met. On load every already-unlocked type is announced again, before the welcome. | Once per type (and again on each load). | high |
| Welcome to School Tycoon . . . you rule the school! | Forced. Every new game and every load. | Once per start or load. | high |
| You have gone bankrupt!! | Droppable. At each day change while money is negative. | Each day in debt. | high |
| You're a millionaire!! | Forced. Whenever money is added while it is at least $1,000,000; in practice at each day change. | Once a day while a millionaire. | high |

## Not yet known

- Whether bushes and "other" objects wear.
- Challenge mode wasn't played. Nothing suggests "Unlocked" is limited to it.

## How ST-Neo does it

`BannerTicker` (`scenes/world/banner_ticker.gd`) is the one-banner ticker; `SchoolBanners`
(`people/school_banners.gd`, owned by `SchoolSim`) decides when each message is attempted. Texts are looked up
by key in the import's table. Where the sim has no counterpart, these stand in:

- Teacher/coach/cook needed: one check per 12 s for the whole school (not per student). A gym with no coach
  holds no students in the sim, so "coach needed" fires for any uncoached working gym while students exist;
  "cook needed" for a student on a meal errand with fewer cooks than food buildings.
- Nurse/detention needed: a student catching an illness with no nurse's office; the player's detention or
  treat command with no building; at each day end a student who "would be sent" (the sim's detention odds,
  rolled on a separate generator) with no detention center. Taking the stats panel's greyed buttons as clickable is not done.
- "Too sick" is posted for a student who leaves ill (not food poisoning) with no nurse's office. No bathroom,
  no food and no detention center leavers don't exist in the sim.
- The food-poisoning event doesn't break the cafeteria yet, so it has no covered maintenance message.
- Focus: `BannerTicker.location` is the building of the latest banner. "Teacher/coach needed" points at the first
  working classroom or gym past the staff count (staff fill rooms in order); "cook needed" at the first food
  building past the cook count.
- Comment lines: `SchoolComments` (`people/school_comments.gd`, owned by `SchoolBanners`); see "How ST-Neo does it" in
  [comments.md](comments.md). The old made-up grounds advice ("These paths are filthy.") is gone.
- The nurse message is attempted when a sick student has no nurse's office to go to (at break start, with the
  student's "unhealthy" remark), not when the illness starts.
