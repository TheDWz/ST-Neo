# Buildings and Grounds

This page covers what can be built, how it is placed on the lot, how unlocks work, and how paths and lawns are painted. Money is in [Simulation](Simulation) and walking is in [People](People).

## Classes

| Class | File | Role |
|---|---|---|
| `BuildingDef` | `game/build/building_def.gd` | One building or decoration from the imported JSON |
| `BuildingCatalog` | `game/build/building_catalog.gd` | Every def, by id, `UniqueName` and group |
| `Footprint` | `game/build/footprint.gd` | Ground boxes from a mesh's `.nodes.json` |
| `LotGrid` | `game/build/lot_grid.gd` | The lot as 1 m cells: `FREE`, `BLOCKED` or an object id |
| `BuildSession` | `game/build/build_session.gd` | Placement, moving, selling, painting, unlocks, operating costs |
| `GroundTiles` | `game/build/ground_tiles.gd` | Painted path/grass/flower tiles and their rendering |
| `GroundsKeeping` | `game/people/grounds_keeping.gd` | Wear and upkeep of paths and decorations |
| `GroundsView` | `game/scenes/world/grounds_view.gd` | Trash decals, dirty decoration tints, leaf particles |

## BuildingDef and the catalog

`BuildingCatalog.load_from(import_dir)` reads `buildings/<group>.json` for each group:

- Buildings: `academic`, `administration`, `athletic`, `entertainment`, `food`, `restrooms`.
- Decorations (`is_decoration = true`): `decorative/trees`, `/statues`, `/fountains`, `/signs`, `/other`, `/fences`, `/bushes`.

Each file is an array of `[section, [[key, value], ...]]` rows. `BuildingDef.from_pairs()` stores every key lower-cased in `raw` and parses these:

| Field | INI key |
|---|---|
| `id` | section name (the save and lookup id) |
| `unique_name` | `UniqueName` (prerequisites, objectives) |
| `type`, `friendly_name`, `description` | `Type`, `FriendlyName`, `Description` |
| `cost`, `operating_cost` | `Cost`, `OperatingCost` (charged at each day end) |
| `bonuses` | `AcademicBonus`, `AthleticBonus`, `DisciplineBonus`, `EntertainmentBonus`, `StarRatingBonus` |
| `decay` | `DecayRate` (buildings) or `Decay` (decorations) |
| `range_of_influence` | `RangeOfInfluence` |
| `locked`, `lock_type`, `lock_values` | `Locked`, `LockType`, `LockValue` |
| `max_staff` | `MaxStaff` |
| `icon`, `classification_icon`, `icon_order` | `IconName`/`CategoryIconName`, `ClassificationIconName`, `IconOrder` |
| `mesh_exterior`, `mesh_interior` | `MeshExterior` (`Mesh` for decorations), `MeshInterior` |
| `seats` | `Seats` (ST-Neo, for mods): student seats for a model without seat points; -1 when absent |
| `footprint_size` | `Footprint=w,d` (ST-Neo, for mods): the ground covered, centred on the origin, for a model without footprint areas |
| `subject` | `Subject` (ST-Neo, for mods): the class a classroom teaches |
| `category` | `Category` (ST-Neo, for mods): the modern rail tab it is listed under; a new name adds a tab before Paths (`ModernBuildModel.categories()`) |

Only `star_rating` and `entertainment` are read from `bonuses` (`SchoolSim.star_parts()`, `entertainment()`). The academic, athletic and discipline bonuses are parsed but unused. Mesh paths map to imported files through `BuildingCatalog.glb_path()` → `Scenario.map_game_path()`.

## Families and sizes

"Family" means two different groupings in the code:

- **For unlocks and `build` objectives:** `BuildSession.built_count(def)` counts every standing building with the same `Type` and `CategoryIconName` whose rank is equal or higher. Ranks come from `RANKS` (`portable` < `standard` < `deluxe`, read from `ClassificationIconName`). So a large building also counts as the small one of its family.
- **For the build UI:** `ModernBuildModel.families()` (`game/ui/modern/modern_build_model.gd`) groups each category's defs by `icon`, sorts them by rank, and labels them Small/Medium/Large. The original-style menu (`game/scenes/world/build_menu.gd`) maps the same ranks to card art with `_Portable`/`_Small`/`_Large`.

## Classrooms and subjects

Any working building in the `academic` group with seats is a classroom (`SchoolSim.classrooms()`). Seats are the LEARN action points in its interior, or the def's `Seats` when it sets one.

