class_name RoamingGround
extends RefCounted

## One finite encounter per clearing. All distances refer to feet in sheet coordinates.
## A 232 px leash leaves the full worn path, body offsets and shot radii outside combat.
const RANGE := 232.0
const TRAIL_CLEARANCE := 420.0
const CAMP_CLEARANCE := 720.0 # Includes space to walk around a civilian's station.
const SPACING := 1160.0 # Keep neighbouring fights off the same half-screen.
const TILE := SurveyAtlas.TILE
const SPECIES := [
	[&"wolf", &"spider"],
	[&"reed_heron", &"spider", &"wolf"],
	[&"arctic_wolf", &"ice_spirit", &"arctic_spider"],
	[&"shale_moth", &"rock_beetle", &"rocky_wolf", &"rocky_spider"],
	[&"lava_spirit", &"rock_beetle"]
]
# Each climate offers a local aid or a ration, never a permanent upgrade.
const SUPPLIES := [
	[&"fresh_meat", &"honeycomb"],
	[&"carrot", &"fresh_meat"],
	[&"frozen_berry", &"salted_jerky"],
	[&"garlic", &"honeycomb"],
	[&"dragon_fruit", &"salted_jerky"]
]

var feet: Vector2
var patrol: Vector2
var kind: StringName
var supply: StringName
var shy: bool


## Try the shoulders of connecting trails first, then fill gaps farther afield.
## Filter reserved camps last so adding a civilian never rerolls the rest of the sheet.
static func generate(atlas: SurveyAtlas, world: WorldSeed, sample: Callable, safe_camps: PackedVector2Array) -> Dictionary[int, RoamingGround]:
	var rng := world.make_rng("roaming_grounds")
	var trails := atlas.links + atlas.port_paths
	var homes: Dictionary[int, RoamingGround] = {}
	var inland := atlas.bounds.grow(-CountryGeography.BANK_RANGE) if atlas.country != null else atlas.bounds
	for path: PackedVector2Array in trails:
		for attempt: int in 8:
			var i := rng.randi_range(1, path.size() - 3)
			var along := path[i].lerp(path[i + 1], rng.randf())
			var side := path[i].direction_to(path[i + 1]).orthogonal()
			var point := along + side * rng.randf_range(430, 500) * (-1 if rng.randi() % 2 else 1)
			if _place(point, inland, atlas, trails, sample, homes, rng):
				break
	# One candidate per 24-tile square covers off-trail walks without crowding the screen.
	var step := 24 * TILE
	for y: int in ceili(inland.size.y / step):
		for x: int in ceili(inland.size.x / step):
			for attempt: int in 6:
				var point := inland.position + Vector2(x + rng.randf(), y + rng.randf()) * step
				if _place(point, inland, atlas, trails, sample, homes, rng):
					break
	for id: int in homes.keys():
		for camp: Vector2 in safe_camps:
			if homes[id].feet.distance_squared_to(camp) < CAMP_CLEARANCE * CAMP_CLEARANCE:
				homes.erase(id)
				break
	return homes


static func _place(point: Vector2, inland: Rect2, atlas: SurveyAtlas, trails: Array[PackedVector2Array],
		sample: Callable, homes: Dictionary[int, RoamingGround], rng: RandomNumberGenerator) -> bool:
	var tile := Vector2i((point / TILE).floor())
	var at := (Vector2(tile) + Vector2.ONE * 0.5) * TILE
	if not inland.has_point(at) or at.distance_to(atlas.camp) < 1280.0:
		return false
	for site: SurveySite in atlas.sites:
		if at.distance_to(site.position) < 800.0:
			return false
	for id: int in homes:
		if at.distance_squared_to(homes[id].feet) < SPACING * SPACING:
			return false
	if not _dry(at, sample):
		return false
	var nearest := Vector2.INF
	for path: PackedVector2Array in trails:
		for i: int in range(1, path.size()):
			var foot := Geometry2D.get_closest_point_to_segment(at, path[i - 1], path[i])
			if at.distance_squared_to(foot) < TRAIL_CLEARANCE * TRAIL_CLEARANCE:
				return false
			if at.distance_squared_to(foot) < at.distance_squared_to(nearest):
				nearest = foot
	# Walk a connected chain of tile centres to a known trail. Reject isolated islands.
	var dest := Vector2i((nearest / TILE).floor())
	var cursor := tile
	while not atlas.has_trail(cursor):
		var offset := dest - cursor
		if offset == Vector2i.ZERO:
			return false
		cursor += Vector2i(signi(offset.x), 0) if absi(offset.x) > absi(offset.y) else Vector2i(0, signi(offset.y))
		if sample.call((Vector2(cursor) + Vector2.ONE * 0.5) * TILE) in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN]:
			return false
	var stride := Vector2.RIGHT if rng.randi() % 2 else Vector2.DOWN
	if not _open_run(at, stride, sample):
		stride = stride.orthogonal()
		if not _open_run(at, stride, sample):
			return false
	var region := atlas.region_at(at)
	var ground := RoamingGround.new()
	ground.feet = at
	ground.patrol = stride * TILE * (2 if rng.randi() % 2 else -2)
	var local: Array = SPECIES[region]
	ground.kind = local[rng.randi_range(0, local.size() - 1)]
	ground.supply = SUPPLIES[region][rng.randi() % 2]
	ground.shy = rng.randf() < 0.38 # Roughly two peaceful foragers for every three sentries.
	# Reserve negative IDs for wildlife. Two nine-bit tile axes cover the entire sheet.
	var id := -1 - posmod(tile.x, 512) - 512 * posmod(tile.y, 512)
	homes[id] = ground
	return true


static func _open_run(at: Vector2, stride: Vector2, sample: Callable) -> bool:
	for i: int in [-1, 1, -2, 2]:
		if not _dry(at + stride * (i * TILE), sample):
			return false
	return true


static func _dry(at: Vector2, sample: Callable) -> bool:
	var surface: int = sample.call(at)
	return surface != BiomeData.Biome.MOLTEN and surface not in BiomeData.WET
