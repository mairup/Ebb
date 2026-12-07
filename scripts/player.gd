class_name ExpeditionPlayer
extends CharacterBody2D

signal shot_fired(origin: Vector2, direction: Vector2)
signal pulse_requested(center: Vector2)
signal died
signal notice(message: String)
signal footstep
signal region_changed(next_region: int)
signal fly_mode_changed(enabled: bool)
signal fly_tier_changed(tier: FlyTier)

enum FlyTier { OFF, FLY, HYPER_FLY }

# First-playtest costs share one health reserve with incoming damage.
# A tile takes about a third of a second to cross; stopping takes two tenths or less.
const SPEED: float = 178.0
const WALK_ACCELERATION: float = 1030.0
const WALK_BRAKING: float = 1220.0
const STRIDE: float = 91.0
const DRAIN_PER_SECOND: float = 0.27
const SHOT_COST: float = 1.0
const DODGE_COST: float = 3.0
const SHOT_INTERVAL: float = 0.52
# A committed sidestep clears the golem's strike even on the edge of its warning.
const DODGE_TIME: float = 0.34
const DODGE_SPEED: float = 490.0
const DODGE_COOLDOWN: float = 1.15
const SHOT_OFFSET := Vector2(0, -38)
const FLY_SPEED: float = 2000.0
const HYPER_FLY_SPEED: float = 10000.0
const FLY_TINT := Color(0.75, 0.92, 1.0, 0.75)
const HYPER_FLY_TINT := Color(1.0, 0.72, 0.95, 0.75)

@export var fly_speed: float = FLY_SPEED
@export var hyper_fly_speed: float = HYPER_FLY_SPEED
@export var fly_mode_toggle_key: Key = KEY_F3

var max_hp: float = 100.0
var hp: float = 100.0
var region: int = 0:
	set(value):
		if region != value:
			region = value
			region_changed.emit(value)
var jerky_left: float = 0.0
var soda_left: float = 0.0
var frozen_berry_left: float = 0.0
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


func _ready() -> void:
	_food_rng.randomize()
	_apply_fly_mode()
	inventory.add_item(Item.supply(&"fresh_meat"))
	inventory.collected.connect(_on_collected)


## Replays food outcomes independently of terrain and encounter RNG.
func seed_consumables(seed_value: int) -> void:
	_food_rng.seed = seed_value ^ 0xEBB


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
	jerky_left = maxf(0.0, jerky_left - delta)
	soda_left = maxf(0.0, soda_left - delta)
	frozen_berry_left = maxf(0.0, frozen_berry_left - delta)
	_slow_left = maxf(0.0, _slow_left - delta)
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_shot_cooldown = maxf(0.0, _shot_cooldown - delta)
	if _pulse_left > 0.0:
		_pulse_left = maxf(0.0, _pulse_left - delta)
		queue_redraw()
	_change_hp(-DRAIN_PER_SECOND * unprotected_time)
	if hp <= 0.0:
		return

	var rolling := _roll_left > 0.0
	var shoved := _knockback.length_squared() > 1.0
	if rolling:
		var snow_factor: float = 0.58 if region == 2 and frozen_berry_left <= 0.0 else 1.0
		velocity = _roll_direction * DODGE_SPEED * snow_factor
		_roll_left = maxf(0.0, _roll_left - delta)
		var progress: float = 1.0 - _roll_left / DODGE_TIME
		animated_sprite.rotation = signf(_roll_direction.x if _roll_direction.x != 0.0 else 1.0) * sin(progress * PI) * 0.47
	else:
		var target := direction * SPEED * (0.65 if _slow_left > 0.0 else 1.0)
		var acceleration := WALK_BRAKING if direction.is_zero_approx() else WALK_ACCELERATION
		_walking_velocity = _walking_velocity.move_toward(target, acceleration * delta)
		velocity = _walking_velocity
		animated_sprite.rotation = 0.0
	_play_walk(_roll_direction if rolling else _walking_velocity)
	velocity += _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 2100.0 * delta)
	var before := global_position
	move_and_slide()
	if not rolling and not shoved:
		_stride_distance += before.distance_to(global_position)
		if _stride_distance >= STRIDE:
			_stride_distance = fmod(_stride_distance, STRIDE)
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
	animated_sprite.speed_scale = 0.62 if not direction.is_zero_approx() else 0.80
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
		if OS.is_debug_build() and fly_mode_toggle_key != KEY_NONE and key_event.keycode == fly_mode_toggle_key:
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
	if hp <= 0.0 or fly_mode:
		return
	var origin: Vector2 = global_position + SHOT_OFFSET
	var aim: Vector2 = origin.direction_to(target)
	if aim == Vector2.ZERO:
		return
	_shot_cooldown = SHOT_INTERVAL
	if soda_left <= 0.0:
		_change_hp(-SHOT_COST)
	if hp > 0.0:
		shot_fired.emit(origin, aim)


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


