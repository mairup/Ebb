class_name TrailLandmark
extends Node2D

## World-space waystones and the two travelers who tend the trail.
enum Kind { STONE, BEACON, GUIDE, MEDIC, CACHE }

const INK := Color("#202b2b")
const STONE := Color("#697473")
const LIGHT := Color("#b2b5a2")
const EMBER := Color("#ffb76b")
var kind: Kind = Kind.STONE
var lit: bool = false
var phase: float = 0.0
var number: int = 0


func _ready() -> void:
	z_index = 4


func _process(delta: float) -> void:
	if get_viewport_rect().grow(180).has_point(get_global_transform_with_canvas().origin):
		phase = fmod(phase + delta * 2.4, TAU)
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, 3), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, 59 if kind == Kind.BEACON else 43, Color(0.06, 0.09, 0.10, 0.32))
	draw_set_transform(Vector2.ZERO)
	if kind == Kind.CACHE:
		draw_rect(Rect2(-29, -33, 58, 33), INK)
		draw_rect(Rect2(-25, -27, 50, 22), Color("#925e43"))
		draw_rect(Rect2(-31, -45 if lit else -37, 62, 10), INK)
		draw_rect(Rect2(-26, -43 if lit else -35, 52, 5), Color("#d0a276"))
		draw_rect(Rect2(-4, -27, 8, 18), EMBER)
		draw_rect(Rect2(-9, -21, 18, 6), EMBER)
		return
	if kind in [Kind.GUIDE, Kind.MEDIC]:
		_draw_traveler()
		return
	var scale_factor := 1.45 if kind == Kind.BEACON else 1.0
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_factor)
	draw_colored_polygon(PackedVector2Array([Vector2(-45, 0), Vector2(-40, -13), Vector2(36, -18), Vector2(47, -3), Vector2(38, 4), Vector2(-33, 6)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-29, -8), Vector2(-24, -77), Vector2(-9, -99), Vector2(13, -95), Vector2(27, -70), Vector2(31, -10), Vector2(7, -3)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-22, -13), Vector2(-18, -74), Vector2(-7, -92), Vector2(9, -89), Vector2(18, -66), Vector2(15, -12)]), STONE)
	draw_colored_polygon(PackedVector2Array([Vector2(-18, -74), Vector2(-7, -92), Vector2(9, -89), Vector2(1, -81)]), LIGHT)
	var center := Vector2(-1, -53)
	var glow := EMBER if lit else Color("#bcdbc6")
	var radius := 13.0 + (sin(phase) * 1.4 if lit else 0.0)
	if lit:
		draw_circle(center, radius * 2.2, Color(glow, 0.15))
	var diamond := PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * 9, center + Vector2.DOWN * radius, center + Vector2.LEFT * 9, center + Vector2.UP * radius])
	draw_polyline(diamond, glow, 3.2, true)
	if lit:
		draw_circle(center, 3.5, Color("#fff1b2"))
	for i: int in number:
		var x := (i - (number - 1) / 2.0) * 4.5
		draw_line(Vector2(x - 1, -28), Vector2(x, -21), LIGHT, 1.8)


func _draw_traveler() -> void:
	var cloth := Color("#b77349") if kind == Kind.GUIDE else Color("#758e94")
	var trim := Color("#d6be86") if kind == Kind.GUIDE else Color("#b9d1c6")
	draw_line(Vector2(-9, -28), Vector2(-12, -3), INK, 10)
	draw_line(Vector2(9, -28), Vector2(13, -3), INK, 10)
	draw_colored_polygon(PackedVector2Array([Vector2(-12, -63), Vector2(12, -64), Vector2(24, -39), Vector2(20, -32), Vector2(15, -34), Vector2(17, -19), Vector2(-20, -20), Vector2(-17, -38), Vector2(-24, -32), Vector2(-26, -40)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-10, -60), Vector2(9, -61), Vector2(18, -40), Vector2(11, -42), Vector2(13, -25), Vector2(-14, -25), Vector2(-11, -41), Vector2(-19, -36)]), cloth)
	draw_line(Vector2(-10, -56), Vector2(12, -35), trim, 4)
	draw_circle(Vector2(0, -72), 18, INK)
	draw_circle(Vector2(0, -71), 14, Color("#dfb78c"))
	draw_circle(Vector2(5, -71), 2.3, INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-24, -75), Vector2(-15, -81), Vector2(-8, -94), Vector2(10, -93), Vector2(16, -80), Vector2(25, -77), Vector2(17, -73)]), INK)
	draw_line(Vector2(-12, -81), Vector2(13, -80), trim, 3)
	var pole_x := 27.0
	draw_line(Vector2(pole_x, -66), Vector2(pole_x - 2, 0), INK, 4)
	var lamp := Vector2(pole_x + 6, -51 + sin(phase) * 1.2)
	draw_circle(lamp, 10, Color(EMBER, 0.2))
	draw_rect(Rect2(lamp - Vector2(4, 6), Vector2(8, 12)), EMBER)
