extends SceneTree

## godot --headless --path . --script res://tests/shore_contours.gd
var failures := 0


class Banks extends ChunkGenerator:
	var reads := 0
	var lava := false

	func _init() -> void:
		super(WorldSeed.new(2026))

	func sample_biome(tile: Vector2i) -> BiomeData.Biome:
		reads += 1
		if lava:
			return BiomeData.Biome.MOLTEN if tile.x == 1 else BiomeData.Biome.ROCKY
		return [BiomeData.Biome.GRASS, BiomeData.Biome.SHALLOW_WATER, BiomeData.Biome.WATER, BiomeData.Biome.RIVER_FORD][posmod(tile.x, 4)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := WorldStreamer.new()
	var grid := DualGridManager.new()
	world.dual_grid = grid
	var banks := Banks.new()
	world.generator = banks
	grid.tile_set = TileSet.new()
	grid.tile_set.tile_size = Vector2i(64, 64)
	grid.tile_set.add_source(TileSetAtlasSource.new(), 0)
	root.add_child(grid)
	var cells := {}
	for y: int in range(-4, 5):
		for x: int in range(-2, 6):
			var tile := Vector2i(x, y)
			cells[tile] = banks.sample_biome(tile)
	grid.render_world(cells)
	banks.reads = 0
	for tile: Vector2i in cells:
		if tile.x > -2 and tile.x < 5 and tile.y > -4 and tile.y < 4:
			_check(world.sample_surface((Vector2(tile) + Vector2.ONE * 0.5) * 64.0) == cells[tile], "cell centre %s" % tile)
	_check(world.sample_surface(Vector2(57, 64)) == BiomeData.Biome.GRASS, "dry lip")
	_check(world.sample_surface(Vector2(59, 64)) == BiomeData.Biome.SHALLOW_WATER, "inset waterline")
	_check(world.sample_surface(Vector2(70, -70)) == BiomeData.Biome.GRASS, "projecting bank at negative y")
	_check(world.sample_surface(Vector2(76, -70)) == BiomeData.Biome.SHALLOW_WATER, "water beyond projecting bank")
	for y: int in [-160, -96, -32, 32, 96, 160]:
		for x: int in range(40, 88, 2):
			_check(world.sample_surface(Vector2(x, y - 0.01)) == world.sample_surface(Vector2(x, y + 0.01)), "join at %s" % Vector2i(x, y))
	_check(banks.reads == 0, "loaded contours use cached samples")

	var positions := [Vector2(59, 64), Vector2(70, -70), Vector2(125, 64), Vector2(182, 64), Vector2(211, 64)]
	var expected: Array[int] = []
	for at: Vector2 in positions:
		expected.append(world.sample_surface(at))
	grid.erase_cells([Vector2i(1, 0), Vector2i(1, 1)])
	for i: int in positions.size():
		_check(world.sample_surface(positions[i]) == expected[i], "partially streamed bank")
		_check(world.sample_surface(positions[i] + Vector2.RIGHT * CountryGeography.SIDE) == expected[i], "unloaded adjacent page")
	_check(banks.reads > 0, "missing corners use the generator")

	banks.lava = true
	for tile: Vector2i in cells:
		cells[tile] = banks.sample_biome(tile)
	grid.render_world(cells)
	_check(world.sample_surface(Vector2(57, 64)) == BiomeData.Biome.ROCKY, "solid basalt")
	_check(world.sample_surface(Vector2(59, 64)) == BiomeData.Biome.MOLTEN, "molten lip")
	# Four different corners around a junction. The water stops below halfway
	# down the quad. The remaining shore is solid on the left, molten on the right.
	grid.set_cells({Vector2i(0, 0): BiomeData.Biome.WATER, Vector2i(1, 0): BiomeData.Biome.RIVER_FORD,
		Vector2i(0, 1): BiomeData.Biome.GRASS, Vector2i(1, 1): BiomeData.Biome.MOLTEN})
	_check(world.sample_surface(Vector2(57, 64)) == BiomeData.Biome.GRASS, "solid side of four-way contact")
	_check(world.sample_surface(Vector2(64, 64)) == BiomeData.Biome.MOLTEN, "molten side of four-way contact")
	# Diagonally opposed deep corners each keep their own centre.
	grid.set_cells({Vector2i(0, 0): BiomeData.Biome.WATER, Vector2i(1, 0): BiomeData.Biome.RIVER_FORD,
		Vector2i(0, 1): BiomeData.Biome.RIVER_FORD, Vector2i(1, 1): BiomeData.Biome.WATER})
	_check(world.sample_surface(Vector2(64, 64)) == BiomeData.Biome.WATER, "deep side of diagonal saddle")
	_check(world.sample_surface(Vector2(80, 48)) == BiomeData.Biome.RIVER_FORD, "ford side of diagonal saddle")
	# Two tiles share a bank/shallow edge. Adding grass to the far left can
	# only affect that side's interior. The bank remains solid at the waterline.
	grid.set_cells({Vector2i(0, 0): BiomeData.Biome.GRASS, Vector2i(0, 1): BiomeData.Biome.GRASS,
		Vector2i(1, 0): BiomeData.Biome.RIVER_BANK, Vector2i(1, 1): BiomeData.Biome.SHALLOW_WATER,
		Vector2i(2, 0): BiomeData.Biome.RIVER_BANK, Vector2i(2, 1): BiomeData.Biome.RIVER_BANK})
	var left := grid._layers[1].get_cell_tile_data(Vector2i(1, 1))
	var right := grid._layers[0].get_cell_tile_data(Vector2i(2, 1))
	# Left support TL/TR/BL = 7 and bank coat TR = 2. At the shared edge, both
	# reduce to TR, giving full bank coverage just like the right underpainting.
	_check(roundi(left.modulate.a * 255.0) == 0x72 and is_equal_approx(right.modulate.a, 1.0), "shared bank colour at a third material")
	# The shared edge is grass to bank. Rocky ground on the two far-left
	# corners has zero weight anywhere along this edge on either side.
	grid.set_cells({Vector2i(0, 0): BiomeData.Biome.ROCKY, Vector2i(0, 1): BiomeData.Biome.ROCKY,
		Vector2i(1, 0): BiomeData.Biome.GRASS, Vector2i(1, 1): BiomeData.Biome.RIVER_BANK,
		Vector2i(2, 0): BiomeData.Biome.GRASS, Vector2i(2, 1): BiomeData.Biome.RIVER_BANK})
	var rock := grid._layers[1].get_cell_tile_data(Vector2i(1, 1))
	var left_bank := grid._layers[2].get_cell_tile_data(Vector2i(1, 1))
	var right_bank := grid._layers[1].get_cell_tile_data(Vector2i(2, 1))
	_check(roundi(rock.modulate.a * 255.0) == 0x75, "distant rock contributes no paint to the shared edge")
	_check(roundi(left_bank.modulate.a * 255.0) == 0xf8 and roundi(right_bank.modulate.a * 255.0) == 0xfc, "grass and gravel agree across the shared edge")
	grid.free()
	world.free()
	print("Shore contours and streamed movement samples: %d failures." % failures)
	quit(1 if failures else 0)


func _check(passed: bool, detail: String) -> void:
	if not passed:
		failures += 1
		push_error(detail)
