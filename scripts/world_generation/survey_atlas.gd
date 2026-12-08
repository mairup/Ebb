class_name SurveyAtlas
extends RefCounted

## A sheet's survey stations, settlements, trails and border crossings.
const DEN_NAMES := ["Briar Burrows", "Reed Burrows", "Rime Cavern", "Fault Hollow", "Ember Vent"]
const VILLAGE_NAMES := ["Thatcher's Market", "Stilt Market", "Whitepine Hold", "Splitstone Yard", "Ashcutters' Camp"]
const RELAY_NAMES := ["Rook Mast", "Bellwether Mast", "Last Light Station", "Switchback Repeater", "Furnace Relay"]
const REFUGE_NAMES := ["Alder Lodge", "Willow Infirmary", "Needlewatch Hut", "Old Drillhouse", "Cinder Hospice"]
const RUIN_NAMES := ["Thorn Kiln", "Spillway Kiln", "Blueglass Furnace", "Quarry Kiln", "Cinderworks"]
const OUTPOST_NAMES := ["Merrow", "Harrow", "Auburn", "Calder", "Sorrel", "Ochre", "Foxglove", "Larch", "Kestrel", "Barrow", "Burnt Oak", "Grey Heron"]
const FRONTIER_LANDMARKS := {
	&"den": ["Warren", "Burrows", "Ice Cave", "Fault", "Vent"],
	&"village": ["Cross", "Stilts", "Hold", "Yard", "Foundry"],
	&"relay": ["Mast", "Bell", "Lookout", "Aerial", "Repeater"],
	&"refuge": ["Farm", "Refuge", "Lodge", "Hut", "Hospice"],
	&"ruin": ["Limekiln", "Spillway", "Furnace", "Kiln", "Cinderworks"],
}
const TILE := ExpeditionRoute.TILE_SIZE
const TRAIL_RADIUS := 91.0 # Includes half a tile diagonal and room for the actor to steer.

var camp := ExpeditionRoute.SPAWN
var sites: Array[SurveySite] = []
var links: Array[PackedVector2Array] = []
var target: SurveySite
var bounds: Rect2
var country: CountryGeography
var port_paths: Array[PackedVector2Array] = []
var _origins := PackedInt32Array()
var _routes: Dictionary[Vector2i, int] = {}
var _directions := PackedVector2Array()
var _regions := PackedInt32Array()
var _trail_cells: Dictionary[Vector2i, bool] = {}
var _border_phase: float


func _init(world: WorldSeed, watershed: CountryGeography = null) -> void:
	country = watershed
	var rng := world.make_rng("field_sheets")
	if country != null and country.cell != Vector2i.ZERO:
		_make_frontier(rng)
		_finish_layout(world)
		return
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
		var reach := 1.0
		var spread := 1.0
		if country != null:
			reach = rng.randf_range(0.94, 1.25)
			spread = rng.randf_range(0.78, 1.55)
		var inner := _district_site(kinds[0], camp + spoke * reach * rng.randf_range(1550, 1980) + cross_vector * rng.randf_range(-170, 170), region, rng)
		var left := _district_site(kinds[1], camp + spoke * reach * rng.randf_range(2950, 3450) + cross_vector * spread * rng.randf_range(930, 1270), region, rng)
		var right := _district_site(kinds[2], camp + spoke * reach * rng.randf_range(2950, 3450) - cross_vector * spread * rng.randf_range(930, 1270), region, rng)
		var ruin := _district_site(&"ruin", camp + spoke * reach * rng.randf_range(4580, 5260) + cross_vector * spread * rng.randf_range(-590, 590), region, rng)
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
	_finish_layout(world)


func _finish_layout(world: WorldSeed) -> void:
	bounds = bounds.grow(620.0)
	if country != null:
		_make_ports(world)
		bounds = Rect2(ExpeditionRoute.SPAWN - Vector2.ONE * CountryGeography.HALF, Vector2.ONE * CountryGeography.SIDE)
	for site: SurveySite in sites:
		var apron := 390.0 if site.kind == &"ruin" else 305.0
		_stamp(site.position, site.position, apron, true)


