extends CharacterBody2D

const SPEED = 400.0
## Movement speed while debug fly mode (F3) is active (5x normal walk speed = 31.25 tiles/s).
const FLY_SPEED: float = 2000.0
## Visual tint applied to the sprite while debug fly mode is active.
const FLY_TINT := Color(0.75, 0.92, 1.0, 0.75)

signal fly_mode_changed(enabled: bool)

@export var fly_speed: float = FLY_SPEED
@export var fly_mode_toggle_key: Key = KEY_F3

var selected_slot = 0
var fly_mode: bool = false:
	set(value):
		if value == fly_mode:
			return
		fly_mode = value
		_apply_fly_mode()
		fly_mode_changed.emit(fly_mode)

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

	if fly_mode:
		velocity = Vector2.ZERO
		global_position += direction * fly_speed * delta
	else:
		velocity = direction * SPEED
		move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if fly_mode_toggle_key != KEY_NONE and key_event.keycode == fly_mode_toggle_key:
			fly_mode = not fly_mode
			var viewport: Viewport = get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()


func _apply_fly_mode() -> void:
	if collision_shape != null:
		collision_shape.disabled = fly_mode
	if animated_sprite != null:
		animated_sprite.modulate = FLY_TINT if fly_mode else Color.WHITE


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
