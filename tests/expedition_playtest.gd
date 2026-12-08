extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026
## Add --survey after the seed to walk the marked lanes, inspect evidence and search for food.
var failures: int = 0
var meals: int = 0
var healing: float = 0.0
var locker_items: int = 0
var visited_sources: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene
	var player := game.get_node("Player") as ExpeditionPlayer
	var world := game.get_node("WorldStreamer") as WorldStreamer
	var hud: ExpeditionHUD = game.get("hud")
	var combat: Node = game.get("combat")
	_check_guards(combat, world)
	_check(paused and hud.screen == ExpeditionHUD.Screen.TITLE, "title holds the simulation")
	_key(KEY_ENTER)
	await physics_frame
	_check(hud.mission == "Find your missing arm" and hud.journal_notes.is_empty(), "the destination is known but the route is undiscovered")
	_key(KEY_J)
	var resting_hp := player.hp
	for i: int in 10:
		await physics_frame
	_check(paused and player.hp == resting_hp, "field journal pauses health and travel")
	_key(KEY_ESCAPE)
	var survey := OS.get_cmdline_user_args().has("--survey")
	if not await _travel(game, player, world, hud, survey):
		quit(1)
		return
	_check(hud.stones == 0 and hud.kills == 0, "the party can reach the winch with zero kills and zero waystones")
	if survey:
		_check(visited_sources == 4, "all four optional field sources could be read from the road")
		_check(locker_items > 0, "the marked lanes provided reachable food")
	else:
		_check(hud.journal_notes.is_empty(), "the winch can be located with zero clues")
	_check(hud.visited_regions == 31, "the route crosses all five areas")
	_key(KEY_E)
	_check(hud.screen == ExpeditionHUD.Screen.VICTORY and paused, "recovering the arm ends the run")
	print("Seed %d | %s | %s | %.1f active seconds | %.1f HP | %.1f HP spent | %d kills | %d waystones | %d clues | %d provisions consumed | %d locker items" % [
		world.seed_value, world.generator.rooms.back().approach_name, "marked lanes" if survey else "shortcuts", hud.elapsed, player.hp,
		100.0 + healing - player.hp, hud.kills, hud.stones, visited_sources, meals, locker_items])
	if hud.screen != ExpeditionHUD.Screen.VICTORY:
		quit(1)
		return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	hud = game.get("hud")
	player = game.get_node("Player") as ExpeditionPlayer
	world = game.get_node("WorldStreamer") as WorldStreamer
	_check(hud.screen == ExpeditionHUD.Screen.TITLE and player.hp == 100.0 and hud.stones == 0, "new run resets progress")
	_key(KEY_ENTER)
	await physics_frame
	combat = game.get("combat")
	_fire_at(Vector2(24, 200))
	_check(combat.projectiles.size() == 1, "can fire a practice shot while standing still")
	for i: int in 65:
		await physics_frame
	_check(combat.projectiles.is_empty() and not combat.encounters_awake, "practice shots expire during the quiet opening")
	var stones: Array[TrailLandmark] = game.get("_stones")
	for index: int in [2, 0, 1]:
		player.position = stones[index].position
		_key(KEY_E)
		_key(KEY_E)
	_check(hud.stones == 3 and hud.journal_notes.size() == 3, "optional landmarks work in any order and count once")
	var receiver := game.get("_receiver") as TrailLandmark
	player.position = receiver.position
	_key(KEY_E)
	_check(paused and receiver.lit, "the receiver gives a clue even before visiting Mara or the field case")
	_check_radio(hud, world)
	_key(KEY_E)
	var cached: Array[TrailLandmark] = game.get("_caches")
	player.position = cached[0].position
	var count_before := game.get_child_count()
	_key(KEY_E)
	_key(KEY_E)
	_check(cached[0].lit and game.get_child_count() == count_before + 2, "caches release their supplies once")
	await _revisit_locker(game, world, player, hud)
	var huts: Dictionary = game.get("_shelters")
	if not huts.is_empty():
		var coord: Vector2i = huts.keys()[0]
		var hut: SurveyShelter = huts[coord]
		player.position = hut.position
		for i: int in PlayerInventory.MAX_SLOTS:
			player.inventory.add_item(Item.supply(&"salted_jerky"))
		var nodes_before := game.get_child_count()
		_key(KEY_E)
		_check(not hut.searched and game.get_child_count() == nodes_before, "a full pack leaves supplies in the locker")
		player.inventory.remove_item(0)
		_key(KEY_E)
		_check(not hut.searched, "one free slot takes only one supply")
		game.call("_unload_shelter", coord)
		game.call("_load_shelter", coord)
		player.inventory.remove_item(1)
		_key(KEY_E)
		_check(huts[coord].searched and not player.inventory.inventory_array.has(null), "a returning player can take the remaining supply")
		game.call("_unload_shelter", coord)
		game.call("_load_shelter", coord)
		_check(huts[coord].position == player.position and huts[coord].searched, "reloading the shelter preserves its site and empty locker")
	player.take_hit(200.0)
	_check(paused and hud.screen == ExpeditionHUD.Screen.DEFEAT, "death ends play")
	_key(KEY_ENTER)
	await scene_changed
	_check(current_scene.get("hud").screen == ExpeditionHUD.Screen.TITLE, "retry after defeat")
	print("Expedition checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _check_radio(hud: ExpeditionHUD, world: WorldStreamer) -> void:
	var kiln: EncounterRoom = world.generator.rooms.back()
	var side := "north" if kiln.exit.y < ExpeditionRoute.center_y(kiln.exit.x, world.seed_value) else "south"
	var note := hud.journal_notes[-1]
	_check(kiln.approach_name in note and side in note, "the radio names the chosen kiln and the side its winch stands on")


func _check_guards(combat: Node, world: WorldStreamer) -> void:
	for room: EncounterRoom in world.generator.rooms:
		if room.kind == &"ruined_kiln":
			continue
		if room.kind == &"reed_ford":
			_check(world.current_at(room.hazard).length() > 0.9, "the open gravel ford has a strong downstream current")
			var crossed_water := false
			for j: int in range(1, room.safe_path.size()):
				var start := room.safe_path[j - 1]
				var end := room.safe_path[j]
				var steps := ceili(start.distance_to(end) / 24.0)
				for k: int in steps:
					var at := start.lerp(end, (k + 0.5) / steps)
					if world.sample_surface(at) in BiomeData.WET and not world.generator.river_current(at).is_zero_approx():
						crossed_water = true
						_check(world.current_at(at).length() < 0.2, "the rope crossing breaks the current")
			_check(crossed_water, "the rope crossing still spans flowing water")
		var species: StringName
		match room.kind:
			&"reed_ford": species = &"wolf" if room == world.generator.rooms.front() else &"marsh_flower"
			&"supply_hut": species = &"dwarf_thief"
			&"quarry_yard": species = &"rock_beetle"
		var found := false
		for enemy: Node2D in combat.enemies:
			var feet: Vector2 = enemy.home + enemy.FOOT_OFFSET
			if enemy.kind != species or room.guard_post.distance_to(feet) > 1.0:
				continue
			found = true
			_check(world.sample_surface(feet) not in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN], "the %s guard has walkable footing" % room.kind)
			_check(feet.distance_to(room.shelter) > enemy.guard_radius, "shelter lies outside the %s guard's pursuit range" % room.kind)
			break
		_check(found, "the %s shortcut has its guard on valid ground" % room.kind)


