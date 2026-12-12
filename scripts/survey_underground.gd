class_name SurveyUnderground
extends RefCounted

## Owns the boundary between the live surface and one cave floor. Only the current
## space has physical items or guards. A rope always leads back to the same mouth.
signal relic_recovered(depth: int)
signal guard_fell(kind: StringName, at: Vector2, player_kill: bool)
signal changed

var floor_node: SurveyDelve
var mouth: SurveySite
var entry_at := Vector2.ZERO
var floors: Dictionary = {}
var surface_chalk := Vector2.INF
var surface_drops: Array = []
var _world: WorldStreamer
var _player: ExpeditionPlayer
var _combat: ExpeditionCombat
var _groups: SurveyGroups
var _atmosphere: TrailAtmosphere
var _parent: Node2D


func setup(parent: Node2D, world: WorldStreamer, player: ExpeditionPlayer, combat: ExpeditionCombat, groups: SurveyGroups, atmosphere: TrailAtmosphere) -> void:
	_parent = parent
	_world = world
	_player = player
	_combat = combat
	_groups = groups
	_atmosphere = atmosphere


func enter(site: SurveySite, depth: int = 1) -> void:
	if floor_node == null:
		mouth = site
		entry_at = _player.position
		surface_chalk = _player.chalk_mark
		surface_drops = collect_drops(true)
		_groups.suspend()
		_world.process_mode = Node.PROCESS_MODE_DISABLED
		_world.hide()
		_atmosphere.set_underground(true)
	else:
		_close_floor()
	_combat.clear_projectiles()
	var data: Dictionary = floors.get(Vector2i(site.id, depth), {})
	floor_node = SurveyDelve.new()
	_parent.add_child(floor_node)
	var deepest := 1
	if depth == 1:
		for key: Vector2i in floors:
			if key.x == site.id:
				deepest = maxi(deepest, key.y)
	floor_node.setup(_player, _combat, _world.world_seed, site, depth, data, deepest)
	floor_node.light_with(_atmosphere)
	for child: Node in _parent.get_children():
		if child is TrailAudio:
			floor_node.cue.connect(child.cue)
			break
	_player.region = site.region
	_player.set_chalk_mark(data.get("chalk", Vector2.INF))
	restore_drops(data.get("drops", []))
	floor_node.leave_requested.connect(leave)
	floor_node.winch_requested.connect(_ride_winch)
	floor_node.descend_requested.connect(enter.bind(site, depth + 1))
	floor_node.relic_recovered.connect(relic_recovered.emit)
	floor_node.guard_fell.connect(guard_fell.emit)
	_reset_camera()
	changed.emit()


func _ride_winch(destination: int) -> void:
	if floors.has(Vector2i(mouth.id, destination)):
		enter(mouth, destination)


func leave() -> void:
	if floor_node == null:
		return
	_close_floor()
	_combat.clear_projectiles()
	_player.position = entry_at
	_player.bind_terrain(_world.sample_surface, _world.current_at)
	_combat.setup(_player, _world.sample_surface)
	_player.set_chalk_mark(surface_chalk)
	restore_drops(surface_drops)
	surface_drops = []
	_world.show()
	_world.process_mode = Node.PROCESS_MODE_INHERIT
	_atmosphere.set_underground(false)
	_reset_camera()
	mouth = null
	changed.emit()


func _reset_camera() -> void:
	_player.reset_physics_interpolation()
	var camera := _player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()


func snapshot() -> Dictionary:
	if floor_node != null:
		remember_floor(false)
	return floors


func remember_floor(remove_items: bool) -> void:
	var record := floor_node.snapshot()
	record["drops"] = collect_drops(remove_items)
	record["chalk"] = _player.chalk_mark
	floors[Vector2i(mouth.id, floor_node.depth)] = record


func _close_floor() -> void:
	remember_floor(true)
	floor_node.shutdown()
	floor_node.queue_free()
	floor_node = null


func collect_drops(remove: bool = false) -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	for child: Node in _parent.get_children():
		if child.get_script() != preload("res://scripts/item_pickup.gd") or child.is_queued_for_deletion():
			continue
		var item: Item = child.get("item")
		if item != null:
			drops.append({"kind": item.record_key(), "position": (child as Area2D).position})
		if remove:
			child.queue_free()
	return drops


func restore_drops(drops: Array) -> void:
	for drop: Dictionary in drops:
		var item := Item.from_key(str(drop.get("kind", "")))
		if item != null:
			_player.inventory.place_item(item, drop.position)
