# Building unlocks: how the original locks and unlocks buildings

Measured in December 2026 against the original running locally as a reference. Sources: a read of the
program's lock code, the retail building INIs, and existing reference shots (a locked build card, the
"Unlocked New Building" banner in banners.md). This file describes behaviour only.

## Which items can be locked

- **Only buildings.** The lock keys (`Locked`, `LockType`, `LockValue`) exist only in the six building
  INIs (`Data/Buildings/*.ini`).
- Objects, trees, bushes, paths, lawns and staff are never locked.
- The lock rules are the same in Instant Action and in every challenge. No challenge file changes them.
- The `.sts` does not carry lock state. Every game, new or loaded, starts from the INI flags and works out
  the locks again.

## Lock types

| `LockType` | Rule | Used by |
|---|---|---|
| `none` | Never locked (`Locked=0`). | 15 starter buildings |
| `prereq` | `LockValue` is a comma-separated list of building `UniqueName`s. The building unlocks when **each** listed name has a built count ≥ 1. | every locked building |
| star lock | Unlocks at a star rating; card text "To unlock this building, you need to attain a rating of %0.1f stars." | exists in code, **no building uses it** |

A `LockValue` name that matches no building is logged as "Bad Lock Name" and then **skipped**, which
counts it as met. The card text skips it too. Names are matched without regard to case, so
`port_o_potty` matches Port_o_potty.

### "Built count" (shared with challenge `build` objectives)

Building types form families: the same `Type` and the same `CategoryIconName`. Examples:

- Small, Medium and Large Biology;
- the Small and Large Tennis courts;
- Candy Machine A and B;
- Soda Machine A and B.

Each type has a rank from `ClassificationIconName`: portable < standard < deluxe.

Placing a building adds 1 to the count of every family member whose rank is less than or equal to its
own. Selling or destroying it takes the 1 back off.

Consequences for the prerequisite lists:

- A prerequisite "Small X" is satisfied by a Small, Medium or Large X.
- Two family members of the **same rank** count each other. Placing Candy Machine A also counts as Candy
  Machine B, and the same holds for Soda A and B. So the Classic Cafe needs:
  - one candy machine (either one);
  - one soda machine (either one);
  - one detention center of any size.
- If a building of the locked type is already standing (for example, preset in a challenge school), the
  type counts as unlocked no matter what its prerequisites are.

## The unlock table (retail data)

Starter buildings, unlocked from the start:

- Portable English, Math, Social Studies, Library and Biology;
- Small Janitors Office, Small Maintenance, Landscaping;
- Generic Gym;
- Arcade;
- Candy Machine A and B, Soda Machine A and B;
- Port-O-Potty.

Locked, with what each needs (`UniqueName` lists, verbatim from `LockValue`):

