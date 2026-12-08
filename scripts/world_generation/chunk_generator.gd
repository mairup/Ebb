class_name ChunkGenerator
extends RefCounted

## Generates deterministic chunk biome maps and noise-field samples from a [WorldSeed] and [WorldGenConfig].

## Default chunk edge length in tiles.
const DEFAULT_CHUNK_SIZE := 16

var world_seed: WorldSeed
var config: WorldGenConfig
var chunk_size: int
var fill_biome: BiomeData.Biome
var atlas: SurveyAtlas
var country: CountryGeography
var _neighbors: Dictionary[Vector2i, ChunkGenerator] = {}
const PAGE_TILES := CountryGeography.SIDE / ExpeditionRoute.TILE_SIZE
var rooms: Array[EncounterRoom] = []
var _room_terrain: Dictionary[Vector2i, BiomeData.Biome] = {}

var _fields: Dictionary[String, NoiseField] = {}
var _channel_order: Array[String] = []
var _elevation_field: NoiseField
var _humidity_field: NoiseField
var _temperature_field: NoiseField
var _evil_field: NoiseField
var _habitat := FastNoiseLite.new()
var _noise_origin := Vector2i.ZERO
var _geology_seed: int


func _init(
	p_world_seed: WorldSeed,
	p_chunk_size: int = DEFAULT_CHUNK_SIZE,
	p_fill_biome: BiomeData.Biome = BiomeData.Biome.GRASS,
	p_config: WorldGenConfig = null,
	open_districts: bool = true,
	country_seed: Variant = null,
	country_cell: Vector2i = Vector2i.ZERO
) -> void:
	if p_world_seed == null:
		push_error("ChunkGenerator requires a WorldSeed; using fallback seed 0.")
		world_seed = WorldSeed.new(0)
	else:
		world_seed = p_world_seed

	if p_chunk_size <= 0:
		push_error("ChunkGenerator: chunk_size must be > 0 (got %d); falling back to %d." % [p_chunk_size, DEFAULT_CHUNK_SIZE])
		chunk_size = DEFAULT_CHUNK_SIZE
	else:
		chunk_size = p_chunk_size

	fill_biome = p_fill_biome
	config = p_config if p_config != null else WorldGenConfig.create_default()

	var errors: Array[String] = config.validate()
	if not errors.is_empty():
		push_error("Invalid WorldGenConfig: %s" % "; ".join(errors))

	var terrain_seed := world_seed
	if open_districts and country_seed != null:
		country = CountryGeography.new(int(country_seed), country_cell)
		terrain_seed = WorldSeed.new(country.root_seed)
		_noise_origin = country_cell * PAGE_TILES
	_geology_seed = terrain_seed.master_seed
	for field_cfg: NoiseFieldConfig in config.fields:
		if field_cfg == null or _fields.has(field_cfg.channel):
			continue
		_fields[field_cfg.channel] = NoiseField.new(field_cfg, terrain_seed)
		_channel_order.append(field_cfg.channel)

	_elevation_field = _fields.get(WorldGenConfig.ELEVATION_CHANNEL, null)
	_humidity_field = _fields.get(WorldGenConfig.HUMIDITY_CHANNEL, null)
	_temperature_field = _fields.get(WorldGenConfig.TEMPERATURE_CHANNEL, null)
	_evil_field = _fields.get(WorldGenConfig.EVIL_CHANNEL, null)
	_habitat.seed = terrain_seed.noise_seed("habitat")
	_habitat.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_habitat.frequency = 0.095
	if open_districts:
		atlas = SurveyAtlas.new(world_seed, country)
	else:
		_layout_rooms()


## Reconstructs the original linear survey for its geography and encounter-room checks.
static func original_survey(seed_data: WorldSeed) -> ChunkGenerator:
	return ChunkGenerator.new(seed_data, DEFAULT_CHUNK_SIZE, BiomeData.Biome.GRASS, null, false)


