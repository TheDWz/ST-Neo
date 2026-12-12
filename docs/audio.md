# Audio: music, interface sounds and world sounds

How the original plays its sound: which music plays when, which sound answers each click, which sounds
come from people, buildings and the map, and how loud each one is. Measured in December 2026 against the
original running locally as a reference (see "How this was measured" at the end). This file describes
behaviour only. File names are the disc's own (under `Data/Sounds/`), given without the `.wav` extension.

Each rule carries one of three marks:

- **measured**: seen three times or more and always the same, logged directly, or read straight from the
  data files (segment headers, `.sndt`, building INIs).
- **likely**: seen once or twice, or predicted from the music data and the segment rules below but not
  heard.
- **guess**: from file names or context only.

## 1 Overview

The shell's SETTINGS screen has three volume sliders. They are stored as three floats 0..1 in the game
folder's `settings.dat` (byte offsets 0x3C, 0x40, 0x44); the defaults are 1.0, 0.5 and 0.7. **measured**

| Slider | Default | Covers |
|---|---|---|
| SOUND EFFECTS | 1.0 | Every interface sound (section 3), including the ticker `popup` and the class bell `ringing_bell`; student `select_*` voices; staff `dangle_*` voices; building `Select=` clicks and `LoopWindow=` loops; all `.sndt` people sounds; `hurricane`. At 0 all of these are silent. **measured** |
| MUSIC | 0.5 | The DirectMusic soundtrack only (section 2). Setting it to 0 leaves interface sounds at full level. **measured** |
| AMBIENT SOUND | 0.7 | The map's ambient bed (`beach_ambience` on Beach; by analogy `city_ambience`) and the crowd murmur `outdoor_pop_a`/`_b`. With SFX and Music at 0 these were the only sounds left, and they went with Ambient at 0. **measured**. Birds: probably here too, see Open questions. |

At full SFX, interface sounds play at the file's own level (gain about 1.0, no extra attenuation).
**measured**

**Stereo `_hi` files and Detail.** Every `*_hi.wav` is the stereo version of the plain file with the same
name: same rate (22050 Hz), same length, same pitch. The plain file is the mean of the `_hi` file's left
and right channels, to within 0.5 LSB (5 LSB for `fire_alarm`). This was checked on all 30 UI pairs and
all 4 General pairs. **measured**

The shell SETTINGS "DETAIL" radio picks between them:

| Detail | Plays |
|---|---|
| LOW | the plain mono file (recorded L = R exactly). **measured** |
| MED, HIGH | the `_hi` file if one exists, otherwise the plain one. **measured** for UI sounds; **likely** for building and General sounds, where the plain file and the `_hi` file sound the same, so a recording cannot tell them apart. |

The game reads Detail at launch: changing it in SETTINGS has no effect on sound until the game restarts.
**measured** ST-Neo may apply it at once. Some `_hi` files are effectively mono (L/R correlation about
1.0: `turn`, `turn_newspaper`, `newspaper`, `alt_rollover`). A few are very wide (`place_building`,
`debt`, `stop_time`).

No data file names a `_hi` file. The game picks it by adding the suffix itself. **likely**

## 2 Music

All music lives in DirectMusic segments (`Data/Music/*.sgt`) driven by the script `SchoolTycoon.spt`.
Each segment plays whole WAVs (44.1 kHz stereo MS-ADPCM) on a beat grid. `SchoolTycoon.aud` is one
plain stereo output with no effects: any single stereo music bus is equivalent.

### 2.1 Segment playback rules

These are the rules the soundtrack depends on. A builder needs a music player that has one current
segment and at most one queued segment.

- One segment sounds at a time. Starting a new one replaces the current one, and also drops anything
  queued behind the current one.
- Each segment has a **start boundary**. It says when the segment may start, measured against whatever
  is playing at that moment:
  - **immediate**: start now.
  - **marker, else end**: start at the current segment's next marker. If it has no markers, start when
    the current pass of the current segment ends.
  - **marker, else bar**: start at the current segment's next marker. If it has no markers, start at its
    next bar line.
  - If nothing is playing, any segment starts at once.
- A segment can be **queued** to start the moment the segment ahead of it ends.
- A **looping** segment never ends, so nothing queued behind it ever plays. It stops only when another
  segment replaces it, or when everything is stopped.
- Music volume is in hundredths of a dB: 0 is full, -9600 is silent. A ramp is linear in those units
  over the given time.

Each segment's fields (boundary type, markers, length, repeats) are **measured**: they are read from
the data. What each boundary does is DirectMusic's standard behaviour. It is **likely**, and backed by
two hearings:

- Video C: menu C, then the map intro at C's end, then the queued loop.
- Video A: `Farm_T_2` began exactly 48.0 s after `FF_farm` started, which falls on a marker.

That a new segment drops anything queued is **likely** and unconfirmed.

### 2.2 Segments

Lengths come from each segment's header and tempo track, at 768 ticks per beat in 4/4. Playback stops at
the segment length even when the WAV is longer.

| Segment | Length | Repeats | Start boundary | Content |
|---|---|---|---|---|
| `music_menu_part_a` | 7.651 s | once | immediate | `menu_part_a` (7.652 s). No markers. |
| `music_menu_part_b` | 109.719 s | loops | marker, else end | `menu_part_b`. Markers every 6.857 s (16 beats at 140 bpm); the one at 34.3 s is missing. |
| `music_menu_part_c` | 18.817 s | once | marker, else end | `menu_part_c`. No markers. The "loading" music. |
| `menu_part_d` | 1.856 s | once | marker, else end | `menu_part_d`. The tutorial's lead-in. |
| `tutorial` | 60.000 s | loops | marker, else end | `tutorial`. No markers. |
| `intro_city` | 6.878 s | once | marker, else end | `city_intro` |
| `intro_farm` | 4.000 s | once | marker, else end | `farm_intro` (3.98 s) |
| `intro_beach` | 6.443 s | once | marker, else end | `beach_intro` |
| `ingame_city` | 54.857 s | loops | marker, else end | 140 bpm, 32 bars, 18 variations (table below). Markers every bar (1.714 s). |
| `ingame_farm` | 316.000 s | loops | marker, else end | 120 bpm, 8 variations (table below). Markers every bar (2 s). |
| `ingame_beach_1` | 90.201 s | loops | marker, else end | `beach_a`, 149 bpm. Markers every bar (1.611 s). |
| `ingame_beach_2` | 96.644 s | loops | marker, else end | `beach_b`. Markers every bar, as beach 1. |
| `ingame_beach_3` | 70.872 s | loops | marker, else end | `beach_c`. Markers every bar. |
| `ingame_beach_4` | 141.745 s | loops | marker, else end | `beach_d`. Markers every bar. |
| `trans_city_1` | 1.714 s | once | marker, else bar | `city_T_1` (one bar) |
| `trans_city_2` | 6.000 s | once | marker, else bar | `city_T_2`, whose WAV is 6.857 s long (see Open questions). |
| `trans_farm_1` | 8.000 s | once | marker, else bar | `Farm_T_1` |
| `trans_farm_2` | 4.000 s | once | marker, else bar | `Farm_T_2` |
| `trans_beach_1` | 3.221 s | once | marker, else bar | `beach_T_1` |
| `trans_beach_2` | 3.221 s | once | marker, else end | `beach_T_2` |
| `FF_city` | 41.143 s | loops | marker, else bar | `city_FF_1`, 140 bpm. Markers every 2 bars (3.43 s). |
| `FF_farm` | 48.000 s | loops | marker, else bar | `Farm_FF_1`, 120 bpm. Markers every 4 bars (8 s). |
| `FF_beach` | 12.886 s | loops | marker, else bar | 3 variations, `beach_FF_1`/`_2`/`_3`: a random first pick, then in order 1-2-3-1... The marker track is empty. |

