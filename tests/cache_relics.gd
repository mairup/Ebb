extends SceneTree

var failures := 0
var player: ExpeditionPlayer
var combat: ExpeditionCombat
var world: Node2D
var origin := Vector2(220, 310)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	player = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.add_to_group("player")
	player.set_physics_process(false)
	player.global_position = origin - player.SHOT_OFFSET
	combat = load("res://scripts/combat/expedition_combat.gd").new()
	world.add_child(combat)
	combat.setup(player)
	combat.set_physics_process(false)
	combat.encounters_awake = false
	player.shot_fired.connect(combat.fire_player)
	check(Item.SUPPLIES.size() == 20, "all twenty proposed items are registered")
	for kind: StringName in Item.SUPPLIES:
		var item := Item.supply(kind)
		check(Item.from_key(item.record_key()).kind == kind and root.get_node("ItemIcons").get_icon(item.item_ID) != null, "icon and inventory checkpoint for " + str(kind))
	_battery_and_frost()
	_reflect_and_pierce()
	_ordered_rounds()
	_contact_guard()
	_tracks()
	await _magnet()
	print("Cache relics: %d failures" % failures)
	quit(1 if failures else 0)


func _reset() -> void:
	combat.clear_projectiles()
	for item: Node in world.get_children():
		if item is Area2D:
			world.remove_child(item)
			item.queue_free()
	for foe: ExpeditionCombat.Enemy in combat.enemies.duplicate():
		combat.despawn_enemy(foe)
	for slot: int in 5: player.inventory.remove_item(slot)
	player.restore_progression({})
	player._hurt_left = 0.0
	player._roll_left = 0.0
	player.global_position = origin - player.SHOT_OFFSET
	combat.setup(player)


func _carry(kind: StringName) -> void:
	check(player.inventory.add_item(Item.supply(kind)), "pack space for " + str(kind))


func _use(slot: int) -> void:
	_key(KEY_1 + slot as Key)
	_key(KEY_F)


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key, true)
	key.pressed = false
	root.push_input(key, true)


func _shoot(at: Vector2) -> void:
	player._shot_cooldown = 0.0
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = player.get_canvas_transform() * at
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)


func _foe(at: Vector2) -> ExpeditionCombat.Enemy:
	return combat.spawn_enemy(&"marsh_flower", at, 0) as ExpeditionCombat.Enemy


func _battery_and_frost() -> void:
	_reset()
	_carry(&"spare_battery")
	_use(0)
	check(player.inventory.is_carrying(&"spare_battery"), "the battery stays in its pocket when idle")
	_carry(&"ice_cube")
	_carry(&"vampire_teeth")
	_carry(&"garlic")
	_use(1)
	_use(2)
	_use(3)
	player._physics_process(4.1)
	_use(0)
	check(is_equal_approx(player.teeth_left, 4.9) and is_equal_approx(player.ice_left, 7.9), "latest still-active combat effect receives three seconds")
	_carry(&"spare_battery")
	var saved := player.snapshot_progression()
	player.restore_progression(bytes_to_var(var_to_bytes(saved)))
	_use(0)
	check(is_equal_approx(player.teeth_left, 7.9), "extended timers and their activation order survive checkpoint")
	var foe := _foe(origin + Vector2(100, 0))
	foe.max_health = 180.0
	foe.health = 180.0
	var other := _foe(origin + Vector2(0, 130))
	for destination: Vector2 in [foe.position, other.position, foe.position, foe.position]:
		_shoot(destination)
		combat._physics_process(0.14)
	check(is_equal_approx(foe.frozen_left, 2.0) and other.ice_hits == 1, "three individual hits on one foe freeze it for two seconds")
	var mark := foe.snapshot_state()
	foe.restore_state(mark)
	var before := foe.state_time
	combat._physics_process(1.0)
	check(is_equal_approx(foe.frozen_left, 1.0) and before == foe.state_time, "frozen enemies pause their attack and retain freeze in guard checkpoints")
	_shoot(other.position)
	player.ice_left = 0.0
	combat._physics_process(0.14)
	check(other.ice_hits == 1, "a shot landing after expiry cannot add a freeze charge")


func _reflect_and_pierce() -> void:
	_reset()
	_carry(&"cracked_mirror")
	_carry(&"sickle_cell")
	_use(0)
	combat.setup(player, func(at: Vector2) -> int: return BiomeData.Biome.WATER if at.x >= origin.x + 100.0 else BiomeData.Biome.SHALE)
	var first := _foe(origin + Vector2(65, -120))
	var second := _foe(origin + Vector2(-4, -182))
	_shoot(origin + Vector2(100, -90))
	combat._physics_process(0.5)
	check(first.health == first.max_health - 18 and second.health == second.max_health - 18, "one reflected shot uses its remaining travel to strike two different targets")
	combat.setup(player, func(at: Vector2) -> int: return BiomeData.Biome.CAVE_WALL if absf(at.x-origin.x) >= 70 else BiomeData.Biome.SHALE,
		func(a: Vector2, b: Vector2) -> Vector2:
			if b.x >= origin.x+70: return a.lerp(b, (origin.x+69.95-a.x)/(b.x-a.x))
			if b.x <= origin.x-70: return a.lerp(b, (origin.x-69.95-a.x)/(b.x-a.x))
			return b)
	_shoot(origin + Vector2.RIGHT * 220)
	combat._physics_process(0.10)
	check(combat.projectiles.size() == 1 and combat.projectiles[0].bounced and combat.projectiles[0].motion.x < 0, "a cave wall reflects the first contact")
	combat._physics_process(0.25)
	check(combat.projectiles.is_empty(), "a second wall stops the reflected shot")


