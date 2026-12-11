# Tutorial: how the original plays it

Measured in December 2026 against the original running locally as a reference. Sources: the retail
`Data/UI/SHELL/TUTORIAL/Tutorial.ini` and `tutorial.bin`, the imported texts (`ui/tutorial.json`), the
existing reference shots (`uiref/shell/tutorial_*.png`), and a click-through in the original. This file
describes behaviour only.

## What it is

- **A slideshow on static art.** It is not a live game.
  - The "in-game" pages are a pre-rendered 800×600 picture of an empty Instant Action lot: the HUD shows
    $8000, Day 0 and 0 Students.
  - The menus that seem to open are separate pictures laid over it.
  - Nothing is simulated, no clicks reach a game, and the tutorial never waits for the player to do
    anything.
- A reference screenshot of page 5 matches tutorial.bin's `background0` pixel-for-pixel over 86% of the
  screen. The rest is the dialog box, the arrow and the menu pictures.
- The same shell music plays throughout (cue `DM_music_tutorial`).
- **Entry:** Play select → Tutorial.
- **Controls:** three small buttons under the text box: BACK (prev), QUIT and NEXT.
  - Page 0 has no BACK (reference shot `tutorial_first.png`: only QUIT and NEXT).
  - QUIT returns to the play-select screen at any time.
- Every page uses the same cream text box with a blue border, 242×170, with blue text (ComixHeavy 14) and
  a 10 px inset. The box moves per page (`DialogXCoord/YCoord`), and BACK, QUIT and NEXT move with it, at
  offsets (43,154), (115,154) and (187,154). Box positions:
  - (253,358) on pages 000-057;
  - (44,282) on 100-104;
  - (256,313) on 105-106;
  - (368,313) on 150-153;
  - (279,215) on 999.

## A page (stage)

Each `[NNN]` section of Tutorial.ini is one page, shown in numeric order: 000-007, 050-057, 100-106,
150-153, 999, so 28 pages. A page has:

| Key | Meaning |
|---|---|
| `Background` | Which full-screen picture: 0 = empty lot with the HUD; 1 = a classroom interior (unused); 2 = the shell menu backdrop; 3 = a built campus (unused); 4 = the School Gazette page. |
| text | `screenNNN` from the text table. With `TextAppend=1` the page's text is **added below** the previous page's text, so a numbered list builds up line by line. Without it, the box starts fresh. |
| `Sprites` | Which overlay pictures are shown on this page. The others are hidden. The full set is listed in `[Tutorial] Sprites`: BuildDropDown, BuildSlideOut, BuildDrop2, BuildDialog, PlaceBuilding, Objects, Trees, Paths, StaffDrop, HireStaffDialog, PlaceStaff. |
| `ShowArrow`, `ArrowXCoord/YCoord`, `ArrowFrame` | A blue pointer arrow. The frame picks one of 8 arrow arts: down, left, right and up, each large and small. |
| `HintXCoord/YCoord` | Where the "Hint" box sits. It shows only when `ShowHint` is 1 for that page, holding `hintNNN`. Stage 055 has coordinates but no `ShowHint` and no hint055, so no box. |
| `DialogXCoord/YCoord` | Text box position (see above). |

## The 28 pages

| Page | Picture and overlays | Text (key) | Arrow / hint |
|---|---|---|---|
| 000 | menu backdrop | screen000 "Welcome to the School Tycoon Tutorial!…" | none |
| 001 | lot | screen001 "…let's start by building a Small (Portable) Social Studies Building. Here are the steps:" | none |
| 002 | lot | + screen002 "1. Click the Buildings Button" | arrow at the Buildings button |
| 003 | lot + build column | + screen003 "2. Expand the Academic Building Slider" | arrow at Academic |
| 004 | lot + academic row | + screen004 "3. Mouse over the Social Studies Button" | arrow at Social Studies |
| 005 | lot + row + Portable variant | + screen005 "4. Select the Portable Button" | arrow; hint005 (locked buildings) at (523,346) |
| 006 | lot + row + building card | + screen006 "5. Click on the image of the building" | arrow at the card picture |
| 007 | lot + building placed | screen007 "6. and Click where you want to place the building." | hint007 (rotate / Shift-clone) |
| 050 | lot + building + Objects menu | screen050 "You can also buy decorative objects..." | arrow |
| 051 | + Trees menu | + screen051 "trees, shrubs..." | arrow |
| 052 | + Paths menu | + screen052 "paths and lawns." | arrow |
| 053 | lot + building | screen053 "But first, we should hire a teacher…" | none |
| 054 | lot + building | + screen054 "1. Open the Hire Staff Menu" | arrow at Hire Staff |
| 055 | + staff column | + screen055 "2. Select the Teacher Button" | arrow |
| 056 | + teacher hire dialog | + screen056 "3. Choose a teacher and click the Hire Button." | hint056 (teachers change each time) |
| 057 | teacher placed in classroom | + screen057 "4. Place your new teacher in the classroom." | arrow |
| 100 | lot | screen100 "Students should be arriving soon…" | none |
| 101 | lot | screen101 zoom/rotate buttons | arrow at the nav globe |
| 102 | lot | screen102 game speed | arrow at the speed lamps; hint102 (speed up for students) |
| 103 | lot | screen103 PAUSE | arrow at Pause |
| 104 | lot | screen104 "Clicking this button..." | arrow at Newspaper |
| 105 | Gazette | + screen105 "will open the newspaper…" | hint105 (coupons) at (506,337) |
| 106 | Gazette | + screen106 "Click the Close button to return to the game." | arrow at CLOSE |
| 150 | lot | screen150 challenge objectives button | arrow at View Objectives |
| 151 | lot | screen151 "Important messages will be shown in this area ..." | arrow at the ticker |
| 152 | lot | + screen152 "and archived in the message history here." | arrow at Message History |
| 153 | lot | screen153 the Focus Button | arrow at Focus |
| 999 | menu backdrop | screen999 "That's the end of the School Tycoon Tutorial…" | none |

- Arrow positions and frames are per page in Tutorial.ini. The "Bottom Right UI Overview" heading in the
  file has no pages.
- The arrow targets in the table are inferred from the text and the coordinates.

## Navigation and ending

- **NEXT** goes to the next page.
- **BACK** goes to the previous page and redraws its text. On a run of `TextAppend` pages it removes just
  the last added line. Measured: page 003 → BACK shows page 002's text, ending at "1. Click the Buildings
  Button".
- **Last page (999)**: the menu backdrop with "That's the end of the School Tycoon Tutorial…". This page
  has **no NEXT button**, only BACK and QUIT.
- **QUIT**, on this or any page, returns to the play-select screen (Challenge Mode / Instant Action / Load
  Game / Tutorial).
- Nothing is saved or unlocked by finishing the tutorial.

Shots, in `~/.local/share/st-neo-oracle/shots/`:

- `m7_t_p003.png`, `m7_t_back_p002.png` (TextAppend and BACK);
- `m7_t_p999.png` (last page, BACK and QUIT only);
- `m7_t_quit_end.png` (play-select after QUIT).

## Not yet known

- The exact arrow art for each `ArrowFrame` value. Frame 8 appears on pages with `ShowArrow=0` only.

