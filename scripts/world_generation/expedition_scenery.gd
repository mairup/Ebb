class_name ExpeditionScenery
extends Node2D

## Cached chunk dressing. Ground traces follow the world-space road and fold
## across chunk edges. Large ruins reserve a footprint among the seeded stands.
const SHEET: Texture2D = preload("res://assets/expedition_scenery.png")
const RELIEFS := preload("res://assets/backcountry_props.png")
const SHADOW := preload("res://assets/scenery_shadow.tres")
const RELIEF_CELL := Vector2(176, 176)
# Tall, middle and ground-level pieces each get a different footprint.
const RELIEF_COLUMN := [0, 1, 2, 1, 3, 3]
const RELIEF_SIZE := [62.0, 58.0, 58.0, 48.0, 40.0, 30.0]
const FLECKS: Texture2D = preload("res://assets/ground_flecks.png")
const RUINS: Texture2D = preload("res://assets/trail_ruins.png")
const FRAME := Vector2(48, 64)
const FEET := Vector2(24, 58)
const RUIN_FRAME := Vector2(192, 144)
# The kiln itself belongs to the selected encounter site.
const STATION_OFFSETS := [-285.0, -265.0, -650.0, -260.0]

var _sources: Array[Rect2] = []
var _textures: Array[Texture2D] = []
var _mirrored := PackedByteArray()
var _destinations: Array[Rect2] = []
var _sites: Dictionary[int, Vector2] = {}
var _route_marks: Array[Transform2D] = []
var _route_regions := PackedInt32Array()
var _route_indices := PackedInt32Array()
var _survey_posts: Array[Transform2D] = []
var _chunk_edge: float


func setup(coord: Vector2i, generator: ChunkGenerator, cells: Dictionary[Vector2i, BiomeData.Biome]) -> void:
	var size: int = generator.chunk_size
	var tile_size: int = ExpeditionRoute.TILE_SIZE
	var origin: Vector2i = coord * size
	var seed_value: int = generator.world_seed.master_seed
	var rng: RandomNumberGenerator = generator.world_seed.make_chunk_rng("scenery", coord)
	if generator.country != null:
		var country_origin := origin + generator.country.cell * ChunkGenerator.PAGE_TILES
		rng = WorldSeed.new(generator.country.root_seed).make_chunk_rng("scenery", country_origin)
	_chunk_edge = size * tile_size
	position = Vector2(origin * tile_size)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var chunk_bounds := Rect2(position, Vector2.ONE * _chunk_edge)
	if generator.atlas != null:
		_place_district_traces(chunk_bounds, generator)
	else:
		_place_road_traces(chunk_bounds, generator)
	var footprints: Array[Rect2] = []
	for stage: int in (STATION_OFFSETS.size() if generator.atlas == null else 0):
		var station_x: float = ExpeditionRoute.point(stage, seed_value).x + STATION_OFFSETS[stage]
		var at := Vector2(station_x, ExpeditionRoute.center_y(station_x, seed_value) - 117.0)
		var footprint := Rect2(at - Vector2(210, 230), Vector2(420, 265))
		if footprint.intersects(chunk_bounds):
			footprints.append(footprint)
		if chunk_bounds.has_point(at):
			_sites[stage] = at - position
	for y: int in size:
		for x: int in size:
			var local := Vector2(x + rng.randf(), y + rng.randf()) * tile_size
			var at: Vector2 = position + local
			var obscures_ruin := false
			for footprint: Rect2 in footprints:
				if footprint.has_point(at):
					obscures_ruin = true
					break
			if obscures_ruin:
				continue
			var tile := origin + Vector2i(x, y)
			var region := generator.region_at(at)
			var surface: BiomeData.Biome = cells[tile]
			var density: float = rng.randf()
			var variant: int
			var scale_factor: float
			if surface in BiomeData.WET or surface == BiomeData.Biome.MOLTEN:
				if density > 0.12 or surface == BiomeData.Biome.RIVER_FORD:
					continue
				region = 6 if surface == BiomeData.Biome.MOLTEN else 5
				variant = rng.randi_range(0 if region == 5 else 2, 5)
				scale_factor = rng.randf_range(1.0, 1.7)
			elif surface == BiomeData.Biome.CREVASSE:
				continue
			elif surface == BiomeData.Biome.RIVER_BANK:
				if density > 0.18:
					continue
				region = 3
				variant = rng.randi_range(3, 5)
				scale_factor = rng.randf_range(0.9, 1.4)
			elif surface in BiomeData.TRAILS or (generator.atlas == null and absf(at.y - ExpeditionRoute.center_y(at.x, seed_value)) < 152.0):
				if density > 0.06:
					continue
				variant = 5
				scale_factor = rng.randf_range(0.65, 1.0)
			else:
				var thicket := smoothstep(-0.25, 0.35, -generator.habitat_at(tile))
				if density < lerpf(0.008, 0.12, thicket):
					variant = rng.randi_range(0, 1)
					scale_factor = rng.randf_range(1.9, 3.35)
				elif density < lerpf(0.055, 0.27, thicket):
					variant = rng.randi_range(2, 3)
					scale_factor = rng.randf_range(1.25, 2.0)
				elif density < lerpf(0.16, 0.47, thicket):
					variant = rng.randi_range(4, 5)
					scale_factor = rng.randf_range(1.0, 1.65)
				else:
					continue
				# A tall crown on the south bank can cover an entire shallow cell.
				# Keep the edge readable from above, even where a tile corner rounds off.
				if variant <= 1:
					var canopy_tile := Vector2i(((at - Vector2(0, 40 * scale_factor)) / tile_size).floor())
					var under_canopy: int = cells.get(canopy_tile, -1)
					if under_canopy == -1:
						under_canopy = generator.sample_biome(canopy_tile)
					if under_canopy in BiomeData.WET or under_canopy == BiomeData.Biome.RIVER_BANK:
						continue
			if region < 5:
				var extent := Vector2.ONE * float(RELIEF_SIZE[variant]) * scale_factor
				var familiar_form := int(RELIEF_COLUMN[variant]) + 4 * rng.randi_range(0, 1)
				_mirrored.append(rng.randi_range(0, 1))
				_textures.append(RELIEFS)
				_sources.append(Rect2(Vector2(familiar_form, region) * RELIEF_CELL, RELIEF_CELL))
				_destinations.append(Rect2((local - extent * Vector2(0.5, 0.965)).round(), extent.round()))
			else:
				_mirrored.append(0)
				_textures.append(SHEET)
				_sources.append(Rect2(Vector2(variant, region) * FRAME, FRAME))
				_destinations.append(Rect2((local - FEET * scale_factor).round(), (FRAME * scale_factor).round()))