func _revisit_locker(game: Node, world: WorldStreamer, player: ExpeditionPlayer, hud: ExpeditionHUD) -> void:
	var field: ExpeditionField = game.get("field")
	var room := world.generator.rooms[0]
	var kiln: EncounterRoom = world.generator.rooms.back()
	player.position = room.supply
	await process_frame
	await process_frame
	_check(field.art_by_room.has(room) and field.room_at_store(player.position) == room, "the first locker loads with its terrain")
	for i: int in PlayerInventory.MAX_SLOTS:
		player.inventory.add_item(Item.supply(&"salted_jerky"))
	_key(KEY_E)
	_check(field.supplies_left(room) == 2, "a full inventory leaves both locker items in place")
	player.inventory.remove_item(0)
	_key(KEY_E)
	_check(field.supplies_left(room) == 1, "one free slot takes exactly one ration")
	_check(player.inventory.inventory_array[0].kind == &"fresh_meat", "the first free slot gets guaranteed healing")
	var old_notes := hud.journal_notes.duplicate()
	for expected: int in [1, 0]:
		player.position = kiln.entrance
		await process_frame
		await process_frame
		_check(not field.art_by_room.has(room), "moving to the kiln unloads the first room")
		player.position = room.supply
		await process_frame
		await process_frame
		_check(field.art_by_room.has(room) and field.supplies_left(room) == expected, "the room and its remaining stock return")
		_check(old_notes == hud.journal_notes, "field observations survive streaming out and back")
		player.inventory.remove_item(0)
		_key(KEY_E)
		_check(field.supplies_left(room) == 0 and field.art_by_room[room].depleted, "the locker shows empty after the last ration")
		if expected == 0:
			_check(player.inventory.inventory_array[0] == null, "an empty locker never refills")
		else:
			_check(player.inventory.inventory_array[0].kind == &"salted_jerky", "the ford locker kept its remaining jerky")
	var second_supply: Dictionary[StringName, StringName] = {
		&"supply_hut": &"fresh_meat", &"quarry_yard": &"red_button", &"ruined_kiln": &"dragon_fruit"
	}
	for other: EncounterRoom in world.generator.rooms:
		if not second_supply.has(other.kind):
			continue
		player.position = other.supply
		await process_frame
		await process_frame
		player.inventory.remove_item(0)
		player.inventory.remove_item(1)
		_key(KEY_E)
		var food: Item = player.inventory.inventory_array[0]
		var tool: Item = player.inventory.inventory_array[1]
		_check(food != null and food.kind == &"fresh_meat" and tool != null and tool.kind == second_supply[other.kind], "the %s locker offers its own provisions" % other.kind)
		_check(field.is_sheltered(player.position), "the %s locker provides cover" % other.kind)
		second_supply.erase(other.kind)