static func country_survey(page_world: WorldSeed, root_seed: int, cell: Vector2i) -> ChunkGenerator:
	return ChunkGenerator.new(page_world, DEFAULT_CHUNK_SIZE, BiomeData.Biome.GRASS, null, true, root_seed, cell)


## Chunks visible past an edge sample the same page that will own them after the crossing.
func neighbor_for(shift: Vector2i) -> ChunkGenerator:
	if shift == Vector2i.ZERO:
		return self
	if not _neighbors.has(shift):
		var address := country.cell + shift
		var page := WorldSeed.new(CountryGeography.page_seed(country.root_seed, address))
		if _neighbors.size() >= 12:
			_neighbors.erase(_neighbors.keys()[0])
		_neighbors[shift] = ChunkGenerator.new(page, chunk_size, fill_biome, config, true, country.root_seed, address)
	return _neighbors[shift]


func _tile_page(tile: Vector2i) -> Vector2i:
	return CountryGeography.from_local((Vector2(tile) + Vector2.ONE * 0.5) * ExpeditionRoute.TILE_SIZE)


func region_at(at: Vector2) -> int:
	return atlas.region_at(at) if atlas != null else ExpeditionRoute.region_at(at, world_seed.master_seed)


func _layout_rooms() -> void:
	# River rooms belong to the drainage basin. The branches of winter and quarry
	# sites sit between watercourses, on firm approaches to the survey stations.
	_add_ford(0)
	_add_road_room(&"supply_hut", 0.34)
	_add_road_room(&"quarry_yard", 0.56)
	_add_road_room(&"supply_hut", 0.79)
	_add_ford(1)
	_add_road_room(&"supply_hut", 1.68)
	var quarry_first := world_seed.make_rng("winter_work_camps").randi_range(0, 1) == 1
	_add_road_room(&"quarry_yard" if quarry_first else &"supply_hut", 2.01)
	_add_road_room(&"supply_hut" if quarry_first else &"quarry_yard", 2.43)
	_add_road_room(&"quarry_yard", 2.79)
	_add_road_room(&"supply_hut", 3.04)
	_add_road_room(&"quarry_yard", 3.32)
	var rng := world_seed.make_rng("ruined_kiln_site")
	var variant := rng.randi_range(0, 2)
	var names := ["Quarry Gate", "Ash Switchback", "Cinder Shelf"]
	var sites := [3.51, 3.74, 4.02]
	var x := ExpeditionRoute.SPAWN.x + (float(sites[variant]) + rng.randf_range(-0.02, 0.02)) * ExpeditionRoute.STAGE_SPACING
	if variant >= 1:
		_add_road_room(&"quarry_yard", 3.55)
	if variant == 2:
		_add_road_room(&"supply_hut", 3.79)
	var center := Vector2(x, ExpeditionRoute.center_y(x, world_seed.master_seed))
	rooms.append(EncounterRoom.create(&"ruined_kiln", center, 540, 860, world_seed, rng, names[variant]))
	for room: EncounterRoom in rooms:
		room.paint_lanes(_room_terrain, world_seed.master_seed, _sample_landscape)


func _add_ford(sector: int) -> void:
	var center := river_crossing(sector)
	var rng := world_seed.make_rng("reed_ford_%d" % sector)
	rooms.append(EncounterRoom.create(&"reed_ford", center, 268.0 if sector == 0 else 480.0, 560.0, world_seed, rng))


func _add_road_room(kind: StringName, stage: float) -> void:
	var rng := world_seed.make_rng("%s_%d" % [kind, roundi(stage * 100)])
	var x := ExpeditionRoute.SPAWN.x + (stage + rng.randf_range(-0.035, 0.035)) * ExpeditionRoute.STAGE_SPACING
	if is_equal_approx(stage, 3.32):
		# A haul yard needs a dry footprint downstream from the regional river.
		x = maxf(x, river_crossing(3).x + 1170.0)
	var center := Vector2(x, ExpeditionRoute.center_y(x, world_seed.master_seed))
	rooms.append(EncounterRoom.create(kind, center, rng.randf_range(500, 610), rng.randf_range(550, 690), world_seed, rng))


