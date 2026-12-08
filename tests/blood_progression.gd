extends SceneTree

## godot --headless --path . --script res://tests/blood_progression.gd
var failures: int = 0
var choices: int = 0
var credits: Array[bool] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	player.upgrade_available.connect(func() -> void: choices += 1)
	var combat: Node2D = load("res://scripts/combat/expedition_combat.gd").new()
	world.add_child(combat)
	combat.setup(player)
	combat.set_physics_process(false)
	combat.enemy_removed.connect(func(_enemy: Node2D, by_player: bool) -> void: credits.append(by_player))
	_resources(player)
	_training(player, combat)
	_monsters(player, combat)
	_items(player)
	_blood_relics(world)
	print("Blood, stamina, field training, supplies and enemy checks: %d failure(s)" % failures)
	quit(1 if failures else 0)


func _resources(player: ExpeditionPlayer) -> void:
	player.take_hit(40)
	_check(is_equal_approx(player.stamina_max, 70) and is_equal_approx(player.stamina, 70), "wounds immediately shrink sprint reserve")
	Input.action_press("run")
	Input.action_press("right")
	for i: int in 360:
		player._physics_process(1.0 / 60.0)
	_check(player.exhausted and is_equal_approx(player._walking_velocity.x, ExpeditionPlayer.SPEED), "exhaustion returns a held sprint to walking")
	Input.action_release("run")
	Input.action_release("right")
	for i: int in 150:
		player._physics_process(1.0 / 60.0)
	_check(not player.exhausted and player.stamina > 15, "walking or resting restores stamina after fatigue")
	var hp := player.hp
	player._begin_dodge()
	_check(is_equal_approx(hp - player.hp, ExpeditionPlayer.DODGE_COST), "dodge still spends blood")
	player._physics_process(0.5)


func _training(player: ExpeditionPlayer, combat: Node2D) -> void:
	player.inventory.add_item(Item.supply(&"gold_star"))
	player.grant_xp(5)
	for i: int in 5:
		player.grant_xp(1, true)
	_check(player.xp == 11, "only enemy XP earns the carried fractional Gold Star bonus")
	player.inventory.remove_item(1)
	player.grant_xp(5, true)
	_check(player.xp == 16, "dropping Gold Star removes its effect")
	var hp := player.hp
	player.grant_xp(128)
	_check(choices == 1 and player.level == 5 and player.upgrade_points == 4 and player.xp == 0, "a large field reward queues every earned level")
	for i: int in 4:
		_check(player.apply_upgrade(i), "a training choice spends one point")
	_check(not player.apply_upgrade(0) and player.hp == hp and player.max_hp == 105.0, "capacity does not heal or spend unearned points")
	player._fire(player.global_position + Vector2(200, -38))
	_check(is_equal_approx(player.hp, hp - 1) and is_equal_approx(player._shot_cooldown, player.SHOT_INTERVAL / 1.05), "faster blood shots keep the 1 HP cost")
	combat.fire_player(Vector2(-600,0), Vector2.LEFT)
	_check(is_equal_approx(combat.projectiles[-1].damage, combat.SHOT_DAMAGE * 1.05), "shot damage rank scales actual projectiles")
	Input.action_press("right")
	for i: int in 20:
		player._physics_process(1.0 / 60.0)
	_check(is_equal_approx(player._walking_velocity.x, ExpeditionPlayer.SPEED * 1.03), "movement rank increases actual walking speed")
	player.upgrade_ranks[3] = 90
	for i: int in 70:
		player._physics_process(1.0 / 60.0)
	_check(is_equal_approx(player._walking_velocity.x, ExpeditionPlayer.DODGE_SPEED), "high movement ranks retain the ground-speed limit while accelerating")
	Input.action_release("right")
	for i: int in 26:
		player._physics_process(1.0 / 60.0)
	_check(player._walking_velocity.is_zero_approx(), "a veteran stops within the normal braking distance")
	player.upgrade_ranks[3] = 1


