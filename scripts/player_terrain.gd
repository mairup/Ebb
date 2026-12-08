extends RefCounted

## Constrains foot movement on the same 64-pixel surface grid used by the world.
const TILE: float = ExpeditionRoute.TILE_SIZE
const STEP := TILE / 4.0
var _query: Callable
var _last_safe: Vector2
var _has_safe: bool = false
var _searched_spawn: bool = false
var surface: BiomeData.Biome = BiomeData.Biome.GRASS
var touched_lava: bool = false
var touched_deep: bool = false


func bind(sample_surface: Callable) -> void:
	_query = sample_surface
	_has_safe = false
	_searched_spawn = false


func is_wading() -> bool:
	return surface == BiomeData.Biome.SHALLOW_WATER or surface == BiomeData.Biome.RIVER_FORD


func _sample(at: Vector2) -> BiomeData.Biome:
	return _query.call(at) if _query.is_valid() else BiomeData.Biome.GRASS


func _blocked(kind: BiomeData.Biome) -> bool:
	return kind in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN, BiomeData.Biome.CAVE_WALL]


## Restore a displaced actor to a bank, including when a scene starts inside water.
func settle(at: Vector2) -> Vector2:
	surface = _sample(at)
	if _blocked(surface):
		if _has_safe:
			at = _last_safe
		elif not _searched_spawn:
			_searched_spawn = true
			at = _nearby_bank(at)
		surface = _sample(at)
	if not _blocked(surface):
		_last_safe = at
		_has_safe = true
	return at


func _nearby_bank(at: Vector2) -> Vector2:
	# Only used for a bad external spawn with no safe history. A generated river
	# has a shallow margin; search outward before allowing a stranded actor to exit.
	var center := (at / TILE).floor() * TILE + Vector2.ONE * (TILE / 2.0)
	for ring: int in range(1, 13):
		var closest := Vector2.INF
		for x: int in range(-ring, ring + 1):
			for y: int in range(-ring, ring + 1):
				if absi(x) != ring and absi(y) != ring:
					continue
				var sample_at := center + Vector2(x, y) * TILE
				if at.distance_squared_to(sample_at) < at.distance_squared_to(closest) and not _blocked(_sample(sample_at)):
					closest = sample_at
		if closest.is_finite():
			return closest
	return at


## Sweep each axis in short steps so fast rolls and shoves still slide along banks.
func permitted_motion(from: Vector2, motion: Vector2) -> Vector2:
	touched_lava = false
	touched_deep = false
	if not _query.is_valid() or motion.is_zero_approx():
		return motion
	var steps := maxi(1, ceili(motion.length() / STEP))
	var part := motion / steps
	var at := from
	for i: int in steps:
		if part.x != 0.0:
			var across := at + Vector2(part.x, 0)
			if _can_enter(across):
				at = across
		if part.y != 0.0:
			var along := at + Vector2(0, part.y)
			if _can_enter(along):
				at = along
	return at - from


func _can_enter(at: Vector2) -> bool:
	var kind := _sample(at)
	touched_lava = touched_lava or kind == BiomeData.Biome.MOLTEN
	touched_deep = touched_deep or kind == BiomeData.Biome.WATER
	# Only a malformed spawn entirely surrounded by blocked cells may move until
	# finding its first bank. Normal movement always has a recorded safe position.
	return not _blocked(kind) or not _has_safe