## Converts a local pixel position in the tile grid to an integer tile coordinate.
static func world_pos_to_tile(local_pos: Vector2, tile_size: Vector2i) -> Vector2i:
	if tile_size.x <= 0 or tile_size.y <= 0:
		push_error("ChunkGenerator.world_pos_to_tile: tile_size must be positive (got %s); returning Vector2i.ZERO." % tile_size)
		return Vector2i.ZERO
	if not local_pos.is_finite():
		push_error("ChunkGenerator.world_pos_to_tile: local_pos must be finite (got %s); returning Vector2i.ZERO." % local_pos)
		return Vector2i.ZERO
	return Vector2i(
		floori(local_pos.x / float(tile_size.x)),
		floori(local_pos.y / float(tile_size.y))
	)


## Converts a tile coordinate to its containing chunk coordinate.
static func tile_to_chunk(tile_coord: Vector2i, p_chunk_size: int) -> Vector2i:
	if p_chunk_size <= 0:
		push_error("ChunkGenerator.tile_to_chunk: chunk_size must be > 0 (got %d); returning Vector2i.ZERO." % p_chunk_size)
		return Vector2i.ZERO
	return Vector2i(
		floori(float(tile_coord.x) / float(p_chunk_size)),
		floori(float(tile_coord.y) / float(p_chunk_size))
	)


## Returns the top-left tile coordinate of [param chunk_coord].
static func chunk_origin_tile(chunk_coord: Vector2i, p_chunk_size: int) -> Vector2i:
	if p_chunk_size <= 0:
		push_error("ChunkGenerator.chunk_origin_tile: chunk_size must be > 0 (got %d); returning Vector2i.ZERO." % p_chunk_size)
		return Vector2i.ZERO
	return chunk_coord * p_chunk_size


## Returns all tile coordinates belonging to [param chunk_coord].
static func chunk_tile_coords(chunk_coord: Vector2i, p_chunk_size: int) -> Array[Vector2i]:
	if p_chunk_size <= 0:
		push_error("ChunkGenerator.chunk_tile_coords: chunk_size must be > 0 (got %d); returning empty array." % p_chunk_size)
		return []
	var origin: Vector2i = chunk_origin_tile(chunk_coord, p_chunk_size)
	var coords: Array[Vector2i] = []
	coords.resize(p_chunk_size * p_chunk_size)
	var index: int = 0
	for dy: int in p_chunk_size:
		for dx: int in p_chunk_size:
			coords[index] = Vector2i(origin.x + dx, origin.y + dy)
			index += 1
	return coords


## Returns the configured noise channel names in declaration order.
func get_channel_names() -> Array[String]:
	return _channel_order.duplicate()


## Returns the compiled [NoiseField] for [param channel], or [code]null[/code] if unknown.
func get_field(channel: String) -> NoiseField:
	return _fields.get(channel, null)


## Samples the raw named noise field in `[code]0.0..1.0[/code]` at [param tile_coord].
func sample_field(channel: String, tile_coord: Vector2i) -> float:
	var field: NoiseField = _fields.get(channel, null)
	if field == null:
		push_error("ChunkGenerator.sample_field: unknown noise field channel '%s'; returning 0.0." % channel)
		return 0.0
	return field.sample(tile_coord + _noise_origin)


## Samples all tiles in [param chunk_coord] for the raw [param channel] as a row-major array.
func sample_chunk_field(channel: String, chunk_coord: Vector2i) -> PackedFloat32Array:
	var field: NoiseField = _fields.get(channel, null)
	if field == null:
		push_error("ChunkGenerator.sample_chunk_field: unknown noise field channel '%s'; returning empty array." % channel)
		return PackedFloat32Array()
	if _noise_origin == Vector2i.ZERO:
		return field.sample_chunk(chunk_coord, chunk_size)
	var values := PackedFloat32Array()
	for tile: Vector2i in chunk_tile_coords(chunk_coord, chunk_size):
		values.append(field.sample(tile + _noise_origin))
	return values


