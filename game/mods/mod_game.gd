class_name ModGame
extends RefCounted
## What a code mod gets of the open school: handed to StNeoMod._level_loaded and _day_ended. Everything the game
## itself uses is reachable from here (the WorldView, the build session, the simulation, the catalogs); the helpers
## below are the simple way to do the common things. Wiki: Scripting-API.

## The WorldView running the school (scenes/world/world_view.gd).
var view: Node
## Placement, money (session.ledger), the calendar (session.clock) and what is built.
var session: BuildSession
## The students, staff and everything the school does (people/school_sim.gd).
var sim: SchoolSim
## Every building and decoration, by id.
var catalog: BuildingCatalog
## Every student and staff type.
var people: PeopleCatalog

var _rail: Array = []  # [id, label, icon, on_pressed] for add_rail_button


func _init(the_view: Node) -> void:
	view = the_view
	session = view.call("get_build_session")
	sim = view.call("get_school_sim")
	catalog = session.catalog if session != null else null
	people = sim.people if sim != null else null


## The modern HUD, or null while the player uses the Original UI.
func hud() -> ModernHud:
	return view.call("get_modern_hud")


## Shows `text` on the ticker, as the school's own messages are.
func post_ticker(text: String) -> void:
	sim.banners.ticker.show(text)


## Opens `window` as the modern HUD's dialog (closed by its own close button). False in the Original UI.
## shortcut: no Original UI host yet; add one if mods need windows there.
func open_window(window: ModernWindow) -> bool:
	if hud() == null:
		return false
	hud().open_dialog(window)
	return true


## Adds a button to the modern rail (before Paths) calling `on_pressed`; kept while this school is open, so it
## also appears if the player switches from the Original UI to a modern theme. `icon`: a ModernIcons name.
func add_rail_button(id: String, label: String, icon: String, on_pressed: Callable) -> void:
	_rail.append([id, label, icon, on_pressed])
	sync_hud()


## Puts the rail buttons on the modern HUD if it is up (WorldView calls it when the HUD gets a school).
func sync_hud() -> void:
	if hud() != null:
		for b: Array in _rail:
			hud().add_custom_rail_button(b[0], b[1], b[2], b[3])
