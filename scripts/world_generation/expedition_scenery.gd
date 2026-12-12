class_name ExpeditionScenery
extends Node2D

## Cached chunk dressing. Ground traces follow the world-space road and fold
## across chunk edges. Large ruins reserve a footprint among the seeded stands.
const SHEET: Texture2D = preload("res://assets/expedition_scenery.png")
const RELIEFS := preload("res://assets/backcountry_props.png")
const SLEEPERS := preload("res://assets/trail_sleepers.png")
const BOTANY := preload("res://assets/trail_botany.png")
const PLANT_CELL := Vector2(256, 256)
const ROOT := Vector2(0.5, 0.965)
enum Plant {
	OAK, BIRCH, WILLOW, ALDER, FERN, DAISY, LUPINE, OATS,
	ROSE, CATTAIL, WINTERBERRY, JUNIPER, RYE, HEATHER, SNAG, THORN,
}
# Repeated entries weight the most common ground cover in each climate.
const UNDERSTORY := [
	[Plant.FERN, Plant.FERN, Plant.DAISY, Plant.LUPINE, Plant.OATS, Plant.ROSE],
	[Plant.FERN, Plant.CATTAIL, Plant.CATTAIL, Plant.LUPINE, Plant.ROSE],
	[Plant.JUNIPER, Plant.JUNIPER, Plant.WINTERBERRY],
	[Plant.RYE, Plant.HEATHER, Plant.RYE, Plant.THORN],
	[Plant.THORN, Plant.THORN, Plant.RYE],
]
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
var _stand: Node2D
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
	var seed_source := generator.world_seed
	var seed_coord := coord
	if generator.country != null:
		seed_coord = origin + generator.country.cell * ChunkGenerator.PAGE_TILES
		seed_source = WorldSeed.new(generator.country.root_seed)
	var rng := seed_source.make_chunk_rng("scenery", seed_coord)
	var flora := seed_source.make_chunk_rng("understory", seed_coord)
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
				if region <= 1 and flora.randf() < 0.38:
					_plant(flora, Plant.CATTAIL if region == 1 else Plant.OATS, local, flora.randf_range(42.0, 72.0))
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
				_understory(flora, region, Vector2(x, y) * tile_size, thicket)
				if density < lerpf(0.023, 0.155, thicket):
					# Favor groups of trees over scattered boulders on fertile ground.
					variant = 0 if region < 3 and density < 0.10 else rng.randi_range(0, 1)
					scale_factor = rng.randf_range(2.6, 4.43) if variant == 0 and region < 3 else rng.randf_range(1.9, 3.35)
				elif density < lerpf(0.072, 0.24, thicket):
					variant = rng.randi_range(2, 3)
					scale_factor = rng.randf_range(1.25, 2.0)
				elif density < lerpf(0.16, 0.38, thicket):
					variant = rng.randi_range(4, 5)
					scale_factor = rng.randf_range(1.0, 1.65)
				else:
					continue
				if variant <= 1:
					var height := float(RELIEF_SIZE[variant]) * scale_factor
					if not _clear_crown(at, height, generator, cells):
						continue
					if variant == 0 and region < 2 and flora.randf() < 0.78:
						var tree := Plant.WILLOW
						if region == 0:
							tree = [Plant.OAK, Plant.ALDER, Plant.OAK, Plant.BIRCH][flora.randi_range(0, 3)]
						_plant(flora, tree, local, height)
						continue
					if variant == 0 and region == 4 and flora.randf() < 0.42:
						_plant(flora, Plant.SNAG, local, height)
						continue
			if region < 5:
				var extent := Vector2.ONE * float(RELIEF_SIZE[variant]) * scale_factor
				var familiar_form := int(RELIEF_COLUMN[variant]) + 4 * rng.randi_range(0, 1)
				_mirrored.append(rng.randi_range(0, 1))
				_textures.append(RELIEFS)
				_sources.append(Rect2(Vector2(familiar_form, region) * RELIEF_CELL, RELIEF_CELL))
				_destinations.append(Rect2((local - extent * ROOT).round(), extent.round()))
			else:
				_mirrored.append(0)
				_textures.append(SHEET)
				_sources.append(Rect2(Vector2(variant, region) * FRAME, FRAME))
				_destinations.append(Rect2((local - FEET * scale_factor).round(), (FRAME * scale_factor).round()))
	# Cache the two draw lists once. The wind moves the crowns on the GPU.
	_stand = Node2D.new()
	var leaves := ShaderMaterial.new()
	leaves.shader = preload("res://assets/woodland.gdshader")
	leaves.set_shader_parameter("field_brush", DualGridManager.FIELD_BRUSH)
	_stand.material = leaves
	_stand.z_index = 1
	_stand.draw.connect(_draw_stand)
	add_child(_stand)


func _clear_crown(at: Vector2, height: float, generator: ChunkGenerator, cells: Dictionary[Vector2i, BiomeData.Biome]) -> bool:
	# Keep the middle of the crown away from trails. Inspect both flanks
	# for crossings and hot seams, even in the neighbouring streamed chunk.
	var top := at - Vector2(0, height * 0.95)
	var first := Vector2i(((top - Vector2(height * 0.34, 0)) / ExpeditionRoute.TILE_SIZE).floor())
	var last := Vector2i(((at + Vector2(height * 0.34, 0)) / ExpeditionRoute.TILE_SIZE).floor())
	var trunk := floori(at.x / ExpeditionRoute.TILE_SIZE)
	for y: int in range(first.y, last.y + 1):
		for x: int in range(first.x, last.x + 1):
			var tile := Vector2i(x, y)
			var surface: int = cells.get(tile, -1)
			if surface == -1:
				surface = generator.sample_biome(tile)
			if surface in [BiomeData.Biome.RIVER_FORD, BiomeData.Biome.SHALLOW_WATER, BiomeData.Biome.MOLTEN]:
				return false
			if x == trunk and (surface in BiomeData.TRAILS or surface in [BiomeData.Biome.RIVER_BANK, BiomeData.Biome.WATER]):
				return false
	return true