## Samples humidity boosted smoothly near [member WorldGenConfig.spawn_origin] for a lush map center
## and scaled down multiplicatively by [member WorldGenConfig.EVIL_CHANNEL] so high-evil zones stay arid.
func sample_effective_humidity(tile_coord: Vector2i) -> float:
	tile_coord += _noise_origin
	var evil: float = _evil_field.sample(tile_coord) if _evil_field != null else 0.0
	return _compute_effective_humidity(tile_coord, evil)


## Samples temperature moderated toward mild 0.5 near [member WorldGenConfig.spawn_origin]
## and pushed toward cold (0.0) and hot (1.0) extremes by [member WorldGenConfig.EVIL_CHANNEL].
func sample_effective_temperature(tile_coord: Vector2i) -> float:
	tile_coord += _noise_origin
	if _temperature_field == null:
		return 0.0
	var temperature: float = _temperature_field.sample(tile_coord)
	var center_weight: float = _sample_center_weight(tile_coord)
	if center_weight > 0.0 and config.spawn_temperature_moderation > 0.0:
		temperature = lerpf(temperature, 0.5, center_weight * config.spawn_temperature_moderation)
	if _evil_field == null:
		return temperature
	var evil: float = _evil_field.sample(tile_coord)
	if is_zero_approx(evil):
		return temperature
	var contrast: float = evil * config.evil_temperature_contrast
	if contrast < 0.01:
		return temperature
	var centered: float = (temperature - 0.5) * 2.0
	return clampf(0.5 + 0.5 * tanh(contrast * centered) / tanh(contrast), 0.0, 1.0)


## Samples elevation modulated primarily by effective humidity, with gentle eerie shoreline/micro-detail
## from [member WorldGenConfig.EVIL_CHANNEL]: low humidity lifts the big-scale base; high humidity lowers
## the big-scale base and boosts detail; evil dries humidity proportionally and adds subtle high-frequency
## weirdness without driving extra lake spawns.
func sample_effective_elevation(tile_coord: Vector2i) -> float:
	tile_coord += _noise_origin
	if _elevation_field == null:
		return 0.0

	var base_offset: float = 0.0
	var detail_scale: float = 1.0
	var detail_floor: float = 0.0
	var external_detail_scale: float = 0.0
	var evil: float = _evil_field.sample(tile_coord) if _evil_field != null else 0.0

	if _humidity_field != null:
		var humidity: float = _compute_effective_humidity(tile_coord, evil)
		var span: float = config.humidity_range.y - config.humidity_range.x
		var h_norm: float = clampf((humidity - config.humidity_range.x) / span, 0.0, 1.0) if span > 0.0 else 0.5
		var dryness: float = clampf((0.5 - h_norm) * 2.0, 0.0, 1.0)
		var wetness: float = clampf((h_norm - 0.5) * 2.0, 0.0, 1.0)
		base_offset = dryness * config.humidity_dry_base_lift - wetness * config.humidity_wet_base_drop
		detail_scale *= lerpf(1.0, config.humidity_wet_detail_scale, wetness)

	if _evil_field != null:
		detail_scale *= lerpf(config.evil_detail_range.x, config.evil_detail_range.y, evil)
		detail_floor = evil * config.evil_shore_weirdness
		external_detail_scale = evil * config.evil_micro_detail_scale

	return _elevation_field.sample(tile_coord, base_offset, detail_scale, detail_floor, external_detail_scale)


## Samples the effective (cross-field modulated) value for [param channel] at [param tile_coord].
func sample_effective_field(channel: String, tile_coord: Vector2i) -> float:
	match channel:
		WorldGenConfig.ELEVATION_CHANNEL:
			return sample_effective_elevation(tile_coord)
		WorldGenConfig.HUMIDITY_CHANNEL:
			return sample_effective_humidity(tile_coord)
		WorldGenConfig.TEMPERATURE_CHANNEL:
			return sample_effective_temperature(tile_coord)
		_:
			return sample_field(channel, tile_coord)


