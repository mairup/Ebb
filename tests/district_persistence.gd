extends SceneTree

## Uses a fresh field log to exercise surface pickups and rescue through sheet changes.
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
	game._menu_action()
	var landings: Dictionary[Vector2i, Vector2] = {}
	for direction: Vector2i in CountryGeography.DIRECTIONS:
		var player: ExpeditionPlayer = game.player
		var seam: Vector2 = game.atlas.port_route(direction)[-1]
		player.position = seam - Vector2(direction) * 20.0
		var slot := player.inventory.inventory_array.find(null)
		player.inventory.add_item(Item.supply(&"chalk"))
		player.inventory.throw_item(slot, player.position, seam)
		for tick: int in 35:
			await physics_frame
		for drop: Dictionary in game.underground.collect_drops():
			if drop.kind == "chalk" and CountryGeography.from_local(drop.position) == direction:
				landings[direction] = CountryGeography.wrap_local(drop.position, direction)
				break
	_check(landings.size() == 4, "a real throw lands beyond each ford")
	game._save()
	game._save()
	var saved := FieldLog.read_slot()
	_check(saved.drops.is_empty(), "the home sheet excludes supplies across a border")
	for direction: Vector2i in landings:
		var page: Dictionary = saved.country.pages.get(direction, {})
		_check(_count(page.get("drops", []), landings[direction]) == 1, "two saves record one pickup in %s" % direction)
		_check(not saved.country.visited.has(direction), "a throw leaves its destination unexplored")
	# Cross one ford, leave immediately, then enter the same district through its other ford.
	await _cross(Vector2i.RIGHT, 0)
	if landings.has(Vector2i.RIGHT):
		_check(_count(current_scene.underground.collect_drops(), landings[Vector2i.RIGHT]) == 1, "the landed throw is present on arrival")
	if landings.has(Vector2i.UP):
		var unvisited: Dictionary = current_scene.country.pages.get(Vector2i.UP, {})
		_check(_count(unvisited.get("drops", []), landings[Vector2i.UP]) == 1, "taking the east ford preserves the pickup thrown north")
	await _cross(Vector2i.LEFT, 0)
	await _cross(Vector2i.RIGHT, 1)
	game = current_scene
	var bank: Vector2 = game.player.position
	game.player.position += Vector2.RIGHT * 350.0
	game._save()
	reload_current_scene()
	await scene_changed
	game = current_scene
	game._menu_action()
	game.player.take_hit(game.player.max_hp * 2.0)
	game._menu_action()
	_check(game.player.position == bank, "after a restart the second visit rescues at its own arrival bank")
	# A reached refuge remains the checkpoint on subsequent visits at either ford.
	var shelter: Vector2 = game.atlas.camp
	for site: SurveySite in game.atlas.sites:
		if site.kind == &"refuge":
			shelter = site.position
			break
	game.player.position = shelter
	game._physics_process(0.0)
	await _cross(Vector2i.LEFT, 1)
	await _cross(Vector2i.RIGHT, 0)
	game = current_scene
	game.player.take_hit(game.player.max_hp * 2.0)
	game._menu_action()
	_check(game.player.position == shelter, "a reached refuge survives leaving and returning")
	if landings.has(Vector2i.RIGHT):
		var at := landings[Vector2i.RIGHT]
		_check(_count(game.underground.collect_drops(), at) == 1, "repeat crossings preserve exactly one pickup")
		game.player.inventory.remove_item(0)
		game.player.position = at
		for tick: int in 20:
			await physics_frame
		_check(_count(game.underground.collect_drops(), at) == 0 and game.player.inventory.is_carrying(&"chalk"), "the thrown supply can be picked up")
		await _cross(Vector2i.LEFT, 0)
		await _cross(Vector2i.RIGHT, 0)
		_check(_count(current_scene.underground.collect_drops(), at) == 0, "collected supply stays collected on a round trip")
	print("District persistence: %d failures." % failures)
	paused = false
	unload_current_scene()
	quit(1 if failures else 0)


func _cross(direction: Vector2i, alternate: int) -> void:
	var game := current_scene
	var seam: Vector2 = game.atlas.port_route(direction, alternate)[-1]
	game.player.position = seam + Vector2(direction) * 12.0
	game._physics_process(0.0)
	await scene_changed


func _count(drops: Array, at: Vector2) -> int:
	return drops.filter(func(drop: Dictionary) -> bool: return drop.kind == "chalk" and drop.position == at).size()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