The `FF_*` and `trans_*` segments are the **emergency theme** and its stings. They play during
disasters, not at game speed changes. **measured** (section 2.3).

**`ingame_city` variations.** Each variation is four slots of 13.71 s (8 bars). A slot holds one piece:
`city_A1`..`A11`, `B1`..`B3`, `D1`/`D2`, or a `C1`/`C2` piece that fills two slots (27.4 s).

| Var | Slot 1 | Slot 2 | Slot 3 | Slot 4 |
|---|---|---|---|---|
| 0 | A1 | A2 | A3 | B2 |
| 1 | A4 | A6 | A10 | B3 |
| 2 | A3 | A6 | A3 | B2 |
| 3 | A8 | A3 | A5 | B1 |
| 4 | A9 | A6 | A8 | B1 |
| 5 | A1 | A5 | A4 | B3 |
| 6 | A2 | A1 | A3 | A11 |
| 7 | A8 | A6 | A7 | A9 |
| 8 | A2 | A10 | A7 | A4 |
| 9 | A5 | A7 | A11 | A9 |
| 10 | A1 | A2 | A3 | D1 |
| 11 | A8 | A2 | A3 | D2 |
| 12 | A9 | A5 | A10 | D1 |
| 13 | A4 | A2 | A1 | D2 |
| 14 | A4 | A7 | C1 (slots 3-4) | |
| 15 | A11 | A10 | C2 (slots 3-4) | |
| 16 | A8 | A9 | C1 (slots 3-4) | |
| 17 | A10 | A7 | C2 (slots 3-4) | |

**`ingame_farm` variations.** Each variation is six sections, starting at 0, 60, 116, 152, 212 and
260 s. The section lengths are 60, 56, 36, 60, 48 and 56 s. Each piece comes in a `_1` and a `_2` take.

| Var | 0 s | 60 s | 116 s | 152 s | 212 s | 260 s |
|---|---|---|---|---|---|---|
| 0 | A_1 | B_1 | C_1 | AA_1 | CC_1 | BB_1 |
| 1 | A_2 | B_2 | C_2 | AA_2 | CC_2 | BB_2 |
| 2 | A_1 | B_2 | C_1 | AA_2 | CC_1 | BB_1 |
| 3 | AA_1 | BB_1 | C_1 | A_1 | CC_1 | B_1 |
| 4 | A_2 | B_1 | C_2 | A_1 | CC_1 | BB_2 |
| 5 | AA_2 | B_1 | C_1 | AA_1 | CC_2 | B_1 |
| 6 | AA_1 | B_1 | C_1 | A_1 | CC_1 | BB_1 |
| 7 | AA_2 | B_2 | C_2 | A_2 | CC_2 | B_2 |

For `ingame_city` and `ingame_farm`, a variation is picked at random when the segment starts.
**measured** (data). Picking again
on every repeat is DirectMusic's usual behaviour for a looping segment. **likely** (not proven; see Open
questions). Video C heard farm variation 7: `Farm_AA_2` for exactly 60 s, then `Farm_B_2`. **measured**

### 2.3 What plays when

The music player keeps the following state:

- a **mode**: menu (at launch), city, farm, beach or emergency;
- two flags, **faded** and **ducked** (both off at launch);
- whether the menu music has been started yet;
- whether the loading music has been requested since the menu music last started.

The game drives it through a fixed set of calls, named here as the game names them. The table gives what
each call does.

| Call | Effect |
|---|---|
| `DM_volume` | Set the music volume to the MUSIC slider's value, at once. |
| `DM_music_menu` | If the menu music has been started before, first set the volume to the slider value at once. Then clear the loading request, set mode menu, and start `music_menu_part_a` (immediate, so it cuts whatever plays). As part A starts, part B is queued behind it, unless loading has been requested in the meantime. So B starts the moment A ends (7.65 s) and loops. |
| `DM_music_load` | Mark loading as requested, then start `music_menu_part_c` at its boundary: B's next marker (at most 6.86 s away), or A's end if A is still playing. Nothing is queued behind C, so silence follows when it ends, unless something else was asked for. |
| `DM_music_tutorial` | Start `menu_part_d` at its boundary, then queue the `tutorial` loop behind it. The mode is unchanged. |
| `DM_city_music`, `DM_farm_music`, `DM_beach_music` | Only act in mode menu or emergency. From menu: start the map's `intro_*`, then queue its in-game loop. From emergency: start the map's `trans_*_2`, then queue its in-game loop. The mode becomes the map. In a map mode the call does nothing. Beach's loop is a fresh uniform random pick of `ingame_beach_1`..`_4` at each such call; that loop then repeats until replaced. |
| `DM_FF_music` | Set the volume to the slider value at once and clear faded. Then, only in a map mode: start the map's `trans_*_1` at its boundary, queue the map's `FF_*` loop behind it, and set mode emergency. In menu or emergency mode only the volume changes. |
| `DM_volume_fade_out` | Outside emergency mode: ramp the volume to silent over 5000 ms and set faded. In emergency mode it does nothing. |
| `DM_volume_fade_in` | If not ducked: ramp the volume to the slider value over 3000 ms. Always clears faded. |
| `DM_volume_duck_out` | Outside emergency mode: if not faded, silence at once; set ducked. |
| `DM_volume_duck_in` | Outside emergency mode: if not faded, set the slider volume at once; clear ducked. In any mode, if the volume is below the slider value and not faded, restore it. |
| `DM_reset_duck_fade` | Clear both flags. The volume does not change. |
| `DM_stop_everything` | Stop all music at once. The mode does not change. |

All of this is **measured** from the music data. In short: a duck is an instant mute and an instant
restore, and a fade is a 5 s ramp down and a 3 s ramp up. A duck while faded leaves the volume alone. A
fade-in while ducked stays silent until the duck-in. The emergency theme ignores fades and ducks, and
starting it cancels a fade, so it always plays at the slider's full volume.

**When the game makes each call.** Timings are wall-clock seconds at 1x speed.