## Samples all tiles in [param chunk_coord] for the effective (cross-field modulated) [param channel].
func sample_effective_chunk_field(channel: String, chunk_coord: Vector2i) -> PackedFloat32Array:
	if not _fields.has(channel):
		push_error("ChunkGenerator.sample_effective_chunk_field: unknown noise field channel '%s'; returning empty array." % channel)
		return PackedFloat32Array()
	if (
		channel != WorldGenConfig.ELEVATION_CHANNEL
		and channel != WorldGenConfig.HUMIDITY_CHANNEL
		and channel != WorldGenConfig.TEMPERATURE_CHANNEL
	):
		return sample_chunk_field(channel, chunk_coord)

	var origin: Vector2i = chunk_origin_tile(chunk_coord, chunk_size)
	var values := PackedFloat32Array()
	values.resize(chunk_size * chunk_size)
	var index: int = 0
	for dy: int in chunk_size:
		var tile_y: int = origin.y + dy
		for dx: int in chunk_size:
			values[index] = sample_effective_field(channel, Vector2i(origin.x + dx, tile_y))
			index += 1
	return values


## A continuous field connects forest stands, reed beds and exposed rock across chunk seams.
func habitat_at(tile_coord: Vector2i) -> float:
	tile_coord += _noise_origin
	return _habitat.get_noise_2d(tile_coord.x, tile_coord.y)


## Where a drainage basin meets the survey route. Temperate, wetland, winter
## and quarry sectors have different river widths and seed-dependent meanders.
func river_crossing(sector: int) -> Vector2:
	var variation := float(hash(world_seed.master_seed ^ (sector * 631 + 397)) % 10000) / 10000.0
	var spacing := ExpeditionRoute.STAGE_SPACING
	var x := ExpeditionRoute.SPAWN.x + sector * spacing + (335.0 + variation * 55.0 if sector == 0 else spacing * (0.19 + 0.08 * variation))
	return Vector2(x, ExpeditionRoute.center_y(x, world_seed.master_seed))


## Across successive chunks, the same continuous channel can be traced downstream.
func river_center_x(y: float, sector: int) -> float:
	var crossing := river_crossing(sector)
	var a := float(hash(world_seed.master_seed ^ (sector * 157 + 2027)) % 65536) * (TAU / 65536.0)
	var d := y - crossing.y
	return crossing.x + 168.0 * (sin(d / 565.0 + a) - sin(a)) + 68.0 * (sin(d / 254.0 + a * 1.7) - sin(a * 1.7))


func _river_sector(x: float) -> int:
	return floori((x - ExpeditionRoute.SPAWN.x) / ExpeditionRoute.STAGE_SPACING + 0.5)


func _deep_radius(y: float, sector: int) -> float:
	var phase := float(hash(world_seed.master_seed ^ (sector * 31 + 55)) % 65536) * (TAU / 65536.0)
	return 91.0 + 19.0 * sin(y / 350.0 + phase) + (27.0 if sector == 1 else 0.0)


## Current follows the local channel tangent. Ponds outside the riverbed have no drift.
func river_current(at: Vector2) -> Vector2:
	if country != null:
		var shift := CountryGeography.from_local(at)
		if shift != Vector2i.ZERO:
			return neighbor_for(shift).river_current(CountryGeography.wrap_local(at, shift))
		var surface := country.border_surface(at)
		if surface >= 0:
			if surface in BiomeData.WET:
				return country.border_current(at) * (0.25 if surface == BiomeData.Biome.RIVER_FORD else 1.0)
			return Vector2.ZERO
		if region_at(at) != 4 and country.creek_surface(at) in BiomeData.WET:
			return country.creek_current(at)
		return Vector2.ZERO
	var sector := _river_sector(at.x)
	if region_at(at) == 4:
		return Vector2.ZERO
	var center := river_center_x(at.y, sector)
	if absf(at.x - center) > _deep_radius(at.y, sector) + 84.0:
		return Vector2.ZERO
	return Vector2(river_center_x(at.y + 16.0, sector) - center, 16.0).normalized()


