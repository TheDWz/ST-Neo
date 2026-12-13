# ST-Neo M4: Building

## Context
M3 (World) is done and pushed: the three maps load with sky, fog, shadows, ambient sound and the
original's camera. Neon's `BuildingCatalog` (`game/build/`) already loads all 114 buildable defs
(67 buildings, 47 decorations): cost, operating cost, bonuses, decay, locks, meshes, sprite names.

The roadmap's M4: place, rotate and remove buildings, paths, decorations and fences, with costs and
rules from the INIs; money, calendar and the school-day clock.
**Done when:** you can lay out a school, and the money matches the original for the same actions.

What the data already gives us (surveyed):
- **Footprints and placement data:** every building `.glb` has a `.nodes.json` sidecar with:
  - a `footprint` box (sizes in whole metres: 2×3, 8×8, 14×14, 18×18, 26×18), which means a 1 m grid
  - `unwalkable` boxes and a `gridentrance` point on the front edge
  - action points (M5 material)
  - The terrain's own sidecar has `camerabounds` (the ~200 m lot) and pre-placed footprint and
    unwalkable boxes.
- **`simulation.ini`** (imported as `simulation.json`):
  - TIME_VARS: class 70 s, break 30 s, day 100 s
  - INCOME_VARS: BaseDailyIncome 2000, DailyIncomePerStudent 250 ("scaled by star_rating+1.0"),
    BuildingSalesScalar 0.5
  - COST_VARS: salaries and events, M5 material
- **`GroundsKeeping.ini`:** per tile, PathCost 5, GrassCost 5, FlowerCost 10.
- **Starting money:** challenges set `StartingCash` (M7). Instant Action starts at $8,000, seen in the
  oracle, but no INI holds it: probably the executable. That's a constant, marked as a shortcut.
- **Build-menu art:** `ui/ingameui/buildmenu/_builddialog.bin/<n>.png` with a name index matching each
  def's `SpriteNameOfRender`. Display names are in `ui/building_friendly_name_text.json`.
  `game/viewer/catalog.gd::_load_friendly_names` already reads them.
- **Oracle:** the original runs locally under Wine (reference only, never the product): Farmland,
  Instant Action, Day 0, $8,000.

## Phases

**A. Rules data (→ DS, starts now)**
- `game/sim/sim_rules.gd`: a typed loader for `simulation.json` and `groundskeeping.json`, following
  the `BuildingCatalog` pattern (KvText, case-insensitive keys, "5.0f;" style numbers).
- A small `StringTable` lookup, moved out of `viewer/catalog.gd`'s friendly-name loader and reused
  there.
- Tests: fixture plus data.

**B. Placement core (me, critical path)**
- `game/build/lot_grid.gd`: a 1 m occupancy grid over `camerabounds`.
  - Footprint and unwalkable boxes come from the def's `.nodes.json`, rotated in 90° steps.
  - The terrain's own footprints, its unwalkable boxes and the lot edge are pre-blocked.
  - API: `can_place(def, cell, rot)`, `place`, `remove`, `instance_at(cell)`.
  - Pure logic with unit tests: overlap, rotation, edges.
