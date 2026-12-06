extends CharacterBody2D

## Debug flight speed tiers cycled by [member fly_mode_toggle_key] (F3).
enum FlyTier {
	OFF,
	FLY,
	HYPER_FLY,
}

const SPEED = 400.0
## Movement speed while debug fly mode (F3 x1) is active (5x walk = 31.25 tiles/s).
const FLY_SPEED: float = 2000.0
## Movement speed while debug hyper-fly mode (F3 x2) is active (25x walk = 156.25 tiles/s, crosses 1024t in ~6.5s).
const HYPER_FLY_SPEED: float = 10000.0
## Visual tint applied to the sprite while standard debug fly mode is active.
const FLY_TINT := Color(0.75, 0.92, 1.0, 0.75)
## Visual tint applied to the sprite while hyper-fly mode is active.
const HYPER_FLY_TINT := Color(1.0, 0.72, 0.95, 0.75)

signal fly_mode_changed(enabled: bool)
signal fly_tier_changed(tier: FlyTier)

@export var fly_speed: float = FLY_SPEED
@export var hyper_fly_speed: float = HYPER_FLY_SPEED
@export var fly_mode_toggle_key: Key = KEY_F3

var selected_slot = 0
var fly_tier: FlyTier = FlyTier.OFF:
	set(value):
		if value == fly_tier:
			return
		var was_flying: bool = fly_tier != FlyTier.OFF
		fly_tier = value
		var is_flying: bool = fly_tier != FlyTier.OFF
		_apply_fly_mode()
		fly_tier_changed.emit(fly_tier)
		if is_flying != was_flying:
			fly_mode_changed.emit(is_flying)

## Convenience boolean property reflecting whether any debug flight tier is active.
var fly_mode: bool:
	get:
		return fly_tier != FlyTier.OFF
	set(value):
		fly_tier = FlyTier.FLY if value else FlyTier.OFF

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var inventory = get_node("Inventory")


func _ready() -> void:
	_apply_fly_mode()


func _physics_process(delta: float) -> void:
	var direction: Vector2 = Input.get_vector("left", "right", "up", "down")

	if direction == Vector2.ZERO:
		animated_sprite.play("idle")
	elif direction.x > 0:
		animated_sprite.play("walk_right")
	elif direction.x < 0:
		animated_sprite.play("walk_left")
	elif direction.y > 0:
		animated_sprite.play("walk_down")
	else:
		animated_sprite.play("walk_up")

	if fly_tier != FlyTier.OFF:
		velocity = Vector2.ZERO
		var active_speed: float = hyper_fly_speed if fly_tier == FlyTier.HYPER_FLY else fly_speed
		global_position += direction * active_speed * delta
	else:
		velocity = direction * SPEED
		move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo:
		if fly_mode_toggle_key != KEY_NONE and key_event.keycode == fly_mode_toggle_key:
			_cycle_fly_tier()
			var viewport: Viewport = get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()


func _cycle_fly_tier() -> void:
	match fly_tier:
		FlyTier.OFF:
			fly_tier = FlyTier.FLY
		FlyTier.FLY:
			fly_tier = FlyTier.HYPER_FLY
		_:
			fly_tier = FlyTier.OFF


func _apply_fly_mode() -> void:
	if collision_shape != null:
		collision_shape.set_deferred("disabled", fly_tier != FlyTier.OFF)
	if animated_sprite != null:
		match fly_tier:
			FlyTier.FLY:
				animated_sprite.modulate = FLY_TINT
			FlyTier.HYPER_FLY:
				animated_sprite.modulate = HYPER_FLY_TINT
			_:
				animated_sprite.modulate = Color.WHITE


#handle player input (maybe Inputmap, i dont understand it currenlty and i'm to lazy too read it)
func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		var inventory_ui = get_tree().get_first_node_in_group("inventoryUI")
		if event.keycode == KEY_1:
			selected_slot = 0
		if event.keycode == KEY_2:
			selected_slot = 1
		if event.keycode == KEY_3:
			selected_slot = 2
		if event.keycode == KEY_4:
			selected_slot = 3
		if event.keycode == KEY_5:
			selected_slot = 4
		inventory_ui.select_item(selected_slot);
		if event.keycode == KEY_G:
			#ignore input, if slot is null, otherwise game will go boom :(
			if(inventory.inventory_array[selected_slot] != null):
				inventory.drop_item(selected_slot,global_position)
				print("drop item")
		if event.keycode == KEY_Q:
			var mouse_position = get_global_mouse_position()
			#ignore input, if slot is null, otherwise game will go boom :(
			if(inventory.inventory_array[selected_slot] != null):
				inventory.throw_item(selected_slot,global_position,mouse_position);
