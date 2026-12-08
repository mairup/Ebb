class_name ExpeditionPlayer
extends CharacterBody2D

signal shot_fired(origin: Vector2, direction: Vector2)
signal pulse_requested(center: Vector2)
signal died
signal notice(message: String)
signal progression_changed
signal upgrade_available
signal chalk_changed
signal footstep
signal region_changed(next_region: int)
signal fly_mode_changed(enabled: bool)
signal fly_tier_changed(tier: FlyTier)

enum FlyTier { OFF, FLY, HYPER_FLY }

# First-playtest costs share one health reserve with incoming damage.
# A tile takes about a third of a second to cross; stopping takes two tenths or less.
const SPEED: float = 178.0
const RUN_SPEED: float = 265.0
const WADE_SPEED: float = 115.0
const CURRENT_SPEED: float = 27.0 # At full flow a wader drifts less than half a tile per second.
const WALK_ACCELERATION: float = 1030.0
const WALK_BRAKING: float = 1220.0
const STRIDE: float = 91.0
const DRAIN_PER_SECOND: float = 0.27
const SHOT_COST: float = 1.0
const DODGE_COST: float = 3.0
const SHOT_INTERVAL: float = 0.52
# Full health buys roughly seven seconds of uninterrupted sprint. Wounds shorten it.
const SPRINT_DRAIN := 14.0
const STAMINA_RECOVERY := 11.0
# A committed sidestep clears the golem's strike even on the edge of its warning.
const DODGE_TIME: float = 0.34
const DODGE_SPEED: float = 490.0
const DODGE_COOLDOWN: float = 1.15
const SHOT_OFFSET := Vector2(0, -38)
const TIMED_COMBAT := {&"soda_can": &"soda_left", &"vampire_teeth": &"teeth_left", &"garlic": &"garlic_left", &"ice_cube": &"ice_left", &"cracked_mirror": &"mirror_left"}
const FLY_SPEED: float = 2000.0
const HYPER_FLY_SPEED: float = 10000.0
const FLY_TINT := Color(0.75, 0.92, 1.0, 0.75)
const HYPER_FLY_TINT := Color(1.0, 0.72, 0.95, 0.75)

@export var fly_speed: float = FLY_SPEED
@export var hyper_fly_speed: float = HYPER_FLY_SPEED
@export var fly_mode_toggle_key: Key = KEY_F3

var max_hp: float = 100.0
var hp: float = 100.0
var level: int = 1
var xp: int = 0
var xp_needed: int:
	get: return mini(96, 24 + 8 * (level - 1))
var upgrade_points: int = 0
var upgrade_ranks := PackedInt32Array([0, 0, 0, 0])
var stamina_max: float:
	get: return stamina_capacity(hp)
var stamina: float = 100.0
var exhausted: bool = false
var chalk_mark := Vector2.INF
var honey_left: float = 0.0
var teeth_left: float = 0.0
var garlic_left := 0.0
var ice_left := 0.0
var mirror_left := 0.0
var ice_batch := 0
var ring := BloodRing.new()
var _had_ring := false
var _activation_order: Array[StringName] = []
var _recovery_delay: float = 0.0
var _gold_xp_remainder: int = 0
var _chalk_decal: Line2D
var region: int = 0:
	set(value):
		if region != value:
			if region == 4:
				rock_ward = false
			region = value
			region_changed.emit(value)
var jerky_left: float = 0.0
var soda_left: float = 0.0
var frozen_berry_left: float = 0.0
var clear_sight_left: float = 0.0
var rock_ward: bool = false
var _slow_left: float = 0.0
var _hurt_left: float = 0.0
var _roll_left: float = 0.0
var _roll_cooldown: float = 0.0
var _shot_cooldown: float = 0.0
var _pulse_left: float = 0.0
var _roll_direction: Vector2 = Vector2.RIGHT
var _knockback: Vector2 = Vector2.ZERO
var _walking_velocity: Vector2 = Vector2.ZERO
var _stride_distance: float = STRIDE * 0.5
var _shoot_held: bool = false
var _food_rng := RandomNumberGenerator.new()
var _terrain := preload("res://scripts/player_terrain.gd").new()
var _immersion: float = 0.0
var _water_phase: float = 0.0
var _wake_direction: Vector2 = Vector2.RIGHT
var _stream_current: Callable
var _wake_current := Vector2.ZERO
var _lava_recovery: float = 0.0
var _against_deep_water: bool = false

