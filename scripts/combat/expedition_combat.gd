class_name ExpeditionCombat
extends Node2D

## Spawns expedition encounters and resolves their projectiles on the physics clock.

signal enemy_defeated(kind: StringName, at: Vector2)

const Enemy := preload("res://scripts/combat/expedition_enemy.gd")
const Shot := preload("res://scripts/combat/expedition_projectile.gd")
const PLAYER_CENTER := Vector2(0, -45)
const PLAYER_RADIUS := 24.0 # The player's collision rectangle is 52 pixels wide.
const SHOT_DAMAGE := 18.0
const SHOT_SPEED := 980.0
const SHOT_LIFETIME := 0.94
const SHOT_HIT_MARGIN := 5.0
const ALERT_DISTANCE := 720.0 # Start pursuit just inside a typical camera width.

var target: CharacterBody2D
var _sample_ground: Callable
var encounters_awake: bool = true
var enemies: Array[Enemy] = []
var projectiles: Array[Shot] = []


func setup(player: CharacterBody2D, sample_ground: Callable = Callable()) -> void:
	target = player
	_sample_ground = sample_ground


## Adds an enemy centered on [param at] in world coordinates.
func spawn_enemy(kind: StringName, at: Vector2, guard_radius: float = INF) -> Node2D:
	var enemy := Enemy.new()
	if not enemy.configure(kind):
		push_error("Unknown expedition enemy: %s" % kind)
		enemy.free()
		return null
	add_child(enemy)
	enemy.global_position = at
	enemy.bind_ground(_sample_ground)
	enemy.home = enemy.global_position
	enemy.guard_radius = guard_radius
	enemy.projectile_requested.connect(_enemy_projectile)
	enemy.strike.connect(_strike_player)
	if kind == &"dwarf_thief":
		enemy.snatch_requested.connect(_snatch.bind(enemy))
	enemies.append(enemy)
	return enemy


## Fires a blood shot from [param origin] along a world-space [param direction].
func fire_player(origin: Vector2, direction: Vector2) -> void:
	if not direction.is_zero_approx():
		_add_shot(&"blood", origin, direction, SHOT_SPEED, SHOT_DAMAGE, SHOT_LIFETIME)


## Removes hostile shots within [param radius], preserving the player's shots.
func clear_nearby_projectiles(center: Vector2, radius: float) -> void:
	for index: int in range(projectiles.size() - 1, -1, -1):
		var shot: Shot = projectiles[index]
		if shot.kind != &"blood" and shot.global_position.distance_squared_to(center) <= radius * radius:
			_remove_shot(index)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var center: Vector2 = target.global_position + PLAYER_CENTER
	var origin: Vector2 = target.global_position + ExpeditionPlayer.SHOT_OFFSET
	for enemy: Enemy in enemies:
		if not encounters_awake and not enemy.engaged:
			continue
		var shot_reach: float = SHOT_SPEED * SHOT_LIFETIME + enemy.hit_radius + SHOT_HIT_MARGIN
		var retaliating: bool = (enemy.engaged and enemy.health < enemy.max_health
			and enemy.global_position.distance_squared_to(origin) <= shot_reach * shot_reach)
		var near_post := enemy.home.distance_squared_to(center) <= enemy.guard_radius * enemy.guard_radius
		if retaliating or (near_post and enemy.global_position.distance_squared_to(center) <= ALERT_DISTANCE * ALERT_DISTANCE):
			enemy.advance(delta, center)
		elif enemy.engaged:
			enemy.disengage(delta)
	for index: int in range(projectiles.size() - 1, -1, -1):
		var shot: Shot = projectiles[index]
		var start: Vector2 = shot.global_position
		var travel_time: float = minf(shot.life, delta)
		shot.global_position += shot.motion * travel_time
		shot.life -= travel_time
		var hit: bool
		if shot.kind == &"blood":
			hit = _hit_first_enemy(start, shot.global_position, shot.damage)
		else:
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(center, start, shot.global_position)
			hit = nearest.distance_squared_to(center) <= (PLAYER_RADIUS + shot.radius) ** 2
			if hit:
				_strike_player(shot.damage, Vector2.ZERO, 0.0)
		if hit or shot.life <= 0.0:
			_remove_shot(index)


