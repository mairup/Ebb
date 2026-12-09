class_name SurveyDelve
extends Node2D

## One seeded mine level. All positions given to the expedition are world-space feet.
signal leave_requested
signal descend_requested
signal relic_recovered(depth: int)
signal guard_fell(kind: StringName, at: Vector2, player_kill: bool)

const CELL := 100
const SIZE := Vector2i(37, 23)
const STAGE := Vector2(81920, 81920)
const REACH := 105.0
const GUARD_FOOT := Vector2(0, 22)
const MARKS := [&"rope", &"ration", &"relic", &"shaft"]
const CaveArt := preload("res://scripts/survey_delve_art.gd")

var depth: int
var floor_cells: Dictionary[Vector2i, bool] = {}
var marks: Dictionary[StringName, Vector2i] = {}
var ration_taken := false
var relic_taken := false
var threat: int
var _player: ExpeditionPlayer
var _combat: ExpeditionCombat
var _ration: StringName
var _relic: StringName
var _guards: Dictionary[int, Node2D] = {}
var _fallen: Dictionary = {}
var _body := StaticBody2D.new()
var _art := CaveArt.new()


func setup(player: ExpeditionPlayer, combat: ExpeditionCombat, world_seed: WorldSeed, site: SurveySite, floor_depth: int, previous: Dictionary = {}) -> void:
	_player = player
	_combat = combat
	depth = maxi(1, floor_depth)
	global_position = STAGE
	var rng := world_seed.make_rng("mine/%d/%d" % [site.id, depth])
	var decoration_seed := rng.randi()
	_carve(rng)
	_build_walls()
	_ration = [&"fresh_meat", &"salted_jerky", &"honeycomb"][rng.randi_range(0, 2)]
	var specimens: Array[StringName] = [&"vampire_teeth", &"cracked_mirror", &"spare_battery", &"ice_cube"]
	if depth >= 3:
		specimens.append_array([&"blood_ring", &"hemophilia"])
	_relic = specimens[rng.randi_range(0, specimens.size()-1)]
	if not Item.SUPPLIES.has(_relic):
		_relic = &"vampire_teeth"
	ration_taken = previous.get("ration", false)
	relic_taken = previous.get("relic", false)
	_fallen = previous.get("fallen", {}).duplicate()
	var pressure := site.risk - 1 + floori(depth/2.0) + floori((player.level-1)/2.0)
	threat = clampi(int(previous.get("threat", pressure)), 0, 5)
	add_child(_art)
	_art.setup(floor_cells, marks, CELL, decoration_seed, site.region, depth, ration_taken, relic_taken)
	player.global_position = entry_position()
	player.velocity = Vector2.ZERO
	player.bind_terrain(sample_surface)
	combat.setup(player, sample_surface, clip_travel)
	combat.enemy_removed.connect(_on_guard_removed)
	_spawn_watch(rng, site.region, previous.get("guards", {}))


func _carve(rng: RandomNumberGenerator) -> void:
	var hand := 1 if rng.randi_range(0,1) else -1
	var near_y := rng.randi_range(9,13)
	var hub := Vector2i(rng.randi_range(8,11), rng.randi_range(10,12))
	var branch := Vector2i(rng.randi_range(18,21), hub.y + rng.randi_range(-1,1))
	var join := Vector2i(rng.randi_range(26,29), hub.y + rng.randi_range(-2,2))
	marks[&"rope"] = Vector2i(3, near_y)
	marks[&"ration"] = Vector2i(rng.randi_range(13,17), 11 + hand*rng.randi_range(6,8))
	marks[&"relic"] = Vector2i(rng.randi_range(21,25), 11 - hand*rng.randi_range(6,8))
	marks[&"shaft"] = Vector2i(33, rng.randi_range(8,14))
	marks[&"junction"] = hub
	marks[&"branch"] = branch
	marks[&"join"] = join
	_gallery(marks[&"rope"], hub, true)
	_gallery(hub, branch, true)
	_gallery(branch, join, true)
	_gallery(join, marks[&"shaft"], false)
	_gallery(hub, marks[&"ration"], false)
	_gallery(marks[&"ration"], branch, true)
	_gallery(branch, marks[&"relic"], false)
	_gallery(marks[&"relic"], join, true)
	for id: StringName in MARKS:
		_chamber(marks[id], 2)
	_chamber(hub, 2)
	_chamber(branch, 2)
	if rng.randi_range(0,1) == 1:
		var reflected: Dictionary[Vector2i, bool] = {}
		for cell: Vector2i in floor_cells:
			reflected[Vector2i(SIZE.x - 1 - cell.x, cell.y)] = true
		floor_cells = reflected
		for id: StringName in marks:
			marks[id] = Vector2i(SIZE.x - 1 - marks[id].x, marks[id].y)


