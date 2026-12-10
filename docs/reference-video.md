# Reference: gameplay videos

Gameplay videos of the original are our best record of how the game moves and behaves, which the
disc files can't show. Use them as reference only. Nothing from them goes into the repo.

| Video | Length | Format | Content |
|---|---|---|---|
| A <https://youtu.be/hprrTKGwiH4> | 1:27:30 | 16:9, community widescreen patch | longplay, all 3 maps, menus, challenges |
| B <https://youtu.be/0Mct-gLZIcY> | 31:04 | 4:3, stock | Beach Instant Action |
| C <https://youtu.be/liVNP4_ubJE> | 2:15 | 4:3 at 640×480, stock | challenge "Relaxing 1st Day On The Job" (Farmland) |

**The zoom FOV is horizontal.** Farmland's spawn view shows the same width in video A at 16:9 and
video C at 4:3, so the game holds the horizontal FOV fixed; `GameCamera` uses `KEEP_WIDTH`. All FOV
numbers below are horizontal, in scenario units.

Times are video time (h:mm:ss). Unprefixed times are video A. Milestones refer to `ROADMAP.md`.

## Already used (M3 camera)
- **0:01:44** Farmland Instant Action: the spawn view. Yaw 315, a 35° pitch (the lot fences slope
  0.573), zoom FOV 0.032 (best image match; C 0:10 agrees at 4:3).
- **1:21:08** Beach (Fitness Fanatic challenge): spawn view at the same yaw; the HOLLYWOOD
  HIGHSCHOOL arch sits at a diagonal. Zoom 0.030.
- **1:26:44** City Instant Action: spawn view at the same yaw, zoom 0.059 (City's wider range).
- **0:01:48–0:02:30**, **1:26:48–1:27:08**: after a few seconds the camera flies from the gate to
  the lot, zooms out, then settles in on open ground. **Not done yet.**

## By milestone
**M4 Building**
- 0:03:00–0:05:30: the first buildings and paths are placed. Shows the build palette (a grid at the
  top left), placement ghosts, and path drawing at 0:04:30.
- 0:07:00–0:08:30: vending machines, decorations, a building's info popup.
- 0:16:00, 0:18:00: placing a single building on open ground.
- Throughout: money (top centre) dropping as things are bought.

**M5 People**
- 0:04:00: zoomed right in on students walking a path.
- 0:05:30–0:06:00: thought bubbles and emotes over students (smileys and mood icons).
- 0:09:30, 0:19:30, 0:23:00: staff portrait cards (hiring and stats).
- 0:36:00: students crossing open ground between buildings.

**M6 UI and text**
- 0:01:38: the Instant Action screen (Farmland/Beach/City with descriptions).
- 0:01:41, 1:21:06: the loading screen with a hint line.
- 1:20:30–1:20:52: the main menu (Play, Settings, Run Updater, Credits, Quit), then the Play
  submenu (Challenge Mode, Instant Action, Load Game, Tutorial).
- 1:20:42, 1:26:12: the "ARE YOU SURE? YES/NO" quit prompt.
- Every in-game frame shows the HUD:
  - top left: build buttons
  - top centre: money and the 5-star rating
  - top right: zoom, rotate and graph buttons
  - bottom left: a globe with rotate arrows, the message ticker, the pause/speed controls, the day
    and the student count
  - bottom right: the report card (Academics, Athletics, Discipline, Morale, Facilities, Total)
- 0:14:00, 1:12:30, 1:18:00: the School Gazette newspaper popup.

**M7 Content and saves**
- 1:20:54–1:21:04, 1:24:00: the Challenge Mode list (Beginner 1–8, Intermediate 9–16, a third
  tier), with each goal's text.
- 1:21:08, 1:24:30: challenges start with a pre-built school.
- 0:47:00 (tornado), 1:01:00 (storm cloud), 1:07:30–1:08:00 (fire): disasters.

**M8 Audio**
- The whole video has game audio: music changes, UI clicks, ambience, crowds.

## Video B and C highlights (stock 4:3)
- C 0:12–0:20: the build menu's category row and the paths palette ("Paths, $5 each").
- C 0:16, C 0:44: the building card (Capacity, Value, Condition, MOVE/SELL); the teacher card
  (Strict, Fun, Ability, Salary, Fire).
- C 0:24: the HIRE STAFF card (Fun, Strictness, Skill, Salary).
- C 1:24: the placement hint "Right Click to Rotate, Shift Click to Clone".
- C 1:48: a locked building, with the text saying what unlocks it.
- C 2:08: "CONGRATULATIONS!! YOU PASSED!" (best time vs your time, QUIT/PLAY).
- B 8:20–10:00: maintenance and food-poisoning warning icons over buildings; a building fire.
- B 15:40: the finance panel (staff and building expenses).
- B 2:20, B 3:00: math class and gym interiors.

## Not on the roadmap yet
- **Interior views.** Clicking a building switches to a 3D view of its room with students in it:
  - 0:20:30 English class
  - 0:21:30 cafeteria
  - 0:27:00 gym
  - 0:50:30 geography
  - 0:51:30 lab
  - 0:55:00 computer lab
  - 0:55:30 basketball
  - 0:56:30 art
  - 0:58:30 arcade
  - 1:00:00 diner
  - 1:14:30 tennis
  - 1:15:00 science
  - 1:26:00 math
- **Rides:** 1:07:00 roller coaster.
- **Disasters:** tornado and fire (listed under M7 above).
