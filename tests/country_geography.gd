extends SceneTree

## godot --headless --path . --script res://tests/country_geography.gd
var failures := 0
var sampled_passes := 0
var worst_setup_usec := 0


func _initialize() -> void:
	_check_east_ford()
	_check_gravel_shelf()
	var climates: Dictionary[int, bool] = {}
	var blocked_banks := 0
	var lake_chains := 0
	var patterns: Dictionary[int, bool] = {}
	for run: int in 24:
		var master := (run - 11) * 51749
		var address := Vector2i(run % 7 - 3, 5 - run % 12) if run % 4 != 0 else Vector2i.ZERO
		if run % 4 == 3:
			address *= 47
		var page := WorldSeed.new(CountryGeography.page_seed(master, address))
		var before := Time.get_ticks_usec()
		var terrain := ChunkGenerator.country_survey(page, master, address)
		worst_setup_usec = maxi(worst_setup_usec, Time.get_ticks_usec() - before)
		var atlas := terrain.atlas
		var first := atlas.sites[0]
		_check(atlas.sites.size() == 17, "site count", master)
		var names: Dictionary[String, bool] = {}
		for site: SurveySite in atlas.sites:
			names[site.title] = true
		_check(names.size() == atlas.sites.size(), "duplicate names on the local chart", master)
		if address == Vector2i.ZERO:
			_check(first.region == 0 and first.position == ExpeditionRoute.SPAWN, "home camp", master)
		else:
			_check(first.position != ExpeditionRoute.SPAWN and first.title != "Mara's Camp", "frontier station", master)
		var reachable: Dictionary[int, bool] = {0: true}
		var search := PackedInt32Array([0])
		var cursor := 0
		while cursor < search.size():
			var site := atlas.sites[search[cursor]]
			cursor += 1
			_check(terrain.region_at(site.position) == site.region, "local site weather", master)
			for other: int in site.neighbors:
				if not reachable.has(other):
					reachable[other] = true
					search.append(other)
				if site.id < other:
					_check_road(terrain, atlas.route_between(site.id, other), master)
		_check(reachable.size() == 17, "isolated settlement", master)
		var climate_line := PackedInt32Array()
		for i: int in range(-20, 21):
			var climate := terrain.region_at(ExpeditionRoute.SPAWN + Vector2(3072 * i, 0))
			climate_line.append(climate)
			climates[climate] = true
		patterns[hash(climate_line)] = true
		for dir: Vector2i in CountryGeography.DIRECTIONS:
			var other_cell := address + dir
			var neighbor_seed := CountryGeography.page_seed(master, other_cell)
			var next := ChunkGenerator.country_survey(WorldSeed.new(neighbor_seed), master, other_cell)
			var normal := Vector2(dir)
			var tangent := Vector2.DOWN if dir.x != 0 else Vector2.RIGHT
			var origin := ExpeditionRoute.SPAWN + normal * CountryGeography.HALF
			_check(terrain.country.port(dir, 0).distance_to(terrain.country.port(dir, 1)) > 2200.0, "pass alternatives too close", master)
			for alternate: int in 2:
				var port := CountryGeography.crossing(master, address, dir, alternate)
				var opposite := CountryGeography.crossing(master, other_cell, -dir, alternate)
				_check(CountryGeography.wrap_local(port, dir) == opposite, "mismatched neighboring port", master)
				_check(CountryGeography.from_local(port + normal * 2.0) == dir and CountryGeography.from_local(port - normal * 2.0) == Vector2i.ZERO, "edge shift", master)
				var road := atlas.port_route(dir, alternate)
				_check(road.size() >= 4 and road[0] == atlas.sites[atlas.port_origin(dir, alternate)].position and road[-1] == port, "disconnected passage", master)
				_check(road[0].distance_to(road[-1]) >= 1050.0, "pass attached too close to settlement", master)
				_check_road(terrain, road, master)
				var return_road := next.atlas.port_route(-dir, alternate)
				_check(return_road[-1] == opposite, "no onward trail", master)
				_check_road(next, return_road, master)
				for d: int in range(-1280, 1281, 64):
					var pos := port + normal * d
					var here_tile := Vector2i((pos / ExpeditionRoute.TILE_SIZE).floor())
					var there_tile := here_tile - dir * ChunkGenerator.PAGE_TILES
					_check(terrain.sample_biome(here_tile) == next.sample_biome(there_tile), "preview changed terrain", master)
					_check(terrain.habitat_at(here_tile) == next.habitat_at(there_tile), "preview changed vegetation", master)
					_check(terrain.region_at(pos) == next.region_at(CountryGeography.wrap_local(pos, dir)), "border changed climate", master)
					if absi(d) < 140:
						_check(terrain.sample_biome(here_tile) == BiomeData.Biome.RIVER_FORD, "shelf submerged", master)
				sampled_passes += 1
			if run % 8 == 0:
				_check_border_chunk(terrain, next, origin, dir, master)
			var walls := 0
			var dry := 0
			for along: int in range(-7400, 7401, 160):
				var wall := false
				for across: int in range(-768, 769, 96):
					var pos := origin + tangent * along + normal * across
					if terrain.country.border_surface(pos) == BiomeData.Biome.WATER:
						wall = true
						break
				if wall:
					walls += 1
				elif abs(along) < 1450:
					dry += 1
			_check(walls > 54, "watershed has no meaningful stretches that stop movement", master)
			blocked_banks += walls
			if dry > 4:
				lake_chains += 1
	_check(climates.size() == 5 and patterns.size() == 24, "climate diversity", 0)
	_check(lake_chains > 12 and lake_chains < 84, "inland saddles must vary", 0)
	print("Country geography: ", sampled_passes, " two-sided passes, ", blocked_banks,
		" blocked transects, ", lake_chains, " lake chains, five climates, largest sheet build ",
		worst_setup_usec / 1000.0, "ms, ", failures, " failures")
	quit(1 if failures else 0)