func _monsters(player: ExpeditionPlayer, combat: Node2D) -> void:
	var scout: Node2D = combat.spawn_enemy(&"dwarf_pikeman", Vector2(2200, 1000), 255.0, 0)
	var guard: Node2D = combat.spawn_enemy(&"dwarf_pikeman", Vector2(2000, 1400), 255.0, 8)
	_check(guard.threat == 5 and is_equal_approx(guard.max_health, scout.max_health * 1.8), "late districts lock a bounded health tier")
	_check(is_equal_approx(guard.rush_damage, scout.rush_damage * 1.45), "late melee enemies get the corresponding damage tier")
	var target: Vector2 = guard.position + Vector2(125, 0)
	var hp := player.hp
	guard.advance(0.01, target)
	guard.advance(1.0, target + Vector2(0, 80))
	_check(player.hp == hp, "stepping sideways avoids the marked pike line")
	guard.advance(2.0, target)
	guard.advance(0.01, target)
	guard.advance(1.0, target)
	_check(is_equal_approx(hp - player.hp, guard.rush_damage), "waiting on the pike line receives actual tier damage")
	var spider: Node2D = combat.spawn_enemy(&"spider", Vector2(3000,1000), 255.0, 4)
	spider.advance(0.01, spider.position + Vector2.RIGHT * 100)
	spider.advance(1.0, spider.position + Vector2.RIGHT * 100)
	_check(combat.projectiles[-1].kind == &"web" and is_equal_approx(combat.projectiles[-1].damage, 7.0 * 1.36), "web damage uses its shooter's locked tier")
	var thief: Node2D = combat.spawn_enemy(&"dwarf_thief", Vector2(900, 0), 200.0, 2)
	thief.take_damage(5.5)
	thief.flee_with(Item.supply(&"honeycomb"), thief.position + Vector2.LEFT * 100)
	var state: Dictionary = thief.snapshot_state()
	var saved_hp: float = thief.health
	combat.despawn_enemy(thief)
	var returning: Node2D = combat.spawn_enemy(&"dwarf_thief", Vector2(910, 10), 200.0, 2)
	returning.restore_state(state)
	_check(is_equal_approx(returning.health, saved_hp) and returning.stolen_item.kind == &"honeycomb", "streamed thief preserves wound and loot without a kill event")
	_check(credits.is_empty(), "unloading enemies never pays XP")
	combat.rock_landed(scout.position + scout.FOOT_OFFSET, Vector2(45,28), 200)
	combat.fire_player(guard.position - Vector2(78, 0), Vector2.RIGHT)
	guard.health = 1.0
	combat._physics_process(0.1)
	_check(credits == [false, true], "rockfalls and player shots have distinct kill credit")


func _items(player: ExpeditionPlayer) -> void:
	player.inventory.add_item(Item.supply(&"honeycomb"))
	player.inventory.select_item(1)
	player.use_selected()
	var start := player.hp
	Input.action_press("right")
	for i: int in 180:
		player._physics_process(1.0 / 60.0)
	_check(player.hp > start + 18.0 and player.hp < start + 21.0 and player._walking_velocity.x < 22.0, "honeycomb heals over time and slows movement")
	Input.action_release("right")
	player.inventory.add_item(Item.supply(&"chalk"))
	player.use_selected()
	_check(player.chalk_mark == player.global_position and player.inventory.is_carrying(&"chalk"), "chalk leaves a reusable world-space mark")
	player.global_position += Vector2(100,50)
	player.use_selected()
	_check(player.chalk_mark == player.global_position, "using chalk again moves the same mark")
	player.inventory.add_item(Item.from_key("res://scenes/Apple.tscn"))
	var saved := player.snapshot_progression()
	var restored: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	player.get_parent().add_child(restored)
	restored.set_physics_process(false)
	restored.restore_progression(bytes_to_var(var_to_bytes(saved)))
	_check(restored.snapshot_progression() == saved and restored.max_hp == player.max_hp, "run snapshot round-trips training, physiology, effects, XP, RNG and occupied pack slots")


