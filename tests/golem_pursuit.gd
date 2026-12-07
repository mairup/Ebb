extends SceneTree

## godot --headless --path . --script res://tests/golem_pursuit.gd
const STEP := 1.0 / 60.0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	var combat: Node2D = load("res://scripts/combat/expedition_combat.gd").new()
	root.add_child(combat)
	combat.call("setup", player)
	combat.set_physics_process(false)
	player.shot_fired.connect(combat.fire_player)

	# Downward aim places the firing origin seven pixels past the player's center.
	# At 980px only the golem's outer hit circle is within the shot's 921px travel.
	var home := player.position + ExpeditionPlayer.SHOT_OFFSET + Vector2.DOWN * 980.0
	var golem: Node2D = combat.call("spawn_enemy", &"lava_golem", home)
	_tick(combat, 60)
	_check(golem.position.is_equal_approx(home) and not golem.engaged, "an untouched distant golem waits")
	player._fire(home)
	var hp_after_firing := player.hp
	_tick(combat, 60)
	_check(golem.health < golem.max_health, "the edge of the blood shot hits the golem")
	_tick(combat, 450)
	_check(golem.position.distance_to(home) > 300.0, "the struck golem closes to attack range")
	_check(player.hp < hp_after_firing, "the golem hits a stationary player after closing")

	player.position = home + Vector2.RIGHT * 2200.0
	_tick(combat, 360)
	_check(golem.position.is_equal_approx(home) and not golem.engaged, "the golem returns home outside shot range")
	print("Long-range golem pursuit checks finished with %d failures." % failures)
	quit(1 if failures else 0)


func _tick(combat: Node2D, frames: int) -> void:
	for tick: int in frames:
		combat.call("_physics_process", STEP)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
