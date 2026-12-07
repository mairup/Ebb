class_name ExpeditionScenery
extends Node2D

## One cached canvas per streamed chunk. Props are rooted at their base and
## drawn back to front. The trail is reserved for pickups, actors and markers.

const SHEET: Texture2D = preload("res://assets/expedition_scenery.png")
const FLECKS: Texture2D = preload("res://assets/ground_flecks.png")
const FRAME := Vector2(48, 64)
const FEET := Vector2(24, 58)

var _sources: Array[Rect2] = []
var _destinations: Array[Rect2] = []
var _chunk_edge: float


func setup(coord: Vector2i, generator: ChunkGenerator, cells: Dictionary[Vector2i, BiomeData.Biome]) -> void:
	var size: int = generator.chunk_size
	var tile_size: int = ExpeditionRoute.TILE_SIZE
	var origin: Vector2i = coord * size
	var seed_value: int = generator.world_seed.master_seed
	var rng: RandomNumberGenerator = generator.world_seed.make_chunk_rng("scenery", coord)
	_chunk_edge = size * tile_size
	position = Vector2(origin * tile_size)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	for y: int in size:
		for x: int in size:
			var local := Vector2(x + rng.randf(), y + rng.randf()) * tile_size
			var at: Vector2 = position + local
			var region: int = ExpeditionRoute.region_at(at, seed_value)
			var surface: BiomeData.Biome = cells[origin + Vector2i(x, y)]
			var density: float = rng.randf()
			var variant: int
			var scale_factor: float
			if surface == BiomeData.Biome.WATER or surface == BiomeData.Biome.MOLTEN:
				if density > 0.22:
					continue
				region = 6 if surface == BiomeData.Biome.MOLTEN else 5
				variant = rng.randi_range(0 if region == 5 else 2, 5)
				scale_factor = rng.randf_range(1.0, 1.7)
			elif absf(at.y - ExpeditionRoute.center_y(at.x, seed_value)) < 147.0:
				if density > 0.13:
					continue
				variant = 5
				scale_factor = rng.randf_range(0.65, 1.05)
			else:
				if density < 0.054:
					variant = rng.randi_range(0, 1)
					scale_factor = rng.randf_range(1.65, 2.45)
				elif density < 0.21:
					variant = rng.randi_range(2, 3)
					scale_factor = rng.randf_range(1.1, 1.7)
				elif density < 0.53:
					variant = rng.randi_range(4, 5)
					scale_factor = rng.randf_range(0.9, 1.6)
				else:
					continue
			_sources.append(Rect2(Vector2(variant, region) * FRAME, FRAME))
			_destinations.append(Rect2((local - FEET * scale_factor).round(), (FRAME * scale_factor).round()))


func _draw() -> void:
	draw_texture_rect(FLECKS, Rect2(Vector2.ZERO, Vector2.ONE * _chunk_edge), true)
	for i: int in _sources.size():
		draw_texture_rect_region(SHEET, _destinations[i], _sources[i])
