class_name SurveyDelve
extends Node2D

## One seeded mine level. All positions given to the expedition are world-space feet.
signal winch_requested(destination: int)
signal cue(id: StringName)
signal leave_requested
signal descend_requested
signal relic_recovered(depth: int)
signal guard_fell(kind: StringName, at: Vector2, player_kill: bool)

const CELL := 100
const Plan := preload("res://scripts/delve_plan.gd")
const SIZE := Plan.SIZE
const STAGE := Vector2(81920, 81920)
const REACH := 105.0
const GUARD_FOOT := Vector2(0, 22)
# Each release of the counterweight drops one side. The other goes back into the rock.
const FIXTURES := [&"rope", &"ration", &"relic", &"shaft", &"seam", &"gift", &"print", &"winch"]
const PRINTS := ["The first lamp", "The canary boat", "The drowned bell", "The last shift"]
const GIFTS := [&"fridge_magnet", &"garlic", &"gold_star", &"soda_can", &"red_button"]
const DEEP_GIFTS := [&"blood_ring", &"hemophilia", &"vampire_teeth", &"ice_cube", &"cracked_mirror"]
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
var plan := Plan.new()
var winch_depth: int = 1
var choice: StringName = &""
var gift: StringName
var print_xp: int
var _body: StaticBody2D
var _art := CaveArt.new()


func setup(player: ExpeditionPlayer, combat: ExpeditionCombat, world_seed: WorldSeed, site: SurveySite, floor_depth: int, previous: Dictionary = {}, deepest: int = 1) -> void:
	_player = player
	_combat = combat
	depth = maxi(1, floor_depth)
	global_position = STAGE
	var rng := world_seed.make_rng("mine/%d/%d" % [site.id, depth])
	var decoration_seed := rng.randi()
	# Old logs store player feet, chalk and loose items in absolute coordinates.
	# Keep generating those floors with their original RNG sequence indefinitely.
	if not previous.is_empty() and not previous.get("workings", false):
		plan.legacy(rng)
		if depth == 1:
			# Inside every old rope chamber, beyond the two interaction radii.
			plan.marks[&"winch"] = plan.marks[&"rope"] + Vector2i(1, 2)
	else:
		var cycle := world_seed.make_rng("workings/%d" % site.id).randi_range(0, Plan.Cut.size() - 1)
		var shape := (cycle + depth - 1) % Plan.Cut.size()
		plan.survey(world_seed.make_rng("passages/%d/%d" % [site.id, depth]), shape as Plan.Cut, depth)
		choice = previous.get("choice", &"")
		if previous.get("opened", false):
			plan.open_passage()
		# A complete engraving is worth up to one specimen. Take it even with a full pack.
		print_xp = mini(12, 4 + 2 * depth)
		var table := DEEP_GIFTS if depth % 3 == 0 else GIFTS
		gift = table[(cycle + site.region + depth) % table.size()]
	winch_depth = deepest if depth == 1 else 1
	floor_cells = plan.floor_cells
	marks = plan.marks
	_build_walls()
	_ration = [&"fresh_meat", &"salted_jerky", &"honeycomb"][rng.randi_range(0, 2)]
	var specimens: Array[StringName] = [&"vampire_teeth", &"cracked_mirror", &"spare_battery", &"ice_cube"]
	if depth >= 3:
		specimens.append_array([&"blood_ring", &"hemophilia"])
	_relic = specimens[rng.randi_range(0, specimens.size()-1)]
	if plan.cut >= 0 and depth % 3 == 0:
		# Boss cases always pay out a deep specimen, distinct from the balance.
		if gift == &"blood_ring" or gift == &"hemophilia":
			_relic = &"hemophilia" if gift == &"blood_ring" else &"blood_ring"
		else:
			_relic = specimens[rng.randi_range(4, 5)]
	ration_taken = previous.get("ration", false)
	relic_taken = previous.get("relic", false)
	_fallen = previous.get("fallen", {}).duplicate()
	var pressure := site.risk - 1 + floori(depth/2.0) + floori((player.level-1)/2.0)
	threat = clampi(int(previous.get("threat", pressure)), 0, 5)
	add_child(_art)
	_art.setup(plan, CELL, decoration_seed, site.region, depth, winch_depth, gift, print_xp)
	_art.set_caches(ration_taken, relic_taken, choice)
	player.global_position = entry_position()
	player.velocity = Vector2.ZERO
	player.bind_terrain(sample_surface)
	combat.setup(player, sample_surface, clip_travel)
	combat.enemy_removed.connect(_on_guard_removed)
	_spawn_watch(rng, site.region, previous.get("guards", {}))


