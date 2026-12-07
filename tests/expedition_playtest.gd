extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026
## Reach the ending without any mandatory waystones, keys, combat or NPC conversations.
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene
	var player := game.get_node("Player") as ExpeditionPlayer
	var world := game.get_node("WorldStreamer") as WorldStreamer
	var hud: ExpeditionHUD = game.get("hud")
	_check(paused and hud.screen == ExpeditionHUD.Screen.TITLE, "title holds the simulation")
	_key(KEY_ENTER)
	await physics_frame
	_check(hud.mission == "Find your missing arm" and hud.journal_notes.is_empty(), "the destination is known but the route is undiscovered")
	var combat: Node = game.get("combat")
	_fire_at(Vector2(24, 200))
	_check(combat.projectiles.size() == 1, "can fire a practice shot while standing still")
	for i: int in 65:
		await physics_frame
	_check(combat.projectiles.is_empty() and not combat.encounters_awake, "practice shots expire during the quiet opening")
	_key(KEY_J)
	var resting_hp := player.hp
	for i: int in 10:
		await physics_frame
	_check(paused and player.hp == resting_hp, "field journal pauses health and travel")
	_key(KEY_ESCAPE)
	var ending := game.get("_remains") as TrailLandmark
	await _walk_to(player, ending.position, world.seed_value)
	_check(hud.stones == 0 and hud.journal_notes.is_empty(), "no conversation, fuse or waystone is required")
	_check(hud.visited_regions == 31, "the route crosses all five areas")
	_key(KEY_E)
	_check(hud.screen == ExpeditionHUD.Screen.VICTORY and paused, "recovering the arm ends the run")
	print("Arm recovered in %d seconds with %.1f HP and %d optional lights" % [int(hud.elapsed), player.hp, hud.stones])
	if hud.screen != ExpeditionHUD.Screen.VICTORY:
		quit(1)
		return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	hud = game.get("hud")
	player = game.get_node("Player") as ExpeditionPlayer
	_check(hud.screen == ExpeditionHUD.Screen.TITLE and player.hp == 100.0 and hud.stones == 0, "new run resets progress")
	_key(KEY_ENTER)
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
	_key(KEY_E)
	var cached: Array[TrailLandmark] = game.get("_caches")
	player.position = cached[0].position
	var count_before := game.get_child_count()
	_key(KEY_E)
	_key(KEY_E)
	_check(cached[0].lit and game.get_child_count() == count_before + 2, "caches release their supplies once")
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


func _walk_to(player: ExpeditionPlayer, destination: Vector2, world_seed: int) -> void:
	var ticks := 0
	while player.position.distance_to(destination) > 70.0 and ticks < 9000 and player.hp > 0.0:
		var guide := destination
		if destination.x - player.position.x > 200.0:
			var look_ahead := player.position.x + 155.0
			guide = Vector2(look_ahead, ExpeditionRoute.center_y(look_ahead, world_seed))
		_walk(player.global_position.direction_to(guide))
		if player.hp < 66.0:
			_eat_meat(player)
		await physics_frame
		ticks += 1
	_walk(Vector2.ZERO)
	_check(player.position.distance_to(destination) <= 70.0 and player.hp > 0.0, "walked the live trail to %s" % destination)


func _walk(direction: Vector2) -> void:
	for action: StringName in [&"up", &"down", &"left", &"right"]:
		Input.action_release(action)
	if absf(direction.y) > 0.08:
		Input.action_press(&"up" if direction.y < 0 else &"down", absf(direction.y))
	if absf(direction.x) > 0.08:
		Input.action_press(&"left" if direction.x < 0 else &"right", absf(direction.x))


func _eat_meat(player: ExpeditionPlayer) -> void:
	for slot: int in player.inventory.inventory_array.size():
		var item := player.inventory.inventory_array[slot]
		if item != null and item.kind == &"fresh_meat":
			_key(KEY_1 + slot as Key)
			_key(KEY_F)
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