func _travel(game: Node, player: ExpeditionPlayer, world: WorldStreamer, hud: ExpeditionHUD, survey: bool) -> bool:
	var field: ExpeditionField = game.get("field")
	var pending: Array[TrailLandmark] = []
	if survey:
		for key: StringName in [&"_guide", &"_case", &"_receiver", &"_medic"]:
			pending.append(game.get(key))
		pending.sort_custom(func(a: TrailLandmark, b: TrailLandmark) -> bool: return a.position.x < b.position.x)
	else:
		Input.action_press("run")
	for room: EncounterRoom in world.generator.rooms:
		while not pending.is_empty() and pending[0].position.x < room.entrance.x:
			var source: TrailLandmark = pending.pop_front()
			if not await _walk_to(player, source.position, world.seed_value, true):
				return false
			_key(KEY_E)
			_check(hud.screen == ExpeditionHUD.Screen.DIALOGUE, "could read optional source at %s" % source.position)
			if hud.screen != ExpeditionHUD.Screen.DIALOGUE:
				return false
			match source.kind:
				TrailLandmark.Kind.GUIDE: _check("orange" in hud.journal_notes[-1], "Mara identifies the marked route")
				TrailLandmark.Kind.FIELD_CASE: _check("winch" in hud.journal_notes[-1], "the field report identifies the kiln landmark")
				TrailLandmark.Kind.RECEIVER: _check_radio(hud, world)
				TrailLandmark.Kind.MEDIC: _check("shadow" in hud.journal_notes[-1], "Ivo identifies the rockfall warning")
			visited_sources += 1
			_key(KEY_E)
		if not await _walk_to(player, room.entrance, world.seed_value, true):
			return false
		_check(not hud.field_sign.is_empty() and hud.field_sign == field.arrival_hint(player.position), "the HUD displays the local fork at its entrance")
		var lane := room.safe_path if survey else room.short_path
		for waypoint: Vector2 in lane:
			if not survey and room.kind == &"ruined_kiln" and waypoint.is_equal_approx(room.hazard):
				var edge := room.hazard.move_toward(player.position, 195.0)
				if not await _walk_to(player, edge, world.seed_value, false):
					return false
				var fall: LavaRockfall = game.get("atmosphere").kiln_fall
				var warned := false
				for tick: int in 330:
					warned = warned or fall._warning_left > 0.0
					if warned and fall._dust_left > 0.0:
						break
					await physics_frame
				_check(warned and fall._dust_left > 0.0 and fall.position.is_equal_approx(room.hazard), "the visible warning ends in a strike on the short crossing")
			if not await _walk_to(player, waypoint, world.seed_value, false):
				return false
			if survey and field.room_at_store(player.position) == room:
				var before := field.supplies_left(room)
				_key(KEY_E)
				locker_items += before - field.supplies_left(room)
	Input.action_release("run")
	var ending := game.get("_remains") as TrailLandmark
	return await _walk_to(player, ending.position, world.seed_value, false)


func _walk_to(player: ExpeditionPlayer, destination: Vector2, world_seed: int, road: bool) -> bool:
	var ticks := 0
	var last_progress := player.position
	while player.position.distance_to(destination) > 24.0 and player.hp > 0.0:
		var guide := destination
		if road and absf(destination.x - player.position.x) > 200.0:
			var look_ahead := player.position.x + signf(destination.x - player.position.x) * 145.0
			guide = Vector2(look_ahead, ExpeditionRoute.center_y(look_ahead, world_seed))
		_walk(player.global_position.direction_to(guide))
		if ticks % 30 == 0:
			_use_provisions(player)
		await physics_frame
		ticks += 1
		# Two seconds without moving ten pixels indicates a blocked approach, even if it is waded.
		if ticks % 120 == 0:
			if last_progress.distance_to(player.position) < 10.0 or ticks > 9000:
				break
			last_progress = player.position
	_walk(Vector2.ZERO)
	var reached := player.position.distance_to(destination) <= 24.0 and player.hp > 0.0
	_check(reached, "walk to %s stopped at %s with %.1f HP, ground %s" % [destination, player.position, player.hp, player._terrain.surface])
	return reached


func _walk(direction: Vector2) -> void:
	for action: StringName in [&"up", &"down", &"left", &"right"]:
		Input.action_release(action)
	if absf(direction.y) > 0.08:
		Input.action_press(&"up" if direction.y < 0 else &"down", absf(direction.y))
	if absf(direction.x) > 0.08:
		Input.action_press(&"left" if direction.x < 0 else &"right", absf(direction.x))


func _use_provisions(player: ExpeditionPlayer) -> void:
	for slot: int in player.inventory.inventory_array.size():
		var item := player.inventory.inventory_array[slot]
		if item == null:
			continue
		if (item.kind == &"fresh_meat" and player.hp < 72.0) or (item.kind == &"salted_jerky" and player.jerky_left <= 0):
			var before := player.hp
			_key(KEY_1 + slot as Key)
			_key(KEY_F)
			healing += player.hp - before
			meals += 1
			return


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _fire_at(screen_point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_point
	motion.global_position = screen_point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = screen_point
		click.global_position = screen_point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)