## A field station has grown among existing settlements. Scatter them far enough
## apart to read as separate places, then join nearby settlements over a planar network.
func _make_frontier(rng: RandomNumberGenerator) -> void:
	camp += Vector2(rng.randf_range(-2200, 2200), rng.randf_range(-2200, 2200)).round()
	var name_for_camp := "%s %s" % [OUTPOST_NAMES[rng.randi_range(0, OUTPOST_NAMES.size() - 1)],
		["Field Station", "Watch", "Landing", "Depot"][rng.randi_range(0, 3)]]
	_add_site(&"camp", name_for_camp, camp, country.region_at(camp), 0)
	var kinds: Array[StringName] = []
	for i: int in 4:
		kinds.append_array([&"ruin", &"village", &"den", &"refuge" if i < 2 else &"relay"])
	var positions := PackedVector2Array([camp])
	var ruins: Array[SurveySite] = []
	while not kinds.is_empty():
		var place := Vector2.ZERO
		var best_distance := -1.0
		for attempt: int in 14:
			var candidate := ExpeditionRoute.SPAWN + Vector2(rng.randf_range(-6280, 6280), rng.randf_range(-6280, 6280)).round()
			var nearest := INF
			for previous: Vector2 in positions:
				nearest = minf(nearest, candidate.distance_squared_to(previous))
			if nearest > best_distance:
				best_distance = nearest
				place = candidate
		positions.append(place)
		var kind: StringName = kinds.pop_at(rng.randi_range(0, kinds.size() - 1))
		var site := _district_site(kind, place, country.region_at(place), rng)
		if kind == &"ruin":
			ruins.append(site)
	target = ruins[rng.randi_range(0, ruins.size() - 1)]
	var triangles := Geometry2D.triangulate_delaunay(positions)
	var edges: Dictionary[Vector2i, bool] = {}
	for t: int in range(0, triangles.size(), 3):
		for j: int in 3:
			var a := triangles[t + j]
			var b := triangles[t + (j + 1) % 3]
			edges[Vector2i(mini(a, b), maxi(a, b))] = true
	for edge: Vector2i in edges:
		var start := positions[edge.x]
		var end := positions[edge.y]
		var span := start.distance_squared_to(end)
		var nearer_to_a := 0
		var nearer_to_b := 0
		var has_detour := false
		for i: int in positions.size():
			if i == edge.x or i == edge.y:
				continue
			var close_a := start.distance_squared_to(positions[i]) < span
			var close_b := end.distance_squared_to(positions[i]) < span
			nearer_to_a += int(close_a)
			nearer_to_b += int(close_b)
			has_detour = has_detour or (close_a and close_b)
		# Keep the connected relative-neighbourhood graph and additional short local loops.
		if not has_detour or mini(nearer_to_a, nearer_to_b) < 3:
			_connect(edge.x, edge.y, rng)


func _district_site(kind: StringName, at: Vector2, region: int, rng: RandomNumberGenerator) -> SurveySite:
	at = at.round()
	if country != null:
		region = country.region_at(at)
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
	var name_for_site: String = names[region]
	if country != null and country.cell != Vector2i.ZERO:
		var first := rng.randi_range(0, OUTPOST_NAMES.size() - 1)
		for i: int in OUTPOST_NAMES.size():
			var name_index := (first + i) % OUTPOST_NAMES.size()
			name_for_site = "%s %s" % [OUTPOST_NAMES[name_index], FRONTIER_LANDMARKS[kind][region]]
			if not sites.any(func(other: SurveySite) -> bool: return other.title == name_for_site):
				break
	elif country != null:
		# Distinguish two furnace or burrow reports in the same watershed.
		var duplicates := 0
		for other: SurveySite in sites:
			if other.kind == kind and other.region == region:
				duplicates += 1
		if duplicates > 0:
			name_for_site = "%s %s" % [["", "Old", "Lower", "Upper"][duplicates], name_for_site]
	return _add_site(kind, name_for_site, at, region, danger)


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


## Each port starts at an existing inhabited site, then straightens for the last
## stretch so the stone shelf can be seen and walked from either bank.
func _make_ports(world: WorldSeed) -> void:
	var rng := world.make_rng("watershed_tracks")
	var inland := Vector2.ONE * (CountryGeography.HALF - CountryGeography.BANK_RANGE)
	for direction: Vector2i in CountryGeography.DIRECTIONS:
		for alternate: int in 2:
			var end := country.port(direction, alternate)
			var entry := end - Vector2(direction) * CountryGeography.BANK_RANGE
			var home := sites[0]
			for site: SurveySite in sites:
				if site.position.distance_squared_to(entry) < home.position.distance_squared_to(entry):
					home = site
			var tangent := home.position.direction_to(entry).orthogonal()
			var bend := rng.randf_range(185.0, 580.0) * (-1.0 if rng.randi_range(0, 1) == 0 else 1.0)
			var path := PackedVector2Array([home.position])
			for step: int in range(1, 5):
				var progress := step / 5.0
				var offset := (bend + rng.randf_range(-90, 90)) * sin(progress * PI)
				var turn := home.position.lerp(entry, progress) + tangent * offset
				path.append(turn.clamp(ExpeditionRoute.SPAWN - inland, ExpeditionRoute.SPAWN + inland).round())
			path.append(entry)
			path.append(end)
			port_paths.append(path)
			_origins.append(home.id)
			for i: int in range(1, path.size()):
				_stamp(path[i - 1], path[i], TRAIL_RADIUS, false)


func port_route(direction: Vector2i, alternate: int = 0) -> PackedVector2Array:
	var slot := CountryGeography.DIRECTIONS.find(direction) * 2 + alternate
	if alternate < 0 or alternate > 1 or slot < 0 or slot >= port_paths.size():
		return PackedVector2Array()
	return port_paths[slot].duplicate()


func port_origin(direction: Vector2i, alternate: int = 0) -> int:
	var slot := CountryGeography.DIRECTIONS.find(direction) * 2 + alternate
	return _origins[slot] if alternate in [0, 1] and slot >= 0 and slot < _origins.size() else -1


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
	if country != null:
		return country.region_at(at)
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