## Carves a dry winding trail into the streamed terrain. Each sector has a different
## geological formation along its approach, with noise breaking up its edges.
func sample_biome(tile_coord: Vector2i) -> BiomeData.Biome:
	if country != null:
		var shift := _tile_page(tile_coord)
		if shift != Vector2i.ZERO:
			return neighbor_for(shift).sample_biome(tile_coord - shift * PAGE_TILES)
	if atlas != null:
		return _sample_district(tile_coord)
	if _room_terrain.has(tile_coord):
		return _room_terrain[tile_coord]
	return _sample_landscape(tile_coord)


## Survey tracks cross both the local creeks and the country watersheds on stone shelves.
func _sample_district(tile: Vector2i) -> BiomeData.Biome:
	var at := (Vector2(tile) + Vector2.ONE * 0.5) * ExpeditionRoute.TILE_SIZE
	var region := atlas.region_at(at)
	if atlas.is_clearing(tile):
		return BiomeData.TRAILS[region]
	var surveyed := atlas.has_trail(tile)
	if country != null:
		var border := country.border_surface(at)
		if border >= 0:
			if surveyed and border == BiomeData.Biome.RIVER_BANK:
				return BiomeData.TRAILS[region]
			return border as BiomeData.Biome
		if region != 4:
			var stream := country.creek_surface(at)
			if stream >= 0:
				if not surveyed:
					return stream as BiomeData.Biome
				if stream != BiomeData.Biome.RIVER_BANK:
					return BiomeData.Biome.RIVER_FORD
	elif region != 4:
		var sector := _river_sector(at.x)
		var bank := absf(at.x - river_center_x(at.y, sector)) - _deep_radius(at.y, sector)
		if bank < 80.0:
			if surveyed:
				return BiomeData.Biome.RIVER_FORD
			return BiomeData.Biome.WATER if bank < 0.0 else BiomeData.Biome.SHALLOW_WATER
		if bank < 148.0 and not surveyed:
			return BiomeData.Biome.RIVER_BANK
	if surveyed:
		return BiomeData.TRAILS[region]
	var offset := at.y - ExpeditionRoute.center_y(at.x, world_seed.master_seed) if country == null else 0.0
	return _natural_ground(tile, at, region, offset, true)


func _sample_landscape(tile_coord: Vector2i) -> BiomeData.Biome:
	var at: Vector2 = (Vector2(tile_coord) + Vector2(0.5, 0.5)) * ExpeditionRoute.TILE_SIZE
	var region: int = ExpeditionRoute.region_at(at, world_seed.master_seed)
	var offset: float = at.y - ExpeditionRoute.center_y(at.x, world_seed.master_seed)
	var distance: float = absf(offset)
	var width: float = ExpeditionRoute.trail_width(at.x, region, world_seed.master_seed)
	var side_track: float = ExpeditionRoute.side_track_offset(at.x, region)
	var on_side_track := side_track != 0.0 and absf(offset - side_track) < 64.0
	if region != 4:
		var sector := _river_sector(at.x)
		var bank_distance := absf(at.x - river_center_x(at.y, sector)) - _deep_radius(at.y, sector)
		if bank_distance < 80.0:
			# The road and its optional branch cross on a broad rock shelf.
			if distance < maxf(width + 25.0, 157.0) or on_side_track:
				return BiomeData.Biome.RIVER_FORD
			return BiomeData.Biome.WATER if bank_distance < 0.0 else BiomeData.Biome.SHALLOW_WATER
		# Keep at least one firm bank cell on either side at 64px terrain resolution.
		if bank_distance < 168.0 and distance >= width and not on_side_track:
			return BiomeData.Biome.RIVER_BANK
	if distance < width or on_side_track:
		return BiomeData.TRAILS[region]
	return _natural_ground(tile_coord, at, region, offset, distance > maxf(210.0, width + 35.0))