var fly_tier: FlyTier = FlyTier.OFF:
	set(value):
		if value == fly_tier:
			return
		var was_flying: bool = fly_tier != FlyTier.OFF
		fly_tier = value
		_apply_fly_mode()
		fly_tier_changed.emit(fly_tier)
		if fly_mode != was_flying:
			fly_mode_changed.emit(fly_mode)

var fly_mode: bool:
	get:
		return fly_tier != FlyTier.OFF
	set(value):
		fly_tier = FlyTier.FLY if value else FlyTier.OFF

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var inventory: PlayerInventory = $Inventory
@onready var _sprite_home: Vector2 = animated_sprite.position
@onready var _waterline: ShaderMaterial = animated_sprite.material
@onready var _splash: AudioStreamPlayer = $WaterSplash


func _ready() -> void:
	_food_rng.randomize()
	_apply_fly_mode()
	inventory.add_item(Item.supply(&"fresh_meat"))
	inventory.collected.connect(_on_collected)
	inventory.changed.connect(_ring_equipped)


func _ring_equipped() -> void:
	var carried := inventory.is_carrying(&"blood_ring")
	if _had_ring and not carried:
		ring = BloodRing.new()
	_had_ring = carried


## Replays food outcomes independently of terrain and encounter RNG.
func seed_consumables(seed_value: int) -> void:
	_food_rng.seed = seed_value ^ 0xEBB


## Enemy awards alone qualify for Gold Star. Fifths of a point carry between kills.
func grant_xp(amount: int, enemy_reward: bool = false) -> void:
	if amount <= 0 or hp <= 0.0:
		return
	var earned := amount
	if enemy_reward and inventory.is_carrying(&"gold_star"):
		_gold_xp_remainder += amount
		earned += floori(_gold_xp_remainder / 5.0)
		_gold_xp_remainder %= 5
	xp += earned
	var previous_level := level
	while xp >= xp_needed:
		xp -= xp_needed
		level += 1
		upgrade_points += 1
	progression_changed.emit()
	if level != previous_level:
		upgrade_available.emit()


## Index order matches the four field-training cards in the journal.
func apply_upgrade(index: int) -> bool:
	if index < 0 or index >= upgrade_ranks.size() or upgrade_points <= 0:
		return false
	upgrade_points -= 1
	upgrade_ranks[index] += 1
	max_hp = 100.0 + 5.0 * upgrade_ranks[0]
	progression_changed.emit()
	return true


static func stamina_capacity(blood: float) -> float:
	return 25.0 + 0.75 * blood


func shot_damage(base: float) -> float:
	return base * (1.0 + 0.05 * upgrade_ranks[1])


## A JSON-safe run checkpoint. World position, district and chalk location belong to the map.
func snapshot_progression() -> Dictionary:
	return {"level": level, "xp": xp, "ranks": Array(upgrade_ranks), "points": upgrade_points,
		"hp": hp, "stamina": stamina, "exhausted": exhausted, "recovery": _recovery_delay,
		"gold_remainder": _gold_xp_remainder, "food_rng": str(_food_rng.state),
		"jerky": jerky_left, "soda": soda_left, "honey": honey_left, "teeth": teeth_left, "sight": clear_sight_left,
		"berry": frozen_berry_left, "ward": rock_ward, "inventory": inventory.snapshot(),
		"garlic": garlic_left, "ice": ice_left, "mirror": mirror_left, "ice_batch": ice_batch,
		"ring_streak": ring.checkpoint_streak(), "combat_order": Array(_activation_order)}


