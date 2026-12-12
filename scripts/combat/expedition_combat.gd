class_name ExpeditionCombat
extends Node2D

## Spawns expedition encounters and resolves their projectiles on the physics clock.

signal enemy_defeated(kind: StringName, at: Vector2)
signal enemy_removed(enemy: Node2D, by_player: bool)
## Fires on the first frame of an enemy's visible, committed attack.
signal hostile_windup

const Enemy := preload("res://scripts/combat/expedition_enemy.gd")
const Roamer := preload("res://scripts/combat/roaming_enemy.gd")
const Shot := preload("res://scripts/combat/expedition_projectile.gd")
const PLAYER_CENTER := Vector2(0, -45)
const PLAYER_RADIUS := 24.0 # The player's collision rectangle is 52 pixels wide.
const SHOT_DAMAGE := 18.0
const SHOT_SPEED := 980.0
const SHOT_LIFETIME := 0.94
const SHOT_HIT_MARGIN := 5.0
const ALERT_DISTANCE := 720.0 # Start pursuit just inside a typical camera width.
const GARLIC_RADIUS := 63.0
const TRAIL := preload("res://scripts/combat/blood_trail.gd")

var target: CharacterBody2D
var _sample_ground: Callable
var _clip_travel: Callable
var encounters_awake: bool = true
var enemies: Array[Enemy] = []
var projectiles: Array[Shot] = []
var trail := TRAIL.new()


func setup(player: CharacterBody2D, sample_ground: Callable = Callable(), clip_travel: Callable = Callable()) -> void:
	target = player
	_sample_ground = sample_ground
	_clip_travel = clip_travel
	if trail.get_parent() == null:
		trail.z_index = 2
		add_child(trail)


## Sample at the same foot position used for movement, including outside loaded chunks.
func surface_at(feet: Vector2) -> BiomeData.Biome:
	return _sample_ground.call(feet) if _sample_ground.is_valid() else BiomeData.Biome.GRASS


## Adds an enemy centered on [param at] in world coordinates.
func spawn_enemy(kind: StringName, at: Vector2, guard_radius: float = INF, threat: int = 0,
		ground: RoamingGround = null) -> Node2D:
	var enemy: Enemy = Roamer.new() if ground != null else Enemy.new()
	if enemy is Roamer:
		enemy.ground = ground
		var player := target as ExpeditionPlayer
		if player != null:
			enemy.supply_dropped.connect(player.inventory.spawn_pickup)
	if not enemy.configure(kind, threat):
		push_error("Unknown expedition enemy: %s" % kind)
		enemy.free()
		return null
	add_child(enemy)
	enemy.global_position = at
	enemy.bind_ground(_sample_ground, ground != null)
	enemy.home = enemy.global_position
	enemy.guard_radius = guard_radius
	enemy.windup_started.connect(hostile_windup.emit)
	enemy.projectile_requested.connect(_enemy_projectile.bind(enemy.damage_factor, enemy))
	enemy.strike.connect(_enemy_strike.bind(enemy))
	if kind == &"dwarf_thief":
		enemy.snatch_requested.connect(_snatch.bind(enemy))
	enemies.append(enemy)
	return enemy


## Fires a blood shot from [param origin] along a world-space [param direction].
func fire_player(origin: Vector2, direction: Vector2) -> void:
	if not direction.is_zero_approx():
		var player := target as ExpeditionPlayer
		var damage := player.shot_damage(SHOT_DAMAGE) if player != null else SHOT_DAMAGE
		var shot := _add_shot(&"blood", origin, direction, SHOT_SPEED, damage, SHOT_LIFETIME)
		if player != null:
			# A shot keeps the properties it had when it left the bandage.
			shot.max_targets = 2 if player.inventory.is_carrying(&"sickle_cell") else 1
			shot.restores_blood = player.teeth_left > 0.0
			shot.mirror = player.mirror_left > 0.0
			if player.inventory.is_carrying(&"blood_ring"):
				shot.ring = player.ring
				shot.round = shot.ring.fire(damage)


## Stream-out has no death rewards, dropped possessions or death bursts.
func despawn_enemy(node: Node2D) -> void:
	var enemy := node as Enemy
	if enemy != null and enemies.has(enemy):
		enemies.erase(enemy)
		enemy.queue_free()


