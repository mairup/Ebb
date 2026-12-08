class_name WorldStreamer
extends Node2D

## Streams fixed-size chunks around [member target] and updates [member dual_grid].

## Default chunk radius loaded around [member target].
const DEFAULT_LOAD_RADIUS := Vector2i(2, 1)
## Default extra chunk margin retained beyond [member load_radius] before unloading.
const DEFAULT_UNLOAD_MARGIN := 1
## Default zoomed-out camera scale for F4 overview mode (0.25 = 4x wider/taller view, 16x area).
const DEFAULT_OVERVIEW_ZOOM: float = 0.25
## Minimum allowed overview zoom to keep expanded chunk counts bounded.
const MIN_OVERVIEW_ZOOM: float = 0.1

signal chunk_loaded(chunk_coord: Vector2i)
signal chunk_unloaded(chunk_coord: Vector2i)
signal current_chunk_changed(chunk_coord: Vector2i)
signal overview_mode_changed(enabled: bool)

@export var dual_grid: DualGridManager
@export var target: Node2D
@export var camera: Camera2D
@export var config: WorldGenConfig
@export var seed_value: int = 0
@export var use_random_seed: bool = true
@export_range(1, 64, 1, "or_greater") var chunk_size: int = ChunkGenerator.DEFAULT_CHUNK_SIZE
@export var load_radius: Vector2i = DEFAULT_LOAD_RADIUS
@export_range(0, 16, 1, "or_greater") var unload_margin: int = DEFAULT_UNLOAD_MARGIN
@export var fill_biome: BiomeData.Biome = BiomeData.Biome.GRASS
@export var show_debug_grid: bool = false:
	set(value):
		show_debug_grid = value
		if _grid_overlay != null:
			_grid_overlay.visible = show_debug_grid
@export var overview_mode: bool = false:
	set(value):
		if value == overview_mode:
			return
		overview_mode = value
		if _initialized:
			_apply_overview_mode()
			overview_mode_changed.emit(overview_mode)
@export_range(0.1, 1.0, 0.05) var overview_zoom: float = DEFAULT_OVERVIEW_ZOOM
@export var debug_grid_toggle_key: Key = KEY_F1
@export var noise_preview_toggle_key: Key = KEY_F2
@export var overview_toggle_key: Key = KEY_F4

var world_seed: WorldSeed
var generator: ChunkGenerator

var _loaded_chunks: Dictionary[Vector2i, bool] = {}
var _scenery: Dictionary[Vector2i, ExpeditionScenery] = {}
var _current_chunk: Vector2i = Vector2i.ZERO
var _initialized: bool = false
var _grid_overlay: ChunkGridOverlay
var _noise_preview_overlay: NoisePreviewOverlay
var _normal_camera_zoom: Vector2 = Vector2.ONE
var _has_saved_camera_zoom: bool = false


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
	overview_zoom = clampf(overview_zoom, MIN_OVERVIEW_ZOOM, 1.0)

	world_seed = WorldSeed.random() if use_random_seed else WorldSeed.new(seed_value)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed=") and argument.trim_prefix("--seed=").is_valid_int():
			world_seed = WorldSeed.new(argument.trim_prefix("--seed=").to_int())
			break
	if has_meta(&"expedition_seed"):
		world_seed = WorldSeed.new(int(get_meta(&"expedition_seed")))
	seed_value = world_seed.master_seed
	if has_meta(&"country_seed"):
		generator = ChunkGenerator.new(world_seed, chunk_size, fill_biome, config, true,
			int(get_meta(&"country_seed")), get_meta(&"country_cell", Vector2i.ZERO))
	else:
		generator = ChunkGenerator.new(world_seed, chunk_size, fill_biome, config)

	_noise_preview_overlay = NoisePreviewOverlay.new()
	dual_grid.add_child(_noise_preview_overlay)
	_noise_preview_overlay.setup(self)

	_grid_overlay = ChunkGridOverlay.new()
	_grid_overlay.visible = show_debug_grid
	dual_grid.add_child(_grid_overlay)
	_grid_overlay.setup(self)

	_current_chunk = _get_target_chunk()
	if overview_mode:
		_apply_overview_camera_zoom()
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


## Uses the same cell data as the renderer, including on the first frame across a chunk edge.
func sample_surface(at: Vector2) -> BiomeData.Biome:
	if generator == null:
		return fill_biome
	var tile := ChunkGenerator.world_pos_to_tile(dual_grid.to_local(at), dual_grid.tile_set.tile_size)
	var loaded := dual_grid.loaded_surface(tile)
	if loaded >= 0:
		return loaded as BiomeData.Biome
	return generator.sample_biome(tile)


## Downstream pull. Stepping stones on the marked ford break the current.
func current_at(at: Vector2) -> Vector2:
	if generator == null or sample_surface(at) not in BiomeData.WET:
		return Vector2.ZERO
	var local_at := dual_grid.to_local(at)
	var current := generator.river_current(local_at)
	if not current.is_zero_approx():
		for room: EncounterRoom in generator.rooms:
			if room.on_marked_ford(local_at):
				return current * 0.18
	return current


func _unhandled_input(event: InputEvent) -> void:
	if not _initialized or not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if debug_grid_toggle_key != KEY_NONE and key_event.keycode == debug_grid_toggle_key:
			show_debug_grid = not show_debug_grid
			_mark_input_handled()
		elif noise_preview_toggle_key != KEY_NONE and key_event.keycode == noise_preview_toggle_key and _noise_preview_overlay != null:
			_noise_preview_overlay.cycle_channel()
			_mark_input_handled()
		elif overview_toggle_key != KEY_NONE and key_event.keycode == overview_toggle_key:
			overview_mode = not overview_mode
			_mark_input_handled()


