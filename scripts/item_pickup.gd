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
var _terrain := preload("res://scripts/player_terrain.gd").new()
var _released_by: PlayerInventory
var _released_at: Vector2
var _magnet_owner: ExpeditionPlayer
var _magnet_reach := false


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
	if item.kind in Item.FOODS:
		_bind_magnet.call_deferred()


func _bind_magnet() -> void:
	for actor: Node in get_tree().get_nodes_in_group("player"):
		if actor is ExpeditionPlayer and actor.get_parent() == get_parent():
			_magnet_owner = actor
			_magnet_owner.inventory.changed.connect(_check_magnet)
			_check_magnet()
			return


func _check_magnet() -> void:
	_magnet_reach = _magnet_owner.inventory.is_carrying(&"fridge_magnet")
	set_physics_process(_magnet_reach or _throw_left > 0.0 or is_instance_valid(_nearby_inventory))


func _in_magnetic_reach() -> bool:
	if not _magnet_reach or not is_instance_valid(_magnet_owner):
		return false
	# Halving the separation gives exactly twice the existing rectangle/circle contact envelope.
	var circle := $CollisionShape2D as CollisionShape2D
	var body := _magnet_owner.collision_shape
	var separation := (circle.global_position - body.global_position).abs() * 0.5
	var edge := (separation - (body.shape as RectangleShape2D).size * 0.5).max(Vector2.ZERO)
	return edge.length_squared() <= (circle.shape as CircleShape2D).radius ** 2


func _draw() -> void:
	if item != null and item.kind != &"":
		draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, 29.0, Color("#152a2bd0"))
		draw_arc(Vector2.ZERO, 30.0, 0, TAU, 28, Color("#f0cf88"), 3.0, true)


func bind_terrain(query: Callable) -> void:
	_terrain.bind(query)
	global_position = _terrain.settle(global_position)


## Prefer the usual spot in front; try the other sides when a bank cuts it off.
func set_down(source: PlayerInventory) -> void:
	_mark_release(source)
	var farthest := Vector2.ZERO
	for offset: Vector2 in [Vector2(0, 86), Vector2(86, 0), Vector2(-86, 0), Vector2(0, -104)]:
		var reach := _terrain.permitted_motion(global_position, offset)
		if reach.is_equal_approx(offset):
			farthest = reach
			break
		if reach.length_squared() > farthest.length_squared():
			farthest = reach
	global_position += farthest


func throw(direction: Vector2, source: PlayerInventory = null) -> void:
	_mark_release(source)
	_throw_velocity = direction.normalized() * THROW_SPEED
	_throw_left = THROW_TIME
	set_physics_process(true)


func _mark_release(source: PlayerInventory) -> void:
	_released_by = source
	if source != null:
		_released_at = (source.get_parent() as Node2D).global_position


func _physics_process(delta: float) -> void:
	if _throw_left > 0.0:
		global_position += _terrain.permitted_motion(global_position, _throw_velocity * delta)
		_throw_velocity = _throw_velocity.move_toward(Vector2.ZERO, THROW_SPEED * delta / THROW_TIME)
		_throw_left = maxf(0.0, _throw_left - delta)
		return
	if not is_instance_valid(_nearby_inventory) and not _magnet_reach:
		set_physics_process(false)
		return
	_retry_left -= delta
	if _retry_left <= 0.0:
		_retry_left = 0.20
		if is_instance_valid(_nearby_inventory):
			_try_collect(_nearby_inventory)
		elif _in_magnetic_reach():
			_try_collect(_magnet_owner.inventory)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_nearby_inventory = body.get_node_or_null("Inventory") as PlayerInventory
	if _nearby_inventory != null:
		set_physics_process(true)
		_try_collect(_nearby_inventory)


func _on_body_exited(body: Node2D) -> void:
	if _nearby_inventory != null and _nearby_inventory.get_parent() == body:
		if _nearby_inventory == _released_by and body.global_position.distance_squared_to(_released_at) >= 16.0 * 16.0:
			_released_by = null
		_nearby_inventory = null


func _try_collect(source: PlayerInventory) -> void:
	if _collected or _throw_left > 0.0:
		return
	# On a tiny ledge the only legal landing can overlap the person who dropped it.
	# Let them put it down, then step toward it to take it back.
	if source == _released_by:
		var feet := (source.get_parent() as Node2D).global_position
		if feet.distance_squared_to(_released_at) < 16.0 * 16.0:
			return
	if source.add_item(item):
		_collected = true
		queue_free()
