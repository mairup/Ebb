class_name SurveyAtlas
extends RefCounted

## Four districts share a camp. Cross-country links connect their near and far settlements.
const DEN_NAMES := ["", "Reed Burrows", "Rime Cavern", "Fault Hollow", "Ember Vent"]
const VILLAGE_NAMES := ["", "Stilt Market", "Whitepine Hold", "Splitstone Yard", "Ashcutters' Camp"]
const RELAY_NAMES := ["", "Bellwether Mast", "Last Light Station", "Switchback Repeater", "Furnace Relay"]
const REFUGE_NAMES := ["", "Willow Infirmary", "Needlewatch Hut", "Old Drillhouse", "Cinder Hospice"]
const RUIN_NAMES := ["", "Spillway Kiln", "Blueglass Furnace", "Quarry Kiln", "Cinderworks"]
const TILE := ExpeditionRoute.TILE_SIZE
const TRAIL_RADIUS := 91.0 # Includes half a tile diagonal and room for the actor to steer.

var camp := ExpeditionRoute.SPAWN
var sites: Array[SurveySite] = []
var links: Array[PackedVector2Array] = []
var target: SurveySite
var bounds: Rect2
var _routes: Dictionary[Vector2i, int] = {}
var _directions := PackedVector2Array()
var _regions := PackedInt32Array()
var _trail_cells: Dictionary[Vector2i, bool] = {}
var _border_phase: float


