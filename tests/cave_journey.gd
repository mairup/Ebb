extends SceneTree

## Exercise the same rope and E prompts as the expedition. Optional --views saves native frames.
var failures := 0
var views := false
var walk_ticks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--ephemeral"):
		printerr("Run this playtest with --ephemeral.")
		quit(2)
		return
	views = args.has("--views")
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene
	game._menu_action()
	var mouth: SurveySite
	for site: SurveySite in game.atlas.sites:
		if site.kind == &"den":
			mouth = site
			break
	var player: ExpeditionPlayer = game.player
	var entry := mouth.position + SurveyPost.ROPE
	player.set_chalk_mark(game.atlas.camp)
	player.position = entry
	_press()
	var mine: SurveyDelve = game.underground.floor_node
	_check(mine != null and mine.prompt().contains("return rope"), "E at the mouth starts on the return rope")
	if mine == null:
		quit(1)
		return
	print("Mouth ", mouth.id, " ", mouth.title, " cells ", hash(mine.floor_cells), " marks ", mine.marks)
	await _view("rope", player)
	await _go(mine, player, &"ration")
	await _view("ration", player)
	var slots_before := player.inventory.inventory_array.count(null)
	_press()
	_check(mine.ration_taken and player.inventory.inventory_array.count(null) == slots_before - 1, "the ration reaches the pack")
	await _go(mine, player, &"seam")
	var at := mine._world(mine.marks[&"seam"])
	var direction := at.direction_to(mine._world(mine.marks[&"gift"]))
	var beyond := at + direction * mine.CELL
	await physics_frame
	_check(mine.prompt().contains("hollow") and mine.sample_surface(beyond) == BiomeData.Biome.CAVE_WALL, "a hollow wall blocks the way")
	_check(player.test_move(player.global_transform, direction * 92), "the hidden wall is solid")
	_press()
	await physics_frame
	_check(mine.plan.opened and mine.sample_surface(beyond) == BiomeData.Biome.SHALE, "the fault opens")
	_check(not player.test_move(player.global_transform, direction * 92), "the hidden wall yields")
	await _go(mine, player, &"gift")
	await _view("balance", player)
	var free := player.inventory.inventory_array.find(null)
	while player.inventory.inventory_array.has(null):
		player.inventory.add_item(Item.supply(&"fresh_meat"))
	_press()
	_check(mine.choice == &"" and mine.prompt().contains("XP"), "a full pack preserves both options")
	player.inventory.remove_item(free)
	_press()
	_check(mine.choice == &"gift" and player.inventory.is_carrying(mine.gift), "take the item")
	await _go(mine, player, &"print")
	var xp := player.xp
	_press()
	_check(player.xp == xp and mine.choice == &"gift", "the other pan is sealed")
	var chalk := player.position
	player.set_chalk_mark(chalk)
	player.inventory.spawn_pickup(&"carrot", mine.entry_position())
	# Exercise the game's resume path with the same Variant round trip as a field log.
	# Keep the entire transfer in memory, including the floor inventory and entry point.
	var record: Dictionary = game._capture_record()
	record.position = player.position
	record.delve_site = mouth.id
	record.depth = mine.depth
	record.mouth_entry = entry
	root.set_meta(game.TRANSFER, bytes_to_var(var_to_bytes(record)))
	reload_current_scene()
	await scene_changed
	game = current_scene
	player = game.player
	mine = game.underground.floor_node
	_check(player.position == chalk and player.chalk_mark == chalk and mine.plan.opened and mine.choice == &"gift", "resume inside the passage")
	_check(mine.ration_taken and game.underground.collect_drops().size() == 1, "resume caches and drops")
	await _go(mine, player, &"shaft")
	_press()
	mine = game.underground.floor_node
	_check(mine.depth == 2 and game.underground.collect_drops().is_empty(), "a second gallery has independent drops")
	await _go(mine, player, &"seam")
	_press()
	await _go(mine, player, &"print")
	xp = player.xp
	_press()
	_press()
	_check(mine.choice == &"print" and player.xp == xp + mine.print_xp and player.inventory.inventory_array.count(null) == 0, "copy exactly once with a full pack")
	await _go(mine, player, &"shaft")
	_check(mine.prompt().contains("Boss"), "third-floor warning")
	_press()
	mine = game.underground.floor_node
	_check(mine.depth == 3 and mine._guards.size() == 3 and mine._guards[0].kind in [&"fen_matriarch", &"fault_bellkeeper", &"glasswing", &"cinder_stag"], "third-floor watch")
	player.inventory.remove_item(free)
	# Stage the guarded case to avoid making the test sensitive to a particular dodge.
	player.position = mine.relic_position()
	await _view("watch", player)
	_press()
	_check(mine.relic_taken and player.inventory.is_carrying(mine._relic), "take the guarded deep specimen")
	player.position = mine.entry_position()
	_press()
	_check(game.underground.floor_node == null and player.position == entry and player.chalk_mark == game.atlas.camp, "deep rope restores the surface")
	_press()
	mine = game.underground.floor_node
	_check(mine.depth == 1 and mine.winch_depth == 3 and mine.choice == &"gift" and mine.ration_taken, "return to the same visited gallery")
	await _go(mine, player, &"winch")
	await _view("winch", player)
	_press()
	mine = game.underground.floor_node
	_check(mine.depth == 3 and mine.relic_taken and player.position == mine.entry_position(), "winch skips to the deepest visited landing")
	_press()
	_check(game.underground.floor_node == null and player.position == entry and game.world.visible, "winch round trip exits at the same rope")
	if game._root_seed == 2026 and mouth.id == 2:
		# Measured before the gallery revision on 643c660, Briar Burrows.
		game.underground.floors[Vector2i(mouth.id, 1)] = {"ration":true, "fallen":{1:true}}
		_press()
		mine = game.underground.floor_node
		_check(hash(mine.floor_cells) == 3170778194 and mine._relic == &"spare_battery" and mine._ration == &"fresh_meat", "unversioned layout and both loot rolls")
		_check(mine.ration_taken and mine._guards.size() == 1, "legacy tin and casualties")
		var guards: Dictionary = mine.snapshot().guards
		_check(mine.marks.has(&"winch") and mine.winch_depth == 3, "legacy landing gets the deepest visited winch")
		if mine.marks.has(&"winch"):
			var winch := mine.marks[&"winch"]
			_check(mine.floor_cells.has(winch) and winch.distance_to(mine.marks[&"rope"]) * mine.CELL > 2 * mine.REACH, "legacy winch occupies free floor beyond rope reach")
			await _go(mine, player, &"winch")
			_check(mine.prompt().contains("winch to gallery 3"), "legacy winch prompt")
			_press()
			mine = game.underground.floor_node
			_check(mine.depth == 3 and mine.relic_taken, "legacy winch reaches the visited deep floor")
		_press()
		_check(game.underground.floor_node == null and player.position == entry, "legacy trip exits at the same mouth")
		_press()
		mine = game.underground.floor_node
		_check(hash(mine.floor_cells) == 3170778194 and mine.snapshot().guards == guards, "legacy layout and guards survive another save")
		_press()
	print("Cave journey failures ", failures, ", walked physics ticks ", walk_ticks)
	paused = false
	unload_current_scene()
	# As in cave_exchange, allow the audio server to release the region bed.
	var silence_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < silence_at:
		OS.delay_msec(8)
		await process_frame
	quit(1 if failures else 0)


