class_name CountryGeography
extends RefCounted

## Country coordinates are integer addresses. Actors always move in a local sheet,
## so long journeys do not accumulate floating-point position error.
const SIDE := 16384
const HALF := SIDE / 2
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const BANK_RANGE := 1120.0
const FORD_WIDTH := 154.0

var root_seed: int
var cell: Vector2i
var _temperature := FastNoiseLite.new()
var _moisture := FastNoiseLite.new()
var _relief := FastNoiseLite.new()
var _drainage := FastNoiseLite.new()
var _edges: Dictionary[Vector2i, Channel] = {}


## Both adjoining sheets build the same meandering channel and its two crossing shelves.
class Channel extends RefCounted:
	var first: float
	var second: float
	var phase: float
	var width: float
	var flow: float
	var lake_chain: bool
	var saddle: float
	var swing: float

	func _init(root: int, owner: Vector2i, vertical: bool) -> void:
		var rng := WorldSeed.new(root).make_chunk_rng("border_brook" if vertical else "border_sound", owner)
		first = float(rng.randi_range(-88, -18) * ExpeditionRoute.TILE_SIZE)
		second = float(rng.randi_range(18, 88) * ExpeditionRoute.TILE_SIZE)
		phase = rng.randf_range(-PI, PI)
		width = rng.randf_range(216.0, 306.0)
		flow = -1.0 if rng.randi_range(0, 1) == 0 else 1.0
		lake_chain = rng.randf() < 0.52
		saddle = rng.randf_range(-1000.0, 1000.0)
		swing = rng.randf_range(195.0, 450.0)

	func center(along: float) -> float:
		# Channels sweep across the sheet boundary, meeting it at the charted shelves.
		var clearance := minf(absf(along - first), absf(along - second))
		clearance = minf(clearance, absf(absf(along) - HALF))
		var meander := swing * sin(along / 1715.0 + phase) + 87.0 * sin(along / 671.0 - phase)
		return meander * smoothstep(220.0, 1180.0, clearance)

	func surface(along: float, across: float) -> int:
		var from_center := across - center(along)
		var distance := absf(from_center)
		var deep := width + 27.0 * sin(along / 680.0 + phase)
		var port := first if absf(along - first) < absf(along - second) else second
		var from_port := along - port
		var pass_distance := absf(from_port)
		if lake_chain and pass_distance > 350.0:
			# Some boundaries are kettle lakes separated by a broad, dry saddle.
			var inlet := smoothstep(520.0, 1540.0, absf(along - saddle))
			if inlet == 0.0:
				var shoulder := 960.0 - 0.7 * absf(along - saddle)
				return BiomeData.Biome.RIVER_BANK if distance < shoulder else -1
			deep *= inlet
		var bank := deep + 175.0
		var shore := deep + 95.0
		if pass_distance < 480.0:
			# Silt builds up on the two banks at different points. The surveyed
			# centerline and the approach from each adjoining sheet stay open.
			var eddy := 0.5 + 0.5 * sin(from_port / 94.0 + phase + 1.8 * signf(from_center))
			var deposit := 64.0 * eddy * (1.0 - smoothstep(FORD_WIDTH, 480.0, pass_distance))
			shore -= deposit
			deep -= 0.5 * deposit
			if distance <= shore:
				var span := from_center / shore
				var bar_center := flow * FORD_WIDTH * (0.42 * span + 0.15 * sin(PI * span))
				var bar_width := FORD_WIDTH * lerpf(0.69, 0.92, absf(span))
				var to_gravel := absf(from_port - bar_center)
				if to_gravel <= bar_width:
					return BiomeData.Biome.RIVER_FORD
				# A shallow apron slopes below the stones and keeps the full
				# width of previously charted crossings wadeable.
				if pass_distance <= FORD_WIDTH or to_gravel <= bar_width + 72.0:
					return BiomeData.Biome.SHALLOW_WATER
		if distance <= shore:
			return BiomeData.Biome.WATER if distance <= deep else BiomeData.Biome.SHALLOW_WATER
		if distance <= bank:
			return BiomeData.Biome.RIVER_BANK
		return -1


func _init(seed_value: int, address: Vector2i) -> void:
	root_seed = seed_value
	cell = address
	var country := WorldSeed.new(root_seed)
	# Coordinates are expressed in 2048-pixel units. Each weather zone spans
	# several landmarks; moisture/relief share neither the heat field nor its scale.
	_temperature.seed = country.noise_seed("country_heat")
	_moisture.seed = country.noise_seed("country_rain")
	_relief.seed = country.noise_seed("country_relief")
	_drainage.seed = country.noise_seed("country_creeks")
	_drainage.offset = Vector3(135.7, -47.2, 0)
	_temperature.frequency = 0.188
	_moisture.frequency = 0.255
	_relief.frequency = 0.345
	_drainage.frequency = 0.28
	for field: FastNoiseLite in [_temperature, _moisture, _relief, _drainage]:
		field.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		field.fractal_type = FastNoiseLite.FRACTAL_FBM
		field.fractal_octaves = 2
	for direction: Vector2i in DIRECTIONS:
		_edges[direction] = _shared_channel(root_seed, cell, direction)