func _change_hp(amount: float) -> void:
	if hp <= 0.0:
		return
	hp = clampf(hp + amount, 0.0, max_hp)
	if hp <= 0.0:
		_shoot_held = false
		died.emit()


func use_selected() -> void:
	if hp <= 0.0:
		return
	var slot: int = inventory.selected_slot
	var item: Item = inventory.inventory_array[slot]
	if item == null:
		notice.emit("This slot is empty")
		return
	var feedback: String = item.item_name
	match item.kind:
		&"fresh_meat":
			var recovered: float = minf(25.0, max_hp - hp)
			_change_hp(25.0)
			feedback = "Fresh Meat  +%d HP" % ceili(recovered)
		&"salted_jerky":
			jerky_left = 12.0
			feedback = "Natural health drain paused"
		&"wild_berries":
			if _food_rng.randi_range(0, 1) == 1:
				var recovered: float = minf(50.0, max_hp - hp)
				_change_hp(50.0)
				feedback = "Ripe berries  +%d HP" % ceili(recovered)
			else:
				_change_hp(-10.0)
				feedback = "Bitter berries  −10 HP"
		&"soda_can":
			soda_left = 6.0
			feedback = "Blood shots are free for 6s"
		&"red_button":
			_pulse_left = 0.32
			pulse_requested.emit(global_position + SHOT_OFFSET)
			queue_redraw()
			feedback = "Nearby enemy shots cleared"
		&"frozen_berry":
			frozen_berry_left = 12.0
			feedback = "Full dodge speed on snow for 12s"
		_:
			notice.emit("%s can be dropped or thrown" % item.item_name)
			return
	inventory.remove_item(slot)
	if hp > 0.0:
		notice.emit(feedback)


## A short single-line readout for active effects on the HUD.
func get_status_text() -> String:
	var active := PackedStringArray()
	if jerky_left > 0.0:
		active.append("Jerky %ds" % ceili(jerky_left))
	if soda_left > 0.0:
		active.append("Free shots %ds" % ceili(soda_left))
	if frozen_berry_left > 0.0:
		active.append("Snow dodge %ds" % ceili(frozen_berry_left))
	if _slow_left > 0.0:
		active.append("Chilled %ds" % ceili(_slow_left))
	return "  ·  ".join(active)


func _apply_fly_mode() -> void:
	if collision_shape != null:
		collision_shape.set_deferred("disabled", fly_mode)
	if animated_sprite != null:
		match fly_tier:
			FlyTier.FLY:
				animated_sprite.modulate = FLY_TINT
			FlyTier.HYPER_FLY:
				animated_sprite.modulate = HYPER_FLY_TINT
			_:
				animated_sprite.modulate = Color.WHITE


func _draw() -> void:
	draw_set_transform(Vector2(0, -9), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, 31.0, Color("#17252970"))
	draw_set_transform(Vector2.ZERO)
	if _pulse_left > 0.0:
		var progress: float = 1.0 - _pulse_left / 0.32
		draw_arc(SHOT_OFFSET, maxf(1.0, progress * 360.0), 0.0, TAU, 56, Color(1.0, 0.6, 0.54, 1.0 - progress), 5.0, true)
