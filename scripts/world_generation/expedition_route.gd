class_name ExpeditionRoute
extends RefCounted

## World-space trail through the five regions. The camera, NPCs and terrain all
## sample these same positions, including when a previous run seed is replayed.

const SPAWN := Vector2(158.0, 120.0)
const STAGE_SPACING: float = 2880.0
const TILE_SIZE: int = 64


## World position of the camp (0), three waystones (1..3), or the lava beacon (4).
static func point(stage: int, seed_value: int) -> Vector2:
	var x: float = SPAWN.x + clampi(stage, 0, 4) * STAGE_SPACING
	return Vector2(x, center_y(x, seed_value))


## The gently winding centerline also guarantees an overland route past lakes.
static func center_y(x: float, seed_value: int) -> float:
	var phase: float = float(seed_value & 65535) * (TAU / 65536.0)
	var distance: float = x - SPAWN.x
	return SPAWN.y + 240.0 * (sin(distance / 1180.0 + phase) - sin(phase)) + 74.0 * sin(distance / 480.0)


## Grasslands, Swamp, Ice, Rocky and Lava, in increasing order east from camp.
static func region_at(at: Vector2, seed_value: int) -> int:
	var phase: float = float((seed_value >> 16) & 65535) * (TAU / 65536.0)
	var edge: float = 270.0 * sin(at.y / 530.0 + phase) + 115.0 * sin(at.y / 235.0 - phase)
	return clampi(floori((at.x - SPAWN.x + edge) / STAGE_SPACING + 0.5), 0, 4)
