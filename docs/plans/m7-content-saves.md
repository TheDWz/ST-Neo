# M7 — Content and saves

**Done when** every challenge in the original can be started and completed (ROADMAP).

## What we had
- The world, building, people, interiors, events and every screen (M3-M6), but no way to keep a school: no save
  format, Load Game and the Save dialog drawn but inert, the Challenge screen and Tutorial empty.
- The original's content on the player's disc: 24 challenges (`Data/CHALLENGES`: an objective INI and an `.sts`
  school each), the building unlock table, the tutorial slideshow, and the original's own `.sts` saves.

## Phases
**A. Studies (oracle).** How the original runs challenges (objective types, sustain and the win, time limit and Time
Left, Day 0, pass/fail/bankruptcy screens, modifiers, best times), building unlocks, and the tutorial. Written up in
`docs/challenges.md`, `docs/unlocks.md`, `docs/tutorial.md`.

**B. Our own save format.** `to_dict`/`from_dict` per state holder, a versioned JSON file, the Save dialog and Load
Game; a reloaded school carries on identically (`docs/saves.md`).

**C. The original's `.sts` saves.** A reader for the original's save files (`importer/sts_reader.gd`), converted into
our save state; the importer converts the 24 challenge schools at import, and Load Game imports a player's own
`.sts` (`docs/saves.md` "From .sts").

**D. Challenges, unlocks, tutorial.** The Challenge screen (three tabs of eight, descriptions, check marks for best
times), `ChallengeRun` (objectives, sustain, the win, time limit, pass/fail/bankruptcy panels, modifiers, autosave),
building unlocks in the build menus, the tutorial slideshow.

**E. Measured follow-ups.** The star rating (`docs/star_rating.md`), daily income from it, and Day 0 as the school
bus's trip (THE-131); `.sts` person records v11+ and challenge fences' stored condition (THE-132, importer 15).

## Done
- All 24 challenges start from the Challenge screen and can be passed: `test_every_challenge_starts_and_can_be_passed`
  runs each one's objectives to the win on the player's import; the pass, fail and bankruptcy panels and their saves
  are tested. Two starts compared beside the original (Cheapskate Challenge, Get Rich Quick!!): same school, money,
  students, stars and Day 0.
- Saves: our format round-trips every state holder; Load Game lists our saves and imports the original's `.sts`.
- Unlocks follow what is standing, as the original's table says; the tutorial pages step through as measured.

## Accepted gaps
- A challenge opens at the map's start zoom; the original opens one or two zoom steps closer (probably a camera
  stored in the `.sts`, not decoded).
- Day 0 is a timer per map: no school bus is drawn yet.
- Which object kinds the `buildDecorations` objective counts (all decorations here), where a Windows install keeps
  `BestTimes.his`, and the other "Not yet known" items in `docs/challenges.md` and `docs/unlocks.md`.
- The challenge description's small text is thinner than the original's bold small text (M9, THE-133).