func _ordered_rounds() -> void:
	_reset()
	player._hurt_left = 4.0 # Isolate the ring penalty from the flowers' return fire.
	_carry(&"blood_ring")
	_carry(&"sickle_cell")
	var far := _foe(origin + Vector2(660, 0))
	var near := _foe(origin + Vector2(0, 105))
	var second := _foe(origin + Vector2(0, 235))
	for foe: ExpeditionCombat.Enemy in [far, near, second]:
		foe.max_health = 400
		foe.health = 400
	_shoot(far.position)
	_shoot(near.position)
	combat._physics_process(0.28)
	check(player.ring.streak == 0 and near.health == 382 and second.health == 382, "later shot lands immediately but counts once behind the airborne first shot")
	combat._physics_process(0.43)
	check(player.ring.streak == 2, "two fired rounds landed despite the reversed impact order and piercing")
	var saved := player.snapshot_progression()
	combat.clear_projectiles()
	player.restore_progression(saved)
	_shoot(near.position)
	_shoot(origin + Vector2.LEFT * 100)
	var reserve := player.hp
	_key(KEY_1)
	_key(KEY_G)
	combat._physics_process(1.0)
	check(near.health == 328 and second.health == 328, "third released round does triple damage to both contacts even if the ring is subsequently dropped")
	check(is_equal_approx(player.hp, reserve - 5) and player.ring.streak == 0, "a released miss costs five exactly once and dropping the ring resets the next sequence")
	combat._physics_process(0.2)
	check(is_equal_approx(player.hp, reserve - 5), "an expired shot cannot charge twice")
	_carry(&"blood_ring")
	_shoot(origin + Vector2.LEFT * 100)
	reserve = player.hp
	combat.clear_projectiles()
	check(is_equal_approx(reserve, player.hp) and player.ring.pending.is_empty(), "a doorway cancels unfinished rounds without charging a miss")


func _contact_guard() -> void:
	_reset()
	_carry(&"garlic")
	_use(0)
	var center := player.global_position + combat.PLAYER_CENTER
	var wolf := combat.spawn_enemy(&"wolf", center + Vector2(30,0)) as ExpeditionCombat.Enemy
	combat._physics_process(0.02)
	check(wolf.position.distance_to(center) >= combat.GARLIC_RADIUS + wolf.hit_radius, "garlic pushes touching enemies beyond the ring")
	var hp := player.hp
	combat._enemy_projectile(&"web", center + Vector2(80,0), Vector2.LEFT)
	combat._physics_process(0.4)
	check(is_equal_approx(hp-player.hp, 7.0), "projectiles pass through garlic and damage the player")


func _tracks() -> void:
	_reset()
	_carry(&"hemophilia")
	var start := player.position
	combat._physics_process(0.01)
	combat._physics_process(0.3)
	check(combat.trail.starts.is_empty(), "standing still leaves no blood")
	var foe := _foe(start + Vector2(25,0) - ExpeditionCombat.Enemy.FOOT_OFFSET)
	var hp := foe.health
	player.position += Vector2(48,0)
	combat._physics_process(0.25)
	player.position -= Vector2(48,0)
	combat._physics_process(0.25)
	check(is_equal_approx(hp-foe.health, 1.0), "crossing one's tracks does not stack the two damage per second")
	combat._physics_process(3.0)
	hp = foe.health
	combat._physics_process(0.25)
	check(foe.health == hp and combat.trail.starts.is_empty(), "tracks expire after three seconds")
	player.position += Vector2(35,0)
	combat._physics_process(0.1)
	combat.clear_projectiles()
	player.position += Vector2(3000,0)
	combat._physics_process(0.1)
	check(combat.trail.starts.is_empty(), "switching floors clears tracks and the previous foot position")


func _magnet() -> void:
	_reset()
	var item := player.inventory.spawn_pickup(&"fresh_meat", player.position + Vector2(113,0))
	var nonfood := player.inventory.spawn_pickup(&"soda_can", player.position + Vector2(113,0))
	await process_frame
	await process_frame
	check(not item.is_queued_for_deletion(), "beyond normal pickup reach the food stays on the ground")
	_carry(&"fridge_magnet")
	for i: int in 4: _carry(&"chalk")
	item._physics_process(0.25)
	check(not item.is_queued_for_deletion(), "magnet respects a full pack")
	player.inventory.remove_item(4)
	item._physics_process(0.25)
	nonfood._physics_process(0.25)
	check(item.is_queued_for_deletion() and player.inventory.is_carrying(&"fresh_meat") and not nonfood.is_queued_for_deletion(), "double reach collects a food only when space opens")
	_key(KEY_5)
	_key(KEY_G)
	await process_frame
	await process_frame
	check(not player.inventory.is_carrying(&"fresh_meat"), "food deliberately dropped under an active magnet stays down until the player steps towards it")
	player.inventory.remove_item(0)
	var other := player.inventory.spawn_pickup(&"honeycomb", player.position + Vector2(113,0))
	await process_frame
	await process_frame
	other._physics_process(0.25)
	check(not other.is_queued_for_deletion(), "dropping the magnet restores normal reach")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