static func page_seed(country_seed: int, address: Vector2i) -> int:
	if address == Vector2i.ZERO:
		return country_seed
	return WorldSeed.new(country_seed).derive_seed("country_page_%d_%d" % [address.x, address.y])


static func from_local(at: Vector2) -> Vector2i:
	return Vector2i(((at - ExpeditionRoute.SPAWN + Vector2.ONE * HALF) / SIDE).floor())


static func wrap_local(at: Vector2, shift: Vector2i) -> Vector2:
	return at - Vector2(shift) * SIDE


static func _shared_channel(country_seed: int, address: Vector2i, direction: Vector2i) -> Channel:
	var owner := address + direction if direction.x < 0 or direction.y < 0 else address
	return Channel.new(country_seed, owner, direction.x != 0)


static func crossing(country_seed: int, address: Vector2i, direction: Vector2i, alternate: int = 0) -> Vector2:
	var river := _shared_channel(country_seed, address, direction)
	return _port_position(direction, river.first if alternate == 0 else river.second)


static func _port_position(direction: Vector2i, along: float) -> Vector2:
	var tangent := Vector2.DOWN if direction.x != 0 else Vector2.RIGHT
	return ExpeditionRoute.SPAWN + Vector2(direction) * HALF + tangent * along


func port(direction: Vector2i, alternate: int) -> Vector2:
	var river := _edges[direction]
	return _port_position(direction, river.first if alternate == 0 else river.second)


func _climate_position(at: Vector2) -> Vector2:
	return (at - ExpeditionRoute.SPAWN) / 2048.0 + Vector2(cell) * (SIDE / 2048.0)


## The same physical place samples the same climate before and after a page crossing.
func region_at(at: Vector2) -> int:
	var pos := _climate_position(at)
	if pos.length_squared() < 0.36:
		return 0
	var relief := _relief.get_noise_2dv(pos)
	var heat := _temperature.get_noise_2dv(pos) - 0.16 * relief
	if heat < -0.21:
		return 2
	var rain := _moisture.get_noise_2dv(pos)
	if heat > 0.19 and rain < 0.14:
		return 4
	if rain > 0.15 and relief < 0.37:
		return 1
	if relief > 0.03 or rain < -0.19:
		return 3
	return 0


## Contours of a separate drainage field create inland streams across arbitrary angles.
func creek_surface(at: Vector2) -> int:
	var depth := absf(_drainage.get_noise_2dv(_climate_position(at)))
	if depth < 0.030:
		return BiomeData.Biome.WATER
	if depth < 0.055:
		return BiomeData.Biome.SHALLOW_WATER
	if depth < 0.079:
		return BiomeData.Biome.RIVER_BANK
	return -1


func creek_current(at: Vector2) -> Vector2:
	var pos := _climate_position(at)
	var here := _drainage.get_noise_2dv(pos)
	return Vector2(_drainage.get_noise_2dv(pos + Vector2(0, 0.01)) - here,
		here - _drainage.get_noise_2dv(pos + Vector2(0.01, 0))).normalized()


## A negative result leaves the tile to the sheet's inland terrain generator.
func border_surface(at: Vector2) -> int:
	var local := at - ExpeditionRoute.SPAWN
	var vertical := -1
	if absf(absf(local.x) - HALF) < BANK_RANGE:
		var direction := Vector2i.RIGHT if local.x > 0.0 else Vector2i.LEFT
		vertical = _edges[direction].surface(local.y, local.x - direction.x * HALF)
	if absf(absf(local.y) - HALF) < BANK_RANGE:
		var direction := Vector2i.DOWN if local.y > 0.0 else Vector2i.UP
		var horizontal := _edges[direction].surface(local.x, local.y - direction.y * HALF)
		# Two channels meet in deep water at every corner; there is no diagonal land bridge.
		if horizontal == BiomeData.Biome.WATER or vertical == -1:
			return horizontal
	return vertical


func border_current(at: Vector2) -> Vector2:
	var local := at - ExpeditionRoute.SPAWN
	var vertical := absf(local.x) > absf(local.y)
	var direction := (Vector2i.RIGHT if local.x > 0 else Vector2i.LEFT) if vertical else (Vector2i.DOWN if local.y > 0 else Vector2i.UP)
	var channel := _edges[direction]
	var along := local.y if vertical else local.x
	var slope := (channel.center(along + 12.0) - channel.center(along)) / 12.0
	var flow := Vector2(slope, 1) if vertical else Vector2(1, slope)
	return flow.normalized() * channel.flow