## A shot belongs to the space where it was fired.
func clear_projectiles() -> void:
	for index: int in range(projectiles.size() - 1, -1, -1):
		_remove_shot(index, true)
	trail.clear()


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
	var player := target as ExpeditionPlayer
	trail.advance(delta, target.global_position, player != null and player.hp > 0 and player.inventory.is_carrying(&"hemophilia"))
	for i: int in range(enemies.size()-1, -1, -1):
		var enemy := enemies[i]
		var exposure := trail.exposure(enemy.global_position + Enemy.FOOT_OFFSET, enemy.hit_radius * 0.42, delta)
		if exposure > 0.0:
			_damage_enemy(enemy, 2.0 * exposure, true)
			if enemy.is_queued_for_deletion():
				continue
		var active_time := enemy.thaw(delta)
		if _repel_contact(enemy) or active_time <= 0.0:
			continue
		if not encounters_awake and not enemy.engaged:
			continue
		if enemy is Roamer:
			enemy.roam(active_time, target.global_position, center)
			_repel_contact(enemy)
			continue
		var shot_reach: float = SHOT_SPEED * SHOT_LIFETIME + enemy.hit_radius + SHOT_HIT_MARGIN
		var retaliating: bool = (enemy.engaged and enemy.health < enemy.max_health
			and enemy.global_position.distance_squared_to(origin) <= shot_reach * shot_reach)
		var near_post := enemy.home.distance_squared_to(center) <= enemy.guard_radius * enemy.guard_radius
		if retaliating or (near_post and enemy.global_position.distance_squared_to(center) <= ALERT_DISTANCE * ALERT_DISTANCE):
			enemy.advance(active_time, center)
			_repel_contact(enemy)
		elif enemy.engaged:
			enemy.disengage(active_time)
	for index: int in range(projectiles.size() - 1, -1, -1):
		var shot: Shot = projectiles[index]
		var travel_time: float = minf(shot.life, delta)
		shot.life -= travel_time
		if _advance_shot(shot, center, travel_time) or shot.life <= 0.0:
			_remove_shot(index)


func _advance_shot(shot: Shot, center: Vector2, time: float) -> bool:
	while time > 0.000001:
		var start := shot.global_position
		var destination := start + shot.motion * time
		if _clip_travel.is_valid():
			shot.global_position = _clip_travel.call(start, destination)
		elif shot.mirror and _sample_ground.is_valid():
			shot.global_position = _clip_bank(start, destination)
		else:
			shot.global_position = destination
		if shot.range_center.is_finite() and shot.global_position.distance_squared_to(shot.range_center) > RoamingGround.RANGE ** 2:
			return true
		if shot.kind == &"blood":
			if _resolve_blood(shot, start):
				return true
		else:
			var nearest := Geometry2D.get_closest_point_to_segment(center, start, shot.global_position)
			if nearest.distance_squared_to(center) <= (PLAYER_RADIUS + shot.radius) ** 2:
				_strike_player(shot.damage, Vector2.ZERO, 0.0)
				return true
		if shot.global_position.distance_squared_to(destination) < 0.00001:
			return false
		if not shot.mirror or shot.bounced:
			return true
		time -= start.distance_to(shot.global_position) / shot.motion.length()
		var normal := _wall_normal(shot.global_position, shot.motion)
		shot.motion = shot.motion.bounce(normal)
		shot.rotation = shot.motion.angle()
		shot.bounced = true
		shot.global_position += normal * 0.5
		shot.queue_redraw()
	return false


func _wall(at: Vector2) -> bool:
	return _sample_ground.is_valid() and _sample_ground.call(at - ExpeditionPlayer.SHOT_OFFSET) in [BiomeData.Biome.WATER, BiomeData.Biome.CAVE_WALL]


func _clip_bank(start: Vector2, finish: Vector2) -> Vector2:
	var steps := maxi(1, ceili(start.distance_to(finish) / 16.0))
	var safe := start
	for step: int in range(1, steps + 1):
		var probe := start.lerp(finish, float(step)/steps)
		if _wall(probe):
			for i: int in 8:
				var middle := (safe + probe) * 0.5
				if _wall(middle): probe = middle
				else: safe = middle
			return safe
		safe = probe
	return finish


func _wall_normal(at: Vector2, motion: Vector2) -> Vector2:
	var heading := motion.sign()
	var x_blocked := heading.x != 0 and _wall(at + Vector2(heading.x * 2.0, 0))
	var y_blocked := heading.y != 0 and _wall(at + Vector2(0, heading.y * 2.0))
	if x_blocked != y_blocked:
		return Vector2(-heading.x, 0) if x_blocked else Vector2(0, -heading.y)
	return -motion.normalized()


func _repel_contact(enemy: Enemy) -> bool:
	var player := target as ExpeditionPlayer
	if player == null or player.garlic_left <= 0.0:
		return false
	var center := player.global_position + PLAYER_CENTER
	var rim := GARLIC_RADIUS + enemy.hit_radius
	if center.distance_squared_to(enemy.global_position) > rim * rim:
		return false
	enemy.repel(center, rim + 12.0)
	return true


