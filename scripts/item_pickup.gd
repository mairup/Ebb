extends Area2D

@export var item: Item
@onready var icon_sprite: Sprite2D = $SpriteIcon

# A tossed supply slides for a short distance and remains available to reclaim.
const THROW_SPEED: float = 680.0
const THROW_TIME: float = 0.48
var _throw_velocity: Vector2
var _throw_left: float = 0.0
var _nearby_inventory: PlayerInventory
var _retry_left: float = 0.0
var _collected: bool = false


func _ready() -> void:
	if item == null:
		monitoring = false
		set_physics_process(false)
		return
	if item.kind != &"":
		icon_sprite.texture = ItemIcons.get_icon(item.item_ID)
		var icon_size: Vector2 = icon_sprite.texture.get_size()
		icon_sprite.scale = Vector2.ONE * (52.0 / maxf(icon_size.x, icon_size.y))
	else:
		ItemIcons.register_from_sprite(item.item_ID, icon_sprite)
	body_exited.connect(_on_body_exited)
	set_physics_process(false)


func _draw() -> void:
	if item != null and item.kind != &"":
		draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, 29.0, Color("#152a2bd0"))
		draw_arc(Vector2.ZERO, 30.0, 0, TAU, 28, Color("#f0cf88"), 3.0, true)


func throw(direction: Vector2) -> void:
	_throw_velocity = direction.normalized() * THROW_SPEED
	_throw_left = THROW_TIME
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _throw_left > 0.0:
		position += _throw_velocity * delta
		_throw_velocity = _throw_velocity.move_toward(Vector2.ZERO, THROW_SPEED * delta / THROW_TIME)
		_throw_left = maxf(0.0, _throw_left - delta)
		return
	if not is_instance_valid(_nearby_inventory):
		set_physics_process(false)
		return
	_retry_left -= delta
	if _retry_left <= 0.0:
		_retry_left = 0.20
		_try_collect()


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_nearby_inventory = body.get_node_or_null("Inventory") as PlayerInventory
	if _nearby_inventory != null:
		set_physics_process(true)
		_try_collect()


func _on_body_exited(body: Node2D) -> void:
	if _nearby_inventory != null and _nearby_inventory.get_parent() == body:
		_nearby_inventory = null


func _try_collect() -> void:
	if _collected or _throw_left > 0.0:
		return
	if _nearby_inventory.add_item(item):
		_collected = true
		queue_free()
