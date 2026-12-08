extends SceneTree

## godot --headless --path . --script res://tests/expedition_weather.gd
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	var camera := Camera2D.new()
	player.add_child(camera)
	var atmosphere := TrailAtmosphere.new()
	world.add_child(atmosphere)
	atmosphere.setup(player, camera, WorldSeed.new(511))
	atmosphere.set_process(false)
	var rocks := atmosphere._rocks
	rocks.set_physics_process(false)
	var impacts: Array[Vector2] = []
	atmosphere.rock_landed.connect(func(at: Vector2, footprint: Vector2, damage: float) -> void:
		impacts.append(at)
		_check(footprint == LavaRockfall.FOOTPRINT and damage == LavaRockfall.ROCK_DAMAGE, "impact exposes the same footprint and damage as the player hazard")
	)

	atmosphere._process(9.0)
	_check(atmosphere._rain > 0.9, "a passing shower reaches the grasslands")
	atmosphere.under_roof = true
	atmosphere._process(3.0)
	_check(atmosphere._rain < 0.2, "shelter reduces rain")
	atmosphere.under_roof = false
	atmosphere._process(12.0)
	_check(atmosphere._rain < 0.01, "the shower passes")
	atmosphere._process(10.0)
	player.region = 1
	atmosphere._process(6.0)
	_check(atmosphere.fog_density() > 0.9, "dense fog crosses the swamp")
	_check(atmosphere._rain > 0.5, "fine rain can also reach the swamp")
	_eat(player, &"carrot")
	_check(player.clear_sight_left == 12.0 and atmosphere.fog_density() == 0.0, "carrot clears the active bank")
	player._physics_process(12.1)
	_check(atmosphere.fog_density() > 0.9, "fog returns when the carrot expires")
	atmosphere._process(10.0)
	_check(atmosphere.fog_density() == 0.0, "fog lifts between banks")
	atmosphere._process(TrailAtmosphere.FOG_PERIOD - 10.0)
	_check(atmosphere.fog_density() > 0.9, "swamp fog cycles")
	player.region = 2
	atmosphere._process(4.0)
	_check(atmosphere.fog_density() == 0.0, "dense fog stays in the swamp")
	var snowfall := atmosphere._weather.y
	atmosphere.under_roof = true
	atmosphere._process(4.0)
	_check(atmosphere._weather.y < snowfall * 0.3, "roof dampens snow")
	atmosphere.under_roof = false
	_eat(player, &"frozen_berry")
	_check(player.frozen_berry_left == 12.0, "frozen berries protect snow dodges")

	player.region = 4
	var hp := player.hp
	rocks._physics_process(3.0)
	_check(rocks.visible and player.hp == hp, "shadow precedes damage")
	var landing := rocks.global_position
	player.global_position = landing + Vector2.RIGHT * 220.0
	rocks._physics_process(LavaRockfall.WARNING_TIME)
	_check(player.hp == hp and rocks.global_position == landing, "walking clear avoids the fixed footprint")
	_check(impacts.size() == 1 and impacts[0] == landing, "a missed strike still reaches nearby monsters")
	rocks._physics_process(LavaRockfall.DUST_TIME)

	rocks._physics_process(6.0)
	player.global_position = rocks.global_position
	_eat(player, &"dragon_fruit")
	rocks._physics_process(LavaRockfall.WARNING_TIME)
	_check(player.hp == hp and not player.rock_ward, "one falling rock spends the fruit ward")
	rocks._physics_process(LavaRockfall.DUST_TIME)
	rocks._physics_process(6.0)
	player.global_position = rocks.global_position
	rocks._physics_process(LavaRockfall.WARNING_TIME)
	_check(player.hp == hp - LavaRockfall.ROCK_DAMAGE, "second rock hits an unprotected player")
	rocks._physics_process(LavaRockfall.DUST_TIME)

	hp = player.hp
	rocks._physics_process(6.0)
	player.global_position = rocks.global_position
	atmosphere.under_roof = true
	rocks._physics_process(LavaRockfall.WARNING_TIME)
	_check(not rocks.visible and player.hp == hp and impacts.size() == 3, "entering shelter cancels an incoming rock")
	atmosphere._process(4.0)
	_check(atmosphere._weather.z < 0.2, "roof dampens ash")
	atmosphere.under_roof = false
	rocks._physics_process(0.1)
	_check(not rocks.visible, "leaving shelter allows time before the next rock")
	rocks._physics_process(3.0)
	_eat(player, &"dragon_fruit")
	player.region = 3
	rocks._physics_process(LavaRockfall.WARNING_TIME)
	_check(not rocks.visible and not player.rock_ward and player.hp == hp, "leaving Lava ends both rock and ward")
	_check_kilns(world, player, camera)
	print("Biome weather and food checks finished with %d failures." % failures)
	quit(1 if failures else 0)