| Building | Needs |
|---|---|
| Portable Chemistry / Computer / Woodshop / Music / Art | SocialStudiesSmall, LibrarySmall, MathSmall, BiologySmall, EnglishSmall |
| Medium English / Math / Social Studies / Library / Biology | own Small + MusicSmall, ArtSmall, ChemistrySmall, ComputerSmall, WoodshopSmall |
| Medium Chemistry / Computer / Woodshop / Music / Art | own Small + SocialStudiesMedium, LibraryMedium, MathMedium, BiologyMedium, EnglishMedium |
| Large English / Math / Social Studies / Library / Biology | own Medium + MusicMedium, ArtMedium, ChemistryMedium, ComputerMedium, WoodshopMedium |
| Large Chemistry / Computer / Woodshop / Music / Art | own Medium + SocialStudiesLarge, LibraryLarge, MathLarge, BiologyLarge, EnglishLarge |
| Small Detention Center | Port_o_potty |
| Medium / Large Detention Center | the next size down |
| Small Nurses Office | Port_o_potty |
| Medium / Large Nurses Office | the next size down |
| Medium Teachers Lounge | SocialStudiesSmall, LibrarySmall, MathSmall, BiologySmall, EnglishSmall |
| Large Teachers Lounge | TeachersLoungeMedium + SocialStudiesMedium, LibraryMedium, MathMedium, BiologyMedium, EnglishMedium |
| Maintenance (medium) | MaintenanceSmall |
| Medium Janitors Office (JantitorMedium) | JantitorSmall |
| Large Janitors Office (Jantitor) | JantitorMedium |
| Generic Field | GenericGym, port_o_potty |
| Basketball Gym, Baseball Field | MediumBathroom, GenericGym |
| Small Tennis Court | Maintenance, MediumBathroom |
| Large Tennis Court | TennisCourtSmall, Jantitor, SocialStudiesMedium, LibraryMedium, MathMedium, BiologyMedium, EnglishMedium |
| Football Field | DetentionCenterLarge, NursesOfficeLarge, GenericField, MusicLarge, ArtLarge, ChemistryLarge, ComputerLarge, WoodshopLarge |
| Classic (Cafe) | CandyMachineA, CandyMachineB, SodaMachineA, SodaMachineB, DetentionCenterSmall |
| Pizzeria | HalfPipeSmall, Classic |
| Burger Joint | Jantitor, HalfPipe, Minigolf, LargeBathroom |
| Medium Bathroom | Classic |
| Large Bathroom | MediumBathroom, Pizzeria |
| Small Half Pipe | Classic, SocialStudiesSmall, LibrarySmall, MathSmall, BiologySmall, EnglishSmall |
| Half Pipe (large), Mini Golf | HalfPipeSmall, Pizzeria |
| Go Carts | FootballField, BurgerJoint |
| Roller Coaster | TennisCourtLarge, Gocart |

Notes:

- Name matching ignores case (`port_o_potty` works).
- "Jantitor" (sic) is the Large Janitors Office, and "Maintenance" is the medium Maintenance building.
- Arcade has `LockType=prereq` with an empty `LockValue` but `Locked=0`, so it is simply unlocked.

## When locks are evaluated, and stickiness

- Every locked type's requirement is checked again as buildings come and go, and on load.
  - When all prerequisites have a count ≥ 1, the type unlocks. A forced banner shows "Unlocked New
    Building: <friendly name>" (banners.md).
  - On load, every type that is already unlocked is announced again, before the welcome banner.
- **Not sticky within a game.** On each check, a type whose prerequisite count has fallen back to 0 (the
  prerequisite was sold or destroyed, and none of the locked type is standing) is locked again, silently.
  If it unlocks later, the banner shows again.
- **Not kept between games.** Building types are re-read from the INIs for every new game and every load.
  Unlocks are never saved to disk and never carried from one challenge to another. Each challenge school
  starts with the INI locks, then unlocks whatever its preset buildings already satisfy. That happens at
  load, with banners.

## How the build menu shows a locked item

- In the build menu, a locked size variant shows a padlock instead of its picture in the vertical variant
  list (`build_button_locked`).
- Hovering it opens the normal building card with a padlock picture. The cost is still shown.
- The card's text box reads "To unlock this building, you must first build a A, a B and a C". It lists
  only the prerequisites **not yet met**, by friendly name ("Portable Music"), joined with ", a " and
  " and a ".
  - Reference shot: `uiref/ingame/buildmenu_card_locked_medium_english.png`, where Medium English shows
    "…you must first build a Portable Music and a Portable Art".
- A locked building can't be placed.
- The loading-screen hint reads: "Some buildings are locked at first. The more you play, the more
  buildings you can choose from." (tutorial hint005).

## Not yet known

- Exactly when the re-check runs: on each placement and sale, or on a timer. The unlock banner appeared at
  placement time in earlier sessions.
- The friendly-name join was checked for 2 names only. The rule for 3 or more (", a " between all but the
  last pair) is from the code.