func _blood_relics(world: Node2D) -> void:
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.global_position = Vector2(6000, 6000)
	player.set_physics_process(false)
	var combat: Node2D = load("res://scripts/combat/expedition_combat.gd").new()
	world.add_child(combat)
	combat.setup(player)
	combat.encounters_awake = false
	combat.set_physics_process(false)
	player.shot_fired.connect(combat.fire_player)
	player.inventory.add_item(Item.supply(&"sickle_cell"))
	player.inventory.add_item(Item.supply(&"vampire_teeth"))
	player.inventory.select_item(1)
	player.use_selected()
	player.hp = 70
	player.jerky_left = 12.0
	player._physics_process(1.0)
	_check(is_equal_approx(player.hp, 70.0 - player.DRAIN_PER_SECOND * 0.20), "a carried Sickle Cell bleeds through Jerky and persists when used")
	player.inventory.select_item(2)
	player.use_selected()
	_check(player.teeth_left == 6.0 and not player.inventory.is_carrying(&"vampire_teeth"), "Teeth is consumed for its six-second effect")
	var saved := player.snapshot_progression()
	player.teeth_left = 0.0
	player.inventory.remove_item(1)
	player.restore_progression(bytes_to_var(var_to_bytes(saved)))
	_check(player.teeth_left == 6.0 and player.inventory.is_carrying(&"sickle_cell"), "the active Teeth effect and carried relic survive save/load")
	var origin := player.global_position + player.SHOT_OFFSET
	var last: Node2D = combat.spawn_enemy(&"marsh_flower", origin + Vector2(300,0))
	var second: Node2D = combat.spawn_enemy(&"marsh_flower", origin + Vector2(200,0))
	var first: Node2D = combat.spawn_enemy(&"marsh_flower", origin + Vector2(100,0))
	var hp := player.hp
	var damage: float = combat.SHOT_DAMAGE
	player._fire(last.position)
	player.inventory.drop_item(1, player.global_position)
	player._physics_process(6.0)
	_check(is_equal_approx(player.hp, hp - player.SHOT_COST) and player.teeth_left == 0.0, "dropping Sickle immediately stops excess drain and all shots still cost blood")
	combat._physics_process(0.1)
	_check(is_equal_approx(first.health, first.max_health - damage) and is_equal_approx(player.hp, hp + 1.0), "the first swept target heals the firing player even if Teeth expired in flight")
	combat._physics_process(0.02)
	_check(is_equal_approx(first.health, first.max_health - damage) and is_equal_approx(player.hp, hp + 1.0), "a shot inside its first target cannot hit or heal from it twice")
	combat._physics_process(0.3)
	_check(is_equal_approx(second.health, second.max_health - damage) and last.health == last.max_health and is_equal_approx(player.hp, hp + 1.0), "the released piercing shot still strikes its second target after the drop and heals only once")
	player._fire(last.position)
	combat._physics_process(0.4)
	_check(is_equal_approx(first.health, first.max_health - 2*damage) and is_equal_approx(second.health, second.max_health - damage) and is_equal_approx(player.hp, hp), "subsequent shots have neither passive after the drop and timer expiry")
	player.inventory.add_item(Item.supply(&"sickle_cell"))
	player._fire(last.position)
	combat._physics_process(0.4)
	_check(not combat.enemies.has(first) and is_equal_approx(second.health, second.max_health - 2*damage) and last.health == last.max_health, "one long physics step resolves precisely the first two targets, even if the first dies")
	player.teeth_left = 6.0
	hp = player.hp
	player._fire(origin + Vector2.LEFT * 100)
	combat._physics_process(1.0)
	_check(is_equal_approx(player.hp, hp - player.SHOT_COST), "missing during Vampire Teeth spends a shot and gives no healing")


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error(why)