func _understory(rng: RandomNumberGenerator, region: int, origin: Vector2, thicket: float) -> void:
	var chance: float = lerpf(0.24, 0.56, thicket) * [1.0, 1.18, 0.34, 0.47, 0.23][region]
	if rng.randf() > chance:
		return
	var plants: Array = UNDERSTORY[region]
	var kind: Plant = plants[rng.randi_range(0, plants.size() - 1)]
	# Small drifts of one species, inset from the tile rim to keep feet on land.
	var center := origin + Vector2(rng.randf_range(16, 48), rng.randf_range(16, 48))
	var width := rng.randf_range(56.0, 105.0)
	_plant(rng, kind, center, width)
	if rng.randf() < 0.48:
		var side := 1.0 if center.x < origin.x + 32 else -1.0
		_plant(rng, kind, center + Vector2(27 * side, 9), width * 0.65)


func _plant(rng: RandomNumberGenerator, kind: Plant, local: Vector2, width: float) -> void:
	var extent := Vector2(width, width * rng.randf_range(0.84, 1.02)).round()
	_mirrored.append(rng.randi_range(0, 1))
	_textures.append(BOTANY)
	_sources.append(Rect2(Vector2(kind % 4, floori(kind / 4.0)) * PLANT_CELL, PLANT_CELL))
	_destinations.append(Rect2((local - extent * ROOT).round(), extent))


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
				var shift := posmod(index * 17, 7) - 3
				var board := Rect2(-14, -53 + shift, 28, 106)
				var crop := Rect2(posmod(index, 4) * 64, 0, 64, 256)
				draw_texture_rect_region(SLEEPERS, Rect2(board.position + Vector2(4, 3), board.size), crop, Color("#162629aa"))
				draw_texture_rect_region(SLEEPERS, board, crop)
			2:
				var y := 27.0 if posmod(index, 2) else -21.0
				draw_line(Vector2(-7, y), Vector2(4, y - 2), Color("#829b9b"), 2.0)
				draw_line(Vector2(4, y), Vector2(8, y + 5), Color("#a1b4ad"), 2.0)
			3:
				# Broken shale flags, in the same stone as the surrounding outcrops.
				var slab := Vector2(3 if posmod(index, 2) else 6, 3)
				draw_texture_rect_region(RELIEFS, Rect2(-19, -36, 34, 72), Rect2(slab * RELIEF_CELL, RELIEF_CELL))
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
		draw_line(foot, foot + Vector2(15, 8), Color("#26322e88"), 5)
		draw_line(foot, tip, Color("#41372b"), 6)
		draw_line(foot + Vector2.LEFT, tip + Vector2.LEFT, Color("#a17b52"), 2)
		draw_line(tip + Vector2.DOWN * 5, tip + Vector2.DOWN * 10, Color("#ebc892"), 7)
		var flap := tip + Vector2(14, 3) + post.x * 4
		draw_line(tip, flap, Color("#e38746"), 7)
		draw_line(tip + Vector2.UP * 2, flap + Vector2.UP * 2, Color("#ffcf7e"), 2)
	# Pool the contact shadows below the silhouettes, including across chunk seams.
	for i: int in _sources.size():
		var rect := _destinations[i]
		if _textures[i] == SHEET:
			draw_texture_rect_region(SHEET, rect, _sources[i], Color("#eeede1"))
			continue
		if rect.size.x >= 40.0:
			var size_px := rect.size * Vector2(1.14, 0.36)
			var footing := rect.position + rect.size * Vector2(0.55, 0.92)
			draw_texture_rect(SHADOW, Rect2(footing - size_px * 0.5, size_px), false)
	for i: int in _sources.size():
		var rect := _destinations[i]
		if _textures[i] == SHEET or rect.size.x < 95:
			continue
		var foot := rect.position + rect.size * ROOT
		var across := Vector2.LEFT if _mirrored[i] else Vector2.RIGHT
		draw_set_transform_matrix(Transform2D(across, Vector2(-0.40, -0.24), foot - rect.size * Vector2(0.05, 0.06)))
		draw_texture_rect_region(_textures[i], Rect2(-rect.size * ROOT, rect.size), _sources[i], Color("#15263852"))
	draw_set_transform(Vector2.ZERO)
	for stage: int in _sites:
		var at: Vector2 = _sites[stage]
		var rect := Rect2(at - Vector2(96, 123) * 2.2, RUIN_FRAME * 2.2)
		draw_texture_rect_region(RUINS, rect, Rect2(Vector2(stage * RUIN_FRAME.x, 0), RUIN_FRAME))


func _draw_stand() -> void:
	for i: int in _sources.size():
		if _textures[i] == SHEET:
			continue
		var rect := _destinations[i]
		var foot := rect.position + rect.size * ROOT
		var scale_x := -1.0 if _mirrored[i] else 1.0
		var sway := 0.0
		if _textures[i] == BOTANY:
			sway = 0.42 if rect.size.x > 128 else 1.0
		elif _sources[i].position.y <= 2 * RELIEF_CELL.y and fmod(_sources[i].position.x, RELIEF_CELL.x * 4) == 0:
			sway = 0.31
		_stand.draw_set_transform(foot, 0, Vector2(scale_x, 1))
		_stand.draw_texture_rect_region(_textures[i], Rect2(-rect.size * ROOT, rect.size), _sources[i], Color(1, 1, 1, sway))
