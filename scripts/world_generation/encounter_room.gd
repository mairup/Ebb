class_name EncounterRoom
extends RefCounted

## A field site in world coordinates. Both surveyed lines run west to east.
var kind: StringName
var entrance: Vector2
var exit: Vector2
var supply: Vector2
var hazard: Vector2
var guard_post: Vector2
var shelter: Vector2
var safe_path: PackedVector2Array
var short_path: PackedVector2Array
var safe_side: int
var approach_name: String
var bounds: Rect2


## Uses the local road grade to lay out a shelter siding and a direct crossing.
## The ford spans an actual channel, so its crossing is anchored to the river.
static func create(site_kind: StringName, center: Vector2, approach: float, onward: float, world: WorldSeed, rng: RandomNumberGenerator, landmark: String = "") -> EncounterRoom:
	var room := EncounterRoom.new()
	room.kind = site_kind
	room.approach_name = landmark
	room.safe_side = -1 if rng.randi_range(0, 1) == 0 else 1
	var west := center.x - approach
	var east := center.x + onward
	room.entrance = Vector2(west, ExpeditionRoute.center_y(west, world.master_seed))
	room.exit = Vector2(east, ExpeditionRoute.center_y(east, world.master_seed))
	if site_kind == &"ruined_kiln":
		room.exit.y += 230.0 * room.safe_side
	var depth := rng.randf_range(685.0, 845.0)
	var span := room.exit - room.entrance
	# Each template sets its own corner and apron. The raised ford shelf stays close
	# enough to the original crossing for the deep channel to resume downstream.
	var arrival := 0.23
	var corner := 0.54
	var departure := 0.82
	match site_kind:
		&"reed_ford":
			arrival = 0.14
			corner = 0.69
			depth = 340.0 if approach < 300.0 else 825.0
		&"supply_hut":
			corner = 0.42
		&"quarry_yard":
			arrival = 0.12
			departure = 0.90
		&"ruined_kiln":
			depth = 735.0
	room.hazard = center
	if site_kind == &"ruined_kiln":
		# The fallen winch cable leads into a narrow final exposed apron.
		room.hazard = room.exit.lerp(center, 0.35)
	room.guard_post = room.hazard.move_toward(room.exit, 175.0) if site_kind == &"reed_ford" else room.hazard
	# Keep both turns outside the guard's 255px home radius even when the
	# underlying road bends sharply into the selected side of the room.
	var shelf_y := room.guard_post.y + depth * room.safe_side
	var turn_in := room.entrance + span * arrival
	turn_in.x = minf(turn_in.x, room.guard_post.x - 280.0)
	turn_in.y = shelf_y - 0.15 * depth * room.safe_side
	var turn_out := room.entrance + span * departure
	turn_out.x = maxf(turn_out.x, room.guard_post.x + 280.0)
	turn_out.y = turn_in.y
	room.shelter = Vector2(room.entrance.x + span.x * corner, shelf_y)
	room.supply = room.shelter + Vector2(42, 18)
	room.safe_path = PackedVector2Array([
		room.entrance, turn_in, room.shelter, turn_out, room.exit,
	])
	room.short_path = PackedVector2Array([room.entrance, room.hazard, room.exit])
	room.bounds = Rect2(room.entrance, Vector2.ZERO)
	for vertex: Vector2 in room.safe_path + room.short_path:
		room.bounds = room.bounds.expand(vertex)
	room.bounds = room.bounds.grow(140.0)
	return room


## Rasterize the two lanes once per seed. The width includes half a tile diagonal
## and a walking margin so a diagonal cannot slip into blocked terrain at a seam.
func paint_lanes(terrain: Dictionary[Vector2i, BiomeData.Biome], world_seed: int, natural: Callable) -> void:
	var tile_size := ExpeditionRoute.TILE_SIZE
	var first := Vector2i((bounds.position / tile_size).floor())
	var last := Vector2i((bounds.end / tile_size).ceil())
	for y: int in range(first.y, last.y):
		for x: int in range(first.x, last.x):
			var tile := Vector2i(x, y)
			var at := (Vector2(tile) + Vector2.ONE * 0.5) * tile_size
			var under_roof := absf(at.x - shelter.x) < 126.0 and absf(at.y - shelter.y) < 95.0
			var marked := under_roof or _near_line(at, safe_path, 74.0)
			if not marked and not _near_line(at, short_path, 69.0):
				continue
			var region := ExpeditionRoute.region_at(at, world_seed)
			terrain[tile] = BiomeData.TRAILS[region]
			var ground: BiomeData.Biome = natural.call(tile)
			if not under_roof and (ground == BiomeData.Biome.RIVER_FORD or (kind == &"reed_ford" and ground in BiomeData.WET)):
				terrain[tile] = BiomeData.Biome.RIVER_FORD
			elif kind == &"quarry_yard" and not marked:
				terrain[tile] = BiomeData.Biome.SCREE


## Rope and stepping stones give waders purchase on the marked crossing.
func on_marked_ford(at: Vector2) -> bool:
	return kind == &"reed_ford" and bounds.has_point(at) and _near_line(at, safe_path, 74.0)


static func _near_line(at: Vector2, path: PackedVector2Array, radius: float) -> bool:
	for i: int in range(1, path.size()):
		var closest := Geometry2D.get_closest_point_to_segment(at, path[i - 1], path[i])
		if at.distance_squared_to(closest) <= radius * radius:
			return true
	return false
