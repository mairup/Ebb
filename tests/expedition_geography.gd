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
		var generator := ChunkGenerator.new(world)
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
		for x: int in range(158, 11679, 23):
			var at := Vector2(x, ExpeditionRoute.center_y(x, world.master_seed))
			var tile := Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())
			if generator.sample_biome(tile) not in BiomeData.TRAILS:
				_fail("break in dry route", index, x)
				break
		var coord := Vector2i(index - 7, index % 4 - 2)
		var map := generator.generate_chunk(coord)
		generator.generate_chunk(coord + Vector2i.LEFT)
		if map != ChunkGenerator.new(world).generate_chunk(coord):
			_fail("seed replay changed a chunk", index, 0)
	if routes.size() < 24:
		_fail("seeds produced too few distinct trail bends", 0, routes.size())
	print("Geography: 32 seeds, five landmarks and landforms per seed, ", routes.size(), " distinct bends, ", failures, " failures")
	quit(1 if failures else 0)


func _fail(reason: String, sample: int, location: int) -> void:
	failures += 1
	push_error("%s (sample %d, location %d)" % [reason, sample, location])
