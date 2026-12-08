extends SceneTree

## godot --headless --path . --script res://tests/expedition_geography.gd
## Check that seeds change the journey while keeping all five landmarks connected.
const EXPECTED := [
	BiomeData.Biome.GROVE, BiomeData.Biome.REEDBANK, BiomeData.Biome.CREVASSE,
	BiomeData.Biome.SHALE, BiomeData.Biome.MOLTEN,
]
var failures: int = 0


func _initialize() -> void:
	var routes: Dictionary[int, bool] = {}
	for index: int in 32:
		var world := WorldSeed.new(index * 521063)
		var generator := ChunkGenerator.original_survey(world)
		routes[roundi(ExpeditionRoute.center_y(1400, world.master_seed))] = true
		for stage: int in 5:
			var station := ExpeditionRoute.point(stage, world.master_seed)
			if ExpeditionRoute.region_at(station, world.master_seed) != stage:
				_fail("landmark in wrong region", index, stage)
			var nearby: Dictionary[int, bool] = {}
			for dx: int in range(-768, 769, 64):
				var x: float = station.x + dx
				var y := ExpeditionRoute.center_y(x, world.master_seed)
				for dy: int in range(-448, 449, 64):
					var tile := Vector2i((Vector2(x, y + dy) / ExpeditionRoute.TILE_SIZE).floor())
					nearby[generator.sample_biome(tile)] = true
			if not nearby.has(EXPECTED[stage]):
				_fail("missing regional landform beside the route", index, stage)
		var kiln: EncounterRoom = generator.rooms.back()
		for x: int in range(int(ExpeditionRoute.SPAWN.x), ceili(kiln.exit.x), 23):
			var at := Vector2(x, ExpeditionRoute.center_y(x, world.master_seed))
			var tile := Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())
			var surface := generator.sample_biome(tile)
			if surface not in BiomeData.TRAILS and surface not in [BiomeData.Biome.RIVER_FORD, BiomeData.Biome.SCREE]:
				_fail("break in walkable route", index, x)
				break
		for sector: int in 4:
			_check_river(generator, sector, index)
		_check_hinterland(world.master_seed, index)
		var coord := Vector2i(index - 7, index % 4 - 2)
		var map := generator.generate_chunk(coord)
		generator.generate_chunk(coord + Vector2i.LEFT)
		if map != ChunkGenerator.original_survey(world).generate_chunk(coord):
			_fail("seed replay changed a chunk", index, 0)
	if routes.size() < 24:
		_fail("seeds produced too few distinct trail bends", 0, routes.size())
	print("Geography: 32 seeds, 128 connected river crossings, upland and wetland pockets, ", routes.size(), " distinct bends, ", failures, " failures")
	quit(1 if failures else 0)


func _fail(reason: String, sample: int, location: int) -> void:
	failures += 1
	push_error("%s (sample %d, location %d)" % [reason, sample, location])


func _check_river(generator: ChunkGenerator, sector: int, sample: int) -> void:
	var center := generator.river_crossing(sector)
	for dy: int in [-94, -48, 0, 48, 94]:
		var tile := Vector2i(((center + Vector2(0, dy)) / ExpeditionRoute.TILE_SIZE).floor())
		if generator.sample_biome(tile) != BiomeData.Biome.RIVER_FORD:
			_fail("ford is narrower than its usable approach", sample, sector)
	for dy: int in [-580, 565]:
		var y := center.y + dy
		var x := generator.river_center_x(y, sector)
		var found: Dictionary[int, bool] = {}
		for dx: int in range(-340, 341, 24):
			var tile := Vector2i((Vector2(x + dx, y) / ExpeditionRoute.TILE_SIZE).floor())
			found[generator.sample_biome(tile)] = true
		for needed: BiomeData.Biome in [BiomeData.Biome.RIVER_BANK, BiomeData.Biome.SHALLOW_WATER, BiomeData.Biome.WATER]:
			if not found.has(needed):
				_fail("cross section missing bank, shallows or deep channel", sample, sector)
		var current := generator.river_current(Vector2(x, y))
		if current.y < 0.6 or not is_equal_approx(current.length(), 1.0):
			_fail("invalid downstream current", sample, sector)


func _check_hinterland(seed_value: int, sample: int) -> void:
	for stage: int in [0, 3]:
		var station := ExpeditionRoute.point(stage, seed_value)
		var regions: Dictionary[int, bool] = {}
		for dx: int in range(-970, 971, 220):
			for dy: int in range(950, 2401, 150):
				regions[ExpeditionRoute.region_at(station + Vector2(dx, dy), seed_value)] = true
				regions[ExpeditionRoute.region_at(station + Vector2(dx, -dy), seed_value)] = true
		if not regions.has(stage) or not regions.has(stage + 1):
			_fail("hinterland missing embedded wetland or volcanic region", sample, stage)