## Use the expedition's lamplight texture so fixtures light the player and the rock together.
func light_with(atmosphere: TrailAtmosphere) -> void:
	_art.light_with(atmosphere)


func _build_walls() -> void:
	# Merge runs of adjacent rock on each row; physical boundaries follow the feet origin.
	if _body != null:
		_body.collision_layer = 0
		_body.queue_free()
	_body = StaticBody2D.new()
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
				match region:
					1: species = &"fen_matriarch"
					2: species = &"glasswing"
					4: species = &"cinder_stag"
					_: species = &"fault_bellkeeper"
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
	var nearest := &""
	var limit := REACH * REACH
	for id: StringName in FIXTURES:
		if not marks.has(id) or (id == &"seam" and plan.opened):
			continue
		if id in [&"gift", &"print"] and not plan.opened:
			continue
		var distance := _player.global_position.distance_squared_to(_world(marks[id]))
		if distance <= limit:
			nearest = id
			limit = distance
	return nearest


func prompt() -> String:
	match _nearby():
		&"rope": return "E   ·   Climb the return rope to the surface"
		&"shaft":
			var warning := "   ·   Boss below" if (depth + 1) % 3 == 0 else ""
			return "E   ·   Descend to gallery %d%s" % [depth + 1, warning]
		&"winch":
			return "E   ·   Ride the winch to gallery %d" % winch_depth if winch_depth > 1 else "Winch rests until you reach a lower gallery"
		&"ration": return "Ration tin empty" if ration_taken else "E   ·   Pack %s" % Item.SUPPLIES[_ration][1]
		&"relic": return "Specimen logged" if relic_taken else "E   ·   Recover %s from the specimen case" % Item.SUPPLIES[_relic][1]
		&"seam": return "E   ·   Sound the hollow stone"
		&"gift":
			if choice != &"":
				return "The balance has tipped"
			return "E   ·   Take %s instead of %d XP" % [Item.SUPPLIES[gift][1], print_xp]
		&"print":
			if choice != &"":
				return "The balance has tipped"
			return "E   ·   Copy the engraving for %d XP instead of %s" % [print_xp, Item.SUPPLIES[gift][1]]
	return ""


func interact() -> void:
	var id := _nearby()
	match id:
		&"rope": leave_requested.emit()
		&"shaft": descend_requested.emit()
		&"winch":
			if winch_depth > 1:
				winch_requested.emit(winch_depth)
		&"ration":
			if not ration_taken and _pack(_ration):
				ration_taken = true
				_art.set_caches(ration_taken, relic_taken, choice)
		&"relic":
			if not relic_taken and _pack(_relic):
				relic_taken = true
				_art.set_caches(ration_taken, relic_taken, choice)
				relic_recovered.emit(depth)
		&"seam":
			plan.open_passage()
			_build_walls()
			_art.reveal()
			cue.emit(&"stone")
			_player.notice.emit("A hidden passage. The balance lets you take one side.")
		&"gift", &"print":
			if choice != &"" or (id == &"gift" and not _pack(gift)):
				return
			choice = id
			if choice == &"print":
				_player.grant_xp(print_xp)
				_player.notice.emit("%s   ·   Engraving copied   +%d XP" % [PRINTS[(depth - 1) % PRINTS.size()], print_xp])
				cue.emit(&"stone")
			_art.set_caches(ration_taken, relic_taken, choice)


func _pack(kind: StringName) -> bool:
	if _player.inventory.add_item(Item.supply(kind)):
		cue.emit(&"supply")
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
	return {"ration": ration_taken, "relic": relic_taken, "threat": threat, "guards": guards,
		"fallen": _fallen.duplicate(), "workings": plan.cut >= 0, "opened": plan.opened, "choice": choice}


func shutdown() -> void:
	if _combat.enemy_removed.is_connected(_on_guard_removed):
		_combat.enemy_removed.disconnect(_on_guard_removed)
	for guard: Node2D in _guards.values():
		_combat.despawn_enemy(guard)
	_guards.clear()
	_body.collision_layer = 0
	hide()
