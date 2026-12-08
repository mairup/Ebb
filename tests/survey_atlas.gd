extends SceneTree

## godot --headless --path . --script res://tests/survey_atlas.gd
var failures: int = 0
var crossings: int = 0


func _initialize() -> void:
	var targets: Dictionary[int, int] = {}
	var sheets: Dictionary[int, bool] = {}
	var routes := 0
	for i: int in 128:
		var seed_value := (i - 67) * 51749
		var world := WorldSeed.new(seed_value)
		var terrain := ChunkGenerator.new(world)
		var atlas := terrain.atlas
		var replay := SurveyAtlas.new(world)
		_expect(atlas.sites.size() == 17 and atlas.sites[0].position == atlas.camp, "survey camp and outer sites", seed_value)
		var places := PackedVector2Array()
		var counts: Dictionary[StringName, int] = {}
		var near_kinds: Array[StringName] = []
		for site: SurveySite in atlas.sites:
			places.append(site.position)
			counts[site.kind] = counts.get(site.kind, 0) + 1
			_expect(atlas.bounds.has_point(site.position), "site outside the chart", seed_value)
			_expect(terrain.region_at(site.position) == site.region, "local weather contradicts the chart", seed_value)
			_expect(site.position == replay.sites[site.id].position, "replay changes site", seed_value)
			_expect(site.neighbors == replay.sites[site.id].neighbors, "replay changes links", seed_value)
			_expect(terrain.region_at(site.position) == replay.region_at(site.position), "replay changes district", seed_value)
			_check_clearance(terrain, site, seed_value)
			if atlas.sites[0].neighbors.has(site.id):
				near_kinds.append(site.kind)
			if site.kind == &"ruin":
				for other: SurveySite in atlas.sites:
					if other.id != 0 and other.id != site.id:
						_expect(_reachable(atlas, site.id, other.id), "isolated ruin when one site is bypassed", seed_value)
			for neighbor: int in site.neighbors:
				var path := atlas.route_between(site.id, neighbor)
				_expect(atlas.sites[neighbor].neighbors.has(site.id), "one-way survey trail", seed_value)
				_expect(path.size() >= 2 and path[0] == site.position and path[-1] == atlas.sites[neighbor].position, "trail orientation", seed_value)
				if neighbor > site.id:
					_check_lane(terrain, path, seed_value)
					routes += 1
		_expect(near_kinds.size() == 4 and near_kinds.has(&"refuge") and near_kinds.has(&"relay"), "camp needs four first leads with both support options", seed_value)
		_expect(counts.get(&"ruin", 0) == 4 and counts.get(&"relay", 0) == 2 and counts.get(&"refuge", 0) == 2, "wrong destination mix", seed_value)
		_expect(counts.get(&"village", 0) == 4 and counts.get(&"den", 0) == 4, "missing a settlement or den", seed_value)
		_expect(atlas.target.kind == &"ruin" and replay.target.id == atlas.target.id, "replay changes the search target", seed_value)
		sheets[hash(places)] = true
		targets[atlas.target.region] = targets.get(atlas.target.region, 0) + 1
		if i % 16 == 0:
			var tile := Vector2i((atlas.target.position / ExpeditionRoute.TILE_SIZE).floor())
			var coord := ChunkGenerator.tile_to_chunk(tile, terrain.chunk_size)
			var before := terrain.generate_chunk(coord)
			terrain.generate_chunk(coord - Vector2i(1, 1))
			_expect(before == terrain.generate_chunk(coord), "unloading and revisiting changes district terrain", seed_value)
	_expect(sheets.size() == 128 and targets.size() == 4, "sheets and target regions must vary", 0)
	_expect(crossings > 128, "trails must cross actual running water", 0)
	print("Open survey geography: 128 seeds, ", sheets.size(), " layouts, ", routes,
		" traversable two-way links, ", crossings, " sampled ford tiles, target counts ", targets, ", ", failures, " failures")
	quit(1 if failures else 0)


func _check_clearance(terrain: ChunkGenerator, site: SurveySite, seed_value: int) -> void:
	var extent := 340.0 if site.kind == &"ruin" else 245.0
	for i: int in 16:
		var offset := Vector2.RIGHT.rotated(TAU * i / 16.0) * extent
		var tile := Vector2i(((site.position + offset) / ExpeditionRoute.TILE_SIZE).floor())
		_expect(terrain.sample_biome(tile) in BiomeData.TRAILS, "ground under camp furniture is not dry", seed_value)


func _check_lane(terrain: ChunkGenerator, path: PackedVector2Array, seed_value: int) -> void:
	for i: int in range(1, path.size()):
		var leg := path[i] - path[i - 1]
		var steps := ceili(leg.length() / 40.0)
		var margin := leg.orthogonal().normalized() * 23.0
		for j: int in range(steps + 1):
			var at := path[i - 1] + leg * (float(j) / steps)
			for offset: Vector2 in [Vector2.ZERO, margin, -margin]:
				var tile := Vector2i(((at + offset) / ExpeditionRoute.TILE_SIZE).floor())
				var surface := terrain.sample_biome(tile)
				if surface == BiomeData.Biome.RIVER_FORD:
					crossings += 1
				elif surface not in BiomeData.TRAILS:
					_expect(false, "surveyed path cuts into rough or impassable terrain", seed_value)
					return


func _reachable(atlas: SurveyAtlas, target_id: int, bypass: int) -> bool:
	var queue := PackedInt32Array([0])
	var visited: Dictionary[int, bool] = {0: true}
	var cursor := 0
	while cursor < queue.size():
		var site := atlas.sites[queue[cursor]]
		cursor += 1
		if site.id == target_id:
			return true
		for neighbor: int in site.neighbors:
			if neighbor != bypass and not visited.has(neighbor):
				queue.append(neighbor)
				visited[neighbor] = true
	return false


func _expect(condition: bool, words: String, seed_value: int) -> void:
	if not condition:
		failures += 1
		if failures < 12:
			push_error("%s, seed %d" % [words, seed_value])