func _enemy_strike(damage: float, knockback: Vector2, slow_seconds: float, enemy: Enemy) -> void:
	if not _repel_contact(enemy):
		_strike_player(damage, knockback, slow_seconds)


func _resolve_blood(shot: Shot, start: Vector2) -> bool:
	while shot.hit_ids.size() < shot.max_targets:
		var enemy := _first_enemy(start, shot.global_position, shot.hit_ids)
		if enemy == null:
			return false
		if shot.restores_blood and shot.hit_ids.is_empty():
			(target as ExpeditionPlayer).recover_blood_hit()
		shot.hit_ids.append(enemy.get_instance_id())
		var player := target as ExpeditionPlayer
		if player != null and player.ice_left > 0.0:
			enemy.frost_hit(player.ice_batch)
		if shot.round == null:
			_damage_enemy(enemy, shot.damage, true)
		elif shot.round.multiplier > 0:
			_damage_enemy(enemy, shot.damage * shot.round.multiplier, true)
		else:
			shot.round.contacts.append(weakref(enemy))
			shot.round.outcome = 1
			_damage_enemy(enemy, shot.damage, true)
			shot.ring.settle(_damage_enemy)
	return true


func _first_enemy(start: Vector2, finish: Vector2, hit_ids: PackedInt64Array) -> Enemy:
	var first: Enemy
	var first_entry: float = INF
	var travel: Vector2 = finish - start
	var length: float = travel.length()
	if is_zero_approx(length):
		return null
	var direction: Vector2 = travel / length
	for enemy: Enemy in enemies:
		if hit_ids.has(enemy.get_instance_id()):
			continue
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
	return first


## The same impact ellipse hits pursuing enemies and the player.
func rock_landed(at: Vector2, footprint: Vector2, damage: float) -> void:
	for index: int in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[index]
		var offset := (enemy.global_position + Enemy.FOOT_OFFSET - at) / footprint
		if offset.length_squared() <= 1.0:
			_damage_enemy(enemy, damage)


func _damage_enemy(enemy: Enemy, damage: float, by_player: bool = false) -> void:
	if not enemies.has(enemy):
		return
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
	if by_player and enemy is Roamer:
		enemy.drop_supply()
	if enemy.kind == &"lava_spirit":
		for i: int in 6:
			var out := Vector2.RIGHT.rotated(TAU * i / 6.0)
			_enemy_projectile(&"magma", enemy.global_position + out * enemy.hit_radius, out, enemy.damage_factor, enemy)
	enemy.queue_free()
	enemy_removed.emit(enemy, by_player)
	enemy_defeated.emit(enemy.kind, feet)


func _enemy_projectile(kind: StringName, origin: Vector2, direction: Vector2, damage_factor: float = 1.0,
		source: Enemy = null) -> void:
	var shot: Shot
	match kind:
		&"web": shot = _add_shot(kind, origin, direction, 205.0, 7.0 * damage_factor, 3.35)
		&"heavy_web": shot = _add_shot(kind, origin, direction, 205.0, 10.0 * damage_factor, 3.35)
		&"thorn": shot = _add_shot(kind, origin, direction, 262.0, 8.0 * damage_factor, 2.35)
		&"magma": shot = _add_shot(kind, origin, direction, 235.0, 11.0 * damage_factor, 3.45)
		_: return
	# Keep the boundary after the shooter sleeps or dies, including the spirit's death burst.
	if source is Roamer:
		shot.range_center = source.home


func _add_shot(kind: StringName, origin: Vector2, direction: Vector2, speed: float, damage: float, life: float) -> Shot:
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
	return shot


func _remove_shot(index: int, cancel: bool = false) -> void:
	var shot := projectiles[index]
	shot.queue_free()
	projectiles.remove_at(index)
	if shot.round != null and shot.round.outcome == 0:
		shot.round.outcome = 2 if cancel else -1
		shot.ring.settle(_damage_enemy)
		if not cancel:
			(target as ExpeditionPlayer)._change_hp(-5.0)


func _strike_player(damage: float, knockback: Vector2, slow_seconds: float) -> void:
	target.call(&"take_hit", damage, knockback, slow_seconds)


func _snatch(thief: Enemy) -> void:
	var player := target as ExpeditionPlayer
	if player == null or thief.health <= 0.0 or thief.stolen_item != null:
		return
	if _repel_contact(thief):
		return
	var item: Item = player.take_for_thief()
	if item != null:
		thief.flee_with(item, player.global_position + PLAYER_CENTER)
