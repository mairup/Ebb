class_name SurveyShelter
extends Node2D

## Open-sided logging shelters make exploring beyond the survey road worthwhile.
const FLOOR := Rect2(-88, -60, 176, 120)
const TIMBER := Color("#3d3830")
const OAK := Color("#776550")
const RUINS := preload("res://assets/trail_ruins.png")
const ATLAS_FRAME := Vector2(192, 144)
const RUST := Color("#a07b57")
var coord: Vector2i
var explorer: Node2D
var searched: bool = false
var trail_to_south: bool = false
var facade: int = 0
var _inside: bool = false


## The site and provisions can be reconstructed when a streamed chunk returns.
static func site_for(world: WorldStreamer, chunk: Vector2i) -> Vector2:
	var rng := world.world_seed.make_chunk_rng("survey_shelters", chunk)
	if rng.randf() > 0.30 or world.chunk_size < 6:
		return Vector2.INF
	var origin := ChunkGenerator.chunk_origin_tile(chunk, world.chunk_size)
	for attempt: int in 6:
		var tile := origin + Vector2i(rng.randi_range(2, world.chunk_size - 3), rng.randi_range(2, world.chunk_size - 3))
		var site := world.dual_grid.to_global((Vector2(tile) + Vector2.ONE * 0.5) * ExpeditionRoute.TILE_SIZE)
		if absf(site.y - ExpeditionRoute.center_y(site.x, world.seed_value)) < 520:
			continue
		var dry := true
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var surface := world.generator.sample_biome(tile + Vector2i(dx, dy))
				if surface in BiomeData.WET or surface == BiomeData.Biome.MOLTEN or surface == BiomeData.Biome.CREVASSE:
					dry = false
		if dry:
			return site
	return Vector2.INF


func contains(at: Vector2) -> bool:
	return FLOOR.has_point(to_local(at))


func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(_delta: float) -> void:
	var inside := contains(explorer.global_position)
	if inside != _inside:
		_inside = inside
		queue_redraw()


func _draw() -> void:
	# A painted arrow beside the door points back toward the nearest survey road.
	var sign := Vector2(102, 34)
	var arrow := Vector2.DOWN if trail_to_south else Vector2.UP
	draw_line(sign, sign + Vector2(0, 27), TIMBER, 5)
	draw_rect(Rect2(sign - Vector2(12, 14), Vector2(24, 28)), TIMBER)
	draw_line(sign - arrow * 8, sign + arrow * 8, RUST, 3)
	draw_polyline(PackedVector2Array([sign + Vector2(-6, 0), sign + arrow * 8, sign + Vector2(6, 0)]), RUST, 3)
	if not _inside:
		# Use the surveyors' timber and snow-covered cabins for the intact exterior.
		var building := Rect2(-163, -162, 326, 245)
		draw_texture_rect_region(RUINS, building, Rect2(Vector2(facade * ATLAS_FRAME.x, 0), ATLAS_FRAME))
		return
	draw_rect(FLOOR.grow(6), TIMBER)
	draw_rect(FLOOR, OAK)
	for i: int in 9:
		var y := -55.0 + i * 13.0
		draw_line(Vector2(-88, y), Vector2(88, y), TIMBER, 2)
	draw_rect(Rect2(-88, -67, 176, 11), TIMBER)
	for x: int in [-77, 77]:
		draw_rect(Rect2(x - 4, -111, 8, 151), TIMBER)
		draw_line(Vector2(x - 3, -102), Vector2(x - 3, 35), OAK, 2)
	draw_rect(Rect2(-52, -38, 40, 23), Color("#27302b"))
	draw_rect(Rect2(-50, -49 if searched else -40, 36, 8), RUST)
	if not searched:
		draw_rect(Rect2(-33, -37, 5, 9), Color("#dad0a0"))