- Teachers are assigned one per classroom in placing order, and students fill seats in that order.
- The original's classrooms all behave the same: the subject shows up only in the def's id, name and art.
- A def with `Subject=` (a mod's) teaches that subject: each second a taught student is in it, their stats change by the subject's gains from `simulation.json` `[SUBJECTS] Name=academics:0.02,happiness:0.01` (`SchoolSim.subject_gains()`). The build card and the building window show the subject.
- Athletic buildings with standing fitness points are gyms (`gyms()`), coached one per Coach.
- `seats(def)` gives the student seats. `capacity()` sums seats over working classrooms plus coached gyms.

Other groups play these roles:

- `food`: lunch errands. Only food buildings with an interior take a cook or can cause food poisoning.
- `restrooms`: bathroom errands.
- `entertainment`: break-time happiness.

Some buildings are found by `UniqueName` prefix: `NursesOffice*` (treatment), `DetentionCenter*` (detention), and the office prefixes in `SchoolSim.OFFICE_OF`.

## Placement

1. `BuildSession.footprint(def)` reads the `footprint*` areas from the exterior mesh's `.nodes.json`. Fences have none and get a 1×1 m cell.
2. `plan(def, cell, rot)` places the footprint's min corner on `cell`, turned `rot` quarter turns, and returns the transform and covered cells. A building's origin is snapped to a grid point. Everything stands `STAND_HEIGHT` above the ground.
3. The `unwalkable*` areas are the building's body. Footprint cells outside the body form its **apron** (`apron_cells`): open ground drawn as walkway style 0, which decorations may stand on. `held_cells()` is the footprint minus the apron.
4. `check(def, cell, rot, moving_id)` returns `""` or a refusal id, which `refusal_text()` turns into player text:

| Refusal | Cause |
|---|---|
| `locked` | Missing prerequisites |
| `no footprint` | The mesh has no footprint |
| `blocked` | Cells not free, body on another building's apron, or own apron on a building or blocked cell |
| `money` | Can't afford `cost` |

5. `place()` takes the cells, spends the cost, starts the clock (non-decorations only), instances the `.glb`, clears painted path under the body and emits `placed(id)`. `relocate()` moves a building without charging or resetting its age. `remove(id, sell)` refunds `sale_value()` and emits `removed(id, refund)`.

While a building is being placed or moved, `WorldView.placement` (`PlacementGhost`, `game/scenes/world/placement_ghost.gd`) holds its see-through model, rotation and cell, and asks `check()` why a spot is refused. `WorldView` shows the reason and the brackets.

`LotGrid.for_world()` blocks the map's own footprints and unwalkable areas before any player building.

## Unlocks

A def with `Locked` and `LockType` `prereq` stays locked while `missing_prerequisites(def)` is non-empty, which means some `LockValue` name has a built count of 0. Unknown names count as met. A type already standing counts as unlocked. Unlocks are worked out again from the current buildings each time and are never saved. A mod storyline's `unlock` effect adds a `UniqueName` to `BuildSession.unlocked_names`, which skips its prerequisites (saved with the storylines). `SchoolBanners._refresh_unlocks()` posts `UNLOCKED` when a type opens and silently locks it again if a prerequisite goes. See https://github.com/TheDWz/ST-Neo/blob/main/docs/unlocks.md.

## Paths and lawns

`GroundTiles` stores `cell → {kind, style}` with kinds `path` (styles 0-15), `grass` and `flowers`:

- `set_tile()` only paints free cells.
- Path pieces (solo, end, corner, full) and their rotation come from the four neighbours (`path_piece()`), with aprons counting as path. Textures load from `textures/pathtextures/walkway_NN*.png` and `textures/lawntextures/`.
- Rendering is one `MultiMeshInstance3D` per texture, rebuilt once per frame after changes.

`BuildSession.check_paint()` / `paint()` charge `PathCost`, `GrassCost` or `FlowerCost` per tile. Repainting the same tile is free. `unpaint()` refunds nothing. The Paths menu (`game/scenes/world/paths_menu.gd`) offers 16 path swatches and two lawn swatches (grass, flowers). Clear Area erases.

Painting itself is `GroundPainter` (`game/scenes/world/ground_painter.gd`): the tool, the mode and the stroke in progress. `WorldView` owns one as `painter`, feeds it cells from the mouse, fingers and pad, and shows its `status()` on the status line.

**Paint modes** (`GroundPainter.MODES`, `set_paint_mode()`):

| Mode | Behaviour |
|---|---|
| `brush` | Paints under the pointer while dragging, filling gaps with a line |
| `line` | Straight line along the main drag axis, previewed, painted on release |
| `box` | Filled rectangle, previewed, painted on release |
| `smart` | `GroundPainter._smart_route()`: an A* path round anything `check_paint` blocks, with existing same-style path at half cost. Falls back to a straight line when erasing, when there is no route, or when the search area is over 150×150 |

The preview is drawn by `GroundTiles.set_preview()`: white cells will be painted, red cells are refused.

## Grounds objects

Decorations are `BuildingDef`s with `is_decoration`. They are placed through the same `BuildSession.place()`, with no apron, and they don't start the clock. The Objects and Landscape columns (`game/scenes/world/objects_menu.gd`) group them by fences, fountains, statues, other, signs, trees and bushes.

`GroundsKeeping` tracks a condition per decoration:

- Decorations wear at `decay`. Fences and fountains never wear (`wears()`).
- Trees and bushes are `is_plant()` and are tended by Landscapers. Other decorations are tended by Janitors.
- Students wear paths down (`CharacterPathDamage` per step); janitors sweep worn path tiles back to 1.0.
- `trash_level_for()` and `tier_for()` drive the visuals in `GroundsView`.
- Decorations with a `RangeOfInfluence` prompt student remarks (`SchoolComments._decorations`).
