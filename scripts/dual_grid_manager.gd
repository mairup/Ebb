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
	BiomeData.Biome.GRASS: Color("#5b6856"), BiomeData.Biome.WATER: Color("#344c50"),
	BiomeData.Biome.SWAMP: Color("#536357"), BiomeData.Biome.ICE: Color("#a6babb"),
	BiomeData.Biome.ROCKY: Color("#786d69"), BiomeData.Biome.LAVA: Color("#56484b"),
	BiomeData.Biome.CINDER: Color("#38363e"), BiomeData.Biome.MOLTEN: Color("#c95d36"),
	BiomeData.Biome.GRASS_TRAIL: Color("#8f876c"),
	BiomeData.Biome.SWAMP_TRAIL: Color("#7d7962"), BiomeData.Biome.ICE_TRAIL: Color("#c0c9bc"),
	BiomeData.Biome.ROCKY_TRAIL: Color("#9d8a76"), BiomeData.Biome.LAVA_TRAIL: Color("#927161"),
	BiomeData.Biome.GROVE: Color("#45574b"), BiomeData.Biome.REEDBANK: Color("#6a725d"),
	BiomeData.Biome.BLUE_ICE: Color("#7c9a9f"), BiomeData.Biome.CREVASSE: Color("#505f73"),
	BiomeData.Biome.SCREE: Color("#665b59"), BiomeData.Biome.SHALE: Color("#92857a"),
	BiomeData.Biome.BURNT_CRUST: Color("#674e4d"),
	BiomeData.Biome.RIVER_BANK: Color("#77745c"), BiomeData.Biome.SHALLOW_WATER: Color("#567979"),
	BiomeData.Biome.RIVER_FORD: Color("#788876"),
}

var _world: Dictionary = {}
var _layers: Array[TileMapLayer] = []

# The sixteen painted swatches share the display palette of the survey map.
const GROUND := preload("res://assets/backcountry_ground.png")
const PATCH_MEANS: Array[Vector3] = [
	Vector3(0.297, 0.276, 0.133), Vector3(0.264, 0.191, 0.148), Vector3(0.238, 0.190, 0.154), Vector3(0.324, 0.254, 0.185),
	Vector3(0.631, 0.661, 0.730), Vector3(0.338, 0.490, 0.585), Vector3(0.427, 0.418, 0.419), Vector3(0.345, 0.275, 0.283),
	Vector3(0.224, 0.220, 0.229), Vector3(0.258, 0.178, 0.157), Vector3(0.216, 0.192, 0.206), Vector3(0.502, 0.252, 0.162),
	Vector3(0.384, 0.317, 0.261), Vector3(0.349, 0.326, 0.304), Vector3(0.328, 0.361, 0.331), Vector3(0.139, 0.234, 0.264),
]


