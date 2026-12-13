# M11 — Modern UI parity (private builds 1.2 and 1.2.1)

**Done when** every function of the original HUD can be reached from the modern HUD with a finger, so a school can
be played start to finish in Chunky on a phone. The original UI is unchanged.

**Why:** on Android the default interface is Chunky, and the modern HUD had no way to lay paths, lawns or flowers,
no staff, student or building lists, no report card and no way to jump to a ticker message's place. The bug hunt
found it (THE-158 item 7).

## Decisions (the owner approved the plan, 2026-12-12)
- Paths get their own rail button, between Grounds and Staff (the original keeps decorations and painting apart).
- The lists go in one School window with tabs, opened by a new top bar button.
- The report card opens from the top bar's school block (name and stars).
- Left out: the original's box, line and smart path modes (the sim doesn't do them; the original's own menu
  disables them) and the six lawn swatches the sim can't paint.

## What was built (board tickets)
- **THE-165, Paths card and paint bar (Sonnet A).** `ModernPathsWindow` (Paths | Lawns | Clear Area, swatches from
  the player's import) and `ModernPaintBar` (the stroke's tiles and cost, Done) over the existing
  `WorldView.begin_paint` / `end_paint`. A pin on the ticker and F focus the message's place
  (`focus_ticker_location`). P and T open the card on Paths and Lawns. The rail fits all nine buttons at 1080p.
- **THE-166, School window (Sonnet B).** Staff, Students and Buildings tabs with the original's filters,
  Personalities and Thoughts. The list rules moved into `StatsLists.rows` / `averages` / `thoughts`, which both UIs
  call. A tapped row selects the person or building and moves the camera. Long filter rows wrap rather than clip.
  L opens it.
- **THE-167, School report (Haiku).** `ModernReportWindow`: the five report-card stats with their grades and the total,
  graded as the original HUD does. R or a click on the school block opens it.
- **THE-169, docs (Haiku).** PLAYING, touch and modern_ui.
- **THE-168, touch fixes found on the emulator (Sonnet A).** `TouchScroll`: a finger drag scrolls every modern list,
  buttons included. Also readable refusals ("Can't build there", "Not enough money"), the ST-Neo settings page laid out
  for phones (whole rows tappable, no Window options on Android), one scroller in the hire and building windows, and
  windows no longer squeezed above the ticker.
- **THE-170, hiring and moving under a modern theme (Sonnet B).** Drop mode was silent: the prompt and refusals went
  to the original HUD's status line, and the hire ghost started off screen. The paint bar now carries the prompt, a
  Cancel button and the refusal.
- **Lead:** the School report pins its Total row outside the scrolling body, so a phone shows it.

## Checks
- Renders on a headless `kwin_wayland --virtual` display at 1920x1080, 1920x1200 and 2400x1080 (phone), Chunky
  and Glass.
- On the Android emulator, in Chunky:
  - a path, flowers and Clear Area painted by touch, with money charged; Done ends painting;
  - the School window opens from the top bar, and a tapped building row selects it;
  - the report opens from the school's name;
  - a building placed and a teacher hired by touch;
  - the rail scrolls by a drag over its buttons.
  This run is where THE-168 and THE-170 came from.
- Each merge passed the plain and data suites with 0 failed.

## Accepted gaps
- Still no real phone; touch was tested on the emulator and with synthesised events.
- The default camera leaves much of a level's lot under the top bar on a phone; one pan reaches it.
- A tapped row centres its building on screen, where a window on the right covers part of it.
- The ticker pin was checked by tests only, not in a render or on the emulator: no message about a place came up in
  the short run.

## 1.2.1

A settings check on the emulator after the 1.2 tag found two things, fixed in 1.2.1:
- The original's buttons drew their hover art while `_hovered` was set. A finger never sends a mouse exit, so the
  last radio button tapped stayed lit whatever its setting. Under touch, `UiWidget` now skips hover art.
- THE-168 moved both settings page buttons to the bottom-right. On the original's Options page that put "ST-Neo
  settings..." against the Shadow Maps radio, so that button is bottom-left again. ST-Neo's page keeps its button
  bottom-right, clear of the notes.
