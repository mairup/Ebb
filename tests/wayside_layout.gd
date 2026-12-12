extends SceneTree

## Exercise both camp and frontier placement independently of the scene tree.
func _initialize() -> void:
	var failures := 0
	var digest := 0
	var minimum := 10000
	var maximum := 0
	var closest_max := 0.0
	for number: int in 200:
		for cell: Vector2i in [Vector2i.ZERO, Vector2i(5, -9)]:
			var page := WorldSeed.new(CountryGeography.page_seed(number, cell))
			var generator := ChunkGenerator.country_survey(page, number, cell)
			var trail := TrailCompany.new()
			trail.setup(generator, {})
			minimum = mini(minimum, trail.stops.size())
			maximum = maxi(maximum, trail.stops.size())
			var near := INF
			for stop: TrailCompany.Stop in trail.stops:
				var tile := Vector2i((stop.position / SurveyAtlas.TILE).floor())
				if generator.sample_biome(tile) in BiomeData.WET:
					failures += 1
				if stop.kind < TrailCompany.Kind.HIVE:
					near = minf(near, stop.position.distance_to(generator.atlas.camp))
					if stop.target < 0 or generator.atlas.sites[stop.target].kind != TrailCompany.TARGETS[stop.kind]:
						failures += 1
				digest = hash([digest, stop.position, stop.kind, stop.target])
			if cell == Vector2i.ZERO:
				closest_max = maxf(closest_max, near)
			if trail.camps.size() != TrailCompany.CREW.size() or (cell == Vector2i.ZERO and near > 1100.0):
				print("Placement failed ", number, " ", cell, " ", trail.camps.size(), " nearest ", near)
				failures += 1
	print("400 districts | stops ", minimum, "–", maximum, " | longest first home encounter ", closest_max, " | digest ", digest, " | failures ", failures)
	quit(1 if failures else 0)
