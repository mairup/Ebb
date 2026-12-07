extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --seed=2026
## Exercise a complete run with ordinary walking, interactions, supplies and mouse fire.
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
	_check(hud.destination == "Speak to Mara", "opening lead points to the guide")
	var combat: Node = game.get("combat")
	player._fire(player.position + Vector2.LEFT * 700)
	_check(combat.projectiles.size() == 1, "can fire a practice shot in camp")
	for i: int in 65:
		await physics_frame
	_check(combat.projectiles.is_empty() and not combat.encounters_awake, "practice shots expire during the quiet opening")
	_key(KEY_E)
	_check(paused and hud.screen == ExpeditionHUD.Screen.DIALOGUE, "guide conversation opens")
	_key(KEY_E)
	_key(KEY_J)
	var resting_hp := player.hp
	for i: int in 10:
		await physics_frame
	_check(paused and player.hp == resting_hp and hud.journal_notes.size() == 1, "field journal retains the clue and pauses health")
	_key(KEY_ESCAPE)

	# Visit out of order, then restore camp before the timed walking playthrough.
	var camp := player.position
	player.position = ExpeditionRoute.point(4, world.seed_value)
	_key(KEY_E)
	_check(game.get("_boss") == null, "beacon requires all three stones")
	player.position = ExpeditionRoute.point(2, world.seed_value)
	_key(KEY_E)
	_check(hud.stones == 0, "waystones must be lit in order")
	var caches: Array[TrailLandmark] = game.get("_caches")
	player.position = caches[0].position
	var world_nodes := game.get_child_count()
	_key(KEY_E)
	_key(KEY_E)
	_check(caches[0].lit and game.get_child_count() == world_nodes + 2, "cache releases its two supplies only once")
	player.position = camp

	var case_site := game.get("_case") as TrailLandmark
	var receiver := game.get("_receiver") as TrailLandmark
	player.position = receiver.position
	_key(KEY_E)
	_check(hud.destination == "Find the brass fuse", "the receiver cannot be restored without the fuse")
	_key(KEY_E)
	player.position = camp
	for stop: TrailLandmark in [case_site, receiver]:
		await _walk_to(player, stop.position, world.seed_value)
		_key(KEY_E)
		_check(paused and hud.screen == ExpeditionHUD.Screen.DIALOGUE, "evidence opens for inspection")
		_key(KEY_E)
	_check(case_site.lit and receiver.lit and hud.destination == "Light the Reed Waystone", "case and receiver lead to the first stone")
	for stage: int in range(1, 5):
		if stage == 2:
			_check(hud.destination == "Find Ivo's snow shelter", "Reed light points the player to Ivo")
			var medic := game.get("_medic") as TrailLandmark
			await _walk_to(player, medic.position, world.seed_value)
			_key(KEY_E)
			_key(KEY_E)
			_check(hud.destination == "Light the Frost Waystone", "the medic gives the frost key")
		var destination := ExpeditionRoute.point(stage, world.seed_value)
		await _walk_to(player, destination, world.seed_value)
		_key(KEY_E)
		if stage < 4:
			_check(hud.stones == stage, "lit stone %d" % stage)
	var boss := game.get("_boss") as Node2D
	_check(is_instance_valid(boss), "beacon summons the golem")
	if is_instance_valid(boss):
		# Normal viewport events let the player spend health and spawn actual blood projectiles.
		for volley: int in 25:
			if not is_instance_valid(boss) or hud.screen != ExpeditionHUD.Screen.PLAY:
				break
			if player.hp < 68.0:
				_eat_meat(player)
			var target_screen: Vector2 = boss.get_global_transform_with_canvas().origin
			_fire_at(target_screen)
			for i: int in ceili(ExpeditionPlayer.SHOT_INTERVAL * 60) + 2:
				await physics_frame
	_check(hud.screen == ExpeditionHUD.Screen.VICTORY and paused, "blood shots defeat golem and end run")
	print("End of trail: %d seconds, %.1f HP, %d stones, %d kills" % [int(hud.elapsed), player.hp, hud.stones, hud.kills])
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
	while player.position.distance_to(destination) > 70.0 and ticks < 2400 and player.hp > 0.0:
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
