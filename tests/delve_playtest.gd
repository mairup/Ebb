extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/delve_playtest.gd
var failures := 0
var reports := 0
var down := 0
var out := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	var combat: Node2D = load("res://scripts/combat/expedition_combat.gd").new()
	world.add_child(combat)
	var site := SurveySite.new()
	site.id = 7
	site.risk = 2
	site.region = 3
	player.set_physics_process(false)
	combat.set_physics_process(false)
	var layouts: Dictionary = {}
	for seed_value: int in 24:
		for depth: int in [1,3,12]:
			var floor_node := _open(world, player, combat, WorldSeed.new(seed_value), site, depth)
			var expected := 3 if depth >= 3 else 2
			_check(combat.enemies.size() == expected and floor_node.threat <= 5, "a floor has 2–3 guards and capped threat")
			var sentry: Node2D = floor_node._guards[0]
			var expected_sentry := &"fault_bellkeeper" if depth % 3 == 0 else &"shale_moth"
			_check(sentry.kind == expected_sentry, "the quarry gallery introduces moths before its bellkeeper")
			var route := _route(floor_node, &"shaft", true)
			_check(not route.is_empty() and not _route(floor_node, &"ration", false).is_empty() and not _route(floor_node, &"relic", false).is_empty(), "every fixture is connected and a route to the shaft avoids the watch")
			layouts[hash(floor_node.floor_cells)] = true
			floor_node.shutdown()
			floor_node.free()
	_check(layouts.size() >= 65, "independent mines and depths change gallery layout across seeds")

	var mine := _open(world, player, combat, WorldSeed.new(13), site, 3)
	var fingerprint := hash(mine.floor_cells)
	mine.descend_requested.connect(func() -> void: down += 1)
	mine.leave_requested.connect(func() -> void: out += 1)
	mine.relic_recovered.connect(func(_d: int) -> void: reports += 1)
	_check(mine.prompt().contains("return rope") and player.global_position == mine.entry_position(), "entry starts on a marked return rope")
	mine.interact()
	_check(out == 1, "the rope immediately reaches the surface")
	await physics_frame
	var body: StaticBody2D = mine._body
	_check(body.get_child_count() < 130 and body.get_child_count() > 5, "merged wall geometry builds a modest number of real solid shapes")
	var wall_at := _wall_face(mine)
	player.global_position = wall_at + Vector2(0,51)
	_check(player.test_move(player.global_transform, Vector2.UP*96), "the player body physically collides with stone")
	var sample_at := wall_at + Vector2(0,-29)
	_check(mine.sample_surface(sample_at) == BiomeData.Biome.CAVE_WALL, "stone carries a dry solid ground type")
	var shot_at := player.global_position + player.SHOT_OFFSET
	combat.fire_player(shot_at, Vector2.UP)
	combat._physics_process(0.23)
	_check(combat.projectiles.is_empty(), "a blood shot actually expires on the rock face")

	player.global_position = mine.entry_position()
	player.set_physics_process(true)
	combat.set_physics_process(true)
	var route := _route(mine, &"shaft", true)
	var ticks := await _walk(mine, player, route)
	player.set_physics_process(false)
	combat.set_physics_process(false)
	_check(ticks > 400 and ticks < 3200 and mine.prompt().contains("Descend"), "real movement traverses a seeded floor at walking pace")
	_check(mine._fallen.is_empty() and player.hp > 100.0 - ticks/60.0 * ExpeditionPlayer.DRAIN_PER_SECOND - 1.0, "the direct descent needs no kills and avoids contact damage")
	mine.interact()
	_check(down == 1, "the shaft opens another floor while every guard lives")
	player.global_position = mine.ration_position()
	mine.interact()
	mine.interact()
	_check(mine.ration_taken and player.inventory.inventory_array.count(null) == 3, "the ration tin can be emptied once")
	player.global_position = mine.relic_position()
	for i: int in 3:
		player.inventory.add_item(Item.supply(&"fresh_meat"))
	mine.interact()
	_check(not mine.relic_taken and reports == 0, "a full pack leaves the specimen safely in its case")
	player.inventory.remove_item(4)
	mine.interact()
	mine.interact()
	_check(mine.relic_taken and reports == 1, "the optional specimen can be taken once while its guards live")
	var survivor: Node2D = mine._guards[1]
	survivor.take_damage(7)
	var survivor_hp: float = survivor.health
	var dead: Node2D = mine._guards[0]
	combat.rock_landed(dead.global_position+mine.GUARD_FOOT,Vector2(12,12),10000.0)
	var saved: Dictionary = bytes_to_var(var_to_bytes(mine.snapshot()))
	mine.shutdown()
	mine.free()
	var restored := _open(world, player, combat, WorldSeed.new(13), site, 3, saved)
	_check(hash(restored.floor_cells) == fingerprint and restored.ration_taken and restored.relic_taken, "returning to this floor restores layout and exhausted caches")
	_check(restored._guards.size() == 2 and not restored._guards.has(0) and is_equal_approx(restored._guards[1].health, survivor_hp), "dead and wounded occupants persist")
	restored.shutdown()
	restored.free()
	# Pre-roster saves know each slot's health, position and stolen supplies, but omit species.
	saved.fallen.erase(0)
	saved.guards[0] = {"hp": 11.0}
	for slot: int in saved.guards:
		saved.guards[slot].erase("kind")
	var legacy := _open(world, player, combat, WorldSeed.new(13), site, 3, saved)
	var old_guard: Node2D = legacy._guards[0]
	_check(old_guard.kind in [&"rock_beetle", &"rocky_spider"] and is_equal_approx(old_guard.health, 11.0), "an earlier mine keeps its original wounded guard")
	_check(legacy.snapshot().guards[0].kind == old_guard.kind, "saving a legacy gallery records its restored species")
	legacy.shutdown()
	legacy.free()
	print("Delve gallery geometry, playthrough, cover and persistence: %d failures; %d distinct layouts; walk %.1f s" % [failures, layouts.size(), ticks/60.0])
	quit(1 if failures else 0)


