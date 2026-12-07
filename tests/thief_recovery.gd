extends SceneTree

## godot --headless --path . --script res://tests/thief_recovery.gd
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	player.add_to_group("player")
	world.add_child(player)
	player.set_physics_process(false)
	var combat: Node2D = load("res://scripts/combat/expedition_combat.gd").new()
	world.add_child(combat)
	combat.call("setup", player)
	combat.set_physics_process(false)
	var center := Vector2(0, -45)
	var thief: Node2D = combat.call("spawn_enemy", &"dwarf_thief", center)
	var exact_item := Item.supply(&"wild_berries")
	player.inventory.add_item(exact_item)
	player.inventory.select_item(1)

	player._begin_dodge()
	_contact(thief, center)
	_check(thief.get("stolen_item") == null and player.inventory.inventory_array[1] == exact_item, "dodging protects the pack")
	player._physics_process(ExpeditionPlayer.DODGE_TIME + 0.02)
	player.global_position = Vector2.ZERO
	thief.call("advance", thief.recovery + 0.02, center)
	thief.global_position = center
	_contact(thief, center)
	_check(thief.get("stolen_item") == exact_item and player.inventory.inventory_array[1] == null, "contact transfers exactly the selected resource")
	var contact_at: Vector2 = thief.global_position
	for tick: int in 240:
		thief.call("advance", 1.0 / 60.0, center)
	_check(thief.global_position.distance_to(contact_at) < 301.0, "retreat has a bounded destination")
	for tick: int in 10:
		thief.call("disengage", 1.0)
	player._physics_process(0.65)
	thief.emit_signal("snatch_requested")
	_check(thief.get("stolen_item") == exact_item and player.inventory.inventory_array[0] != null, "leaving and returning preserves the original item and prevents repeat theft")

	for slot: int in range(1, PlayerInventory.MAX_SLOTS):
		player.inventory.add_item(Item.supply(&"salted_jerky"))
	_check(not player.inventory.inventory_array.has(null), "pack is full before recovery")
	player.global_position = thief.global_position + Vector2(0,45)
	for shot: int in 5:
		combat.call("fire_player", thief.global_position - Vector2(65,0), Vector2.RIGHT)
		combat.call("_physics_process", 0.1)
	for tick: int in 18:
		await physics_frame
	var recovered: Array[Area2D] = []
	for child: Node in world.get_children():
		if child is Area2D and child.get("item") == exact_item:
			recovered.append(child)
	_check(recovered.size() == 1 and not player.inventory.inventory_array.has(null), "repeated shots leave one exact world pickup beside a full pack")
	player.inventory.remove_item(4)
	for tick: int in 18:
		await physics_frame
	_check(player.inventory.inventory_array[4] == exact_item, "the recovered item can be picked up once a slot opens")

	player.hp = 0.0
	var last_thief: Node2D = combat.call("spawn_enemy", &"dwarf_thief", player.global_position + center)
	_contact(last_thief, player.global_position + center)
	_check(last_thief.get("stolen_item") == null and not player.inventory.inventory_array.has(null), "dead players cannot be robbed")
	# Ground enemies cannot carry loot across a deep channel. A rock at their feet can finish a wounded enemy.
	combat.setup(player, func(at: Vector2) -> BiomeData.Biome:
		return BiomeData.Biome.WATER if at.x >= 90.0 else BiomeData.Biome.GRASS)
	var walker: Node2D = combat.spawn_enemy(&"wolf", Vector2.ZERO)
	for tick: int in 120:
		walker.advance(1.0 / 60.0, Vector2(260, 0))
	_check(walker.position.x < 90.0, "a pursuing wolf stops at the deep bank")
	walker.home = Vector2(300, 0)
	for tick: int in 60:
		walker.disengage(1.0 / 60.0)
	_check(not walker.engaged, "a wolf goes dormant if deep water cuts off its return path")
	var spirit: Node2D = combat.spawn_enemy(&"lava_spirit", Vector2(165, 50))
	var shots_before: int = combat.projectiles.size()
	combat.rock_landed(Vector2(165, 72), Vector2(45, 28), 36.0)
	_check(not combat.enemies.has(spirit) and combat.enemies.has(walker), "the impact damages enemies inside its footprint")
	_check(combat.projectiles.size() == shots_before + 6, "the fallen lava spirit throws embers around its landing site")
	print("Thief recovery checks finished with %d failures." % failures)
	quit(1 if failures > 0 else 0)


func _contact(thief: Node2D, target: Vector2) -> void:
	thief.call("advance", 0.01, target)
	thief.call("advance", thief.windup + 0.01, target)
	thief.call("advance", 0.02, target)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