- `game/build/placed_building.gd`: instances the exterior `.glb` (reusing World's attachment path), so
  shadows and particles come along.
- Placement origin convention: the footprint's min corner snaps to a cell, with the rotation pivot at
  the footprint centre. Check it against the oracle by placing one building there.

**C. Money and clock (me, then DS for tests)**
- `game/sim/school_clock.gd`: day counter, class and break phases from TIME_VARS, speeds 1×/2×/4× and
  pause (the HUD has these).
- `game/sim/ledger.gd`: money, plus a transaction log for checks.
  - Build: −cost. Sell: +cost × 0.5.
  - End of day: +income − operating costs.
  - The exact daily formula and when it applies come from the oracle (E), not guesses.

**D. Build mode in the world view (→ Neon, once B and C land)**
- A minimal functional build menu: groups, then items, each with its render image, name and cost.
  Money and day sit on a HUD strip.
- A ghost follows the mouse ray to the ground, snapped, tinted green or red. R or right-click rotates,
  click places, and a bulldozer tool removes.
- Uses only the B and C APIs. The original's actual panel layouts are M6.

**E. Oracle money checks (me)**
1. In the original:
   - Place a cheap building (soda machine), sell it, then a classroom.
   - Lay paths, grass and flowers.
   - Let days pass at 0 students.
   - Screenshot money after each step.
2. Write the numbers into `docs/plans/m4-building.md`.
3. Encode the same action sequence as a headless test (`test_money_oracle.gd`) that must reproduce
   them.
4. Also check:
   - placement rules: whether a building needs path access to its `gridentrance`, and whether it can
     sit on existing paths
   - the path tile size

**F. Paths, grass, flowers, fences (me for the format, DS/Neon for the painting tool)**
- Grounds keeping: paint tiles at their per-tile cost, drawn as a ground overlay. Tile size and
  textures come from the oracle and the texture folders.
- Fences: drag runs along grid edges, costed per piece from `decorative/fences.json`.
- `Path.dat` (11.5 MB, the same size on every map) is pathfinding data, M5. Decode only what painting
  needs.

**G. Close-out (me):** docs, ROADMAP tick, push, notification.

## Out of scope
- People, salaries, students and income from students (M5): at 0 students only the base income
  matters, which E checks.
- The original's panel layouts and tooltips (M6).
- Challenges, `StartingCash` and saves (M7).
- Interiors (M5.5).

## Delegation and order
- A starts now with DS.
- I do B and C. D goes to Neon once B and C land, with a precise ticket.
- E runs alongside B, since the oracle answers B's open questions.
- F follows E.
- Every agy run uses `--remote-control`. I review each diff, run the tests myself, and merge.
- Notifications: a decision that's yours, and M4 done.

## Verification
- All tests pass with and without data.
- `test_money_oracle.gd` reproduces the original's money after the recorded action sequence.
- In the world view: build a small school on each map. Placement is blocked on overlap and off the lot,
  rotation works, selling refunds half, days advance, and money changes as in the original.
- `git ls-files`: no game data.

## Risk and ETA
- **Unknowns:**
  - the daily money formula and its timing
  - placement rules (path access)
  - path tile size and rendering
  The oracle answers all three.
- **ETA:** 6–10 hours.
- The plan is also committed as `docs/plans/m4-building.md`.

## Oracle findings (Farmland, Instant Action, 0 students; recorded 2026-12-10)
The original, run locally under Wine as a reference only. Encoded in `game/tests/test_build_session.gd`.
- **Build:** money drops by `Cost` at once ($8,000 → $7,200 for an $800 soda machine).
- **Sell:** the info panel's "Value" is half the cost (BuildingSalesScalar 0.5) × (1 − DecayRate ×
  game seconds since built), rounded down to $10, and selling pays exactly that.
  - An $800 machine with DecayRate 0.0005 read $390 at 1–45 s, $380 at 60–90 s and $370 at 120 s.
  - Sold after about a minute, it returned $380.
- **Calendar:** Day 0 holds until the first building is placed (over an hour with nothing built).
  After that a day lasts 100 s (LengthOfDay).
- **Running costs:** each day end charges every building's OperatingCost: $10 a day for one soda
  machine. With 0 students no income arrives, so BaseDailyIncome needs students (M5).
- **Lot:** only `camerabounds` (the 200 m square from the gate corner) is buildable. The ghost is red
  off it and green on it.
- **Placement:** clicking the render in the item card starts it. Right-click rotates, shift-click
  places another copy, and a trash can cancels.
- **Paths:** the path tool paints a soft round dab about 1 m across, $5 each (PathCost). Textures are
  in `Data/Textures/PATHTEXTURES` and `LAWNTEXTURES`.
- **Paths and buildings:**
  - Paths are tiles that adapt to their edge neighbours: 16 styles, each with a full, end, corner and
    solo piece. Dragging a diagonal row gives a chain of solo dabs.
  - A building placed over painted path clears the path under it; a decoration stands on the path (as in the original).
  - Placement doesn't need path access: a soda machine went down mid-lot with no path near it.
- **Fences:** the Objects menu holds 8 fence and wall types at $20 each. Each is a single 1 m panel
  placed like a building (right-click rotates, shift-click repeats), with no drag tool.
- **Not checked yet:**
  - whether you can buy without enough money (we refuse)
  - the class and break order in a day
  - whether the path bulldozer refunds anything