func restore_progression(data: Dictionary) -> void:
	level = maxi(1, int(data.get("level", 1)))
	xp = clampi(int(data.get("xp", 0)), 0, xp_needed - 1)
	var ranks: Array = data.get("ranks", [])
	for i: int in upgrade_ranks.size():
		upgrade_ranks[i] = maxi(0, int(ranks[i])) if i < ranks.size() else 0
	upgrade_points = maxi(0, int(data.get("points", 0)))
	max_hp = 100.0 + 5.0 * upgrade_ranks[0]
	hp = clampf(float(data.get("hp", max_hp)), 0.0, max_hp)
	stamina = clampf(float(data.get("stamina", stamina_max)), 0.0, stamina_max)
	exhausted = data.get("exhausted", false)
	_recovery_delay = clampf(float(data.get("recovery", 0.0)), 0, 0.65)
	_gold_xp_remainder = clampi(int(data.get("gold_remainder", 0)), 0, 4)
	if data.has("food_rng"):
		_food_rng.state = int(data.food_rng)
	jerky_left = maxf(0, float(data.get("jerky", 0.0)))
	soda_left = maxf(0, float(data.get("soda", 0.0)))
	honey_left = maxf(0, float(data.get("honey", 0.0)))
	teeth_left = maxf(0.0, float(data.get("teeth", 0.0)))
	garlic_left = maxf(0.0, float(data.get("garlic", 0.0)))
	ice_left = maxf(0.0, float(data.get("ice", 0.0)))
	mirror_left = maxf(0.0, float(data.get("mirror", 0.0)))
	ice_batch = int(data.get("ice_batch", 0))
	_activation_order.clear()
	for kind: StringName in data.get("combat_order", TIMED_COMBAT.keys()):
		if TIMED_COMBAT.has(kind) and (data.has("combat_order") or float(get(TIMED_COMBAT[kind])) > 0.0):
			_activation_order.append(kind)
	clear_sight_left = maxf(0, float(data.get("sight", 0.0)))
	frozen_berry_left = maxf(0, float(data.get("berry", 0.0)))
	rock_ward = data.get("ward", false)
	if data.has("inventory"):
		inventory.restore(data.inventory)
	ring = BloodRing.new()
	ring.streak = clampi(int(data.get("ring_streak", 0)), 0, 2) if _had_ring else 0
	progression_changed.emit()


func _update_stamina(delta: float, wants_run: bool) -> bool:
	stamina = minf(stamina, stamina_max)
	if exhausted and stamina >= stamina_max * (0.55 if wants_run else 0.18):
		exhausted = false
	if wants_run and not exhausted:
		stamina = maxf(0.0, stamina - SPRINT_DRAIN * delta)
		exhausted = stamina <= 0.0
		_recovery_delay = 0.65
		return not exhausted
	var rest_time := maxf(0.0, delta - _recovery_delay)
	_recovery_delay = maxf(0.0, _recovery_delay - delta)
	stamina = minf(stamina_max, stamina + STAMINA_RECOVERY * rest_time)
	return false


## Bind the generated world's surface sampler after the camp spawn has been set.
func bind_terrain(sample_surface: Callable, stream_current: Callable = Callable()) -> void:
	_terrain.bind(sample_surface)
	inventory.bind_terrain(sample_surface)
	_stream_current = stream_current
	global_position = _terrain.settle(global_position)


func _on_collected(item: Item) -> void:
	notice.emit("Packed %s" % item.item_name)


