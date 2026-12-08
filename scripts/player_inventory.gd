class_name PlayerInventory
extends Node

signal changed
signal collected(item: Item)

const MAX_SLOTS: int = 5
var inventory_array: Array[Item] = [null, null, null, null, null]
var selected_slot: int = 0
var _surface_query: Callable


func bind_terrain(query: Callable) -> void:
	_surface_query = query


func is_carrying(kind: StringName) -> bool:
	for supply: Item in inventory_array:
		if supply != null and supply.kind == kind:
			return true
	return false


func snapshot() -> Dictionary:
	var supplies: Array[String] = []
	for item: Item in inventory_array:
		supplies.append(item.record_key() if item != null else "")
	return {"slots": supplies, "selected": selected_slot}


func restore(data: Dictionary) -> void:
	var slots: Array = data.get("slots", [])
	for i: int in MAX_SLOTS:
		inventory_array[i] = Item.from_key(str(slots[i])) if i < slots.size() else null
	selected_slot = clampi(int(data.get("selected", 0)), 0, MAX_SLOTS - 1)
	changed.emit()


func add_item(item: Item) -> bool:
	var index: int = inventory_array.find(null)
	if item == null or index == -1:
		return false
	inventory_array[index] = item
	changed.emit()
	collected.emit(item)
	return true


func select_item(index: int) -> void:
	if index >= 0 and index < MAX_SLOTS and selected_slot != index:
		selected_slot = index
		changed.emit()


func remove_item(index: int) -> void:
	if index >= 0 and index < MAX_SLOTS and inventory_array[index] != null:
		inventory_array[index] = null
		changed.emit()


## A thief takes the first occupied slot starting at the selected slot and wrapping around.
func take_for_thief() -> Item:
	for offset: int in MAX_SLOTS:
		var index: int = (selected_slot + offset) % MAX_SLOTS
		var item: Item = inventory_array[index]
		if item != null:
			remove_item(index)
			return item
	return null


## Places a named supply at a world-space position and returns its pickup node.
func spawn_pickup(kind: StringName, world_position: Vector2) -> Area2D:
	var item: Item = Item.supply(kind)
	if item == null:
		return null
	return place_item(item, world_position)


func drop_item(index: int, player_position: Vector2) -> void:
	if index < 0 or index >= MAX_SLOTS or inventory_array[index] == null:
		return
	var pickup := place_item(inventory_array[index], player_position)
	if pickup != null:
		pickup.call("set_down", self)
		remove_item(index)


func throw_item(index: int, hand_position: Vector2, mouse_position: Vector2) -> void:
	if index < 0 or index >= MAX_SLOTS or inventory_array[index] == null:
		return
	var item: Item = inventory_array[index]
	if not item.throwable:
		return
	# Aim from the hand, but the terrain under the throw starts at the player's feet.
	var pickup: Area2D = place_item(item, (get_parent() as Node2D).global_position)
	if pickup != null:
		pickup.call("throw", hand_position.direction_to(mouse_position), self)
		remove_item(index)


## Places the exact carried resource back into the world, preserving per-item data.
func place_item(item: Item, world_position: Vector2) -> Area2D:
	# The player's parent is the active world even while the main scene is still entering the tree.
	var world := get_parent().get_parent() as Node2D
	if world == null:
		return null
	var scene := load(item.path_to_scene) as PackedScene
	if scene == null:
		return null
	var pickup := scene.instantiate() as Area2D
	pickup.set("item", item)
	pickup.position = world.to_local(world_position)
	world.add_child(pickup)
	pickup.call("bind_terrain", _surface_query)
	return pickup
