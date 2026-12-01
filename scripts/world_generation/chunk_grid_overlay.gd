class_name ChunkGridOverlay
extends Node2D

## Debug overlay that draws tile grid lines, chunk borders, and chunk coordinates over loaded chunks.

const OVERLAY_Z_INDEX := 0
const TILE_LINE_COLOR := Color(1.0, 1.0, 1.0, 0.15)
const CHUNK_BORDER_COLOR := Color(1.0, 1.0, 1.0, 0.5)
const CURRENT_CHUNK_BORDER_COLOR := Color(1.0, 0.9, 0.25, 0.85)
const LABEL_COLOR := Color(1.0, 1.0, 1.0, 0.9)
const LABEL_SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.75)
const LABEL_FONT_SIZE := 20
const LABEL_PADDING := Vector2(10.0, 26.0)

var _streamer: WorldStreamer


## Binds this overlay to [param streamer] and redraws whenever loaded chunks change.
func setup(streamer: WorldStreamer) -> void:
	_streamer = streamer
	z_index = OVERLAY_Z_INDEX
	_streamer.chunk_loaded.connect(_on_chunks_changed)
	_streamer.chunk_unloaded.connect(_on_chunks_changed)
	_streamer.current_chunk_changed.connect(_on_chunks_changed)
	queue_redraw()


func _on_chunks_changed(_chunk_coord: Vector2i) -> void:
	queue_redraw()


func _draw() -> void:
	if _streamer == null or _streamer.dual_grid == null or _streamer.dual_grid.tile_set == null:
		return

	var tile_size: Vector2i = _streamer.dual_grid.tile_set.tile_size
	var chunk_tiles: int = _streamer.chunk_size
	var chunk_px := Vector2(chunk_tiles * tile_size.x, chunk_tiles * tile_size.y)
	var current_chunk: Vector2i = _streamer.get_current_chunk()
	var font: Font = ThemeDB.fallback_font

	for coord: Vector2i in _streamer.get_loaded_chunks():
		var origin := Vector2(coord.x * chunk_px.x, coord.y * chunk_px.y)

		for i: int in range(1, chunk_tiles):
			var x_offset: float = origin.x + float(i * tile_size.x)
			draw_line(
				Vector2(x_offset, origin.y),
				Vector2(x_offset, origin.y + chunk_px.y),
				TILE_LINE_COLOR,
				1.0
			)
			var y_offset: float = origin.y + float(i * tile_size.y)
			draw_line(
				Vector2(origin.x, y_offset),
				Vector2(origin.x + chunk_px.x, y_offset),
				TILE_LINE_COLOR,
				1.0
			)

		var is_current: bool = coord == current_chunk
		var border_color: Color = CURRENT_CHUNK_BORDER_COLOR if is_current else CHUNK_BORDER_COLOR
		var border_width: float = 3.0 if is_current else 2.0
		draw_rect(Rect2(origin, chunk_px), border_color, false, border_width)

		if font != null:
			var label: String = "chunk (%d, %d)" % [coord.x, coord.y]
			var label_pos: Vector2 = origin + LABEL_PADDING
			draw_string(font, label_pos + Vector2(1.0, 1.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, LABEL_SHADOW_COLOR)
			draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, LABEL_COLOR)
