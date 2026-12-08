extends SceneTree

## godot --headless --path . --script res://tests/room_geography.gd
## Sweep lane width, choice, climate transitions, deterministic replay and kiln siting.
var failures: int = 0


func _initialize() -> void:
	var approaches: Dictionary[String, int] = {}
	var directions: Dictionary[int, int] = {}
	var layout_hashes: Dictionary[int, bool] = {}
	var room_count := 0
	for index: int in 200:
		var seed_value := (index - 101) * 51749
		var generator := ChunkGenerator.original_survey(WorldSeed.new(seed_value))
		var previous := ExpeditionRoute.SPAWN
		var signature := PackedVector2Array()
		for room: EncounterRoom in generator.rooms:
			room_count += 1
			signature.append(room.shelter)
			signature.append(room.hazard)
			_check(room.entrance.x > previous.x, "overlap between approaches", seed_value)
			_check(room.short_path[0] == room.entrance and room.safe_path[0] == room.entrance, "unmarked entrance", seed_value)
			_check(room.short_path[-1] == room.exit and room.safe_path[-1] == room.exit, "lanes do not join", seed_value)
			_check(_length(room.safe_path) > _length(room.short_path) + 60.0, "shelter route should take longer", seed_value)
			_check(room.shelter.distance_to(room.hazard) > 250, "exposed and sheltered choices overlap", seed_value)
			# Allow 23px for the difference between the two actor centre offsets
			# in addition to the 255px guard range, in any walking direction.
			for j: int in range(1, room.safe_path.size()):
				var closest := Geometry2D.get_closest_point_to_segment(room.guard_post, room.safe_path[j - 1], room.safe_path[j])
				_check(closest.distance_to(room.guard_post) > 278.0, "a posted guard can engage the marked lane", seed_value)
			if room.kind == &"quarry_yard":
				_check(_surface(generator, room.hazard) == BiomeData.Biome.SCREE, "quarry loading yard lacks exposed scree", seed_value)
			_check_path(generator, room.safe_path, seed_value)
			_check_path(generator, room.short_path, seed_value)
			for station: Vector2 in [room.supply, room.shelter, room.exit]:
				_check(_surface(generator, station) not in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN], "stranded interaction", seed_value)
			_check(_surface(generator, room.shelter) not in BiomeData.WET, "shelter stands in water", seed_value)
			if room.kind == &"reed_ford":
				_check(_surface(generator, room.hazard) == BiomeData.Biome.RIVER_FORD, "reed ford misses river", seed_value)
			for x: int in range(ceili(previous.x), floori(room.entrance.x), 55):
				var road := Vector2(x, ExpeditionRoute.center_y(x, seed_value))
				_check(_surface(generator, road) not in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN], "road connector blocked", seed_value)
			previous = room.exit
			directions[room.safe_side] = directions.get(room.safe_side, 0) + 1
		var kiln: EncounterRoom = generator.rooms.back()
		_check(kiln.kind == &"ruined_kiln" and ExpeditionRoute.region_at(kiln.exit, seed_value) == 4, "kiln must end the five-biome journey", seed_value)
		approaches[kiln.approach_name] = approaches.get(kiln.approach_name, 0) + 1
		layout_hashes[hash(signature)] = true
		if index % 20 == 0:
			var replay := ChunkGenerator.original_survey(WorldSeed.new(seed_value))
			for i: int in generator.rooms.size():
				_check(replay.rooms[i].safe_path == generator.rooms[i].safe_path and replay.rooms[i].short_path == generator.rooms[i].short_path, "same seed changes geometry", seed_value)
	_check(approaches.size() == 3 and directions.size() == 2 and layout_hashes.size() == 200, "seeds must vary landmark, siding and site", 0)
	print("Room geography: 200 seeds, ", room_count, " sites, ", layout_hashes.size(), " layouts, kiln sites ", approaches, ", ", failures, " failures")
	quit(1 if failures else 0)


func _check_path(generator: ChunkGenerator, path: PackedVector2Array, seed_value: int) -> void:
	for i: int in range(1, path.size()):
		var delta := path[i] - path[i - 1]
		var stride := maxi(1, ceili(delta.length() / 26.0))
		var margin := delta.orthogonal().normalized() * 17.0
		for step: int in range(stride + 1):
			var point := path[i - 1] + delta * (float(step) / stride)
			for offset: Vector2 in [Vector2.ZERO, margin, -margin]:
				if _surface(generator, point + offset) in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN]:
					_check(false, "blocked lane at %s" % (point + offset), seed_value)
					return


func _length(line: PackedVector2Array) -> float:
	var total := 0.0
	for i: int in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
	return total


func _surface(generator: ChunkGenerator, at: Vector2) -> BiomeData.Biome:
	return generator.sample_biome(Vector2i((at / ExpeditionRoute.TILE_SIZE).floor()))


func _check(ok: bool, message: String, seed_value: int) -> void:
	if not ok:
		failures += 1
		if failures <= 12:
			push_error("%s, seed %d" % [message, seed_value])