func _hit_first_enemy(start: Vector2, finish: Vector2, damage: float) -> bool:
	var first: Enemy
	var first_entry: float = INF
	var travel: Vector2 = finish - start
	var length: float = travel.length()
	if is_zero_approx(length):
		return false
	var direction: Vector2 = travel / length
	for enemy: Enemy in enemies:
		var offset: Vector2 = enemy.global_position - start
		var projected: float = offset.dot(direction)
		var radius: float = enemy.hit_radius + SHOT_HIT_MARGIN
		var perpendicular_sq: float = offset.length_squared() - projected * projected
		if perpendicular_sq > radius * radius:
			continue
		var half_chord: float = sqrt(maxf(0.0, radius * radius - perpendicular_sq))
		var entry: float = maxf(0.0, projected - half_chord)
		if projected + half_chord >= 0.0 and entry <= length and entry < first_entry:
			first_entry = entry
			first = enemy
	if first == null:
		return false
	_damage_enemy(first, damage)
	return true


## The same impact ellipse hits pursuing enemies and the player.
func rock_landed(at: Vector2, footprint: Vector2, damage: float) -> void:
	for index: int in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[index]
		var offset := (enemy.global_position + Enemy.FOOT_OFFSET - at) / footprint
		if offset.length_squared() <= 1.0:
			_damage_enemy(enemy, damage)


func _damage_enemy(enemy: Enemy, damage: float) -> void:
	enemy.take_damage(damage)
	enemy.engaged = true
	if enemy.health > 0.0:
		return
	enemies.erase(enemy)
	var feet := enemy.global_position + Enemy.FOOT_OFFSET
	if enemy.stolen_item != null:
		var player := target as ExpeditionPlayer
		player.inventory.place_item(enemy.stolen_item, feet)
		enemy.stolen_item = null
	if enemy.kind == &"lava_spirit":
		for i: int in 6:
			var out := Vector2.RIGHT.rotated(TAU * i / 6.0)
			_enemy_projectile(&"magma", enemy.global_position + out * enemy.hit_radius, out)
	enemy.queue_free()
	enemy_defeated.emit(enemy.kind, feet)


func _enemy_projectile(kind: StringName, origin: Vector2, direction: Vector2) -> void:
	match kind:
		&"web": _add_shot(kind, origin, direction, 205.0, 7.0, 3.35)
		&"heavy_web": _add_shot(kind, origin, direction, 205.0, 10.0, 3.35)
		&"thorn": _add_shot(kind, origin, direction, 262.0, 8.0, 2.35)
		&"magma": _add_shot(kind, origin, direction, 235.0, 11.0, 3.45)


func _add_shot(kind: StringName, origin: Vector2, direction: Vector2, speed: float, damage: float, life: float) -> void:
	var shot := Shot.new()
	shot.kind = kind
	shot.motion = direction.normalized() * speed
	shot.damage = damage
	shot.life = life
	shot.radius = 13.0 if kind == &"magma" else 7.0
	shot.z_index = 9
	add_child(shot)
	shot.global_position = origin
	shot.rotation = direction.angle()
	projectiles.append(shot)


func _remove_shot(index: int) -> void:
	projectiles[index].queue_free()
	projectiles.remove_at(index)


func _strike_player(damage: float, knockback: Vector2, slow_seconds: float) -> void:
	target.call(&"take_hit", damage, knockback, slow_seconds)


func _snatch(thief: Enemy) -> void:
	var player := target as ExpeditionPlayer
	if player == null or thief.health <= 0.0 or thief.stolen_item != null:
		return
	var item: Item = player.take_for_thief()
	if item != null:
		thief.flee_with(item, player.global_position + PLAYER_CENTER)
