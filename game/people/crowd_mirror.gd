# SPDX-License-Identifier: GPL-3.0-or-later
class_name CrowdMirror
extends RefCounted
## Multiplayer (docs/multiplayer.md): a guest shows the host's people instead of running its own crowd, so every
## figure stands where it does on the host. The host takes a snapshot() with each batch of ticks; the guest show()s it
## and advance()s every frame, gliding each figure to its new place over one batch.

## Each figure: person id -> [x, z, yaw, clip, clip time, shown]. Figures walking off after leaving are included.
static func snapshot(crowd: Crowd) -> Dictionary:
	var out := {}
	for view in crowd.all_views():
		if view.person == null:
			continue
		var anim := view.get_animation_player()
		var at := anim.current_animation_position if anim != null and anim.is_playing() else 0.0
		var xz := view.current_xz()
		out[view.person.id] = [xz.x, xz.y, view.rotation.y, view.current_clip(), at, view.visible]
	return out


## Puts the host's `snap` on this guest's figures. One gone from it that was walking off is gone on the host too.
static func show(crowd: Crowd, snap: Dictionary) -> void:
	var leaving: Array[PersonView] = crowd.get("_leaving")
	for view in crowd.all_views():
		var s: Array = snap.get(view.person.id if view.person != null else -1, [])
		if s.is_empty():
			if leaving.has(view):
				leaving.erase(view)
				view.free()
			continue
		view.mirror(Vector2(s[0], s[1]), float(s[2]), String(s[3]), float(s[4]), bool(s[5]))


## Moves every figure `game_dt` along its glide (one batch, WorldNet.BATCH_SECONDS of real time at `speed`).
static func advance(crowd: Crowd, game_dt: float, speed: int) -> void:
	var glide := WorldNet.BATCH_SECONDS * maxi(speed, 1)
	var rng: RandomNumberGenerator = crowd.get("_illness_rng")
	var import_dir := String(crowd.get("_import_dir"))
	for view in crowd.all_views():
		view.mirror_step(game_dt, glide)
		view.sync_illness(import_dir, rng, game_dt)
