extends SceneTree

## Exercise cave/surface boundaries and a real restart without opening a player's log.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "ebb-playtest-" not in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(FieldLog.SLOT) or OS.get_cmdline_user_args().has("--ephemeral"):
		printerr("Select a fresh ebb-playtest- user-data directory for this persistence test.")
		quit(2)
		return
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene
	var player: ExpeditionPlayer = game.player
	game._menu_action()
	player.position = game.atlas.camp + SurveyPost.CACHE
	_press(KEY_R)
	_press(KEY_R)
	_press(KEY_R)
	_press(KEY_E)
	_check(player.inventory.is_carrying(&"salted_jerky") and not player.inventory.is_carrying(&"chalk") and game.stock_used.get(0) == 1, "browsing can pack the third supply while leaving two earlier items in place")
	var mouth: SurveySite
	for site: SurveySite in game.atlas.sites:
		if site.kind == &"den":
			mouth = site
			break
	var camp_item: Vector2 = game.atlas.camp + Vector2(210, 0)
	player.inventory.spawn_pickup(&"soda_can", camp_item)
	player.set_chalk_mark(camp_item)
	player.position = mouth.position + SurveyPost.ROPE
	game.groups.update(player.position, player.level)
	var guard: Node2D = game.groups.living[Vector2i(mouth.id, 0)]
	player.position = guard.global_position - ExpeditionCombat.PLAYER_CENTER + Vector2.RIGHT * 45.0
	game.combat._physics_process(1.0 / 60.0)
	_check(guard.state == ExpeditionCombat.Enemy.State.WINDUP and game.sound._warning.playing, "the surface attack tell and warning begin together")
	player.position = game.atlas.camp
	_press(KEY_E)
	_check(game.hud.screen == ExpeditionHUD.Screen.DIALOGUE and not game.sound._warning.playing, "speaking to Mara cuts off the warning")
	_press(KEY_E)
	player.position = mouth.position + SurveyPost.ROPE
	var roster: Dictionary = game.groups.snapshot()
	game.combat.fire_player(player.position, Vector2.UP)
	game.interact()
	var down: RefCounted = game.underground
	_check(down.floor_node != null and down.floor_node.depth == 1, "E at a physical surface rope enters the den")
	if down.floor_node == null:
		quit(1)
		return
	_check(game.groups.living.is_empty() and game.groups.snapshot() == roster and game.combat.projectiles.is_empty(), "surface guards and missiles leave the active simulation")
	var cave_guard: Node2D = down.floor_node._guards[0]
	player.position = cave_guard.global_position - ExpeditionCombat.PLAYER_CENTER + Vector2.RIGHT * 45.0
	game.combat._physics_process(1.0 / 60.0)
	_check(cave_guard.state == ExpeditionCombat.Enemy.State.WINDUP and game.sound._warning.playing, "the next encounter has its own warning below ground")
	_press(KEY_M)
	_check(game.hud.screen == ExpeditionHUD.Screen.MAP and game.hud._chart.chalk_mark == camp_item, "the surface map retains its own chalk while underground")
	_press(KEY_M)
	player.position = down.floor_node.relic_position()
	game.interact()
	_check(down.floor_node.relic_taken, "a specimen is taken from the interior case")
	var cave_item: Vector2 = down.floor_node.ration_position()
	player.inventory.spawn_pickup(&"carrot", cave_item)
	player.set_chalk_mark(cave_item)
	player.position = down.floor_node.shaft_position()
	game.interact()
	_check(down.floor_node.depth == 2 and down.collect_drops().is_empty(), "deeper floor keeps an independent inventory of loose supplies")
	player.position = down.floor_node.ration_position()
	game.interact()
	_check(down.floor_node.ration_taken, "depth-two ration collected")
	game._save()
	var saved := FieldLog.read_slot()
	_check(saved.depth == 2 and saved.delve_site == mouth.id, "field log records the active cave and depth")
	paused = false
	reload_current_scene()
	await scene_changed
	game = current_scene
	game._menu_action()
	_check(game._taken_stock.get(0) == PackedInt32Array([2]), "locker selections survive a restart")
	player = game.player
	down = game.underground
	_check(down.floor_node != null and down.floor_node.depth == 2 and down.floor_node.ration_taken and player.position == saved.position, "restart resumes the same underground floor, position and stock")
	player.position = down.floor_node.entry_position()
	game.interact()
	_check(down.floor_node == null and player.position.distance_to(mouth.position) < 200.0, "depth-two rope returns directly to its actual mouth")
	_check(player.chalk_mark == camp_item and _contains(down.collect_drops(), "soda_can", camp_item), "surface chalk and loose items return")
	player.position = mouth.position + SurveyPost.ROPE
	game.interact()
	_check(down.floor_node.relic_taken and player.chalk_mark == cave_item and _contains(down.collect_drops(), "carrot", cave_item), "returning to floor one preserves the opened case, chalk and loose gear")
	var free_slot := player.inventory.inventory_array.find(null)
	if free_slot < 0:
		free_slot = 0
		player.inventory.remove_item(free_slot)
	player.inventory.add_item(Item.supply(&"wild_berries"))
	player.inventory.select_item(free_slot)
	var probe := RandomNumberGenerator.new()
	probe.seed = 13
	var before_roll := probe.state
	while probe.randi_range(0, 1) != 0:
		before_roll = probe.state
	player._food_rng.state = before_roll
	player.hp = 6.0
	_press(KEY_F)
	var fallen := FieldLog.read_slot()
	_check(fallen.get("fallen", false) and "wild_berries" not in fallen.player.inventory.slots, "lethal berries are spent in the immediate defeat checkpoint")
	game._menu_action()
	_check(down.floor_node == null and player.position == game.atlas.camp and player.hp > 0.0, "a downed explorer returns to camp with blood")
	player.position = mouth.position + SurveyPost.ROPE
	game.interact()
	_check(down.collect_drops().size() >= 3, "the equipment from an underground defeat stays on that floor")
	player.position = down.floor_node.entry_position()
	game.interact()
	_check(game.country.cell == Vector2i.ZERO and not game.assignment.finished, "the cave return keeps the far-country commission open")
	var found: Dictionary = {}
	for page: int in 24:
		for place: SurveySite in game.atlas.sites:
			if place.kind in [&"den", &"village", &"ruin"]:
				player.position = place.position
				game.interact()
			for kind: StringName in game._stock(place):
				found[kind] = true
		if game.catalogue.size() == 12 and found.size() == Item.SUPPLIES.size():
			break
		# This fixture stages the local sampling points. The end-to-end playtest walks them.
		var old_id := game.get_instance_id()
		var old_cell: Vector2i = game.country.cell
		player.position = game.atlas.port_route(Vector2i.RIGHT)[-1] - Vector2(12, 0)
		Input.action_press("right")
		for i: int in 120:
			await physics_frame
			if current_scene == game and game.hud.screen == ExpeditionHUD.Screen.UPGRADE:
				_press(KEY_4)
			if current_scene != null and current_scene.get_instance_id() != old_id:
				break
		Input.action_release("right")
		if current_scene == null or current_scene.get_instance_id() == old_id:
			_check(false, "specimen survey could cross to the neighbouring district")
			break
		game = current_scene
		player = game.player
		_check(game.country.cell == old_cell + Vector2i.RIGHT, "new specimen survey takes place in its own district")
		if page == 0:
			var entry := player.position
			player.take_hit(player.max_hp * 2.0)
			game._menu_action()
			_check(player.hp > 0 and player.position.distance_to(entry) < 70.0 and player.position.distance_to(game.atlas.camp) > CountryGeography.HALF - 100, "a defeat on an unknown bank returns to that bank without moving toward the district centre")
	_check(game.catalogue.size() == 12 and game.hud.kills == 0, "all twelve outer-region records can be filed without a kill across districts")
	_check(found.size() == Item.SUPPLIES.size() and found.size() == 20, "country lockers supply all twenty proposed pickups")
	print("Cave exchange and restart: %d failures." % failures)
	paused = false
	unload_current_scene()
	var silence_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < silence_at:
		OS.delay_msec(8)
		await process_frame
	quit(1 if failures else 0)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _contains(drops: Array, kind: String, at: Vector2) -> bool:
	for drop: Dictionary in drops:
		if drop.kind == kind and drop.position == at:
			return true
	return false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