func _ground_material(patch: int, deposit: int, strength: float, exposure: float = 1.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/terrain_ink.gdshader")
	material.set_shader_parameter("grain", preload("res://assets/terrain_grain.png"))
	material.set_shader_parameter("painted_ground", GROUND)
	material.set_shader_parameter("atlas_cell", Vector2(patch % 4, floori(patch / 4.0)))
	material.set_shader_parameter("mean_ink", PATCH_MEANS[patch])
	material.set_shader_parameter("outdoor_ground", true)
	material.set_shader_parameter("deposit_cell", Vector2(deposit % 4, floori(deposit / 4.0)))
	material.set_shader_parameter("deposit_ink", PATCH_MEANS[deposit])
	material.set_shader_parameter("deposit_exposure", exposure)
	material.set_shader_parameter("paint_strength", strength)
	# Only compacted earth has the finer, sparse gravel. Ice and mineral
	# trails retain the size of the surrounding slabs.
	material.set_shader_parameter("worn_earth", patch == 12)
	return material


func _flow_material(kind: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/flowing_water.gdshader")
	material.set_shader_parameter("grain", preload("res://assets/terrain_grain.png"))
	material.set_shader_parameter("painted_ground", GROUND)
	material.set_shader_parameter("surface_kind", kind)
	return material


func _surface_materials() -> Dictionary[int, ShaderMaterial]:
	var surfaces: Dictionary[int, ShaderMaterial] = {}
	surfaces[BiomeData.Biome.GRASS] = _ground_material(0, 1, 0.98, 0.77)
	surfaces[BiomeData.Biome.GROVE] = _ground_material(1, 0, 0.94, 1.10)
	surfaces[BiomeData.Biome.SWAMP] = _ground_material(2, 3, 0.96, 0.88)
	surfaces[BiomeData.Biome.REEDBANK] = _ground_material(3, 2, 1.00, 0.81)
	surfaces[BiomeData.Biome.ICE] = _ground_material(4, 5, 1.19, 0.84)
	surfaces[BiomeData.Biome.BLUE_ICE] = _ground_material(5, 4, 1.04, 1.12)
	surfaces[BiomeData.Biome.CREVASSE] = surfaces[BiomeData.Biome.BLUE_ICE]
	surfaces[BiomeData.Biome.ROCKY] = _ground_material(6, 7, 1.09, 0.84)
	surfaces[BiomeData.Biome.SHALE] = _ground_material(7, 13, 1.02, 0.77)
	surfaces[BiomeData.Biome.SCREE] = _ground_material(13, 6, 0.98, 1.13)
	surfaces[BiomeData.Biome.LAVA] = _ground_material(8, 9, 1.04, 0.81)
	surfaces[BiomeData.Biome.CINDER] = _ground_material(9, 8, 1.02, 0.81)
	surfaces[BiomeData.Biome.BURNT_CRUST] = _ground_material(10, 9, 0.98, 0.85)
	surfaces[BiomeData.Biome.RIVER_BANK] = surfaces[BiomeData.Biome.SCREE]
	# Foot traffic exposes gravel, blue ice or ash between the quieter worn patches.
	surfaces[BiomeData.Biome.GRASS_TRAIL] = _ground_material(12, 13, 0.97, 0.84)
	surfaces[BiomeData.Biome.SWAMP_TRAIL] = _ground_material(12, 2, 0.98, 0.83)
	surfaces[BiomeData.Biome.ICE_TRAIL] = _ground_material(4, 5, 0.95, 0.88)
	surfaces[BiomeData.Biome.ROCKY_TRAIL] = _ground_material(13, 12, 0.96, 0.92)
	surfaces[BiomeData.Biome.LAVA_TRAIL] = _ground_material(9, 12, 0.98, 0.94)
	surfaces[BiomeData.Biome.WATER] = _flow_material(0)
	surfaces[BiomeData.Biome.SHALLOW_WATER] = _flow_material(1)
	surfaces[BiomeData.Biome.RIVER_FORD] = _flow_material(2)
	surfaces[BiomeData.Biome.MOLTEN] = _flow_material(3)
	return surfaces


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
	# The mask combines the original atlas outline with a smooth curve through
	# the same four corners. Alpha encodes a 24-pixel signed distance on each side.
	atlas.texture = preload("res://assets/terrain_shoulders.png")
	atlas.texture_region_size = team_atlas.texture_region_size
	var runtime_set := TileSet.new()
	runtime_set.tile_size = tile_set.tile_size
	runtime_set.add_source(atlas, 0)
	var materials := _surface_materials()
	for mask: int in range(1, 16):
		var uv: Vector2i = NEIGHBOR_TO_ATLAS[mask] + WHITE_BLOCK
		atlas.create_tile(uv)
		for surface: int in COLORS:
			var id: int = atlas.create_alternative_tile(uv, surface + 1)
			var color: Color = COLORS[surface]
			var data := atlas.get_tile_data(uv, id)
			data.modulate = Color(color.r / WHITE_VALUE, color.g / WHITE_VALUE, color.b / WHITE_VALUE)
			data.material = materials[surface]
	# Four sampled corners allow at most four distinct surfaces in one display cell.
	for index: int in 4:
		var layer := TileMapLayer.new()
		layer.tile_set = runtime_set
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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


## Surface under an actor's feet, or -1 outside the currently loaded chunks.
func loaded_surface(tile: Vector2i) -> int:
	return _world.get(tile, -1)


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
