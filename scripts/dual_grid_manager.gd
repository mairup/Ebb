class_name DualGridManager
extends Node2D

@export var tile_set: TileSet

const BASE_BIOME := BiomeData.Biome.GRASS
# The team's white atlas block supplies a paintable mask for each corner combination.
const WHITE_BLOCK := Vector2i(0, 4)
const WHITE_VALUE: float = 222.0 / 255.0
const NEIGHBOR_TO_ATLAS := [
	Vector2i.ZERO, Vector2i(3, 3), Vector2i(0, 2), Vector2i(1, 2),
	Vector2i(0, 0), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 1),
	Vector2i(1, 3), Vector2i(0, 1), Vector2i(1, 0), Vector2i(2, 2),
	Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)
]
# Ground colors are intentionally quieter than enemies, blood shots and the beacon.
const COLORS := {
	BiomeData.Biome.GRASS: Color("#799373"), BiomeData.Biome.WATER: Color("#547c83"),
	BiomeData.Biome.SWAMP: Color("#5e7d72"), BiomeData.Biome.ICE: Color("#bdcfd0"),
	BiomeData.Biome.ROCKY: Color("#918982"), BiomeData.Biome.LAVA: Color("#75585d"),
	BiomeData.Biome.CINDER: Color("#57464f"), BiomeData.Biome.MOLTEN: Color("#db774e"),
	BiomeData.Biome.GRASS_TRAIL: Color("#a49d7f"),
	BiomeData.Biome.SWAMP_TRAIL: Color("#898d75"), BiomeData.Biome.ICE_TRAIL: Color("#a6bac0"),
	BiomeData.Biome.ROCKY_TRAIL: Color("#ae9d87"), BiomeData.Biome.LAVA_TRAIL: Color("#9b7770"),
}

var _world: Dictionary = {}
var _layers: Array[TileMapLayer] = []


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> bool:
	if not _layers.is_empty():
		return true
	if tile_set == null or not tile_set.has_source(0):
		push_error("DualGridManager requires the terrain atlas.")
		return false
	var team_atlas := tile_set.get_source(0) as TileSetAtlasSource
	var atlas := TileSetAtlasSource.new()
	atlas.texture = team_atlas.texture
	atlas.texture_region_size = team_atlas.texture_region_size
	var runtime_set := TileSet.new()
	runtime_set.tile_size = tile_set.tile_size
	runtime_set.add_source(atlas, 0)
	for mask: int in range(1, 16):
		var uv: Vector2i = NEIGHBOR_TO_ATLAS[mask] + WHITE_BLOCK
		atlas.create_tile(uv)
		for surface: int in COLORS:
			var id: int = atlas.create_alternative_tile(uv, surface + 1)
			var color: Color = COLORS[surface]
			atlas.get_tile_data(uv, id).modulate = Color(color.r / WHITE_VALUE, color.g / WHITE_VALUE, color.b / WHITE_VALUE)
	# Four sampled corners allow at most four distinct surfaces in one display cell.
	for index: int in 4:
		var layer := TileMapLayer.new()
		layer.tile_set = runtime_set
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.collision_enabled = false
		layer.navigation_enabled = false
		layer.position = -Vector2(tile_set.tile_size) / 2.0
		add_child(layer)
		move_child(layer, index)
		_layers.append(layer)
	return true


## Draws all surfaces in [param world] from scratch.
func render_world(world: Dictionary) -> void:
	if not _ensure_initialized():
		return
	_world = world.duplicate()
	for layer: TileMapLayer in _layers:
		layer.clear()
	update_cells(world.keys())


## Merges loaded cells and repaints affected corners, including chunk boundaries.
func set_cells(cells: Dictionary) -> void:
	if not _ensure_initialized():
		return
	_world.merge(cells, true)
	update_cells(cells.keys())


## Erases unloaded cells and repairs the border of surviving chunks.
func erase_cells(world_cells: Array) -> void:
	if not _ensure_initialized():
		return
	for coord: Vector2i in world_cells:
		_world.erase(coord)
	update_cells(world_cells)


func update_cells(world_cells: Array) -> void:
	if not _ensure_initialized():
		return
	var touched: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in world_cells:
		touched[cell] = true
		touched[cell + Vector2i.RIGHT] = true
		touched[cell + Vector2i.DOWN] = true
		touched[cell + Vector2i.ONE] = true
	for cell: Vector2i in touched:
		_render_cell(cell)


func _render_cell(cell: Vector2i) -> void:
	var tl: int = _world.get(cell - Vector2i.ONE, -1)
	var tr: int = _world.get(cell + Vector2i.UP, -1)
	var bl: int = _world.get(cell + Vector2i.LEFT, -1)
	var br: int = _world.get(cell, -1)
	var count: int = 0
	if tl == tr and tl == bl and tl == br:
		if tl >= 0:
			_layers[0].set_cell(cell, 0, NEIGHBOR_TO_ATLAS[15] + WHITE_BLOCK, tl + 1)
			count = 1
	else:
		var masks: Dictionary[int, int] = {}
		var bit: int = 1
		for surface: int in [tl, tr, bl, br]:
			var biome: int = BASE_BIOME if surface < 0 else surface
			masks[biome] = masks.get(biome, 0) | bit
			bit <<= 1
		var biomes: Array[int] = masks.keys()
		biomes.sort()
		for biome: int in biomes:
			var mask: int = 15 if count == 0 else masks[biome]
			_layers[count].set_cell(cell, 0, NEIGHBOR_TO_ATLAS[mask] + WHITE_BLOCK, biome + 1)
			count += 1
	for index: int in range(count, _layers.size()):
		_layers[index].erase_cell(cell)