func _physics_process(delta: float) -> void:
	if hp <= 0.0:
		return
	var direction: Vector2 = Input.get_vector("left", "right", "up", "down")
	if fly_mode:
		_play_walk(direction)
		var active_speed: float = hyper_fly_speed if fly_tier == FlyTier.HYPER_FLY else fly_speed
		velocity = Vector2.ZERO
		_walking_velocity = Vector2.ZERO
		global_position += direction * active_speed * delta
		return

	var unprotected_time: float = maxf(0.0, delta - jerky_left)
	global_position = _terrain.settle(global_position)
	jerky_left = maxf(0.0, jerky_left - delta)
	soda_left = maxf(0.0, soda_left - delta)
	teeth_left = maxf(0.0, teeth_left - delta)
	if garlic_left > 0.0:
		garlic_left = maxf(0.0, garlic_left - delta)
		queue_redraw()
	ice_left = maxf(0.0, ice_left - delta)
	mirror_left = maxf(0.0, mirror_left - delta)
	frozen_berry_left = maxf(0.0, frozen_berry_left - delta)
	clear_sight_left = maxf(0.0, clear_sight_left - delta)
	_lava_recovery = maxf(0.0, _lava_recovery - delta)
	_slow_left = maxf(0.0, _slow_left - delta)
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_shot_cooldown = maxf(0.0, _shot_cooldown - delta)
	if _pulse_left > 0.0:
		_pulse_left = maxf(0.0, _pulse_left - delta)
		queue_redraw()
	var honey_time := minf(honey_left, delta)
	honey_left -= honey_time
	var drain := DRAIN_PER_SECOND * unprotected_time
	if inventory.is_carrying(&"sickle_cell"):
		drain += DRAIN_PER_SECOND * 0.20 * delta
	_change_hp((40.0 / 6.0) * honey_time - drain)
	if hp <= 0.0:
		return

	var rolling := _roll_left > 0.0
	var shoved := _knockback.length_squared() > 1.0
	var wading := _terrain.is_wading()
	var wants_run := Input.is_action_pressed("run") and not direction.is_zero_approx() and not rolling and not wading and honey_left <= 0.0
	var running := _update_stamina(delta, wants_run)
	if rolling:
		var on_snow := _terrain.surface in [BiomeData.Biome.ICE, BiomeData.Biome.ICE_TRAIL, BiomeData.Biome.BLUE_ICE, BiomeData.Biome.CREVASSE]
		var snow_factor: float = 0.58 if on_snow and frozen_berry_left <= 0.0 else 1.0
		velocity = _roll_direction * DODGE_SPEED * snow_factor * (0.65 if wading else 1.0)
		if honey_left > 0.0:
			velocity *= 0.10
		_roll_left = maxf(0.0, _roll_left - delta)
		var progress: float = 1.0 - _roll_left / DODGE_TIME
		animated_sprite.rotation = signf(_roll_direction.x if _roll_direction.x != 0.0 else 1.0) * sin(progress * PI) * 0.47
	else:
		var pace := RUN_SPEED if running else SPEED
		if wading:
			pace = WADE_SPEED
		pace *= 1.0 + 0.03 * upgrade_ranks[3]
		if honey_left > 0.0:
			pace *= 0.10
		var target := direction * minf(pace * (0.65 if _slow_left > 0.0 else 1.0), DODGE_SPEED)
		var acceleration := WALK_BRAKING if direction.is_zero_approx() else WALK_ACCELERATION
		_walking_velocity = _walking_velocity.move_toward(target, acceleration * delta)
		velocity = _walking_velocity
		animated_sprite.rotation = 0.0
	_play_walk(_roll_direction if rolling else _walking_velocity)
	velocity += _knockback
	if wading and not velocity.is_zero_approx() and _stream_current.is_valid():
		# A planted foot holds. Taking a step exposes the wader to the current.
		var current: Vector2 = _stream_current.call(global_position)
		velocity += current * CURRENT_SPEED
	velocity = velocity.limit_length(DODGE_SPEED)
	_knockback = _knockback.move_toward(Vector2.ZERO, 2100.0 * delta)
	var before := global_position
	if delta > 0.0:
		velocity = _terrain.permitted_motion(before, velocity * delta) / delta
	move_and_slide()
	global_position = _terrain.settle(global_position)
	_update_water_pose(delta, global_position - before)
	if _terrain.touched_deep and not _against_deep_water:
		notice.emit("Deep water. Look for a shallow crossing.")
	_against_deep_water = _terrain.touched_deep
	if _terrain.touched_lava and _lava_recovery <= 0.0:
		_lava_recovery = 1.8
		_hurt_left = 0.55
		_change_hp(-6.0)
		if hp <= 0.0:
			return
		notice.emit("The lava burns. Keep to the crust.")
	if not rolling and not shoved:
		_stride_distance += before.distance_to(global_position)
		if _stride_distance >= STRIDE:
			_stride_distance = fmod(_stride_distance, STRIDE)
			if _terrain.is_wading():
				_splash.play()
			else:
				footstep.emit()

	if not Input.is_action_pressed("blood_shot"):
		_shoot_held = false
	if _shoot_held and _shot_cooldown <= 0.0 and _roll_left <= 0.0:
		_fire(get_global_mouse_position())
	if _hurt_left > 0.0 and fmod(_hurt_left, 0.12) > 0.05:
		animated_sprite.modulate = Color("#ff8b89")
	elif _roll_left > 0.0:
		animated_sprite.modulate = Color(0.77, 1.0, 0.96, 0.65)
	elif _slow_left > 0.0:
		animated_sprite.modulate = Color("#99d9ff")
	else:
		animated_sprite.modulate = Color.WHITE


