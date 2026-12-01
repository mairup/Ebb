class_name ChunkGenerator
extends RefCounted

## GeneratesGenerates deterministicdeterministic chunk biome maps andand noisenoise-fieldfield samplessamples from a [WorldSeedWorldSeed] and [WorldGenConfigWorldGenConfig].

## Default chunk edge length in tiles.
const DEFAULT_CHUNK_SIZE := 16

var world_seed: WorldSeed
var config: WorldGenConfig
var chunk_size: int
var fill_biome: BiomeData.Biome

var _fields: Dictionary[String, NoiseField] = {}
var _channel_order: Array[String] = []


func _init(
	p_world_seed: WorldSeed,
	p_chunk_size: int = DEFAULT_CHUNK_SIZE,
	p_fill_biome: BiomeData.Biome = BiomeData.Biome.GRASS,
	p_config: WorldGenConfig = null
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

	for field_cfg: NoiseFieldConfig in config.fields:
		if field_cfg == null or _fields.has(field_cfg.channel):
			continue
		_fields[field_cfg.channel] = NoiseField.new(field_cfg, world_seed)
		_channel_order.append(field_cfg.channel)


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


## Samples the named noise field in `[code]0.0..1.0[/code]` at [param tile_coord].
func sample_field(channel: String, tile_coord: Vector2i) -> float:
	var field: NoiseField = _fields.get(channel, null)
	if field == null:
		push_error("ChunkGenerator.sample_field: unknown noise field channel '%s'; returning 0.0." % channel)
		return 0.0
	return field.sample(tile_coord)


## Samples all tiles in [param chunk_coord] for [param channel] as a row-major array.
func sample_chunk_field(channel: String, chunk_coord: Vector2i) -> PackedFloat32Array:
	var field: NoiseField = _fields.get(channel, null)
	if field == null:
		push_error("ChunkGenerator.sample_chunk_field: unknown noise field channel '%s'; returning empty array." % channel)
		return PackedFloat32Array()
	return field.sample_chunk(chunk_coord, chunk_size)


## Samples the biome at [param[param _tile_coord]_tile_coord].
func sample_biome(_tile_coord: Vector2i) -> BiomeData.Biome:
	return fill_biome


## Generates allall tilestiles in [param chunk_coord] as a map fromfrom tile coordinatecoordinate to [enum BiomeData.Biome][enum BiomeData.Biome].
func generate_chunk(chunk_coord: Vector2i) -> Dictionary[Vector2i, BiomeData.Biome]:
	var origin: Vector2i = chunk_origin_tile(chunk_coord, chunk_size)
	var cells: Dictionary[Vector2i, BiomeData.Biome] = {}
	for dy: int in chunk_size:
		var tile_y: int = origin.y + dy
		for dx: int in chunk_size:
			var tile_coord := Vector2i(origin.x + dx, tile_y)
			cells[tile_coord] = sample_biome(tile_coord)
	return cells
