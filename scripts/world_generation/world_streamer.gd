class_name WorldStreamer
extends Node2D

## Streams fixed-size chunks around [member target] and updates [member dual_grid].

## Default chunk radius loaded around [member target].
const DEFAULT_LOAD_RADIUS := Vector2i(2, 2)
## Default extra chunk margin retained beyond [member load_radius] before unloading.
const DEFAULT_UNLOAD_MARGIN := 1

signal chunk_loaded(chunk_coord: Vector2i)
signal chunk_unloaded(chunk_coord: Vector2i)
signal current_chunk_changed(chunk_coord: Vector2i)

@export var dual_grid: DualGridManager
@export var target: Node2D
@export var config: WorldGenConfig
@export var seed_value: int = 0
@export var use_random_seed: bool = false
@export_range(1, 64, 1, "or_greater") var chunk_size: int = ChunkGenerator.DEFAULT_CHUNK_SIZE
@export var load_radius: Vector2i = DEFAULT_LOAD_RADIUS
@export_range(0, 16, 1, "or_greater") var unload_margin: int = DEFAULT_UNLOAD_MARGIN
@export var fill_biome: BiomeData.Biome = BiomeData.Biome.GRASS
@export var show_debug_grid: bool = false:
	set(value):
		show_debug_grid = value
		if _grid_overlay != null:
			_grid_overlay.visible = show_debug_grid
@export var debug_grid_toggle_key: Key = KEY_F1
@export var noise_preview_toggle_key: Key = KEY_F2

var world_seed: WorldSeed
var generator: ChunkGenerator

var _loaded_chunks: Dictionary[Vector2i, bool] = {}
var _current_chunk: Vector2i = Vector2i.ZERO
var _initialized: bool = false
var _grid_overlay: ChunkGridOverlay
var _noise_preview_overlay: NoisePreviewOverlay


func _ready() -> void:
	if dual_grid == null or target == null:
		push_error("WorldStreamer requires both dual_grid and target to be assigned.")
		return
	if dual_grid.tile_set == null or dual_grid.tile_set.tile_size.x <= 0 or dual_grid.tile_set.tile_size.y <= 0:
		push_error("WorldStreamer requires dual_grid.tile_set with positive tile_size.")
		return

	chunk_size = maxi(chunk_size, 1)
	load_radius = Vector2i(maxi(load_radius.x, 0), maxi(load_radius.y, 0))
	unload_margin = maxi(unload_margin, 0)

	world_seed = WorldSeed.random() if use_random_seed else WorldSeed.new(seed_value)
	seed_value = world_seed.master_seed
	generator = ChunkGenerator.new(world_seed, chunk_size, fill_biome, config)

	_noise_preview_overlay = NoisePreviewOverlay.new()
	dual_grid.add_child(_noise_preview_overlay)
	_noise_preview_overlay.setup(self)

	_grid_overlay = ChunkGridOverlay.new()
	_grid_overlay.visible = show_debug_grid
	dual_grid.add_child(_grid_overlay)
	_grid_overlay.setup(self)

	_current_chunk = _get_target_chunk()
	_sync_chunks_around(_current_chunk)
	current_chunk_changed.emit(_current_chunk)
	_initialized = true


func _process(_delta: float) -> void:
	if not _initialized or target == null:
		return
	var next_chunk: Vector2i = _get_target_chunk()
	if next_chunk != _current_chunk:
		_current_chunk = next_chunk
		_sync_chunks_around(_current_chunk)
		current_chunk_changed.emit(_current_chunk)


func _unhandled_input(event: InputEvent) -> void:
	if not _initialized or not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if debug_grid_toggle_key != KEY_NONE and key_event.keycode == debug_grid_toggle_key:
			show_debug_grid = not show_debug_grid
			var viewport: Viewport = get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()
		elif noise_preview_toggle_key != KEY_NONE and key_event.keycode == noise_preview_toggle_key and _noise_preview_overlay != null:
			_noise_preview_overlay.cycle_channel()
			var viewport: Viewport = get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()


## Returns the chunk coordinates currently loaded in memory.
func get_loaded_chunks() -> Array[Vector2i]:
	var chunks: Array[Vector2i] = []
	for coord: Vector2i in _loaded_chunks:
		chunks.append(coord)
	return chunks


## Returns the chunk coordinate [member target] currently occupies.
func get_current_chunk() -> Vector2i:
	return _current_chunk


## Returns the currently previewed noise channel name, or [code]""[/code] when hidden.
func get_active_noise_preview_channel() -> String:
	if _noise_preview_overlay == null:
		return ""
	return _noise_preview_overlay.get_active_channel()


func _get_target_chunk() -> Vector2i:
	var local_pos: Vector2 = dual_grid.to_local(target.global_position)
	var tile_coord: Vector2i = ChunkGenerator.world_pos_to_tile(local_pos, dual_grid.tile_set.tile_size)
	return ChunkGenerator.tile_to_chunk(tile_coord, chunk_size)


func _sync_chunks_around(center_chunk: Vector2i) -> void:
	var unload_limit := Vector2i(load_radius.x + unload_margin, load_radius.y + unload_margin)
	var to_unload: Array[Vector2i] = []
	for loaded_coord: Vector2i in _loaded_chunks:
		var delta: Vector2i = (loaded_coord - center_chunk).abs()
		if delta.x > unload_limit.x or delta.y > unload_limit.y:
			to_unload.append(loaded_coord)

	for chunk_coord: Vector2i in to_unload:
		_unload_chunk(chunk_coord)

	for dy: int in range(-load_radius.y, load_radius.y + 1):
		for dx: int in range(-load_radius.x, load_radius.x + 1):
			var chunk_coord := Vector2i(center_chunk.x + dx, center_chunk.y + dy)
			if not _loaded_chunks.has(chunk_coord):
				_load_chunk(chunk_coord)


func _load_chunk(chunk_coord: Vector2i) -> void:
	var cells: Dictionary[Vector2i, BiomeData.Biome] = generator.generate_chunk(chunk_coord)
	dual_grid.set_cells(cells)
	_loaded_chunks[chunk_coord] = true
	chunk_loaded.emit(chunk_coord)


func _unload_chunk(chunk_coord: Vector2i) -> void:
	var coords: Array[Vector2i] = ChunkGenerator.chunk_tile_coords(chunk_coord, chunk_size)
	dual_grid.erase_cells(coords)
	_loaded_chunks.erase(chunk_coord)
	chunk_unloaded.emit(chunk_coord)
