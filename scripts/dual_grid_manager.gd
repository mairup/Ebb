class_name DualGridManager
extends Node2D

@export var tile_set: TileSet

const SOURCE := 0
const BLOCK_COLS := 4
const BLOCK_HEIGHT := 4
const BASE_BIOME := BiomeData.Biome.GRASS
const BASE_ATLAS := Vector2i(0, 7)  # solid opaque grass tile in tiles_sprite.png
## Muted lake blue matching the sage grass palette in tiles_sprite.png.
const WATER_TINT := Color(0.28, 0.54, 0.78, 1.0)

# Add a biome here (and to BiomeData.Biome) and nothing else.
# block = which 4-row block of the atlas, base = what it sits on.
# Optional "tint" generates a runtime-recolored atlas source from that block.
const BIOMES := {
	BiomeData.Biome.WATER: {
		"block": 0,
		"base": BiomeData.Biome.GRASS,
		"tint": WATER_TINT,
	},
}

# Bits: TL=1, TR=2, BL=4, BR=8
const NEIGHBOR_TO_ATLAS := {
	0b0001: Vector2i(3, 3), 0b0010: Vector2i(0, 2), 0b0011: Vector2i(1, 2),
	0b0100: Vector2i(0, 0), 0b0101: Vector2i(3, 2), 0b0110: Vector2i(2, 3),
	0b0111: Vector2i(3, 1), 0b1000: Vector2i(1, 3), 0b1001: Vector2i(0, 1),
	0b1010: Vector2i(1, 0), 0b1011: Vector2i(2, 2), 0b1100: Vector2i(3, 0),
	0b1101: Vector2i(2, 0), 0b1110: Vector2i(1, 1), 0b1111: Vector2i(2, 1),
}

var _world: Dictionary = {}           # Vector2i -> BiomeData.Biome
var _layers: Array[TileMapLayer] = [] # index = tier
var _tier_biomes: Array = []          # _tier_biomes[tier] = [biomes in that tier]
var _fill: Dictionary = {}            # biome -> { biome: true, ... } counted as "filled"
var _biome_source: Dictionary = {}    # biome -> TileSet source id
var _biome_row_offset: Dictionary = {} # biome -> vertical atlas row offset
var _runtime_tile_set: TileSet
var _top_tier := 0
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> bool:
	if _initialized:
		return true
	if tile_set == null:
		push_error("DualGridManager requires tile_set to be assigned.")
		return false
	if tile_set.tile_size.x <= 0 or tile_set.tile_size.y <= 0:
		push_error("DualGridManager requires tile_set.tile_size to have positive dimensions (got %s)." % tile_set.tile_size)
		return false

	_build_biome_tables()
	_runtime_tile_set = _build_runtime_tile_set()
	var offset := -Vector2(tile_set.tile_size) / 2.0
	for t: int in range(_top_tier + 1):
		var layer := TileMapLayer.new()
		layer.tile_set = _runtime_tile_set
		layer.position = offset
		add_child(layer)  # added in tier order, so higher tiers draw on top
		move_child(layer, t)
		_layers.append(layer)
	_initialized = true
	return true


func _build_biome_tables() -> void:
	# Tier = depth in the base chain
	var tiers := {}
	_top_tier = 0
	for b in BIOMES:
		var t := 0
		var cur: int = b
		while cur != BASE_BIOME:
			t += 1
			cur = BIOMES[cur]["base"]
		tiers[b] = t
		_top_tier = max(_top_tier, t)

	_tier_biomes.resize(_top_tier + 1)
	for i in _tier_biomes.size():
		_tier_biomes[i] = []
	for b in BIOMES:
		_tier_biomes[tiers[b]].append(b)

	# Fill set: a biome plus everything that sits on it
	for b in BIOMES:
		_fill[b] = {}
	for b in BIOMES:
		var cur: int = b
		while cur != BASE_BIOME:
			_fill[cur][b] = true
			cur = BIOMES[cur]["base"]


func _build_runtime_tile_set() -> TileSet:
	var runtime_set := tile_set.duplicate(false) as TileSet
	var base_source := runtime_set.get_source(SOURCE) as TileSetAtlasSource
	var base_image: Image = null
	var ref_luminance: float = 0.5
	if base_source != null and base_source.texture != null:
		base_image = base_source.texture.get_image()
		if base_image != null and base_image.is_compressed():
			base_image.decompress()
		if base_image != null:
			ref_luminance = _sample_reference_luminance(base_image, tile_set.tile_size)

	for b in BIOMES:
		var cfg: Dictionary = BIOMES[b]
		if cfg.has("tint") and base_image != null:
			var tint: Color = cfg["tint"]
			var block_index: int = cfg["block"]
			var tinted_source: TileSetAtlasSource = _create_tinted_atlas_source(
				base_image,
				block_index,
				tile_set.tile_size,
				tint,
				ref_luminance
			)
			var source_id: int = runtime_set.get_next_source_id()
			runtime_set.add_source(tinted_source, source_id)
			for atlas_coord: Vector2i in NEIGHBOR_TO_ATLAS.values():
				tinted_source.create_tile(atlas_coord)
			_biome_source[b] = source_id
			_biome_row_offset[b] = 0
		else:
			_biome_source[b] = SOURCE
			_biome_row_offset[b] = int(cfg["block"]) * BLOCK_HEIGHT

	return runtime_set


