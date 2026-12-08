class_name ExpeditionRoute
extends RefCounted

## World-space trail through the five regions. The camera, NPCs and terrain all
## sample these same positions, including when a previous run seed is replayed.

const SPAWN := Vector2(158.0, 120.0)
# A 10,600 px leg gave a 4m20 survey. Longer legs and room sidings leave time
# to read the country and put the marked expedition near the six-minute target.
const STAGE_SPACING: float = 14100.0
const TILE_SIZE: int = 64


## World position of the camp (0), three waystones (1..3), or the lava beacon (4).
static func point(stage: int, seed_value: int) -> Vector2:
	var x: float = SPAWN.x + clampi(stage, 0, 4) * STAGE_SPACING
	return Vector2(x, center_y(x, seed_value))


## Two scales of bends join successive waystones. Subtracting the phase value
## at zero keeps the team's original camp coordinate stable across seeds.
static func center_y(x: float, seed_value: int) -> float:
	var phase: float = float(hash(seed_value) % 65536) * (TAU / 65536.0)
	var bend: float = phase * 1.77
	var distance: float = x - SPAWN.x
	return SPAWN.y + 365.0 * (sin(distance / 940.0 + phase) - sin(phase)) + 120.0 * (sin(distance / 415.0 + bend) - sin(bend))


## Road widens at stations and contracts between them. The minimum radius
## keeps the centerline walkable even after sampling the 64px tile grid.
static func trail_width(x: float, region: int, seed_value: int) -> float:
	var phase: float = float(hash(seed_value ^ 2711) % 65536) * (TAU / 65536.0)
	var along: float = x - SPAWN.x
	var station: float = absf(wrapf(along + STAGE_SPACING * 0.5, 0.0, STAGE_SPACING) - STAGE_SPACING * 0.5)
	var clearing: float = 1.0 - smoothstep(80.0, 390.0, station)
	return 82.0 + 14.0 * sin(along / 220.0 + phase) + clearing * (40.0 if region == 1 else 112.0)


## A weathered side track departs and returns within the grass and quarry sectors.
static func side_track_offset(x: float, stage: int) -> float:
	if stage != 0 and stage != 3:
		return 0.0
	var local_x: float = x - (SPAWN.x + stage * STAGE_SPACING)
	var t: float = clampf((local_x - 365.0) / 1090.0, 0.0, 1.0)
	return sin(t * PI) ** 2 * (-282.0 if stage == 0 else 274.0)


## The surveyed trail joins the five stations in order. Beyond it, continental
## climate and local depressions form irregular winter, wetland and volcanic pockets.
static func region_at(at: Vector2, seed_value: int) -> int:
	var phase: float = float(hash(seed_value ^ 9403) % 65536) * (TAU / 65536.0)
	var edge: float = 270.0 * sin(at.y / 530.0 + phase) + 115.0 * sin(at.y / 235.0 - phase)
	var corridor := clampi(floori((at.x - SPAWN.x + edge) / STAGE_SPACING + 0.5), 0, 4)
	var away := absf(at.y - center_y(at.x, seed_value))
	if away < 550.0:
		return corridor
	var ridge := sin(at.x / 1740.0 + phase + 1.2 * sin(at.y / 1550.0))
	var hollow := sin(at.y / 1030.0 - phase + 0.77 * sin(at.x / 1240.0))
	var remote := 0.5 + 0.25 * ridge + 0.25 * hollow
	var home_climate := 0.18 if corridor <= 1 else (0.50 if corridor == 2 else 0.83)
	var climate := lerpf(home_climate, remote, smoothstep(1450.0, 4200.0, away))
	var basin := 0.54 * sin(at.y / 277.0 + phase + at.x / 690.0) + 0.46 * sin(at.x / 574.0 - phase - at.y / 617.0)
	var pocket := smoothstep(550.0, 1110.0, away)
	if climate < 0.36:
		return 1 if lerpf(1.0 if corridor == 1 else -1.0, basin, pocket) > 0.14 else 0
	if climate > 0.64:
		return 4 if lerpf(1.0 if corridor == 4 else -1.0, basin, pocket) > 0.18 else 3
	return 2