func _check_kilns(world: Node2D, player: ExpeditionPlayer, camera: Camera2D) -> void:
	var approaches: Dictionary[String, bool] = {}
	var sides: Dictionary[int, bool] = {}
	camera.position = Vector2(0, -49)
	camera.position_smoothing_enabled = true
	for seed_value: int in [0, 2, 3, 6, 12, 14]:
		var seed_data := WorldSeed.new(seed_value)
		var kiln: EncounterRoom = ChunkGenerator.original_survey(seed_data).rooms.back()
		approaches[kiln.approach_name] = true
		sides[kiln.safe_side] = true
		var atmosphere := TrailAtmosphere.new()
		world.add_child(atmosphere)
		atmosphere.setup(player, camera, seed_data)
		atmosphere.set_kiln(kiln)
		var fixed := atmosphere.kiln_fall
		var ambient := atmosphere._rocks
		var hp := player.hp
		for end: Vector2 in [kiln.entrance, kiln.exit]:
			var heading := Vector2.LEFT if end == kiln.entrance else Vector2.RIGHT
			player.global_position = end + heading * 1600.0
			player.region = 4
			atmosphere.under_roof = false
			ambient._physics_process(3.0)
			fixed._physics_process(0.1)
			_check(ambient.visible and not fixed.visible, "ambient lava rockfall resumes outside the kiln, seed %d" % seed_value)
			player.global_position = end + heading * 240.0
			player.region = ExpeditionRoute.region_at(player.global_position, seed_value)
			ambient._physics_process(0.2)
			fixed._physics_process(0.2)
			_check(fixed.visible and not ambient.visible, "the preview starts and cancels any incoming ambient strike before the junction, seed %d" % seed_value)
			for vertex: Vector2 in kiln.safe_path:
				player.global_position = vertex
				player.region = ExpeditionRoute.region_at(vertex, seed_value)
				ambient._physics_process(6.0)
				_check(not ambient.visible, "the marked siding stays clear of ambient stones, seed %d" % seed_value)
			# The far edge under the roof needs the widest view of the crossing.
			player.global_position = kiln.shelter + Vector2(heading.x * 80.0, kiln.safe_side * 55.0)
			player.region = ExpeditionRoute.region_at(player.global_position, seed_value)
			atmosphere.under_roof = true
			fixed._physics_process(LavaRockfall.WARNING_TIME)
			fixed._physics_process(LavaRockfall.DUST_TIME)
			fixed._physics_process(3.0)
			_check(fixed.visible and fixed._warning_left > 0.0 and fixed.global_position == kiln.hazard, "the fixed shadow repeats while the survivor waits under the roof, seed %d" % seed_value)
			for tick: int in 120:
				atmosphere._process(1.0 / 60.0)
			camera.reset_smoothing()
			camera.force_update_scroll()
			var extent := camera.get_viewport_rect().size / camera.zoom
			var view := Rect2(camera.get_screen_center_position() - extent * 0.5, extent)
			var footprint := LavaRockfall.FOOTPRINT * fixed.scale
			var survivor_visible := view.has_point(player.global_position + Vector2.UP * 110.0) and view.has_point(player.global_position)
			_check(survivor_visible and view.encloses(Rect2(kiln.hazard - footprint, 2.0 * footprint)), "the survivor and fixed shadow are both on screen under cover, seed %d" % seed_value)
			fixed._physics_process(LavaRockfall.WARNING_TIME)
			_check(fixed._dust_left > 0.0 and player.hp == hp, "the fixed impact completes safely while under cover, seed %d" % seed_value)
		atmosphere.under_roof = false
		atmosphere._process(5.0)
		_check(camera.offset.is_zero_approx(), "leaving the shelter restores the normal view")
		atmosphere.free()
	_check(approaches.size() == 3 and sides.size() == 2, "weather coverage includes all three kiln sites and both siding directions")


func _eat(player: ExpeditionPlayer, kind: StringName) -> void:
	var food := Item.supply(kind)
	_check(player.inventory.add_item(food), "new supply enters the pack")
	_check(root.get_node("ItemIcons").get_icon(food.item_ID) != null, "supply has a world and inventory icon")
	player.inventory.select_item(player.inventory.inventory_array.find(food))
	player.use_selected()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