func _sample_reference_luminance(atlas_image: Image, cell_size: Vector2i) -> float:
	var sample_x: int = BASE_ATLAS.x * cell_size.x + cell_size.x / 2
	var sample_y: int = BASE_ATLAS.y * cell_size.y + cell_size.y / 2
	if sample_x >= 0 and sample_x < atlas_image.get_width() and sample_y >= 0 and sample_y < atlas_image.get_height():
		var px: Color = atlas_image.get_pixel(sample_x, sample_y)
		if px.a > 0.0:
			return maxf(px.get_luminance(), 0.05)
	return 0.5


func _create_tinted_atlas_source(
	atlas_image: Image,
	block_index: int,
	cell_size: Vector2i,
	tint: Color,
	ref_luminance: float
) -> TileSetAtlasSource:
	var block_w: int = BLOCK_COLS * cell_size.x
	var block_h: int = BLOCK_HEIGHT * cell_size.y
	var region := Rect2i(0, block_index * block_h, block_w, block_h)
	var block_img: Image = atlas_image.get_region(region)
	if block_img.get_format() != Image.FORMAT_RGBA8:
		block_img.convert(Image.FORMAT_RGBA8)

	for y: int in block_h:
		for x: int in block_w:
			var px: Color = block_img.get_pixel(x, y)
			if px.a <= 0.0:
				continue
			# Preserve relative shading from the land block while recoloring to the target tint.
			var shade: float = clampf(px.get_luminance() / ref_luminance, 0.0, 1.5)
			var recolored := Color(
				clampf(tint.r * shade, 0.0, 1.0),
				clampf(tint.g * shade, 0.0, 1.0),
				clampf(tint.b * shade, 0.0, 1.0),
				px.a
			)
			block_img.set_pixel(x, y, recolored)

	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(block_img)
	source.texture_region_size = cell_size
	return source


# ---- Public API ----

## Draws the whole world from scratch.
##
## Clears every layer, then draws tiles for all cells in [param world].
## Cells missing from the dictionary are treated as [constant BASE_BIOME].
##
## [param world]: [Dictionary] mapping [Vector2i] cell positions (in tile units)
## to [enum BiomeData.Biome] values.
##
## Example:
## [codeblock]
## var world := {
##     Vector2i(0, 0): BiomeData.Biome.GRASS,
##     Vector2i(1, 0): BiomeData.Biome.WATER,
## }
## dual_grid.render_world(world)
## [/codeblock]
func render_world(world: Dictionary) -> void:
	if not _ensure_initialized():
		return
	_world = world.duplicate()
	for layer in _layers:
		layer.clear()
	update_cells(world.keys())


## Merges [param cells] into the rendered world and redraws only affected display cells.
func set_cells(cells: Dictionary) -> void:
	if not _ensure_initialized():
		return
	for coord: Vector2i in cells:
		_world[coord] = cells[coord]
	update_cells(cells.keys())


## Removes [param world_cells] from the rendered world and erases or redraws affected display cells.
func erase_cells(world_cells: Array) -> void:
	if not _ensure_initialized():
		return
	for coord: Vector2i in world_cells:
		_world.erase(coord)
	update_cells(world_cells)


# Redraw only around these world cells (use this for chunks or changes later).
func update_cells(world_cells: Array) -> void:
	if not _ensure_initialized():
		return
	var todo := {}
	for c in world_cells:
		# A world cell touches 4 display cells
		for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			todo[c + o] = true
	for d in todo:
		_render_cell(d)


# ---- Internals ----

func _biome_at(c: Vector2i) -> int:
	return _world.get(c, BASE_BIOME)


func _has_loaded_neighbor(d: Vector2i) -> bool:
	return (
		_world.has(d + Vector2i(-1, -1))
		or _world.has(d + Vector2i(0, -1))
		or _world.has(d + Vector2i(-1, 0))
		or _world.has(d + Vector2i(0, 0))
	)


func _mask(d: Vector2i, biome: int) -> int:
	var fill: Dictionary = _fill[biome]
	var mask := 0
	if _biome_at(d + Vector2i(-1, -1)) in fill: mask |= 1  # TL
	if _biome_at(d + Vector2i( 0, -1)) in fill: mask |= 2  # TR
	if _biome_at(d + Vector2i(-1,  0)) in fill: mask |= 4  # BL
	if _biome_at(d + Vector2i( 0,  0)) in fill: mask |= 8  # BR
	return mask


func _render_cell(d: Vector2i) -> void:
	if not _has_loaded_neighbor(d):
		for layer: TileMapLayer in _layers:
			layer.erase_cell(d)
		return

	var covered := false
	for tier in range(_top_tier, 0, -1):
		var layer := _layers[tier]
		var drawn := false
		if not covered:
			for biome in _tier_biomes[tier]:
				var mask := _mask(d, biome)
				if mask != 0:
					var source_id: int = _biome_source[biome]
					var row_offset: int = _biome_row_offset[biome]
					var atlas: Vector2i = NEIGHBOR_TO_ATLAS[mask] + Vector2i(0, row_offset)
					layer.set_cell(d, source_id, atlas)
					drawn = true
					covered = mask == 0b1111
					break
		if not drawn:
			layer.erase_cell(d)

	if covered:
		_layers[0].erase_cell(d)
	else:
		_layers[0].set_cell(d, SOURCE, BASE_ATLAS)
