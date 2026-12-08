extends SceneTree

## godot --headless --path . --script res://tests/shore_traversal.gd
var failures: int = 0
var shots: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	player.add_to_group("player")
	world.add_child(player)
	player.global_position = Vector2(32, 32)
	player.bind_terrain(_banks, func(_at: Vector2) -> Vector2: return Vector2.RIGHT)
	player.shot_fired.connect(func(_at: Vector2, _aim: Vector2) -> void: shots += 1)
	var bindings := InputMap.action_get_events(&"run")
	_check(not bindings.is_empty() and bindings[0].physical_keycode == KEY_SHIFT, "Shift is the run binding")
	Input.action_press("run")
	Input.action_press("down")
	await _ticks(25)
	_check(is_equal_approx(player.velocity.length(), ExpeditionPlayer.RUN_SPEED), "running reaches full speed on dry land")
	Input.action_release("down")
	Input.action_press("right")
	await _ticks(45)
	var downstream_pace := ExpeditionPlayer.WADE_SPEED + ExpeditionPlayer.CURRENT_SPEED
	_check(player.get_status_text().contains("Wading") and is_equal_approx(player.velocity.length(), downstream_pace), "the current carries a wading runner downstream")
	_check(player.animated_sprite.position.y > -59.0, "wading visibly submerges the lower body")
	_check(player._wake_current == Vector2.RIGHT, "the current carries the wake downstream")
	var hp_before := player.hp
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(600, 220)
	Input.action_press("blood_shot")
	player._unhandled_input(click)
	await _ticks(12)
	_check(shots == 0 and hp_before - player.hp < 0.1, "moving fire requests spend no shot or health")
	Input.action_release("right")
	await _ticks(16)
	_check(shots == 1, "holding fire shoots after releasing movement")
	Input.action_release("blood_shot")
	Input.action_release("run")

	player.position = Vector2(185, 90)
	Input.action_press("right")
	await _ticks(2)
	player._begin_dodge()
	await _ticks(26)
	_check(player.position.x < 192.0 and player.position.x >= 185.0, "a roll cannot cross into deep water")
	Input.action_press("up")
	var shore_y := player.position.y
	await _ticks(24)
	_check(player.position.x < 192.0 and player.position.y < shore_y - 19, "diagonal input slides along the bank")
	Input.action_release("right")
	Input.action_release("up")
	await _ticks(15)
	player.take_hit(2.0, Vector2(1300, 0))
	await _ticks(35)
	_check(player.position.x < 192.0, "knockback cannot enter deep water")

	player.position = Vector2(175, 250)
	Input.action_press("right")
	await _ticks(106)
	_check(player.position.x > 320.0 and not player.get_status_text().contains("Wading"), "a shallow ford connects both banks")
	_check(is_equal_approx(player.animated_sprite.position.y, -64.0), "the actor emerges on shore")
	_check(player._wake_current.is_zero_approx(), "the downstream drift clears on land")
	await _ticks(55)
	_check(player.position.x < 448.0 and player.hp <= hp_before - 6, "molten ground burns and stops the actor")
	Input.action_release("right")
	Input.action_press("left")
	var lava_edge := player.position.x
	await _ticks(25)
	_check(player.position.x < lava_edge - 20, "the actor can retreat from molten ground")
	Input.action_release("left")

	player.position = Vector2(250, 30)
	player.bind_terrain(_banks)
	_check(_banks(player.position) != BiomeData.Biome.WATER, "a bad deep-water spawn recovers to a bank")
	var dry := player.position
	player.position = Vector2(252, 90)
	await _ticks(2)
	_check(player.position.distance_to(dry) < 12.0, "external displacement into deep water returns to last safe footing")
	await _check_supplies(player, world)
	# The audio mixer releases wading footsteps on its own real-time clock even
	# when the test advances physics with --fixed-fps.
	var splash_sample: WeakRef = weakref(player.get_node("WaterSplash").stream)
	player.queue_free()
	var deadline := Time.get_ticks_msec() + 2000
	while splash_sample.get_ref() != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(splash_sample.get_ref() == null, "wading audio releases after the player leaves the tree")
	print("Shore traversal and planted-fire checks finished with %d failure(s)." % failures)
	quit(1 if failures else 0)


func _check_supplies(player: ExpeditionPlayer, world: Node2D) -> void:
	# A one-tile channel lets a drop cross into the far bank if only its endpoint is tested.
	player.global_position = Vector2(180, 126)
	player.bind_terrain(func(at: Vector2) -> BiomeData.Biome:
		return BiomeData.Biome.WATER if at.y >= 128 and at.y < 192 else BiomeData.Biome.GRASS)
	var carried := player.inventory.inventory_array[0]
	_key(KEY_G)
	await _ticks(20)
	_check(world.get_child_count() == 2 and player.inventory.inventory_array[0] == null, "G leaves a supply on the ground at the bank")
	if world.get_child_count() != 2:
		return
	var supply := world.get_child(1) as Area2D
	_check(supply.global_position.y < 128 and supply.global_position.distance_to(player.position) >= 70, "the dropped supply stays on the near bank outside collection range")
	Input.action_press("right")
	await _ticks(29)
	Input.action_release("right")
	await _ticks(15)
	_check(player.inventory.inventory_array[0] == carried, "walking to the G drop recovers the original item")

	var launch := player.get_global_mouse_position() - ExpeditionPlayer.SHOT_OFFSET - Vector2(220, -150)
	player.global_position = launch
	player.bind_terrain(func(at: Vector2) -> BiomeData.Biome:
		return BiomeData.Biome.MOLTEN if at.x >= launch.x + 38 and at.x < launch.x + 102 else BiomeData.Biome.GRASS)
	_key(KEY_Q)
	_check(world.get_child_count() == 2 and player.inventory.inventory_array[0] == null, "Q releases the carried supply")
	if world.get_child_count() != 2:
		return
	supply = world.get_child(1) as Area2D
	supply._physics_process(0.3)
	await _ticks(30)
	var travel := supply.global_position - launch
	_check(travel.x >= 0 and travel.x < 38 and travel.y < -76, "a diagonal throw slides along molten ground without crossing it in a long frame")
	Input.action_press("up")
	await _ticks(60)
	Input.action_release("up")
	await _ticks(15)
	_check(player.inventory.inventory_array[0] == carried, "walking along the bank recovers the thrown item")

	player.global_position = Vector2(32, 32)
	player.bind_terrain(func(at: Vector2) -> BiomeData.Biome:
		return BiomeData.Biome.GRASS if Rect2(0, 0, 64, 64).has_point(at) else BiomeData.Biome.WATER)
	_key(KEY_G)
	await _ticks(20)
	_check(world.get_child_count() == 2 and player.inventory.inventory_array[0] == null, "a drop on a small ledge stays out of the pack even when it must overlap the player")
	Input.action_press("right")
	await _ticks(22)
	Input.action_release("right")
	await _ticks(15)
	_check(player.inventory.inventory_array[0] == carried, "the same item on a small ledge is reclaimable")


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _banks(at: Vector2) -> BiomeData.Biome:
	if at.x >= 448.0 and at.x < 512.0:
		return BiomeData.Biome.MOLTEN
	if at.x >= 192.0 and at.x < 320.0:
		return BiomeData.Biome.WATER if at.y < 192.0 else BiomeData.Biome.RIVER_FORD
	if at.x >= 64.0 and at.x < 192.0:
		return BiomeData.Biome.SHALLOW_WATER
	return BiomeData.Biome.GRASS


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
