class_name DualGridManager
extends Node2D

@export var tile_set: TileSet

const BASE_BIOME := BiomeData.Biome.GRASS
# Four bits describe one surface at the four surrounding cell centres.
const ALL_CORNERS := 15
# Water stores two bits per corner: dry, shallow, deep, or ford.
enum River { DRY, SHALLOW, DEEP, FORD }
const WATER_SOURCE := 1
# Ground colors are intentionally quieter than enemies, blood shots and the beacon.
const COLORS := {
	BiomeData.Biome.GRASS: Color("#648948"), BiomeData.Biome.WATER: Color("#344c50"),
	BiomeData.Biome.SWAMP: Color("#436950"), BiomeData.Biome.ICE: Color("#a6babb"),
	BiomeData.Biome.ROCKY: Color("#786d69"), BiomeData.Biome.LAVA: Color("#56484b"),
	BiomeData.Biome.CINDER: Color("#38363e"), BiomeData.Biome.MOLTEN: Color("#c95d36"),
	BiomeData.Biome.GRASS_TRAIL: Color("#a58b5d"),
	BiomeData.Biome.SWAMP_TRAIL: Color("#907c60"), BiomeData.Biome.ICE_TRAIL: Color("#d4cebb"),
	BiomeData.Biome.ROCKY_TRAIL: Color("#b19269"), BiomeData.Biome.LAVA_TRAIL: Color("#a37554"),
	BiomeData.Biome.GROVE: Color("#365f44"), BiomeData.Biome.REEDBANK: Color("#899553"),
	BiomeData.Biome.BLUE_ICE: Color("#7c9a9f"), BiomeData.Biome.CREVASSE: Color("#505f73"),
	BiomeData.Biome.SCREE: Color("#665b59"), BiomeData.Biome.SHALE: Color("#92857a"),
	BiomeData.Biome.BURNT_CRUST: Color("#674e4d"),
	BiomeData.Biome.RIVER_BANK: Color("#77745c"), BiomeData.Biome.SHALLOW_WATER: Color("#567979"),
	BiomeData.Biome.RIVER_FORD: Color("#788876"),
}

var _world: Dictionary = {}
var _layers: Array[TileMapLayer] = []
# Only mixed shores, lava margins and unfinished chunk borders need sub-tile queries.
var _contacts: Dictionary[Vector2i, Vector4i] = {}
const CORNER_CELLS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i.UP, Vector2i.LEFT, Vector2i.ZERO]