func _natural_ground(tile_coord: Vector2i, at: Vector2, region: int, offset: float, may_flood: bool) -> BiomeData.Biome:
	var habitat: float = habitat_at(tile_coord)
	var phase: float = float(hash(_geology_seed ^ 9751) % 65536) * TAU / 65536.0
	if country != null:
		at += Vector2(_noise_origin) * ExpeditionRoute.TILE_SIZE
		offset = 1290.0 * sin(at.y / 1675.0 + at.x / 3815.0 + 2.4 * sin(at.x / 3900.0 + phase))
	var lake: bool = may_flood and _elevation_field != null and sample_effective_elevation(tile_coord) < config.elevation_threshold
	match region:
		0:
			if lake:
				return BiomeData.Biome.WATER
			return BiomeData.Biome.GROVE if habitat < -0.07 else fill_biome
		1:
			var current: float = absf(sin(offset / 177.0 + at.x / 660.0 + 1.4 * sin(at.x / 390.0 + phase)) + habitat * 0.7)
			if lake or current < 0.39:
				return BiomeData.Biome.WATER
			return BiomeData.Biome.REEDBANK if current < 0.75 else BiomeData.Biome.SWAMP
		2:
			var fissure: float = absf(sin((at.x * 0.54 + at.y) / 230.0 + phase + 1.9 * habitat))
			if fissure < 0.22:
				return BiomeData.Biome.CREVASSE
			return BiomeData.Biome.BLUE_ICE if lake or fissure < 0.66 else BiomeData.Biome.ICE
		3:
			var terrace: float = sin((at.y - 0.23 * at.x) / 85.0 + 1.1 * habitat + phase)
			if terrace < -0.30:
				return BiomeData.Biome.SCREE
			return BiomeData.Biome.SHALE if terrace > 0.43 else BiomeData.Biome.ROCKY
		_:
			var wave: float = sin(at.x / 310.0 + phase)
			var rift: float = -345.0 + 110.0 * wave if offset < 0.0 else 430.0 + 135.0 * sin(at.x / 460.0 - phase)
			var rim: float = absf(offset - rift) - (50.0 + 36.0 * sin(at.x / 170.0 + phase) + habitat * 80.0)
			if lake or rim < 0.0:
				return BiomeData.Biome.MOLTEN
			if rim < 85.0:
				return BiomeData.Biome.CINDER
			return BiomeData.Biome.BURNT_CRUST if habitat > 0.12 else BiomeData.Biome.LAVA


## Generates all tiles in [param chunk_coord] as a map from tile coordinate to [enum BiomeData.Biome].
func generate_chunk(chunk_coord: Vector2i) -> Dictionary[Vector2i, BiomeData.Biome]:
	var origin: Vector2i = chunk_origin_tile(chunk_coord, chunk_size)
	var cells: Dictionary[Vector2i, BiomeData.Biome] = {}
	for dy: int in chunk_size:
		var tile_y: int = origin.y + dy
		for dx: int in chunk_size:
			var tile_coord := Vector2i(origin.x + dx, tile_y)
			cells[tile_coord] = sample_biome(tile_coord)
	return cells


func _sample_center_weight(tile_coord: Vector2i) -> float:
	if config.spawn_lush_radius <= 0.0:
		return 0.0
	var dx: float = float(tile_coord.x) - config.spawn_origin.x
	var dy: float = float(tile_coord.y) - config.spawn_origin.y
	var dist: float = sqrt(dx * dx + dy * dy)
	return 1.0 - smoothstep(0.0, config.spawn_lush_radius, dist)


func _compute_effective_humidity(tile_coord: Vector2i, evil: float) -> float:
	if _humidity_field == null:
		return 0.0
	var humidity: float = _humidity_field.sample(tile_coord)
	var center_weight: float = _sample_center_weight(tile_coord)
	if center_weight > 0.0 and config.spawn_humidity_boost > 0.0:
		humidity = lerpf(humidity, 1.0, center_weight * config.spawn_humidity_boost)
	if _evil_field != null:
		humidity *= lerpf(1.0, config.evil_humidity_scale, evil)
	return clampf(humidity, 0.0, 1.0)