func _open(world: Node2D, player: ExpeditionPlayer, combat: Node2D, seed_value: WorldSeed, site: SurveySite, depth: int, state: Dictionary = {}) -> Node2D:
	var floor_node: Node2D = load("res://scripts/survey_delve.gd").new()
	world.add_child(floor_node)
	floor_node.setup(player, combat, seed_value, site, depth, state)
	return floor_node


func _route(floor_node: Node2D, target: StringName, avoid_watch: bool) -> Array[Vector2i]:
	var start: Vector2i = floor_node.marks[&"rope"]
	var end: Vector2i = floor_node.marks[target]
	var queue: Array[Vector2i] = [start]
	var prev := {start:start}
	var step := 0
	while step < queue.size():
		var cell := queue[step]
		step += 1
		if cell == end:
			var path: Array[Vector2i] = []
			while cell != start:
				path.push_front(cell)
				cell = prev[cell]
			return path
		for direction: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
			var next := cell+direction
			if prev.has(next) or not floor_node.floor_cells.has(next):
				continue
			if avoid_watch and not _quiet(floor_node, next):
				continue
			prev[next] = cell
			queue.append(next)
	return []


func _quiet(floor_node: Node2D, cell: Vector2i) -> bool:
	var center: Vector2 = floor_node._world(cell) + Vector2(0,-45)
	for guard: Node2D in floor_node._guards.values():
		if center.distance_to(guard.home) <= guard.guard_radius + 45:
			return false
	return true


func _wall_face(floor_node: Node2D) -> Vector2:
	for cell: Vector2i in floor_node.floor_cells:
		if not floor_node.floor_cells.has(cell+Vector2i.UP) and cell.distance_to(floor_node.marks[&"rope"]) < 3:
			return floor_node._world(cell) - Vector2(0,floor_node.CELL*0.5)
	return Vector2.INF


func _walk(floor_node: Node2D, player: ExpeditionPlayer, route: Array[Vector2i]) -> int:
	var ticks := 0
	for cell: Vector2i in route:
		var target: Vector2 = floor_node._world(cell)
		while player.global_position.distance_to(target) > 8.0 and ticks < 3200:
			var offset: Vector2 = target - player.global_position
			Input.action_press("left") if offset.x < -5.0 else Input.action_release("left")
			Input.action_press("right") if offset.x > 5.0 else Input.action_release("right")
			Input.action_press("up") if offset.y < -5.0 else Input.action_release("up")
			Input.action_press("down") if offset.y > 5.0 else Input.action_release("down")
			await physics_frame
			ticks += 1
	for action: String in ["left","right","up","down"]:
		Input.action_release(action)
	return ticks


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