func _gallery(start: Vector2i, end: Vector2i, horizontal_first: bool) -> void:
	var elbow := Vector2i(end.x, start.y) if horizontal_first else Vector2i(start.x, end.y)
	for waypoint: Vector2i in [elbow, end]:
		var direction := (waypoint - start).sign()
		_chamber(start, 1)
		while start != waypoint:
			start += direction
			_chamber(start, 1)


func _chamber(center: Vector2i, radius: int) -> void:
	for x: int in range(-radius, radius+1):
		for y: int in range(-radius, radius+1):
			if radius == 2 and absi(x) + absi(y) == 4:
				continue
			floor_cells[center + Vector2i(x,y)] = true


func _build_walls() -> void:
	# Merge runs of adjacent rock on each row; physical boundaries follow the feet origin.
	add_child(_body)
	for y: int in SIZE.y:
		var start := -1
		for x: int in SIZE.x + 1:
			var wall := x < SIZE.x and not floor_cells.has(Vector2i(x,y))
			if wall and start == -1:
				start = x
			elif not wall and start >= 0:
				var shape := RectangleShape2D.new()
				shape.size = Vector2((x-start)*CELL, CELL)
				var piece := CollisionShape2D.new()
				piece.shape = shape
				piece.position = Vector2((start+x)*CELL*0.5, (y+0.5)*CELL - 45.5)
				_body.add_child(piece)
				start = -1


func _world(cell: Vector2i) -> Vector2:
	return to_global((Vector2(cell) + Vector2(0.5,0.5))*CELL)


func entry_position() -> Vector2:
	return _world(marks[&"rope"])


func ration_position() -> Vector2:
	return _world(marks[&"ration"])


func relic_position() -> Vector2:
	return _world(marks[&"relic"])


func shaft_position() -> Vector2:
	return _world(marks[&"shaft"])


func sample_surface(at: Vector2) -> BiomeData.Biome:
	var cell := Vector2i((to_local(at)/CELL).floor())
	return BiomeData.Biome.SHALE if floor_cells.has(cell) else BiomeData.Biome.CAVE_WALL


## Ray-march grid boundaries at foot height. Both enemy and player shots stop on the stone face.
func clip_travel(start: Vector2, finish: Vector2) -> Vector2:
	var from := to_local(start - _player.SHOT_OFFSET)/CELL
	var to := to_local(finish - _player.SHOT_OFFSET)/CELL
	var move := to-from
	var cell := Vector2i(from.floor())
	if not floor_cells.has(cell):
		return start
	var step := Vector2i(move.sign())
	var tx := INF
	var ty := INF
	var dx := INF
	var dy := INF
	if step.x != 0:
		dx = 1.0 / absf(move.x)
		tx = (cell.x + (1 if step.x > 0 else 0) - from.x) / move.x
	if step.y != 0:
		dy = 1.0 / absf(move.y)
		ty = (cell.y + (1 if step.y > 0 else 0) - from.y) / move.y
	while minf(tx, ty) <= 1.0:
		var t := minf(tx, ty)
		if tx <= t:
			cell.x += step.x
			tx += dx
			if not floor_cells.has(cell):
				return start.lerp(finish, maxf(0, t-0.0001))
		if ty <= t:
			cell.y += step.y
			ty += dy
			if not floor_cells.has(cell):
				return start.lerp(finish, maxf(0, t-0.0001))
	return finish


