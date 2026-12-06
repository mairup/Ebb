class_name NoisePreviewOverlay
extends Node2D

## Debug heatmap overlay that renders configured world-generation noise channels over loaded chunks.

const OVERLAY_Z_INDEX := 0
const OVERLAY_ALPHA := 0.78
const HUD_MARGIN := Vector2(16.0, 14.0)
const HUD_FONT_SIZE := 18

var _streamer: WorldStreamer
var _channel_names: Array[String] = []
var _active_index: int = -1
var _empty_notice_visible: bool = false
var _chunk_textures: Dictionary[Vector2i, ImageTexture] = {}
var _hud_layer: CanvasLayer
var _hud_label: Label


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_update_hud()


## Binds this overlay to [param streamer] and subscribes to chunk and visibility updates.
func setup(streamer: WorldStreamer) -> void:
	_streamer = streamer
	_channel_names = _streamer.generator.get_channel_names()
	z_index = OVERLAY_Z_INDEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false

	_build_hud()
	_streamer.chunk_loaded.connect(_on_chunk_loaded)
	_streamer.chunk_unloaded.connect(_on_chunk_unloaded)
	_streamer.visibility_changed.connect(_on_streamer_visibility_changed)


## Cycles through hidden state and each configured noise channel in declaration order.
func cycle_channel() -> void:
	if _channel_names.is_empty():
		_empty_notice_visible = not _empty_notice_visible
		visible = _empty_notice_visible
		_update_hud()
		return
	var next_index: int = _active_index + 1
	if next_index >= _channel_names.size():
		set_active_channel("")
	else:
		set_active_channel(_channel_names[next_index])


## Activates heatmap preview for [param channel], or hides the overlay when [param channel] is empty.
func set_active_channel(channel: String) -> void:
	_empty_notice_visible = false
	if channel.is_empty():
		_active_index = -1
		visible = false
		_chunk_textures.clear()
		_update_hud()
		queue_redraw()
		return

	var found: int = _channel_names.find(channel)
	if found == -1:
		push_warning("NoisePreviewOverlay: unknown channel '%s'." % channel)
		return

	_active_index = found
	visible = true
	_rebuild_all_loaded_chunks()
	_update_hud()
	queue_redraw()


## Returns the currently previewed channel name, or [code]""[/code] when hidden.
func get_active_channel() -> String:
	if _active_index < 0 or _active_index >= _channel_names.size():
		return ""
	return _channel_names[_active_index]


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.position = HUD_MARGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(panel)

	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", HUD_FONT_SIZE)
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_hud_label)

	_hud_layer.visible = false


func _update_hud() -> void:
	if _hud_layer == null or _hud_label == null:
		return
	if not is_visible_in_tree() or (_streamer != null and not _streamer.is_visible_in_tree()):
		_hud_layer.visible = false
		return
	if _channel_names.is_empty():
		_hud_label.text = " Noise Preview [F2]: no fields configured in WorldGenConfig "
		_hud_layer.visible = _empty_notice_visible
		return
	if _streamer == null or _streamer.generator == null:
		_hud_layer.visible = false
		return

	var channel: String = get_active_channel()
	if channel.is_empty():
		_hud_layer.visible = false
		return

	var field: NoiseField = _streamer.generator.get_field(channel)
	var cfg_summary: String = field.config.summary() if field != null else ""
	var seed_id: int = _streamer.world_seed.master_seed if _streamer.world_seed != null else 0
	_hud_label.text = " Noise Preview [F2] (%d/%d): %s  |  %s  |  seed=%d " % [
		_active_index + 1,
		_channel_names.size(),
		channel,
		cfg_summary,
		seed_id,
	]
	_hud_layer.visible = true


func _on_streamer_visibility_changed() -> void:
	_update_hud()


func _on_chunk_loaded(chunk_coord: Vector2i) -> void:
	if _active_index < 0:
		return
	_chunk_textures[chunk_coord] = _build_chunk_texture(chunk_coord)
	queue_redraw()


func _on_chunk_unloaded(chunk_coord: Vector2i) -> void:
	if _chunk_textures.erase(chunk_coord):
		queue_redraw()


func _rebuild_all_loaded_chunks() -> void:
	_chunk_textures.clear()
	if _streamer == null or _active_index < 0:
		return
	for coord: Vector2i in _streamer.get_loaded_chunks():
		_chunk_textures[coord] = _build_chunk_texture(coord)


func _build_chunk_texture(chunk_coord: Vector2i) -> ImageTexture:
	var channel: String = get_active_channel()
	var field: NoiseField = _streamer.generator.get_field(channel)
	var chunk_tiles: int = _streamer.chunk_size
	var values: PackedFloat32Array = _streamer.generator.sample_effective_chunk_field(channel, chunk_coord)
	var low: Color = field.config.preview_low_color
	var high: Color = field.config.preview_high_color

	var img := Image.create_empty(chunk_tiles, chunk_tiles, false, Image.FORMAT_RGBA8)
	var index: int = 0
	for dy: int in chunk_tiles:
		for dx: int in chunk_tiles:
			var t: float = values[index]
			var color: Color = low.lerp(high, t)
			color.a = OVERLAY_ALPHA
			img.set_pixel(dx, dy, color)
			index += 1
	return ImageTexture.create_from_image(img)


func _draw() -> void:
	if _active_index < 0 or _streamer == null or _streamer.dual_grid == null or _streamer.dual_grid.tile_set == null:
		return

	var tile_size: Vector2i = _streamer.dual_grid.tile_set.tile_size
	var chunk_tiles: int = _streamer.chunk_size
	var chunk_px := Vector2(chunk_tiles * tile_size.x, chunk_tiles * tile_size.y)

	for coord: Vector2i in _chunk_textures:
		var origin := Vector2(coord.x * chunk_px.x, coord.y * chunk_px.y)
		draw_texture_rect(_chunk_textures[coord], Rect2(origin, chunk_px), false)
