class_name ExpeditionField
extends Node2D

## Route furniture streams with its terrain. Locker stock belongs to the expedition.
var art_by_room: Dictionary[EncounterRoom, EncounterRoomArt] = {}
var _stock_used: Dictionary[EncounterRoom, int] = {}
var _loaded_count: Dictionary[EncounterRoom, int] = {}
var _world: WorldStreamer


func setup(world: WorldStreamer) -> void:
	_world = world
	_world.chunk_loaded.connect(_chunk_changed.bind(1))
	_world.chunk_unloaded.connect(_chunk_changed.bind(-1))
	for coord: Vector2i in _world.get_loaded_chunks():
		_chunk_changed(coord, 1)


func _chunk_changed(coord: Vector2i, change: int) -> void:
	var size := Vector2(_world.dual_grid.tile_set.tile_size * _world.chunk_size)
	var chunk := Rect2(_world.dual_grid.to_global(Vector2(coord) * size), size)
	for room: EncounterRoom in _world.generator.rooms:
		if not room.bounds.grow(180).intersects(chunk):
			continue
		var count: int = _loaded_count.get(room, 0) + change
		if count == 0:
			_loaded_count.erase(room)
			art_by_room[room].queue_free()
			art_by_room.erase(room)
			continue
		_loaded_count[room] = count
		if not art_by_room.has(room):
			var art := EncounterRoomArt.new()
			art.configure(room)
			art.depleted = supplies_left(room) == 0
			add_child(art)
			art_by_room[room] = art


func supplies_left(room: EncounterRoom) -> int:
	return 2 - _stock_used.get(room, 0)


## Food is packed first so a person with a single free slot can recover.
func take_provisions(room: EncounterRoom, pack: PlayerInventory) -> String:
	var second: StringName
	match room.kind:
		&"reed_ford": second = &"salted_jerky"
		&"supply_hut": second = &"fresh_meat"
		&"quarry_yard": second = &"red_button"
		_: second = &"dragon_fruit"
	var stock: Array[StringName] = [&"fresh_meat", second]
	var received := PackedStringArray()
	for i: int in range(_stock_used.get(room, 0), stock.size()):
		var item := Item.supply(stock[i])
		if not pack.add_item(item):
			break
		received.append(item.item_name)
		_stock_used[room] = i + 1
	if received.is_empty():
		return "Pack full. The locker will keep."
	var art := art_by_room[room]
	art.depleted = supplies_left(room) == 0
	return "Packed " + " and ".join(received)


func room_at_store(at: Vector2) -> EncounterRoom:
	for room: EncounterRoom in art_by_room:
		if room.supply.distance_squared_to(at) < 82.0 * 82.0:
			return room
	return null


func is_sheltered(at: Vector2) -> bool:
	for room: EncounterRoom in art_by_room:
		if Rect2(room.shelter - Vector2(90, 60), Vector2(180, 120)).has_point(at):
			return true
	return false


## Read a local sign at walking speed, on either approach to the fork.
func arrival_hint(at: Vector2) -> String:
	for room: EncounterRoom in art_by_room:
		if at.distance_squared_to(room.entrance) > 240.0 * 240.0:
			continue
		var side := "north" if room.safe_side < 0 else "south"
		match room.kind:
			&"reed_ford": return "Reed ford   ·   Rope and provisions %s. Fast water ahead." % side
			&"supply_hut": return "Supply hut   ·   Rations %s. Thief tracks on the cut-through." % side
			&"quarry_yard": return "Quarry yard   ·   Sheds %s. Dragon fruit on the beetle tracks." % side
			&"ruined_kiln": return "%s   ·   Cover %s. Watch the falling stone." % [room.approach_name, side]
	return ""