func _play_walk(direction: Vector2) -> void:
	animated_sprite.speed_scale = clampf(direction.length() / SPEED * 0.62, 0.35, 1.0) if not direction.is_zero_approx() else 0.80
	if direction.is_zero_approx():
		animated_sprite.play("idle")
	elif absf(direction.x) >= absf(direction.y):
		animated_sprite.play("walk_right" if direction.x > 0.0 else "walk_left")
	else:
		animated_sprite.play("walk_down" if direction.y > 0.0 else "walk_up")


func _unhandled_input(event: InputEvent) -> void:
	if hp <= 0.0 or get_tree().paused:
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo:
		if OS.is_debug_build() and OS.get_cmdline_user_args().has("--survey-debug") and fly_mode_toggle_key != KEY_NONE and key_event.keycode == fly_mode_toggle_key:
			fly_tier = (int(fly_tier) + 1) % 3 as FlyTier
			get_viewport().set_input_as_handled()
			return
		var key: int = key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
		if key >= KEY_1 and key <= KEY_5:
			inventory.select_item(key - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("use_supply"):
		use_selected()
	elif event.is_action_pressed("drop_supply"):
		inventory.drop_item(inventory.selected_slot, global_position)
	elif event.is_action_pressed("throw_supply"):
		inventory.throw_item(inventory.selected_slot, global_position + SHOT_OFFSET, get_global_mouse_position())
	elif event.is_action_pressed("dodge"):
		_begin_dodge()
	elif event.is_action_pressed("blood_shot"):
		_shoot_held = true
		if not _feet_planted():
			notice.emit("Release movement to fire.")
		if _shot_cooldown <= 0.0 and _roll_left <= 0.0:
			var click := event as InputEventMouseButton
			var target := get_canvas_transform().affine_inverse() * click.position if click != null else get_global_mouse_position()
			_fire(target)
	elif event.is_action_released("blood_shot"):
		_shoot_held = false
	else:
		return
	get_viewport().set_input_as_handled()


func _fire(target: Vector2) -> void:
	if hp <= 0.0 or fly_mode or not _feet_planted():
		return
	var origin: Vector2 = global_position + SHOT_OFFSET
	var aim: Vector2 = origin.direction_to(target)
	if aim == Vector2.ZERO:
		return
	_shot_cooldown = SHOT_INTERVAL / (1.0 + 0.05 * upgrade_ranks[2])
	if soda_left <= 0.0:
		_change_hp(-SHOT_COST)
	if hp > 0.0:
		shot_fired.emit(origin, aim)


func _feet_planted() -> bool:
	return (
		_roll_left <= 0.0 and _walking_velocity.is_zero_approx()
		and _knockback.is_zero_approx()
		and Input.get_vector("left", "right", "up", "down").is_zero_approx()
	)


func _begin_dodge() -> void:
	if _roll_cooldown > 0.0 or fly_mode:
		return
	var direction: Vector2 = Input.get_vector("left", "right", "up", "down")
	if direction == Vector2.ZERO:
		direction = (global_position + SHOT_OFFSET).direction_to(get_global_mouse_position())
	_roll_direction = direction if direction != Vector2.ZERO else Vector2.RIGHT
	_knockback = Vector2.ZERO
	_walking_velocity = Vector2.ZERO
	_roll_left = DODGE_TIME
	_roll_cooldown = DODGE_COOLDOWN
	_change_hp(-DODGE_COST)


## Receives an enemy hit. Dodge frames and a short recovery window prevent repeated contact damage.
func take_hit(amount: float, knockback: Vector2 = Vector2.ZERO, slow_seconds: float = 0.0) -> void:
	if amount <= 0.0 or not _vulnerable_to_contact():
		return
	_hurt_left = 0.55
	_knockback = knockback
	_slow_left = maxf(_slow_left, slow_seconds)
	_change_hp(-amount)


## A failed snatch leaves both the pack and the contact recovery timer untouched.
func take_for_thief() -> Item:
	if not _vulnerable_to_contact():
		return null
	var taken: Item = inventory.take_for_thief()
	if taken != null:
		_hurt_left = 0.55
		notice.emit("Thief took %s! Defeat it to recover your supply." % taken.item_name)
	return taken


func _vulnerable_to_contact() -> bool:
	return hp > 0.0 and not fly_mode and _roll_left <= 0.0 and _hurt_left <= 0.0


func consume_rock_ward() -> bool:
	var consumed := rock_ward
	rock_ward = false
	return consumed


## Dodge frames and ordinary hit recovery take priority over a single-use ward.
func take_rock_hit(amount: float) -> void:
	if amount <= 0.0 or not _vulnerable_to_contact():
		return
	if consume_rock_ward():
		notice.emit("Dragon Fruit blocked the falling rock.")
	else:
		take_hit(amount)


func _change_hp(amount: float) -> void:
	if hp <= 0.0:
		return
	hp = clampf(hp + amount, 0.0, max_hp)
	stamina = minf(stamina, stamina_max)
	if hp <= 0.0:
		_shoot_held = false
		died.emit()


func recover_blood_hit() -> void:
	_change_hp(2.0)


func use_selected() -> void:
	if hp <= 0.0:
		return
	var slot: int = inventory.selected_slot
	var item: Item = inventory.inventory_array[slot]
	if item == null:
		notice.emit("This slot is empty")
		return
	var feedback: String = item.item_name
	var blood_change := 0.0
	match item.kind:
		&"fresh_meat":
			var recovered: float = minf(25.0, max_hp - hp)
			blood_change = 25.0
			feedback = "Fresh Meat  +%d HP" % ceili(recovered)
		&"salted_jerky":
			jerky_left = 12.0
			feedback = "Natural health drain paused"
		&"honeycomb":
			honey_left = 6.0
			feedback = "Honeycomb · 40 HP over 6s, slow footing"
		&"gold_star":
			notice.emit("Gold Star · +20% enemy XP while carried")
			return
		&"vampire_teeth":
			teeth_left = 6.0
			feedback = "Vampire Teeth · first hit returns 2 HP"
		&"sickle_cell":
			notice.emit("Sickle Cell · piercing blood, +20% bleed while carried")
			return
		&"chalk":
			set_chalk_mark(global_position)
			notice.emit("Chalk mark moved to your position")
			return
		&"wild_berries":
			if _food_rng.randi_range(0, 1) == 1:
				var recovered: float = minf(50.0, max_hp - hp)
				blood_change = 50.0
				feedback = "Ripe berries  +%d HP" % ceili(recovered)
			else:
				blood_change = -10.0
				feedback = "Bitter berries  −10 HP"
		&"soda_can":
			soda_left = 6.0
			feedback = "Blood shots are free for 6s"
		&"garlic":
			garlic_left = 4.0
			feedback = "Garlic · contact guard for 4s"
		&"ice_cube":
			if ice_left <= 0.0:
				ice_batch += 1
			ice_left = 12.0
			feedback = "Ice Cube · three hits freeze a foe"
		&"cracked_mirror":
			mirror_left = 8.0
			feedback = "Cracked Mirror · shots ricochet once"
		&"spare_battery":
			var extended := _extend_combat_effect()
			if extended == &"":
				notice.emit("Battery kept · activate a combat effect first")
				return
			feedback = "%s   +3s" % Item.SUPPLIES[extended][1]
		&"fridge_magnet", &"blood_ring", &"hemophilia":
			notice.emit(item.description)
			return
		&"red_button":
			_pulse_left = 0.32
			pulse_requested.emit(global_position + SHOT_OFFSET)
			queue_redraw()
			feedback = "Nearby enemy shots cleared"
		&"frozen_berry":
			frozen_berry_left = 12.0
			feedback = "Full dodge speed on snow for 12s"
		&"carrot":
			clear_sight_left = 12.0
			feedback = "The fog clears for 12s"
		&"dragon_fruit":
			rock_ward = true
			feedback = "Shielded against one falling rock"
		_:
			notice.emit("%s can be dropped or thrown" % item.item_name)
			return
	if TIMED_COMBAT.has(item.kind):
		_activation_order.erase(item.kind)
		_activation_order.append(item.kind)
	inventory.remove_item(slot)
	if blood_change != 0.0:
		_change_hp(blood_change)
	if hp > 0.0:
		notice.emit(feedback)


## A short single-line readout for active effects on the HUD.
func _extend_combat_effect() -> StringName:
	for index: int in range(_activation_order.size() - 1, -1, -1):
		var kind := _activation_order[index]
		var property: StringName = TIMED_COMBAT[kind]
		var duration := float(get(property))
		if duration > 0.0:
			set(property, duration + 3.0)
			return kind
	return &""


func get_status_text() -> String:
	var active := PackedStringArray()
	if inventory.is_carrying(&"blood_ring"):
		active.append("Ring primed" if ring.streak == 2 else "Blood Ring %d/2" % ring.streak)
	if not fly_mode and _terrain.is_wading():
		active.append("Wading")
	if honey_left > 0.0:
		active.append("Honeycomb %ds" % ceili(honey_left))
	if teeth_left > 0.0:
		active.append("Vampire Teeth %ds" % ceili(teeth_left))
	if garlic_left > 0.0:
		active.append("Garlic %ds" % ceili(garlic_left))
	if ice_left > 0.0:
		active.append("Ice %ds" % ceili(ice_left))
	if mirror_left > 0.0:
		active.append("Mirror %ds" % ceili(mirror_left))
	if exhausted:
		active.append("Winded")
	if clear_sight_left > 0.0:
		active.append("Clear sight %ds" % ceili(clear_sight_left))
	if rock_ward:
		active.append("Rock ward")
	if jerky_left > 0.0:
		active.append("Jerky %ds" % ceili(jerky_left))
	if soda_left > 0.0:
		active.append("Free shots %ds" % ceili(soda_left))
	if frozen_berry_left > 0.0:
		active.append("Snow dodge %ds" % ceili(frozen_berry_left))
	if _slow_left > 0.0:
		active.append("Chilled %ds" % ceili(_slow_left))
	return "  ·  ".join(active)


## The field mark stays at a world position independently of the carried chalk.
func set_chalk_mark(at: Vector2) -> void:
	chalk_mark = at
	if not is_instance_valid(_chalk_decal):
		_chalk_decal = Line2D.new()
		_chalk_decal.top_level = true
		_chalk_decal.z_index = 2
		_chalk_decal.width = 3.5
		_chalk_decal.default_color = Color("#e8dcb9")
		_chalk_decal.points = PackedVector2Array([Vector2(-12,5), Vector2(0,-7), Vector2(12,5), Vector2(-12,5), Vector2(0,12), Vector2(12,5)])
		add_child(_chalk_decal)
	_chalk_decal.visible = at.is_finite()
	if at.is_finite():
		_chalk_decal.global_position = at
	chalk_changed.emit()


func _apply_fly_mode() -> void:
	if collision_shape != null:
		collision_shape.set_deferred("disabled", fly_mode)
	if animated_sprite != null:
		if fly_mode and _immersion > 0.0:
			_immersion = 0.0
			animated_sprite.position = _sprite_home
			_waterline.set_shader_parameter("immersion", _immersion)
			queue_redraw()
		match fly_tier:
			FlyTier.FLY:
				animated_sprite.modulate = FLY_TINT
			FlyTier.HYPER_FLY:
				animated_sprite.modulate = HYPER_FLY_TINT
			_:
				animated_sprite.modulate = Color.WHITE


func _update_water_pose(delta: float, travel: Vector2) -> void:
	var depth := 0.58 if _terrain.surface == BiomeData.Biome.SHALLOW_WATER else 0.30 if _terrain.is_wading() else 0.0
	if depth <= 0.0 and _immersion <= 0.0:
		return
	_immersion = move_toward(_immersion, depth, delta * 1.8)
	_water_phase = fmod(_water_phase + delta, 8.0)
	_wake_current = _stream_current.call(global_position) if depth > 0.0 and _stream_current.is_valid() else Vector2.ZERO
	if travel.length_squared() > 0.1:
		_wake_direction = travel.normalized()
	animated_sprite.position = _sprite_home + Vector2.DOWN * _immersion * 59.0
	_waterline.set_shader_parameter("immersion", _immersion)
	queue_redraw()


func _draw() -> void:
	if _immersion > 0.0:
		var line := Vector2(0, -6)
		var strength := minf(1.0, _immersion / 0.30)
		var moving := _walking_velocity.length_squared() > 16.0 or _roll_left > 0.0
		for i: int in 2:
			var age := fmod(_water_phase * 0.8 + i * 0.5, 1.0)
			var drift := age * (_wake_current * 18.0 - _wake_direction * (42.0 if moving else 1.0))
			draw_set_transform(line + drift, 0.0, Vector2(1.0, 0.36))
			var crest := Color(0.74, 0.86, 0.81, (1.0 - age) * strength * 0.75)
			draw_arc(Vector2.ZERO, 20.0 + age * 23.0, 0.2, 2.85, 16, crest, 2.8, true)
			draw_arc(Vector2.ZERO, 20.0 + age * 23.0, 3.35, 5.85, 16, crest, 2.8, true)
	else:
		draw_set_transform(Vector2(5, -6), 0.0, Vector2(1.0, 0.32))
		draw_circle(Vector2.ZERO, 28.0, Color("#1725296c"))
		draw_set_transform(Vector2(0, -6), 0.0, Vector2(1.0, 0.27))
		draw_circle(Vector2.ZERO, 17.0, Color("#19252085"))
	draw_set_transform(Vector2.ZERO)
	if garlic_left > 0:
		draw_arc(Vector2(0, -42), 63.0, 0.0, TAU, 56, Color("#cad69c99"), 3.0, true)
	if _pulse_left > 0.0:
		var progress: float = 1.0 - _pulse_left / 0.32
		draw_arc(SHOT_OFFSET, maxf(1.0, progress * 360.0), 0.0, TAU, 56, Color(1.0, 0.6, 0.54, 1.0 - progress), 5.0, true)