## Follow cell centers with normal movement. Optional screenshot mode stages the same views.
func _go(mine: SurveyDelve, player: ExpeditionPlayer, mark: StringName) -> void:
	var target := mine.marks[mark]
	if views:
		player.position = mine._world(target)
		return
	var start := Vector2i((mine.to_local(player.position) / mine.CELL).floor())
	var parents := {start:start}
	var pending: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < pending.size() and not parents.has(target):
		var at := pending[cursor]
		cursor += 1
		for step: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]:
			var next := at + step
			if not parents.has(next) and mine.floor_cells.has(next):
				parents[next] = at
				pending.append(next)
	if not parents.has(target):
		_check(false, "unreachable " + str(mark))
		return
	var path: Array[Vector2i] = []
	while target != start:
		path.push_front(target)
		target = parents[target]
	for cell: Vector2i in path:
		var end := mine._world(cell)
		var remaining := 100
		while player.position.distance_to(end) > 8 and remaining > 0:
			var offset := end - player.position
			Input.action_press("left") if offset.x < -5.0 else Input.action_release("left")
			Input.action_press("right") if offset.x > 5.0 else Input.action_release("right")
			Input.action_press("up") if offset.y < -5.0 else Input.action_release("up")
			Input.action_press("down") if offset.y > 5.0 else Input.action_release("down")
			await physics_frame
			remaining -= 1
			walk_ticks += 1
		if remaining == 0:
			_check(false, "blocked on the way to " + str(mark) + " at " + str(cell))
			quit(1)
			return
	for action: String in ["left","right","up","down"]:
		Input.action_release(action)


func _press() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _view(label: String, player: ExpeditionPlayer) -> void:
	if not views:
		return
	player.reset_physics_interpolation()
	(player.get_node("Camera2D") as Camera2D).reset_smoothing()
	for frame: int in 32:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png("res://.godot/caves-" + label + ".png") == OK, "saved " + label)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