## At the east pass the gravel bar crosses the river on a slant. People who
## were standing at the edge of the old shelf must still have safe footing.
func _check_gravel_shelf() -> void:
	const SEED := 2026
	var geography := CountryGeography.new(SEED, Vector2i.ZERO)
	var crossing := geography.port(Vector2i.RIGHT, 1)
	var centers := PackedFloat32Array()
	for across: float in [-160.0, 160.0]:
		var gravel := PackedFloat32Array()
		for along: int in range(-320, 321, 8):
			var ground := geography.border_surface(crossing + Vector2(across, along))
			if ground == BiomeData.Biome.RIVER_FORD:
				gravel.append(along)
			if absf(along) <= CountryGeography.FORD_WIDTH:
				_check(ground != BiomeData.Biome.WATER, "charted shelf submerged", SEED)
		_check(not gravel.is_empty(), "missing gravel at the east crossing", SEED)
		if not gravel.is_empty():
			centers.append((gravel[0] + gravel[-1]) * 0.5)
	if centers.size() == 2:
		_check(absf(centers[0] - centers[1]) > ExpeditionRoute.TILE_SIZE * 0.5, "gravel bar runs square across the channel", SEED)


## A three-hour run reached this bank off the marked line. A walker can take
## the signed ford from the settlement or backtrack along the bank to rejoin it.
func _check_east_ford() -> void:
	const SEED := 2026
	const CELL := Vector2i(79, -66)
	var page := WorldSeed.new(CountryGeography.page_seed(SEED, CELL))
	var terrain := ChunkGenerator.country_survey(page, SEED, CELL)
	var road := terrain.atlas.port_route(Vector2i.RIGHT, 1)
	var approaches: Array[PackedVector2Array] = [
		PackedVector2Array([road[0]]),
		PackedVector2Array([Vector2(6655.824, 124.637), Vector2(6470, 124.637), Vector2(6470, 225)]),
	]
	for approach: PackedVector2Array in approaches:
		var walker := preload("res://scripts/player_terrain.gd").new()
		walker.bind(func(pos: Vector2) -> BiomeData.Biome:
			return terrain.sample_biome(Vector2i((pos / ExpeditionRoute.TILE_SIZE).floor())))
		var feet := walker.settle(approach[0])
		var bends := approach.slice(1) + road.slice(1)
		for bend: Vector2 in bends:
			var max_steps := 2 * ceili(feet.distance_to(bend)) + 15
			for tick: int in max_steps:
				if feet.distance_to(bend) <= 3.0:
					break
				var pace := ExpeditionPlayer.WADE_SPEED if walker.is_wading() else ExpeditionPlayer.SPEED
				var motion := feet.direction_to(bend) * pace
				if walker.is_wading():
					motion += terrain.river_current(feet) * ExpeditionPlayer.CURRENT_SPEED
				feet += walker.permitted_motion(feet, motion / 60.0)
				feet = walker.settle(feet)
			if feet.distance_to(bend) > 3.0:
				_check(false, "lost east-ford passage from %s at %s toward %s" % [approach[0], feet, bend], SEED)
				break


func _check_border_chunk(here: ChunkGenerator, there: ChunkGenerator, at: Vector2, dir: Vector2i, seed_value: int) -> void:
	var tile := Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())
	var home_chunk := ChunkGenerator.tile_to_chunk(tile, here.chunk_size)
	var away_chunk := ChunkGenerator.tile_to_chunk(tile - dir * ChunkGenerator.PAGE_TILES, there.chunk_size)
	var a := ExpeditionScenery.new()
	var b := ExpeditionScenery.new()
	a.setup(home_chunk, here, here.generate_chunk(home_chunk))
	b.setup(away_chunk, there, there.generate_chunk(away_chunk))
	_check(a._sources == b._sources and a._destinations == b._destinations, "border scenery changed on arrival", seed_value)
	_check(a._route_regions == b._route_regions and a._route_indices == b._route_indices, "border tracks changed on arrival", seed_value)
	a.free()
	b.free()


func _check_road(terrain: ChunkGenerator, road: PackedVector2Array, seed_value: int) -> void:
	for i: int in range(1, road.size()):
		var start := road[i - 1]
		var leg := road[i] - start
		var steps := maxi(1, ceili(leg.length() / 44.0))
		var side := leg.orthogonal().normalized() * 22.0
		for j: int in range(steps + 1):
			for margin: Vector2 in [Vector2.ZERO, side, -side]:
				var pos := start + leg * (float(j) / steps) + margin
				var surface := terrain.sample_biome(Vector2i((pos / ExpeditionRoute.TILE_SIZE).floor()))
				if surface != BiomeData.Biome.RIVER_FORD and surface not in BiomeData.TRAILS:
					_check(false, "closed road at %s on sheet %s, surface %d" % [pos, terrain.country.cell, surface], seed_value)
					return


func _check(condition: bool, message: String, seed_value: int) -> void:
	if not condition:
		failures += 1
		if failures < 10:
			push_error("%s, seed %d" % [message, seed_value])