| Situation | Calls | What is heard | Mark |
|---|---|---|---|
| Launch, logos, intro movie | none; the music system is not even loaded yet | silence | measured |
| Main menu first appears | `DM_volume`, then `DM_music_menu`, in the same instant | menu A, then menu B looping | calls measured; sound likely |
| Play, Instant Action, Challenge, Load Game screens, Back | none | menu B keeps looping | measured |
| Settings screen opened | `DM_reset_duck_fade` | no change | measured |
| Music slider moved | on every change: new volume, then `DM_volume` | instant level change | measured |
| START pressed (Instant Action on any map, a challenge, Load Game > Start) | `DM_music_load` within 0.5 s of the click | menu C at menu B's next marker, once (18.8 s). Video C: C began about 1 s after START. | measured |
| World finished loading, just before the HUD shows | the map's `DM_*_music`, with no stop before it | the map intro waits for C to end, then the in-game loop follows. Video C: C at 0:05.53, `farm_intro` at 0:24.29 (C's end), the farm loop at 0:28.29 (intro + 4.00 s). | measured |
| Tutorial (Play > Tutorial), first page shown | `DM_music_tutorial` | menu D at B's next marker, then the tutorial loop | call measured; sound likely |
| Tutorial pages, and its game view | none (the tutorial has no map music) | the tutorial loop continues | measured |
| QUIT on a tutorial page | `DM_music_menu` | menu A, then B | measured |
| Each new school day (see 2.4) | from Day 2: `DM_volume_fade_in` at the day change, `DM_volume_fade_out` 30.0 s later. Day 1 is shifted (2.4) | 3 s fade up, 30 s of music, 5 s fade down, silent until the next day | measured |
| Speed lamps 1x/2x/4x, Pause button, Space, PAUSE overlay | none | music unaffected by speed and pause | measured |
| Disaster starts (tornado, fire, food poisoning seen) | `DM_FF_music`, often twice in the same instant, then every ~5 s while it lasts | `trans_*_1` at the in-game loop's next bar marker, then the `FF_*` loop at full slider volume. Video A: `Farm_FF_1` from 0:46:52, tornado at about 0:47:00. | calls measured; sound likely |
| Disaster over | the map's `DM_*_music`, 2-3 times within about 10 s; only the first does anything | `trans_*_2` at the FF loop's next marker (farm every 8 s, city every 3.43 s; beach has none, so at the end of the current 12.9 s pass), then the in-game loop (Beach: a new random pick). Video A: `Farm_T_2` at 0:47:40.2, exactly 48.0 s (6 markers) after `FF_farm` began. A whole episode lasted about 55 s. | calls measured; sound partly measured |
| Newspaper, finance panel, building card, hire panel, zoom and rotate drop-downs, Save Game screen | none (no duck) | no change | measured |
| Bankruptcy notices ("3 days left", modal) and "Sorry, you failed" | none; the day fades continue between notices | no change | measured |
| QUIT on the failed notice | `DM_music_menu` | menu A, then B | measured |
| Challenge passed | not reached in the reference runs; in video C the in-game loop plays on at the same level through the first 5 s of the dialog | no change | likely |
| Credits screen | none | menu B continues | measured |
| Exit Game > ARE YOU SURE > YES | `DM_music_menu` alone, 1.6-1.9 s after YES | menu A cuts the map music, then B. The volume is restored to the slider value, so quitting in the silent part of a day brings the menu music back at full level. | call measured; sound likely |
| Switching map | exit to menu, then START on the other map | the new map gets its intro, since the mode is menu again | measured |
| Loading a save from the main menu | as START: `DM_music_load`, then the map's call | as START; then the day fades | measured |
| Window loses or regains focus | none | (the whole game's sound goes silent while unfocused, outside the music logic) | likely |

Never called in any situation tried: `DM_stop_everything`, `DM_volume_duck_out`, `DM_volume_duck_in`.
**measured** over the situations listed above.

**Do not hard-code delays.** In-game music begins about 18.8 s after START (plus the wait for B's next
marker) because the map intro waits for menu C to end. If loading takes longer than C, nothing is playing
when the map call comes, and the intro starts at once. Implement the boundary rule, not a fixed delay.

### 2.4 Day fades

In an established school the music plays for only part of each day **measured** (6 cycles at 1x, exact to
±0.1 s, in three schools: 52 students, the same save cut to 8 students, and challenge e004 with 11
students):

- The day number goes up (the daily income is added): fade in over 3 s.
- 30.0 s later: fade out over 5 s.
- The remaining 70.0 s of the 100 s day are silent.

These are the `simulation.ini` lengths: `LengthOfDay` 100, `LengthOfBreaks` 30, `LengthOfClasses` 70.
Whether the music window is the break and the silence the classes is **likely** (only the timing is
measured). At higher speeds the same calls come on the faster schedule, sometimes as out/in pairs a few
ms apart. This fits the near-silent in-game music in videos A and B.

A new school **measured** (the original with the disc's own DirectMusic, heard, not only the call log):

- Day 0 makes no day-fade calls: the in-game theme plays at full level through Day 0.
- The first building sends the school bus, and Day 0 ends when it arrives (`challenges.md`, Day 0: 11 s on
  Farmland). Measured on Farmland: first classroom at 57.1 s, `DM_volume_fade_in` at 59.2 s (nothing is
  faded, so nothing changes), `DM_volume_fade_out` at 68.2 s, which is the Day 0 -> 1 change.
- Day 1 is shifted: fade out at the Day 0 -> 1 change, fade in about 20 s later, fade out 30 s after that,
  then silent until Day 2.
- From Day 2 on: the rule above.

Video C (challenge "Relaxing 1st Day", a fresh school, days 0-2) kept the music at one level for 100 s
across two day changes. That does not happen on the disc build (probably another build or DirectX
version); ST-Neo follows the disc build.

### 2.5 Music slider curve

The slider sets the music volume in hundredths of a dB. Measured points follow, from the slider thumb's
x on the 800×600 screen. The track runs from about 33 to 232; v is the approximate slider value, taken as
(x − 40) / 200 so that the default 0.5 sits at x 140, where it was measured.

| Thumb x | v (approx.) | Measured | 40·log10(v) |
|---|---|---|---|
| 30 (far left) | 0 | silent (-100 dB) | silent |
| 60 | 0.10 | -38.2 dB | -40.0 dB |
| 90 | 0.25 | -26.9 dB | -24.1 dB |
| 120 | 0.40 | -17.6 dB | -15.9 dB |
| 140 (default) | 0.50 | -12.5 dB | -12.0 dB |
| 160 | 0.60 | -8.5 dB | -8.9 dB |
| 200 | 0.80 | -2.5 dB | -3.9 dB |
| 230 (far right) | 0.95 | -0.35 dB | -0.9 dB |

Rule: volume = 40·log10(v) dB, i.e. amplitude = v², with 0 silent. **likely** (within 3 dB of every
point). Whether SOUND EFFECTS and AMBIENT SOUND use the same curve is not measured.

## 3 Interface sounds

All files are in `Sounds/UI` unless noted; all are on the SOUND EFFECTS slider and non-positional.

Hover sounds play once when the pointer enters the widget, not while it rests there. A click after a
fresh move plays the hover sound first, then the click sound about 0.2 s later. Some clicks play the
hover sound again after the click (the widget re-enters its hover state): marked "+ hover again".
**measured**

"No UI sound" means no file from `Sounds/UI` or `Sounds/General` played; a person's or building's own
sound may still play (section 4).

### 3.1 Shell screens

Covers the main menu, Play select, Challenge, Instant Action, Load Game, Settings, Credits and the
in-game Save dialog.

| Action | Sound | Mark |
|---|---|---|
| Hover a big label button (PLAY, SETTINGS, RUN UPDATER, CREDITS, QUIT, Challenge Mode, Instant Action, Load Game, Back, BACK, START, DONE, Save dialog SAVE/BACK) | `rollover` | measured |
| Click a forward button (PLAY, SETTINGS, CREDITS, Challenge Mode, Instant Action, Load Game) | `downclick` | measured |
| Click a back button (Back, BACK on Credits/Challenge/Instant Action/Load, Settings DONE) | `back` | measured |
| Settings radio button: hover / click | `ingame_rollover` / `downclick` | measured |
| Settings volume slider handle: hover | `ingame_rollover` | measured |
| Settings slider drag and release | nothing more | likely |
| Challenge tab (1-8 / 9-16 / 17-24): click | `ingame_rollover` + `downclick` | guess (once) |
| List rows (challenges, maps, saves, Save dialog): hover or click | silent | measured |
| START on Load Game or Instant Action: click | silent (only its hover `rollover`) | likely |
| Save dialog BACK: click | nothing heard | guess (once) |
| Skipping the splash or intro (Esc) | silent | likely |

### 3.2 In-game HUD

| Action | Sound | Mark |
|---|---|---|
| Hover a round HUD button: top bar (Buildings, Objects, Landscape, Paths, Hire Staff, Staff List, Student List, Building List, Graphs, Options) and bottom (Pause, Newspaper, View Objectives, View Banner History) | `alt_rollover_c` | measured |
| Click a top-bar button, opening its drop-down column | `ingame_downclick_a` | measured |
| Click the same button again, closing the column | `ingame_downclick_a`, or only `alt_rollover_c` again (about half each) | likely |
| Drop-down column entries (build groups, object groups, landscape groups, Paths/Terrain/Clear Area, hire categories, list categories, graph entries, Save Game/Exit Game): hover / click | `alt_rollover_b` / `ingame_downclick_b` | measured. A click on a build group (Restrooms) was silent once (guess). |
| Item tiles in an open row: hover | `alt_rollover_b` | measured |
| Click an Objects item (starts placement) | `buy` | likely |
| Click the building card's picture (starts building placement) | `buy` | guess (one weak match) |
| Click a Landscape item (tree) | `ingame_downclick_c` | likely |
| Click a building icon (pins the building card) | silent | guess |
| Building card: close X hover / picture hover | `ingame_rollover` / `alt_rollover` | likely |
| Nav box + / − / rotate left / rotate right: hover | `rollover` | measured |
| Nav box + or − click (zoom) | `rollover` | measured |
| Nav box rotate click | `ingame_downclick_a` (+ hover again, on rotate right) | measured |
| Nav box globe: hover and click | silent | measured |
| Speed lamps and Full Screen icon: hover | `alt_rollover` | measured |
| Speed lamp click: 1x / 2x / 4x | `ingame_downclick_a` / `_b` / `_c` | likely |
| Click the lamp already selected | silent | measured |
| Pause button: click that pauses / unpauses | `downclick` / `back` | guess / likely |
| Space key (pause toggle), Esc | silent | likely |
| Money box, star rating, Day and Students fields: hover | silent | measured |
| Focus arrow: hover | silent | likely |
| Focus arrow click; Full Screen icon click | not measured | |
| Selecting a building, object or person in the world | no UI sound | likely |

The `ingame_downclick_a`/`_b`/`_c` split belongs to the widget, not to chance: speed lamps always gave
a/b/c, top-bar buttons always a, column entries always b. **likely**

### 3.3 Panels, notepads, dialogs

| Action | Sound | Mark |
|---|---|---|
| Newspaper button click (opens the paper) | `downclick` (once `ingame_downclick_a`) | likely |
| Newspaper NEXT / BACK: hover / click (another issue) | `alt_rollover` / `turn_newspaper` | measured |
| Newspaper event buttons (Pep Rally ...): hover / click (opens the Events dialog) | `alt_rollover` / `downclick` | measured / likely |
| Events dialog PURCHASE / CANCEL: hover | `ingame_rollover` | likely |
| Events dialog CANCEL click | `back` | likely |
| Events dialog PURCHASE click | not measured | |
| Newspaper CLOSE: hover / click | `ingame_rollover` / `back` | measured |
| Objectives or Banner History: open with its button | `downclick`, then `ingame_rollover` about 0.4 s later | likely |
| Objectives or Banner History: close with its button again | `back` | likely |
| Notepad list Up / Down: hover / click | `alt_rollover` / `ingame_downclick_b` (+ hover again) | measured |
| Notepad list name rows: hover / click | no UI sound (a student click plays a voice, 4.1) | measured |
| Notepad list Close: hover / click | `ingame_rollover` / `back` | likely |
| Side-panel tabs (staff/student/building stats): hover / click | `alt_rollover` / `turn` | likely |
| Side-panel hand (M), Fire, Close: hover | `ingame_rollover` | measured |
| Side-panel Close click | silent | likely |
| Fire click (staff stats) | `fire` | likely |
| Decoration panel MOVE / SELL: hover | `alt_rollover` | likely |
| Decoration panel SELL click | `sell` | likely |
| Building panel SELL click | `sell` | guess (weak) |
| Hire panel previous / next candidate: hover / click | `alt_rollover_b` / `ingame_downclick_b` | likely |
| Hire panel Hire: hover | `alt_rollover` | likely |
| Hire panel Hire click | not measured (nobody was hired) | |
| Hire panel and Paths panel close X: hover / click | `ingame_rollover` / `back` | likely |
| Paths panel texture tile click | silent | guess |
| ARE YOU SURE? YES / NO: hover | `ingame_rollover` | likely |
| ARE YOU SURE? NO click | `back` | likely |
| ARE YOU SURE? YES click | silent (back to the main menu) | likely |

### 3.4 Building, placing, demolishing

| Action | Sound | Mark |
|---|---|---|
| Placement ghost: click on a valid spot, decoration (fountain placed, money charged) | `place_building` | likely (one clean match) |
| Placement ghost: click on a valid spot, building | unknown; see Open questions | |
| Placement ghost: click where it cannot go (red) | `cannot_do` | measured |
| Placement ghost: right-click rotate | silent | likely |
| Pointer onto the trash-can panel | `open_lid` | measured |
| Click the trash can (cancels the placement) | `destroy_building` | measured |
| Clear Area drag that removes trees or bushes | `bulldozer` (silent over empty ground) | likely |
| Dropping a staff member carried with the hand | `place_building` | measured (section 4.1) |

### 3.5 Interface sounds without a click

| When | Sound | Mark |
|---|---|---|
| Some ticker lines: "TORNADO!!!", an earthquake (about 2 s after Create Havoc), "A detention center needs to be built.", "Fire!!" | `popup` | likely. Which lines: see Open questions. |
| A building fire ("Fire!!" ticker) | `General/fire_alarm` | guess (one match 0.85; not heard in another fire) |
| School bell during play, with no click | `ringing_bell`, gain 0.48-0.73. Heard 30 s apart once (9.3 s and 39.1 s), and once in other 2-3 minute stretches. | likely sound; cause guess (the class or break change) |
| Star rating going up (about 11 s after a save loaded, while the rating settled) | `star_up` | guess |

### 3.6 Interface WAVs never heard

`close`, `close_lid`, `expand`, `debt`, `newspaper`, `star_down`, `stop_time` (and their `_hi` twins).
Guesses from names and context only:

| File | Guessed use |
|---|---|
| `close_lid` | pointer leaving the trash panel without clicking (counterpart of `open_lid`) |
| `close`, `expand` (0.17 s each) | the Full Screen viewport shrinking and expanding |
| `debt` | money going below 0 |
| `newspaper` | a new issue arriving |
| `star_down` | the star rating dropping |
| `stop_time` (3.7 s, very wide) | not pause (neither the Pause button nor Space plays it); perhaps a challenge's time limit running out |

## 4 World sounds

### 4.1 Voices

| Trigger | Sound | Behaviour | Mark |
|---|---|---|---|
| Select a student (a name click in the Student List) | `People/Students/<archetype>/select_*`, random pick | One voice per click, starting 0-1 s after it, gain about 1.0, not positional. No repeat while the student stays selected. 17 of 20 and 4 of 5 clicks played a voice; the rest were silent (see Open questions). Heard for MaleNerd, Rocker, Bully, MaleNormal. | measured |
| Select a teacher or other staff member (Staff List) | none | 8 tries, no voice | measured |
| Pick up a staff member with the hand (side panel "M") | `People/<Teachers or Employees>/<who>/dangle_*`, random pick | Repeats every 1.5-4 s while the person is carried; stops on drop, and the drop plays `UI/place_building`. Positional: the level follows the zoom (4.6). Heard for MaleCoach_2 and Principal. Lunch staff, janitors and the rest have `dangle_*` files too; students have none. | measured |
| A teacher teaching (clips `teach1`..`teach5`) | `teach_*`, from `.sndt` | Positional, radius 70, min 15 | data measured; never heard |
| Random chatter | none | In about 15 minutes of recordings no voice played without a selection or pick-up | measured |
| Fights, detention, expulsion, a student leaving | none, only the ticker `popup` | | likely |
| `fart_*` (Bully, MaleNerd, Rocker) | in no data file | never heard; perhaps an emote triggered by the program | guess |

The select voice can go through the interface (non-positional) path. `dangle_*` is a 3D sound at the
carried person.

Archetype folders: model `Nerd_Female` uses `Students/FemaleNerd`, `Nerd_Male` uses `MaleNerd`,
`Normal_Female` uses `FemaleNormal`, `Normal_Male` uses `MaleNormal`, and `Snob_Female` uses
`FemaleSnob`. `Bully`, `Cheerleader` and `Rocker` keep their names. `Teacher_Female01`..`03` use
`Teachers/FemaleTeacher_1`..`3`, `Teacher_Male01`/`02` use `MaleTeacher_1`/`2`, `Coach_Female01`/`02`
use `FemaleCoach_1`/`2`, `Coach_Male01`/`02` use `MaleCoach_1`/`2`, and `Principal` uses `Principal`.
**measured** (from the `.sndt` paths)

### 4.2 Sound triggers (`.sndt`)

64 files, 631 triggers. Plain text: `SOUND_TRIGGER_VERSION=1.400000`, `NumTriggers=N`, then N blocks of
`key=value` lines; the count always matches. **measured**

| Field | Meaning | Mark |
|---|---|---|
| `m_WavFilename` | Path from the game root. Strip any prefix up to `Data/`: 50 triggers carry leftover authoring prefixes such as `C:/Work/SchoolTycoon/` or `W:/SCHOOL_TYCOON/`. Match case-insensitively. A `*` means pick one matching file at random each time it plays. | measured (the random pick is heard in `select_*`) |
| `m_AnimationName` | The model clip that fires the trigger (`Computer`, `Arcade`, `Flu`, `Run_Panic`, `teach1`..`5`, `Sweep`, `Clean`, `Idle` ...). Case varies between files (`BaseBall`/`Baseball`, `teach2`/`Teach2`): match case-insensitively. | measured |
| `m_TriggerNameReference` | A label only. Several triggers share one. Nothing depends on it. | likely |
| `m_JointName` | Always `Scene` (581) or `Scene Root` (50): the model root. Sounds are not attached to bones. | measured |
| `m_AttachPosition` | Emitter offset in model space, in metres (trees 0,0,0; buildings up to 32, 28, 2.7). Matches the mesh's sound attach-point nodes. | measured |
| `m_LocalAnimationTriggerTime` | Seconds into the clip at which the sound starts. A clip with several triggers plays several sounds per loop: the basketball bounces at 0.36, 1.16, 1.98, 4.16 and 4.49 s, with falling volume. | measured |
| `m_bLooping` | 1 on 21 triggers: the music-room instruments (drums, flute, clarinet, tuba, trumpet, guitar), Bully's `table_saw_running`, Rocker's `rock_out_*`. The sound loops while the clip plays. | guess |
| `m_bFadesWithDistance` | Always 1: every `.sndt` sound is positional. | measured |
| `m_bStackablePlayedSound` | 0 on 498, 1 on 133. Mixed even for the same sound on different models (typing is 1 for Bully and the nerds, 0 for Cheerleader and Normal_Male). 1 = a new instance may overlap one still playing on this emitter; 0 = skip it while this emitter's sound still plays. | guess |
| `m_VolumeScalar` | 0.4-1.0, a gain on the sound (scratch 0.7, kicks 0.8, the later bounces 0.4-0.7). | likely |
| `m_OrthoRadius`, `m_MinOrthoRadius` | Range in the normal map camera. | likely |
| `m_PerspectiveRadius`, `m_MinPerspectiveRadius` | Range in the perspective cameras (the picture-in-picture and full-screen interior views, the meshes' baked cameras). The two pairs differ on only 4 sounds: JanitorsOffice 60/100 and 5/25, RollerCoaster 80/100 and 30/25, Snob baseball 10/100, Rocker `Sit_Flu` cough 35/100. | likely |

Radius model: full volume within Min, silent beyond Radius, falling in between. **guess** for the shape.
Min ranges from 2 to 30 and Radius from 10 to 200. The commonest pairs (Radius/Min) are 100/20 (91
triggers), 35/10 (90), 25/5 (88), 35/5 (55), 200/20 (46), 100/15 (38) and 100/25 (49).

**Data faults to tolerate.** The original stays silent on all of these. **measured**

- WAVs referenced but missing from the disc:
  - Bully `calculator_*` (18 triggers) and `sneeze_*`;
  - `drums` for Cheerleader, Normal_Female and Normal_Male (clip `Music2`);
  - MaleNormal `sneeze_*`;
  - the Principal's `teach_a`/`b`/`c_*` and FemaleTeacher_1's `teach_a`/`b`/`c_*`, so the principal
    and that teacher have no teaching voice.
- The nerds' `Flu` triggers point at `sneeze_*`, although the trigger is named `cough_*`. FemaleNerd
  `cough_0`/`_1` exist, but nothing references them.
- Many triggers use another archetype's folder: everyone's calculator is MaleNerd's, and the cell-phone
  sounds are FemaleNormal's. Treat the path as data; don't derive it.

**Triggers by model**

| Group | Model (triggers) | Sounds |
|---|---|---|
| Students | Bully (84), Cheerleader (90), Nerd_Female (28), Nerd_Male (109), Normal_Female (59), Normal_Male (90), Rocker (36), Snob_Female (31) | activity sounds by clip (Appendix A) |
| Teachers | Coach_Female01 (3), Coach_Female02 (3), Coach_Male01 (4), Coach_Male02 (3), Principal (3), Teacher_Female01 (3), Teacher_Female02 (3), Teacher_Female03 (6), Teacher_Male01 (9), Teacher_Male02 (11) | `teach1`..`teach5` → the person's `teach_*` (radius 60-70, min 15). Extras: MaleCoach_1 `rub_hands`; FemaleTeacher_3 `put_down`/`pick_up` on `idle`; MaleTeacher_1 uses MaleNerd's `calculator` on `teach3` (radius 25, min 2); MaleTeacher_2 `write` on `Idle` (4 per loop), `fish` on `fishsize`, `pants_pull` on `pantpull`. |
| Employees | Janitor (9), Landscaper (2), Maintenance (1) | Janitor `Clean` → 5 × `spray` then `wipe` (2.86-5.24 s); `Sweep` → 3 × `sweep`. Landscaper `Spray_High`/`Spray_Low` → `spray`. Maintenance `Fix` → `fix`. All radius 100, min 12-15. No `.sndt` for lunch staff. |
| Trees | 39 files, 1 trigger each | Clip `Clean` (presumably the landscaper trimming; guess), at 0.01-0.02 s, radius 100, min 25: palms → `Buildings/TREE_palm`; aspens → `tree_aspen`; maple and oak → `tree_maple_oak`; pines → `tree_pine`. |
| Building exteriors | English_large (2), JanitorsOffice large and medium (1 each), RollerCoaster (1) | Clip `Idle`: a random `Buildings/ENGLISH_loop_perp_*` at two points; `JANITOR_LARGE_loop_perp` / `JANITOR_MEDIUM_loop_perp`; `ROLLER_COASTER_loop_perp`. |

### 4.3 Building sound keys (`Data/Buildings/*.ini`)

Per building section: `Select=` (63 buildings), `LoopWindow=` (35), `LoopPerspective=` (32). 44 of the
files they name are missing from the disc: most Math, Music medium/small, Biology medium/small, the
Workshop loops, all Bathroom loops, the Halfpipe and Landscaping loops, `cafe_loop`,
`roller_coaster_loop`, `burger_loop_perp`, and `golf_loop_.wav` (a typo). Vending and pop machines use
`*` (`vendingmachine_*_click`, `popmachine_*_click`): a random pick. `FOUNTAIN_1`..`6_loop_perp` are
referenced nowhere. **measured** (data)

| Key | Behaviour | Mark |
|---|---|---|
| `Select=` | Plays once when the building is selected from the Building List (`BIOLOGY_LARGE_click` gain 1.0, `BASEBALL_FIELD_click` 1.0, `COMPUTER_LARGE_click` 0.69). Not positional. A world click that selects the building plays it too (Deluxe Chemistry 5 times, Large Tennis Court once; an earlier "did not" was wrong), and so does placing one, which auto-selects it (Q7). | measured |
| `LoopWindow=` | Loops back-to-back only while the building is shown in the full-screen interior view, from about 2 s after entering until leaving, at gain 0.5-0.6 wherever the camera is (`COMPUTER_LARGE_loop`, 1.87 s, three times). Not heard in the picture-in-picture panel. Silent for an empty Biology classroom in both views. | measured; "needs a class in session" a guess |
| `LoopPerspective=` | Never heard (`COMPUTER_LARGE_loop_perp` not found even at a low threshold). The `*_loop_perp` files that do play are the four `.sndt` exterior emitters above. | measured not heard; purpose unknown |

All three are on the SOUND EFFECTS slider. **measured**

### 4.4 Events

| Event | Sound | Mark |
|---|---|---|
| Hurricane (Create Havoc) | `General/hurricane` starts 0.2 s after the click, then about 15 s of loud wind and rain that matches no disc WAV (perhaps layered or synthesised). SOUND EFFECTS slider. | likely |
| Tornado | `General/tornado` loops back to back (6.6 s) while the tornado is on the map, positional, gain 0.04 at the default zoom and 0.13-0.17 two steps in (section 6, answer 10). The ticker `popup` plays. | measured |
| Earthquake | `earthquake` once from the "EARTHQUAKE!!!" line, gain about 0.3, not positional; the ticker `popup` plays about 2 s after the click. | likely |
| Building fire | `fire_alarm` once (3.5); `fire_level_2` as a weak positional loop at each burning building (`_3` and `_1` not used: which level when is unknown, section 6, answer 9). | likely |
| School events (dance, pep rally, science fair) | `event_dance`, `event_pep_rally`, `event_science_fair` never heard. A bought Pep Rally played nothing in the next ~2 game minutes at 4x. | not measured |
| Ticker line | `UI/popup` (3.5) | likely |
| Class bell | `UI/ringing_bell` (3.5), SOUND EFFECTS slider | likely |
| Panic running (`Run_Panic`, radius 100, min 25) | each archetype's `panic` from `.sndt`; probably the reaction to tornado or fire | data measured; use guess |

### 4.5 Ambience and birds

The map's ambient sources are the terrain mesh's sound nodes (`docs/formats.md`, type 62 `sound`): a
looping bed or weighted random one-shots with mean delays (birds 25-45 s, chickens 30/45 s, city 25 s).

| Sound | Behaviour | Mark |
|---|---|---|
| `General/beach_ambience` | A loop on the Beach map, heard everywhere, gain 0.5-0.7 at default zoom. AMBIENT slider. | measured |
| `General/outdoor_pop_a`, `_b` | Crowd murmur every 10-50 s, heard everywhere, gain 0.5-0.7 at default zoom. AMBIENT slider. | measured |
| `General/indoor_pop_a`..`d` | Never heard; perhaps the interior views with students. | guess |
| `General/bird_1`, `_2`, `_5`, `_11` | Random birds, heard about 1.8× louder than the file. The other birds (`0`, `3`, `4`, `6`-`10`, `12`) were never heard. | likely; slider in Open questions |
| `city_ambience`, `car_0`..`2`, `chickens_0`/`_1` | Never heard (no City or Farmland ambience recorded). | not measured |

One steady background bed on the Farmland save matched no General file. It is probably the building
loops or the people sounds. **guess**

### 4.6 Distance and zoom

Measured with a carried staff member (`dangle_*`) held under the cursor while zooming. Gains are against
the file's own level:

| Zoom | Gain |
|---|---|
| 2 steps in | 0.52-0.53 |
| 1 step in | 0.29-0.33 |
| default | 0.16-0.22 |
| 1-3 steps out | falling to 0.08-0.10 at 3 steps out |

So in the map camera a positional sound sits at about 0.2 of full volume at the default zoom. It grows
about 1.7× per zoom step in, and falls to about 0.1 three steps out. **likely** (the steps lagged on a
loaded machine).

The camera's distance or zoom drives the level, not only the source's place on screen. Sounds far from
the screen centre still came through at 0.01-0.08 (soccer, vending), as the large radii suggest.
**likely**

In the perspective views, a baseball hit next to the full-screen camera played at 1.0, and vending
machines beside the field at about 0.02. A building's `LoopWindow` plays at 0.5-0.6 regardless of
position. **measured**

The curve's exact shape, and what Min and Radius mean in metres, are not measured. Use the `.sndt` radii
as the spec, with inverse-distance falloff: full inside Min, silent beyond Radius. **guess**

## 5 What ST-Neo has and what to build

**Already there**

- `game/audio/music_director.gd` (M8-2): the music player of section 2, autoloaded as `Music`. It carries the
  segment table of 2.2 as constants and has one method per call of 2.3 (`music_menu()`, `map_music("farm")`,
  `ff_music()`, `volume_fade_out()`...). The volume is relative to the MUSIC slider, which the "Music" bus carries.
  The shell calls it when the main menu first appears, for SETTINGS, the tutorial and its QUIT, START, the world
  loaded (the map comes from the scenario's `[AUDIO] InGameSound`) and the exit to the menu. `world_view.gd` adds
  the day fades and the emergency theme: a Create Havoc disaster, a burning building or food poisoning's victims
  still at school; fires and food poisoning are over at the day end, when the burnt buildings and the sick are gone.
  The day fades follow `SchoolClock`'s day change, whose Day 0 ends when the bus arrives (THE-131). It plays the
  importer's QOA copies (`docs/formats.md`, Music); an import older than 17 stays silent.
- `game/importer/sgt_extract.gd`: dumps the WAVs embedded in each `.sgt` (`import_job.gd` `_import_sgt`).
  It does not read segment length, start boundary, markers, tempo or the city and farm variation
  layouts. Section 2.2 gives all of these, so the director can carry them as a constant table, or the
  importer can be extended to read them.
- `game/importer/ms_adpcm.gd`: decodes the music WAVs (MS-ADPCM).
- `game/viewer/audio_catalog.gd`: lists the imported sounds and loads any WAV/OGG as an `AudioStream`.
- `game/world/ambient_sound.gd`: the map's type-62 sources (loop beds and weighted random one-shots,
  inverse-distance falloff), placed by `world.gd`. It plays on the default bus.
- `.sndt` files are imported to JSON already (`import_job.gd` `_KV_EXTS`, `KvText`). Nothing reads them
  at runtime.
- `game/util/user_settings.gd`: a `ConfigFile` holding the intro flag, the display settings, the three
  volumes (0..1, stored under `[volume]`) and Detail. The shell's sliders edit the volumes, live on the
  Music, SFX and Ambient buses (`default_bus_layout.tres`), with the section 2.5 curve. Detail is
  `UserSettings.audio_detail()`, the same radio as the shadow size; `AudioCatalog.path_for_detail()` picks
  the `_hi` file for interface, world and voice sounds.
- Interface sounds (item 3): `UiWidget.hovered` is re-emitted by `UiScreen.widget_hovered`, and
  `game/ui/ui_sounds.gd` holds the section 3 table (screen key, widget name, container) and the one
  player on the SFX bus. Entries marked guess or never heard, and rows the doc doesn't cover, are silent.
- Audio buses Music, SFX and Ambient exist (`game/default_bus_layout.tres`). `AmbientSound` plays on Ambient.
- Hooks for the director and the sounds:
  - `SchoolClock.day_ended`;
  - `SchoolEvents.started`/`ended` for tornado, earthquake and hurricane;
  - `SchoolEvents.fire_started`;
  - `SchoolHealth.food_poisoning`;
  - `banner_ticker.changed`, `SchoolNews.issued`;
  - the shell's screen changes, START, and Exit.
- Fires and food poisoning have no "over" signal yet. The emergency theme's return needs one.

**To build** (one ticket each)

1. **Volume buses and settings.**
   - Buses Music, SFX and Ambient.
   - Three volumes in `UserSettings`, defaulting to 1.0, 0.5 and 0.7, using the curve in 2.5.
   - Detail in `UserSettings`, used to choose the `_hi` files.
   - Enable the shell's sliders and Detail radio.
   - Put `AmbientSound` on the Ambient bus.
2. **Music director.** An autoload player with one current and one queued segment.
   - Implement the boundary rules (2.1), driven by the segment table (2.2), with the variation picks.
   - Model the mode and the faded and ducked flags (2.3) and the day fades (2.4).
   - Wire it to: main menu shown, START, world loaded, tutorial, exit to menu, day change, and disaster
     start and end.
   - Implement `DM_music_menu`'s restore-volume rule.
   - Test it with a fake clock: menu C → intro at C's end → loop; the emergency round trip at the next
     marker.
3. **Interface sounds.**
   - Add a hover signal to `UiWidget` and re-emit it from `UiScreen`.
   - Add a per-screen table of widget → (hover sound, click sound) from section 3.
   - Play through one non-positional player on the SFX bus, picking `_hi` by Detail.
   - Cover the non-click sounds: `popup` on ticker lines, `cannot_do`, `open_lid`, `destroy_building`,
     `place_building`, `sell`, `fire`, `turn_newspaper`.
4. **`.sndt` triggers.**
   - Per model, map clip → triggers.
   - Fire each trigger when its clip reaches the trigger time (each loop).
   - Play through an `AudioStreamPlayer3D` at the attach offset, on the SFX bus, with the volume scalar
     and the radius pair of the active camera.
   - Do random picks for `*`, and honour the looping and stacking flags (4.2).
   - Skip missing files silently.
5. **Voices and building sounds.**
   - `select_*` on selecting a student from the list.
   - Repeating `dangle_*` while a staff member is carried, and `place_building` on the drop.
   - Building `Select=` on a Building List pick.
   - `LoopWindow=` while the full-screen interior is open.
   - The `.sndt` exterior loops.
   - `hurricane` on Create Havoc.
6. **Disaster and fire sounds** (done in `WorldSounds`, driven by `SchoolEvents`): the tornado loop at the
   tornado, the earthquake once, the hurricane loop until it ends, a `fire_level_2` loop per burning building.
   The tornado and fire loops use `SoundTriggers.gain()` and `zoom_gain()`; their radii and the fire's level are guesses.

## 6 Open questions

1. **Day fades in video C.** *Answered (follow-up study):* the switch is not in the game state. The same fresh
   challenge fades in the original from the **first classroom placed**; Day 0 makes no music calls (the theme plays
   on at full level). On the first day the music fades out at the Day 0→1 change, returns about 20 s later for 30 s,
   then is silent until Day 2; from Day 2 the usual rhythm (in at the day change, out 30 s later). Heard with the
   disc's own DirectMusic, not only logged. Video C's flat Day 1 is likely another build or DirectX runtime: follow
   the oracle. Student count, day number, challenge mode and "first days" are ruled out. **measured** Still
   unknown: what the 20 s Day 1 offset is tied to. The music director follows this (2.4).
2. **Is the 30 s music window the break?** Only the timing (fade in at the day change, out 30 s later)
   is measured.
3. **Variation re-picks.** Do `ingame_city`, `ingame_farm` and `FF_beach` pick a new variation on every
   repeat, or keep the first? No recording covers a full 316 s farm pass.
4. **`trans_city_2` tail.** Its WAV (6.857 s) is longer than the segment (6.0 s). Does the last 0.86 s
   ring on under `ingame_city`, or is it cut?
5. **Ducks.** No dialog tried used the duck calls. Not tried: interior (3D room) views, event purchases,
   challenge results, Run Updater, Credits.
6. **Music actually heard.** The music sequencing comes from logged calls plus the
   reference videos. Only the menu music, the farm load-intro-loop chain and the farm emergency stings
   were actually heard.
7. **Building placement sound.** *Answered:* placing a building plays `place_building` (gain about 1.0,
   0.6-0.7 s after the click), like a decoration. The new building is auto-selected, so its `Select=` file plays
   at the same moment (gain 0.55-0.86) when it has one. The earlier miss was the two overlapping. **measured**
8. **Which ticker lines play `popup`.** *Answered:* alert lines only. `popup` with "A detention center needs to
   be built.", "Food poisoning in the cafeteria!", "TORNADO!!!" and "EARTHQUAKE!!!". "Fire!!" plays `fire_alarm`
   instead. Silent: every "Student leaves school" reason, good/boring teachers, not enough entertainment, hire
   maintenance, new newspaper, event offers, the Welcome line. **measured**. "Unlocked New Building" is likely a
   popup line (one case); "A new teacher/coach is required" unchecked; some repeats 2-5 s apart were silent
   (rule unknown).
9. **Fire sounds.** *Answered:* `fire_alarm` plays once when "Fire!!" appears (4 clean cases, **measured**).
   `fire_level_2` and `_3` are weak positional loops while a building burns (**likely**; which level when is
   unknown).
10. **Disaster sounds.** *Answered:* they all play, quietly and positionally (louder zoomed in), on the SOUND
    EFFECTS slider; they were missed under the old 0.6 match threshold. `tornado.wav` loops back to back (6.6 s)
    while the tornado is on the map, gain 0.04 at default zoom, 0.13-0.17 two steps in (**measured**).
    `earthquake.wav` at gain about 0.3 for 16-20 s from "EARTHQUAKE!!!" (**likely**). `hurricane.wav` loops
    (**measured**). With all three sliders at 0 the whole run was digital silence.
11. **Birds' slider.** *Answered:* AMBIENT. Ambient only: a bird about every 30 s (21 in 440 s, gain about
    0.95); SFX only: none in 240 s; Music only: silence between the music windows. **measured** (the old lone
    `bird_5` with Music up stays unexplained).
12. **Student voice on a world click.** *Answered:* yes. A world click that selects a student plays that
    student's `select_*` voice, 0.5 s after the click, gain about 1.0 (4 of 4). A building's `Select=` plays on a
    world click too (see 4.3). **measured**
13. **Missing select voices.** *Answered:* no cooldown (five students 1.3 s apart all spoke). Clicking the
    student who is already selected plays nothing (3 of 3); selecting another and back speaks again. Students who
    had already left never opened a panel, which explains the earlier misses. One miss stays unexplained (19 of 20
    spoke). **measured**
14. **Class bell cadence.** Heard 30 s apart once, then rarely. Does it follow the 70/30 class/break
    schedule? The ring and the music fade-in may share a moment.
15. **`_hi` outside the interface.** Is the Detail rule the same for building, General and people
    sounds?
16. **`LoopPerspective=`.** It never played. Another camera mode, or unused?
17. **`LoopWindow=` and occupancy.** Does it need a class in session?
18. **Radius curve.** The falloff shape (linear or inverse), what Min and Radius mean in metres, and how
    the zoom maps to distance.
19. **Stacking and looping flags.** `m_bStackablePlayedSound` and `m_bLooping` were never observed.
20. **Slider curves.** Music: a few points only. SOUND EFFECTS and AMBIENT: not measured.
21. **Never heard.**
    - Interface: `close`, `close_lid`, `expand`, `debt`, `newspaper`, `star_down`, `stop_time`.
    - General: `city_ambience`, `car_*`, `chickens_*`, `event_*`, `fire_level_*`, `indoor_pop_*`, most
      birds.
    - People: all `teach_*` lines, `fart_*`, VendingMachine `hit_*`, MaleCoach_1 `crack_neck`, tree and
      employee work sounds, most `.sndt` sounds.
    - Buildings: `FOUNTAIN_*_loop_perp`.
    - Events: the event-purchase click and its sound; the challenge-won and lost dialogs.

## How this was measured

The original ran locally under Wine as a reference instrument, never as part of ST-Neo:

- The game's output was recorded while a script clicked, hovered and zoomed, with time-stamped logs.
- The recordings were matched against every WAV on the disc by normalised cross-correlation. The
  matcher's self-tests found the planted WAVs at the right times and told mono from stereo `_hi` apart.
  "Gain" is the matched level relative to the file.
- The game's calls into its music script were logged with timestamps, with a screenshot at each call.
- The volume sliders were set by editing `settings.dat`.
- The music timings were checked against the soundtrack of the reference videos (`docs/reference-video.md`),
  matched against the 53 music WAVs.
- The segment, script, `.sndt` and INI data were read directly.

Nothing of the program was disassembled or decompiled.

The reference machine was slow and heavily loaded, so load times and the zoom-step gains are
approximate. The order of calls and the 30/70 s day rhythm do not depend on the hardware.

## Appendix A: `.sndt` student sounds by clip

Sounds are under `People/Common/` (activity sounds) or `People/Students/<archetype>/` (shown as
`Archetype/sound`). The models using each sound are in brackets. Wildcards and take numbers are left
off. The radius, trigger time and volume of each trigger come from the files themselves; read them
there, not from this table.

| Clip | Sounds (models) |
|---|---|
| `Academic1`, `Academic2` | Workshop `table_saw_running` (loop), `table_saw`, `table_saw_short` (Bully); MaleNormal `jump_up`, `jump_down`, `yell` (Normal_Male) |
| `Academic3` | Workshop table saw set (Bully); Chalkboard `write_chalkboard`, `wipe_chalkboard` (Normal_Male) |
| `Arcade` | PlayingArcade `arcade_game` (all but Snob_Female); FemaleSnob `play_arcade` |
| `Art_Goof1`, `Art_Goof2` | Bully `pound_fist`; Clap `clap` + Cheerleader `cheer`; MaleNerd `calculator` (Nerd_Male); FemaleNormal `cell_ring`, `cell_turn_on`, `cell_turn_off` (+ `cell_talkie_talk` on Goof2) (Normal_Female); Rocker `air_guitar` |
| `Athletic1` | Bully `pound_fist`; Soccer `bounce` (Normal_Male) |
| `Bad_Action` | Bully `pound_fist` |
| `BaseBall` | Baseball `hit` (Bully, Cheerleader, Normal_Female, Normal_Male); FemaleSnob `hit_baseball` |
| `BBall` | Basketball `ball_basketball_bounce` (all but Rocker), `ball_into_hoop` (Bully, Normal_Female), `ball_bounce_off_backboard` (Cheerleader, nerds, Normal_Male, Snob_Female) |
| `Biology` | Rocker `rock_out` (loop) |
| `Biology_Goof1`, `Biology_Goof2`, `Chemistry_Goof1`, `Chemistry_Goof2`, `Computer_Goof2`, `Sit_Goof` | Bully `spitwad` or `calculator`; Cheerleader `blow`, `pop_bubble`, `giggle`; MaleNerd `calculator` (Nerd_Male); FemaleNormal cell-phone set (Normal_Female, Biology_Goof1); MaleNormal `gameboy` (Normal_Male); Rocker `rock_out`, `air_guitar` |
| `CandyMachine` | VendingMachine `press_once`, `vend_candy` (all), `insert_coin` (Cheerleader, Normal_Female, Normal_Male), `press_multiple` (Bully) |
| `Chemistry` | Bully `hit_desk`; Chemistry `pour_liquid` (Nerd_Female, Normal_Female, Normal_Male); Chemistry `stir` (Rocker); FemaleSnob `stir` |
| `Computer` | KeyboardType `type` (most), `type_single` (Normal_Female, Snob_Female) |
| `Computer_Goof1` | KeyboardType `type` (Bully, Normal_Male); Cheerleader `blow`, `pop_bubble`; MaleNerd `calculator`; FemaleNormal cell-phone set; Rocker `rock_out` |
| `Detention` | Bully `hit_desk`; MaleNerd `calculator` (Nerd_Male) |
| `Entertainment1` | Bully `pound_fist`; VendingMachine `insert_coin`, PlayingArcade `arcade_game` (Normal_Male) |
| `Entertainment1_In` | `sneeze` (Bully, Nerd_Female, Nerd_Male, Normal_Male) |
| `Flu`, `Sit_Flu` | each archetype's `cough` (the nerds: `sneeze`) |
| `Food1` | VendingMachine `press_multiple`, `shake`, `vend_pop` (Bully); FemaleNormal `shreek`; Soccer `bounce` (Normal_Male) |
| `FoodFight_Hit` | FoodFight `hit` (Bully, Normal_Female, Normal_Male) |
| `FoodFight_Throw` | Bully `pound_fist`; FoodFight `flick_fork` (Normal_Male) |
| `FootBall` | Football `kick` (Normal_Male); FemaleSnob `kick_football` |
| `Good_ReAction` | Clap `clap`, Cheerleader `cheer` |
| `Halfpipe` | Rocker `ollie`, `land`, `skate` |
| `KickBall_In` | Soccer `kick` (all); Clap `clap` (Cheerleader) |
| `Lice` | Scratch `scratch` (all) |
| `MiniGolf` | Bully `pound_fist`; Golf `hit` (Normal_Female, Normal_Male) |
| `Music` (loop) | Bully `drums`, Cheerleader `flute`, FemaleNerd `clarinet`, MaleNerd `tuba`, FemaleNormal `trumpet`, MaleNormal `clarinet`, Rocker `guitar`, FemaleSnob `flute` |
| `Music2` (loop) | `drums` (Bully, Cheerleader, Normal_Female, Normal_Male; missing on disc except Bully's) |
| `NurseSpecific` | Bully `move_curtain`; NurseOffice `catscan`, `beep` (Normal_Male) |
| `Run_Panic` | each archetype's `panic` |
| `Sit_Clap` | Clap `clap` (Cheerleader, Normal_Male), Cheerleader `cheer`; Rocker `rock_out` |
| `Sit_Learn` | Bully `hit_desk`; Write `write`, `scratch` (Normal_Male) |
| `SodaMachine` | VendingMachine `press_once`, `vend_pop` (all), `insert_coin` (Normal_Male) |
| `Standing_Goof1`, `Standing_Goof2` | Bully `pound_fist`; Clap `clap` + Cheerleader `cheer`; MaleNerd `calculator`; FemaleNormal cell-phone set; MaleNormal `gameboy` (Goof1); Rocker `air_guitar` |
| `StopBall_In` | Clap `clap` (Cheerleader) |
| `Tennis` | Tennis `hit_ball` (Cheerleader, Normal_Female, Normal_Male, Snob_Female) |
| `WoodShop` | Workshop `screw` (Bully), `wrench` (Cheerleader), `hammer` (Nerd_Female, Normal_Female, Snob_Female), `manual_saw` (Normal_Male), `sand` (Rocker) |
| `WoodShop_Goof1`, `WoodShop_Goof2` | Bully `spitwad` (Goof1); Cheerleader `blow`, `pop_bubble`; MaleNerd `calculator`; FemaleNormal `hammer_desk`, `shreek`; MaleNormal `gameboy`; Rocker `rock_out` (Goof1) |