# The sixteen painted swatches share the display palette of the survey map.
const FIELD_BRUSH := preload("res://assets/trail_brush.png")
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
	material.set_shader_parameter("field_brush", FIELD_BRUSH)
	material.set_shader_parameter("growing", patch < 4)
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
	surfaces[BiomeData.Biome.GRASS] = _ground_material(0, 1, 0.69, 0.77)
	surfaces[BiomeData.Biome.GROVE] = _ground_material(1, 0, 0.63, 1.34)
	surfaces[BiomeData.Biome.SWAMP] = _ground_material(2, 3, 0.68, 1.09)
	surfaces[BiomeData.Biome.REEDBANK] = _ground_material(3, 2, 0.67, 0.68)
	surfaces[BiomeData.Biome.ICE] = _ground_material(4, 5, 0.94, 0.84)
	surfaces[BiomeData.Biome.BLUE_ICE] = _ground_material(5, 4, 0.93, 1.12)
	surfaces[BiomeData.Biome.CREVASSE] = surfaces[BiomeData.Biome.BLUE_ICE]
	surfaces[BiomeData.Biome.ROCKY] = _ground_material(6, 7, 0.83, 0.84)
	surfaces[BiomeData.Biome.SHALE] = _ground_material(7, 13, 0.85, 0.77)
	surfaces[BiomeData.Biome.SCREE] = _ground_material(13, 6, 0.82, 1.13)
	surfaces[BiomeData.Biome.LAVA] = _ground_material(8, 9, 1.04, 0.81)
	surfaces[BiomeData.Biome.CINDER] = _ground_material(9, 8, 1.02, 0.81)
	surfaces[BiomeData.Biome.BURNT_CRUST] = _ground_material(10, 9, 0.98, 0.85)
	surfaces[BiomeData.Biome.RIVER_BANK] = surfaces[BiomeData.Biome.SCREE]
	# Foot traffic exposes gravel, blue ice or ash between the quieter worn patches.
	surfaces[BiomeData.Biome.GRASS_TRAIL] = _ground_material(12, 13, 0.97, 0.84)
	surfaces[BiomeData.Biome.SWAMP_TRAIL] = _ground_material(12, 2, 0.98, 0.83)
	surfaces[BiomeData.Biome.ICE_TRAIL] = _ground_material(4, 5, 0.68, 0.87)
	surfaces[BiomeData.Biome.ROCKY_TRAIL] = _ground_material(13, 12, 0.96, 0.92)
	surfaces[BiomeData.Biome.LAVA_TRAIL] = _ground_material(9, 12, 0.98, 0.94)
	surfaces[BiomeData.Biome.WATER] = _flow_material(0)
	surfaces[BiomeData.Biome.MOLTEN] = _flow_material(3)
	for trail: int in BiomeData.TRAILS:
		surfaces[trail].set_shader_parameter("walked_path", true)
	return surfaces


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> bool:
	if not _layers.is_empty():
		return true
	if tile_set == null or not tile_set.has_source(0):
		push_error("DualGridManager requires the terrain atlas.")
		return false
	# Each white tile represents one support mask, keeping surface alternatives
	# below Godot's reserved flip bits. A vertex alpha byte carries both masks.
	var blank := Image.create_empty(tile_set.tile_size.x * ALL_CORNERS, tile_set.tile_size.y, false, Image.FORMAT_RGBA8)
	blank.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(blank)
	var ground := TileSetAtlasSource.new()
	ground.texture_region_size = tile_set.tile_size
	ground.texture = texture
	var river := TileSetAtlasSource.new()
	river.texture_region_size = tile_set.tile_size
	river.texture = texture
	var runtime_set := TileSet.new()
	runtime_set.tile_size = tile_set.tile_size
	runtime_set.add_source(ground, 0)
	runtime_set.add_source(river, WATER_SOURCE)
	river.create_tile(Vector2i.ZERO)
	var materials := _surface_materials()
	for support: int in range(1, ALL_CORNERS + 1):
		var coords := Vector2i(support - 1, 0)
		ground.create_tile(coords)
		for coat: int in range(1, ALL_CORNERS + 1):
			if (support & coat) != coat:
				continue
			var encoded := (support << 4) | coat
			for surface: int in materials:
				if surface == BiomeData.Biome.WATER:
					continue
				var id := ground.create_alternative_tile(coords, _ground_variant(surface, coat))
				var color: Color = COLORS[surface]
				var data := ground.get_tile_data(coords, id)
				data.modulate = Color(color, float(encoded) / 255.0)
				data.material = materials[surface]
	for state: int in range(1, 256):
		var id := river.create_alternative_tile(Vector2i.ZERO, state)
		var data := river.get_tile_data(Vector2i.ZERO, id)
		data.modulate = _river_masks(state)
		data.material = materials[BiomeData.Biome.WATER]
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


func _ground_variant(surface: int, mask: int) -> int:
	return (surface << 4) | mask


func _river_corner(surface: int) -> River:
	match surface:
		BiomeData.Biome.WATER: return River.DEEP
		BiomeData.Biome.SHALLOW_WATER: return River.SHALLOW
		BiomeData.Biome.RIVER_FORD: return River.FORD
		_: return River.DRY


func _river_masks(state: int) -> Color:
	var wet := 0
	var deep := 0
	var ford := 0
	for corner: int in 4:
		var kind := (state >> (corner * 2)) & 3
		if kind != River.DRY:
			wet |= 1 << corner
		if kind == River.DEEP:
			deep |= 1 << corner
		elif kind == River.FORD:
			ford |= 1 << corner
	return Color(float(wet) / ALL_CORNERS, float(deep) / ALL_CORNERS, float(ford) / ALL_CORNERS)


## Draws all surfaces in [param world] from scratch.
func render_world(world: Dictionary) -> void:
	if not _ensure_initialized():
		return
	_world = world.duplicate()
	_contacts.clear()
	for layer: TileMapLayer in _layers:
		layer.clear()
	update_cells(world.keys())


## Surface under an actor's feet, or -1 outside the currently loaded chunks.
func loaded_surface(tile: Vector2i) -> int:
	return _world.get(tile, -1)