func _spawn_watch(rng: RandomNumberGenerator, region: int, saved: Dictionary) -> void:
	var kinds: Array[StringName] = [&"rock_beetle", &"dwarf_pikeman", &"rocky_spider"]
	match region:
		1: kinds = [&"spider", &"marsh_flower", &"dwarf_thief"]
		2: kinds = [&"arctic_spider", &"dwarf_pikeman", &"arctic_wolf"]
		4: kinds = [&"rock_beetle", &"rocky_spider", &"dwarf_pikeman"]
	if rng.randi_range(0,1):
		kinds.reverse()
	var count := 3 if depth >= 3 else 2
	var side := signi(marks[&"shaft"].x - marks[&"rope"].x)
	var upper := signi(marks[&"junction"].y - marks[&"relic"].y)
	var posts := [Vector2(-side * 137, upper * 82), Vector2(side*125, -upper*75), Vector2(side*21, -upper*135)]
	for slot: int in count:
		if _fallen.has(slot):
			continue
		var point: Vector2 = relic_position() + posts[slot] - GUARD_FOOT
		var species: StringName = kinds[slot]
		if saved.has(slot):
			# Previously visited galleries stored wounds by slot and used the original seeded roster.
			species = saved[slot].get("kind", species)
		elif slot == 0:
			if depth >= 3 and depth % 3 == 0:
				species = &"fen_matriarch" if region == 1 else &"fault_bellkeeper"
			else:
				species = &"reed_heron" if region == 1 else &"shale_moth"
		var guard := _combat.spawn_enemy(species, point, 280.0, threat)
		guard.set_meta(&"delve_guard_slot", slot)
		if saved.has(slot):
			var record: Dictionary = saved[slot]
			var at := to_global(Vector2(record.get("at", to_local(point))))
			if sample_surface(at + GUARD_FOOT) != BiomeData.Biome.CAVE_WALL:
				guard.global_position = at
			guard.restore_state(record)
		_guards[slot] = guard


func _on_guard_removed(guard: Node2D, by_player: bool) -> void:
	if not guard.has_meta(&"delve_guard_slot"):
		return
	var slot: int = guard.get_meta(&"delve_guard_slot")
	if _guards.get(slot) != guard:
		return
	_fallen[slot] = true
	_guards.erase(slot)
	guard_fell.emit(guard.kind, guard.global_position + GUARD_FOOT, by_player)


func _nearby() -> StringName:
	for id: StringName in MARKS:
		if _player.global_position.distance_squared_to(_world(marks[id])) <= REACH*REACH:
			return id
	return &""


func prompt() -> String:
	match _nearby():
		&"rope": return "E   ·   Climb the return rope to the surface"
		&"shaft": return "E   ·   Descend to gallery %d" % (depth+1)
		&"ration": return "Ration tin empty" if ration_taken else "E   ·   Pack %s" % Item.SUPPLIES[_ration][1]
		&"relic": return "Specimen logged" if relic_taken else "E   ·   Recover %s from the specimen case" % Item.SUPPLIES[_relic][1]
	return ""


func interact() -> void:
	match _nearby():
		&"rope": leave_requested.emit()
		&"shaft": descend_requested.emit()
		&"ration":
			if not ration_taken and _pack(_ration):
				ration_taken = true
				_art.set_caches(ration_taken, relic_taken)
		&"relic":
			if not relic_taken and _pack(_relic):
				relic_taken = true
				_art.set_caches(ration_taken, relic_taken)
				relic_recovered.emit(depth)


func _pack(kind: StringName) -> bool:
	if _player.inventory.add_item(Item.supply(kind)):
		return true
	_player.notice.emit("Pack full. Use or drop one supply to take this.")
	return false


func snapshot() -> Dictionary:
	var guards := {}
	for slot: int in _guards:
		var guard := _guards[slot]
		var state: Dictionary = guard.snapshot_state()
		state["kind"] = guard.kind
		state["at"] = to_local(guard.global_position)
		guards[slot] = state
	return {"ration": ration_taken, "relic": relic_taken, "threat": threat, "guards": guards, "fallen": _fallen.duplicate()}


func shutdown() -> void:
	if _combat.enemy_removed.is_connected(_on_guard_removed):
		_combat.enemy_removed.disconnect(_on_guard_removed)
	for guard: Node2D in _guards.values():
		_combat.despawn_enemy(guard)
	_guards.clear()
	_body.collision_layer = 0
	hide()