## Survey ribbons stop at clearings, leaving room for each settlement's own silhouette.
func _place_district_traces(bounds: Rect2, generator: ChunkGenerator) -> void:
	var sheets := [Vector2i.ZERO]
	if generator.country != null:
		sheets.clear()
		var first := CountryGeography.from_local(bounds.position)
		var last := CountryGeography.from_local(bounds.end - Vector2.ONE * 0.01)
		for y: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				sheets.append(Vector2i(x, y))
	for shift: Vector2i in sheets:
		var atlas := generator.neighbor_for(shift).atlas
		var offset := Vector2(shift) * CountryGeography.SIDE
		_place_sheet_traces(bounds, generator, atlas, offset, atlas.links)
		_place_sheet_traces(bounds, generator, atlas, offset, atlas.port_paths)


func _place_sheet_traces(bounds: Rect2, generator: ChunkGenerator, atlas: SurveyAtlas, offset: Vector2, paths: Array[PackedVector2Array]) -> void:
	for route: PackedVector2Array in paths:
		for i: int in range(1, route.size()):
			var start := route[i - 1] + offset
			var end := route[i] + offset
			if not Rect2(start, Vector2.ZERO).expand(end).grow(80).intersects(bounds):
				continue
			var leg := end - start
			var count := maxi(1, ceili(leg.length() / 42.0))
			for j: int in count:
				var at := start + leg * ((j + 0.5) / count)
				var tile := Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())
				if not bounds.has_point(at) or atlas.is_clearing(Vector2i(((at - offset) / ExpeditionRoute.TILE_SIZE).floor())):
					continue
				var region := generator.region_at(at)
				var ford := generator.sample_biome(tile) == BiomeData.Biome.RIVER_FORD
				var index := j + i * 7
				if ford or index % 3 == 0:
					_route_marks.append(Transform2D(leg.angle(), at - position))
					_route_regions.append(5 if ford else region)
					_route_indices.append(index)
				if j == count / 2 and not ford:
					_survey_posts.append(Transform2D(leg.angle(), at - position + leg.normalized().orthogonal() * 63.0))


func _place_road_traces(bounds: Rect2, generator: ChunkGenerator) -> void:
	# A globally numbered sleeper belongs to exactly one chunk on both axes.
	const GAP: float = 24.0
	var seed_value := generator.world_seed.master_seed
	for index: int in range(ceili(bounds.position.x / GAP), ceili(bounds.end.x / GAP)):
		var x := index * GAP
		var at := Vector2(x, ExpeditionRoute.center_y(x, seed_value))
		if not bounds.has_point(at):
			continue
		var region := ExpeditionRoute.region_at(at, seed_value)
		var is_ford := generator.sample_biome(Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())) == BiomeData.Biome.RIVER_FORD
		var from_station: float = x - ExpeditionRoute.point(region, seed_value).x
		var t: float = float(hash(index ^ seed_value) % 1000) / 1000.0
		if not is_ford:
			if region == 1 and absf(from_station) > 370.0:
				continue
			if region == 3 and absf(from_station + 180.0) > 620.0:
				continue
			if region in [0, 2, 4] and t < (0.50 if region == 0 else 0.80):
				continue
		var tangent := Vector2(24.0, ExpeditionRoute.center_y(x + GAP, seed_value) - at.y)
		_route_marks.append(Transform2D(tangent.angle(), at - position))
		_route_regions.append(5 if is_ford else region)
		_route_indices.append(index)