## A foot, projectile or pickup uses the same four samples as the visible bank.
func surface_at(local_at: Vector2, generator: ChunkGenerator) -> BiomeData.Biome:
	var tile := ChunkGenerator.world_pos_to_tile(local_at, tile_set.tile_size)
	var loaded := loaded_surface(tile)
	var grid_position := local_at / Vector2(tile_set.tile_size) + Vector2.ONE * 0.5
	var cell := Vector2i(grid_position.floor())
	if loaded >= 0 and not _contacts.has(cell):
		return loaded as BiomeData.Biome
	var samples: Vector4i = _contacts.get(cell, Vector4i(-1, -1, -1, -1))
	for i: int in 4:
		if samples[i] < 0:
			samples[i] = generator.sample_biome(cell + CORNER_CELLS[i])
	var nearest := int(tile.x == cell.x) + 2 * int(tile.y == cell.y)
	var base := samples[nearest]
	if samples.x == samples.y and samples.x == samples.z and samples.x == samples.w:
		return base as BiomeData.Biome
	var uv := _contour_uv(grid_position - Vector2(cell), local_at)
	var weights := Vector4((1.0 - uv.x) * (1.0 - uv.y), uv.x * (1.0 - uv.y), (1.0 - uv.x) * uv.y, uv.x * uv.y)
	var wet := 0.0
	var deep := 0.0
	var ford := 0.0
	var molten := 0.0
	var nearest_dry := base
	var dry_weight := -1.0
	for i: int in 4:
		var kind := _river_corner(samples[i])
		var weight := weights[i]
		if kind != River.DRY:
			wet += weight
			if kind == River.DEEP:
				deep += weight
			elif kind == River.FORD:
				ford += weight
		elif samples[i] == BiomeData.Biome.MOLTEN:
			molten += weight
		elif weight > dry_weight:
			nearest_dry = samples[i]
			dry_weight = weight
	if wet >= 0.5:
		if ford >= wet * 0.5:
			return BiomeData.Biome.RIVER_FORD
		if deep >= wet * 0.5:
			return BiomeData.Biome.WATER
		return BiomeData.Biome.SHALLOW_WATER
	if molten >= (1.0 - wet) * 0.5:
		return BiomeData.Biome.MOLTEN
	if _river_corner(base) != River.DRY or base == BiomeData.Biome.MOLTEN:
		return nearest_dry as BiomeData.Biome
	return base as BiomeData.Biome


## Mirrors contour_uv in survey_pigment.gdshaderinc. The bend vanishes at cell
## centres and repeats with the 16384-pixel expedition sheet.
static func _contour_uv(uv: Vector2, at: Vector2) -> Vector2:
	var phase := at * (TAU / 1024.0)
	var bend := Vector2(
		0.14 * sin(3.0 * phase.y + sin(phase.x + phase.y)) + 0.065 * sin(8.0 * phase.y + 2.0 * phase.x),
		0.14 * sin(3.0 * phase.x - sin(phase.y)) + 0.065 * sin(8.0 * phase.x + 2.0 * phase.y + 2.7))
	var envelope := 4.0 * uv * (Vector2.ONE - uv)
	return uv + bend * envelope * envelope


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
		_contacts.erase(cell)
		if tl >= 0:
			var river := _river_corner(tl)
			if river == River.DRY:
				_layers[0].set_cell(cell, 0, Vector2i(ALL_CORNERS - 1, 0), _ground_variant(tl, ALL_CORNERS))
			else:
				# 0b01010101 repeats the same two-bit state in all four corners.
				_layers[0].set_cell(cell, WATER_SOURCE, Vector2i.ZERO, river * 85)
			count = 1
	else:
		var masks: Dictionary[int, int] = {}
		var wet_state := 0
		var ordinary := 0
		var molten := 0
		var samples: Array[int] = [tl, tr, bl, br]
		for corner: int in samples.size():
			var surface := samples[corner]
			var river := _river_corner(surface)
			if river != River.DRY:
				wet_state |= river << (2 * corner)
				continue
			var biome: int = BASE_BIOME if surface < 0 else surface
			if biome == BiomeData.Biome.MOLTEN:
				molten |= 1 << corner
			else:
				ordinary |= 1 << corner
				masks[biome] = masks.get(biome, 0) | (1 << corner)
		var biomes: Array[int] = masks.keys()
		biomes.sort()
		if wet_state != 0 or molten != 0 or samples.has(-1):
			_contacts[cell] = Vector4i(tl, tr, bl, br)
		else:
			_contacts.erase(cell)
		# Only a material's own corners supply paint. Normalize over those
		# corners and the coats beneath, so a far corner vanishes at a shared edge.
		var painted := 0
		for biome: int in biomes:
			painted |= masks[biome]
			var coat := ALL_CORNERS if count == 0 else masks[biome]
			var support := ALL_CORNERS if count == 0 else painted
			_layers[count].set_cell(cell, 0, Vector2i(support - 1, 0), _ground_variant(biome, coat))
			count += 1
		# Normalizing each coat by its available ground keeps its edge independent
		# of the other tile's far corners. Water then covers the finished bank.
		if molten != 0:
			var coat := ALL_CORNERS if count == 0 else molten
			var support := ALL_CORNERS if count == 0 else (ordinary | molten)
			_layers[count].set_cell(cell, 0, Vector2i(support - 1, 0), _ground_variant(BiomeData.Biome.MOLTEN, coat))
			count += 1
		if wet_state != 0:
			_layers[count].set_cell(cell, WATER_SOURCE, Vector2i.ZERO, wet_state)
			count += 1
	for index: int in range(count, _layers.size()):
		_layers[index].erase_cell(cell)