func _init(world: WorldSeed) -> void:
	var rng := world.make_rng("field_sheets")
	_border_phase = rng.randf_range(-PI, PI)
	var rotation := rng.randf_range(-PI, PI)
	var permutation: Array[int] = [1, 2, 3, 4]
	# Fisher-Yates with the sheet RNG keeps the deal independent of global RNG.
	for i: int in range(permutation.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := permutation[j]
		permutation[j] = permutation[i]
		permutation[i] = temp
	_regions = PackedInt32Array(permutation)
	var relay_side := rng.randi_range(0, 1)
	var inner_safe := rng.randi_range(0, 3)
	var inner_ids := PackedInt32Array()
	var left_ids := PackedInt32Array()
	var right_ids := PackedInt32Array()
	var ruins: Array[SurveySite] = []
	bounds = Rect2(camp, Vector2.ZERO)
	_add_site(&"camp", "Mara's Camp", camp, 0, 0)
	for quadrant: int in 4:
		var region := _regions[quadrant]
		var spoke := Vector2.RIGHT.rotated(rotation + quadrant * TAU / 4.0 + rng.randf_range(-0.09, 0.09))
		_directions.append(spoke)
		var cross_vector := spoke.orthogonal()
		var safe_kind := &"relay" if quadrant % 2 == relay_side else &"refuge"
		var kinds: Array[StringName] = [safe_kind, &"den", &"village"]
		# Two immediate destinations are staffed; the other two are hostile.
		var shuffle_with := rng.randi_range(1, 2) if posmod(quadrant - inner_safe, 4) >= 2 else 0
		kinds[0] = kinds[shuffle_with]
		kinds[shuffle_with] = safe_kind
		if rng.randf() < 0.5:
			var other := kinds[1]
			kinds[1] = kinds[2]
			kinds[2] = other
		var inner := _district_site(kinds[0], camp + spoke * rng.randf_range(1550, 1980) + cross_vector * rng.randf_range(-170, 170), region, rng)
		var left := _district_site(kinds[1], camp + spoke * rng.randf_range(2950, 3450) + cross_vector * rng.randf_range(930, 1270), region, rng)
		var right := _district_site(kinds[2], camp + spoke * rng.randf_range(2950, 3450) - cross_vector * rng.randf_range(930, 1270), region, rng)
		var ruin := _district_site(&"ruin", camp + spoke * rng.randf_range(4580, 5260) + cross_vector * rng.randf_range(-590, 590), region, rng)
		ruins.append(ruin)
		inner_ids.append(inner.id)
		left_ids.append(left.id)
		right_ids.append(right.id)
		_connect(0, inner.id, rng)
		_connect(inner.id, left.id, rng)
		_connect(inner.id, right.id, rng)
		_connect(left.id, ruin.id, rng)
		_connect(right.id, ruin.id, rng)
		if rng.randf() < 0.5:
			_connect(left.id, right.id, rng)
	for i: int in 4:
		var next := (i + 1) % 4
		_connect(inner_ids[i], inner_ids[next], rng)
		# Link adjacent outer shoulders in either direction without crossing the camp.
		if i % 2 == relay_side or rng.randf() < 0.5:
			_connect(right_ids[i], left_ids[next], rng)
	target = ruins[rng.randi_range(0, ruins.size() - 1)]
	bounds = bounds.grow(620.0)
	for site: SurveySite in sites:
		var apron := 390.0 if site.kind == &"ruin" else 305.0
		_stamp(site.position, site.position, apron, true)


func _district_site(kind: StringName, at: Vector2, region: int, rng: RandomNumberGenerator) -> SurveySite:
	var names: Array
	var danger := 0
	match kind:
		&"den":
			names = DEN_NAMES
			danger = rng.randi_range(1, 3)
		&"village":
			names = VILLAGE_NAMES
			danger = rng.randi_range(1, 3)
		&"ruin":
			names = RUIN_NAMES
			danger = rng.randi_range(1, 2)
		&"relay": names = RELAY_NAMES
		_: names = REFUGE_NAMES
	return _add_site(kind, names[region], at.round(), region, danger)


func _add_site(kind: StringName, title: String, at: Vector2, region: int, risk: int) -> SurveySite:
	var site := SurveySite.new()
	site.id = sites.size()
	site.kind = kind
	site.title = title
	site.position = at
	site.region = region
	site.risk = risk
	sites.append(site)
	bounds = bounds.expand(at)
	return site


func _connect(a: int, b: int, rng: RandomNumberGenerator) -> void:
	var start := sites[a].position
	var end := sites[b].position
	var side := start.direction_to(end).orthogonal()
	var curve := rng.randf_range(-285.0, 285.0)
	var path := PackedVector2Array([start])
	for i: int in range(1, 5):
		var t := i * 0.2
		var offset := sin(t * PI) * (curve + rng.randf_range(-70.0, 70.0))
		path.append((start.lerp(end, t) + side * offset).round())
	path.append(end)
	_routes[Vector2i(mini(a, b), maxi(a, b))] = links.size()
	links.append(path)
	sites[a].neighbors.append(b)
	sites[b].neighbors.append(a)
	for i: int in range(1, path.size()):
		_stamp(path[i - 1], path[i], TRAIL_RADIUS, false)


## Linked trails can be followed in either direction. A missing edge returns an empty line.
func route_between(from_id: int, to_id: int) -> PackedVector2Array:
	var edge: int = _routes.get(Vector2i(mini(from_id, to_id), maxi(from_id, to_id)), -1)
	if edge < 0:
		return PackedVector2Array()
	var path := links[edge].duplicate()
	if path[0] != sites[from_id].position:
		path.reverse()
	return path


## Exactly the cell mask used by the chunk builder. Creeks under trail tiles remain wadeable.
func has_trail(tile: Vector2i) -> bool:
	return _trail_cells.has(tile)


func is_clearing(tile: Vector2i) -> bool:
	return _trail_cells.get(tile, false)


func _stamp(a: Vector2, b: Vector2, radius: float, clearing: bool) -> void:
	var minimum := Vector2i(((a.min(b) - Vector2.ONE * radius) / TILE).floor())
	var maximum := Vector2i(((a.max(b) + Vector2.ONE * radius) / TILE).floor())
	var radius_sq := radius * radius
	for y: int in range(minimum.y, maximum.y + 1):
		for x: int in range(minimum.x, maximum.x + 1):
			var at := (Vector2(x, y) + Vector2.ONE * 0.5) * TILE
			var on_line := a if clearing else Geometry2D.get_closest_point_to_segment(at, a, b)
			if at.distance_squared_to(on_line) <= radius_sq:
				_trail_cells[Vector2i(x, y)] = clearing


## Warped watersheds give the four surrounding districts winding boundaries.
## This sampler is shared by terrain, the paper chart and the player's local weather.
func region_at(at: Vector2) -> int:
	var delta := at - camp
	delta += Vector2(sin(delta.y / 710.0 + _border_phase), sin(delta.x / 965.0 - _border_phase)) * 155.0
	if delta.length_squared() < 1140.0 * 1140.0:
		return 0
	var best := -INF
	var region := 0
	for i: int in 4:
		var projection := delta.dot(_directions[i])
		if projection > best:
			best = projection
			region = _regions[i]
	return region