func _draw() -> void:
	draw_texture_rect(FLECKS, Rect2(Vector2.ZERO, Vector2.ONE * _chunk_edge), true, Color(1.0, 1.0, 1.0, 0.23))
	for i: int in _route_marks.size():
		var trace := _route_marks[i]
		var index: int = _route_indices[i]
		draw_set_transform(trace.origin, trace.get_rotation())
		match _route_regions[i]:
			0:
				var offset: float = 20.0 if posmod(index, 3) == 0 else -23.0
				draw_line(Vector2(-9, offset), Vector2(5, offset + 1), Color("#5c594b88"), 2.0)
			1:
				var shift: int = posmod(index * 17, 7) - 3
				draw_rect(Rect2(-13, -47, 26, 95), Color("#343d38"))
				draw_rect(Rect2(-12, -43 + shift, 22, 86), Color("#766b55") if posmod(index, 3) else Color("#86775c"))
				draw_line(Vector2(-10, -38 + shift), Vector2(-10, 38 + shift), Color("#a18c6b"), 2.0)
				for side: int in [-1, 1]:
					draw_rect(Rect2(-3, side * 33, 3, 3), Color("#434741"))
					if posmod(index, 4) == 0:
						draw_rect(Rect2(-3, side * 49 - 7, 7, 15), Color("#504b3f"))
						draw_rect(Rect2(-3, side * 49 - 7, 7, 3), Color("#9b8967"))
			2:
				var y := 27.0 if posmod(index, 2) else -21.0
				draw_line(Vector2(-7, y), Vector2(4, y - 2), Color("#829b9b"), 2.0)
				draw_line(Vector2(4, y), Vector2(8, y + 5), Color("#a1b4ad"), 2.0)
			3:
				draw_rect(Rect2(-4, -25, 8, 50), Color("#615447"))
				for side: int in [-1, 1]:
					draw_line(Vector2(-13, side * 16), Vector2(13, side * 16), Color("#505552"), 4.0)
					draw_line(Vector2(-13, side * 16 - 1), Vector2(13, side * 16 - 1), Color("#a39b85"), 1.5)
			4:
				draw_line(Vector2(-11, -7), Vector2(6, -15), Color("#604e4a"), 3.0)
			5:
				var y := 16.0 if posmod(index, 2) else -10.0
				var length: float = 15.0 + posmod(index * 3, 10)
				var foot := trace.origin + trace.y * y
				var width := length * 2.38
				var stone := Vector2(1 if index % 3 == 0 else 2 if index % 3 == 1 else 3, 3)
				draw_set_transform(Vector2.ZERO)
				draw_texture_rect(SHADOW, Rect2(foot - Vector2(width * 0.44, 5), Vector2(width, 10)), false)
				draw_texture_rect_region(RELIEFS, Rect2(foot - Vector2(width * 0.5, width * 0.46), Vector2(width, width * 0.49)),
					Rect2(stone * RELIEF_CELL, RELIEF_CELL), Color(1.22, 1.22, 1.10))
	draw_set_transform(Vector2.ZERO)
	for post: Transform2D in _survey_posts:
		var foot := post.origin
		var tip := foot + Vector2(1, -33)
		draw_line(foot, foot + Vector2(11, 3), Color("#26322e68"), 4)
		draw_line(foot, tip, Color("#514b40"), 4)
		draw_line(tip, tip + post.x * 11 + Vector2(1, 3), Color("#d89963"), 5)
	for i: int in _sources.size():
		var rect := _destinations[i]
		if _textures[i] == RELIEFS and rect.size.x >= 40.0:
			var size_px := Vector2(rect.size.x * 0.93, rect.size.y * 0.23)
			var footing := rect.position + rect.size * Vector2(0.55, 0.92)
			draw_texture_rect(SHADOW, Rect2(footing - size_px * 0.5, size_px), false)
		if _mirrored[i]:
			draw_set_transform(Vector2(rect.position.x + rect.end.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect_region(_textures[i], rect, _sources[i], Color("#eeede1"))
		if _mirrored[i]:
			draw_set_transform(Vector2.ZERO)
	for stage: int in _sites:
		var at: Vector2 = _sites[stage]
		var rect := Rect2(at - Vector2(96, 123) * 2.2, RUIN_FRAME * 2.2)
		draw_texture_rect_region(RUINS, rect, Rect2(Vector2(stage * RUIN_FRAME.x, 0), RUIN_FRAME))