## Returns the chunk coordinates currently loaded in memory.
func get_loaded_chunks() -> Array[Vector2i]:
	var chunks: Array[Vector2i] = []
	for coord: Vector2i in _loaded_chunks:
		chunks.append(coord)
	return chunks


## Returns the chunk coordinate [member target] currently occupies.
func get_current_chunk() -> Vector2i:
	return _current_chunk


## Returns the active chunk load radius (expanded automatically while [member overview_mode] is enabled).
func get_effective_load_radius() -> Vector2i:
	return _effective_load_radius()


## Returns the currently previewed noise channel name, or [code]""[/code] when hidden.
func get_active_noise_preview_channel() -> String:
	if _noise_preview_overlay == null:
		return ""
	return _noise_preview_overlay.get_active_channel()


func _mark_input_handled() -> void:
	var viewport: Viewport = get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _resolve_camera() -> Camera2D:
	if camera != null:
		return camera
	var viewport: Viewport = get_viewport()
	if viewport != null:
		return viewport.get_camera_2d()
	return null


func _apply_overview_camera_zoom() -> void:
	var cam: Camera2D = _resolve_camera()
	if cam == null:
		return
	if overview_mode:
		if not _has_saved_camera_zoom:
			_normal_camera_zoom = cam.zoom
			_has_saved_camera_zoom = true
		var clamped_zoom: float = clampf(overview_zoom, MIN_OVERVIEW_ZOOM, 1.0)
		cam.zoom = Vector2(clamped_zoom, clamped_zoom)
	elif _has_saved_camera_zoom:
		cam.zoom = _normal_camera_zoom
		_has_saved_camera_zoom = false


func _apply_overview_mode() -> void:
	_apply_overview_camera_zoom()
	# Trim chunks immediately when leaving overview mode so extra overview chunks don't linger.
	_sync_chunks_around(_current_chunk, not overview_mode)


func _effective_load_radius() -> Vector2i:
	if not overview_mode:
		return load_radius
	var cam: Camera2D = _resolve_camera()
	var viewport: Viewport = get_viewport()
	if cam == null or viewport == null or cam.zoom.x <= 0.0 or cam.zoom.y <= 0.0:
		return load_radius
	var view_world_px: Vector2 = viewport.get_visible_rect().size / cam.zoom
	var chunk_px := Vector2(
		float(chunk_size * dual_grid.tile_set.tile_size.x),
		float(chunk_size * dual_grid.tile_set.tile_size.y)
	)
	# Half the zoomed-out viewport in chunks, plus 1 chunk of margin for player offset
	# inside the current chunk and camera smoothing lag.
	var needed_x: int = ceili(view_world_px.x / (2.0 * chunk_px.x)) + 1
	var needed_y: int = ceili(view_world_px.y / (2.0 * chunk_px.y)) + 1
	return Vector2i(maxi(load_radius.x, needed_x), maxi(load_radius.y, needed_y))


func _get_target_chunk() -> Vector2i:
	var local_pos: Vector2 = dual_grid.to_local(target.global_position)
	var tile_coord: Vector2i = ChunkGenerator.world_pos_to_tile(local_pos, dual_grid.tile_set.tile_size)
	return ChunkGenerator.tile_to_chunk(tile_coord, chunk_size)


func _sync_chunks_around(center_chunk: Vector2i, immediate_unload: bool = false) -> void:
	var active_radius: Vector2i = _effective_load_radius()
	var margin: int = 0 if immediate_unload else unload_margin
	var unload_limit := Vector2i(active_radius.x + margin, active_radius.y + margin)
	var to_unload: Array[Vector2i] = []
	for loaded_coord: Vector2i in _loaded_chunks:
		var delta: Vector2i = (loaded_coord - center_chunk).abs()
		if delta.x > unload_limit.x or delta.y > unload_limit.y:
			to_unload.append(loaded_coord)

	for chunk_coord: Vector2i in to_unload:
		_unload_chunk(chunk_coord)

	for dy: int in range(-active_radius.y, active_radius.y + 1):
		for dx: int in range(-active_radius.x, active_radius.x + 1):
			var chunk_coord := Vector2i(center_chunk.x + dx, center_chunk.y + dy)
			if not _loaded_chunks.has(chunk_coord):
				_load_chunk(chunk_coord)


func _load_chunk(chunk_coord: Vector2i) -> void:
	var cells: Dictionary[Vector2i, BiomeData.Biome] = generator.generate_chunk(chunk_coord)
	dual_grid.set_cells(cells)
	var scenery := ExpeditionScenery.new()
	scenery.setup(chunk_coord, generator, cells)
	dual_grid.add_child(scenery)
	dual_grid.move_child(scenery, _noise_preview_overlay.get_index())
	_scenery[chunk_coord] = scenery
	_loaded_chunks[chunk_coord] = true
	chunk_loaded.emit(chunk_coord)


func _unload_chunk(chunk_coord: Vector2i) -> void:
	var coords: Array[Vector2i] = ChunkGenerator.chunk_tile_coords(chunk_coord, chunk_size)
	dual_grid.erase_cells(coords)
	_scenery[chunk_coord].queue_free()
	_scenery.erase(chunk_coord)
	_loaded_chunks.erase(chunk_coord)
	chunk_unloaded.emit(chunk_coord)
