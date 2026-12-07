class_name TrailLandmark
extends Node2D

## World-space waystones and the two travelers who tend the trail.
enum Kind { STONE, REMAINS, GUIDE, MEDIC, CACHE, FIELD_CASE, RECEIVER }

const INK := Color("#202b2b")
const STONE := Color("#697473")
const LIGHT := Color("#b2b5a2")
const EMBER := Color("#ffb76b")
var kind: Kind = Kind.STONE
var lit: bool = false
var phase: float = 0.0
var number: int = 0
var signal_lamp: PointLight2D


func _ready() -> void:
	z_index = 4


func _process(delta: float) -> void:
	if get_viewport_rect().grow(180).has_point(get_global_transform_with_canvas().origin):
		phase = fmod(phase + delta * 2.4, TAU)
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, 3), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, 59 if kind == Kind.REMAINS else 43, Color(0.06, 0.09, 0.10, 0.32))
	draw_set_transform(Vector2.ZERO)
	if kind == Kind.REMAINS:
		_draw_kiln()
		return
	if kind == Kind.RECEIVER:
		_draw_receiver()
		return
	if kind == Kind.FIELD_CASE:
		_draw_case()
		return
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


## An abandoned loading crane is visible above the slag. The cuff is the same ochre as the field report.
func _draw_kiln() -> void:
	var soot := Color("#272626")
	var iron := Color("#74635a")
	draw_colored_polygon(PackedVector2Array([Vector2(-99, 4), Vector2(-85, -30), Vector2(-39, -42), Vector2(18, -34), Vector2(82, -17), Vector2(110, 8), Vector2(45, 19), Vector2(-74, 15)]), soot)
	for i: int in 3:
		for j: int in 4:
			var brick := Rect2(-72 + j * 31 + (i % 2) * 7, -22 - i * 13, 30, 12)
			draw_rect(brick, Color("#6a5044") if (j + i) % 3 == 0 else Color("#4c403b"))
	draw_line(Vector2(-48, -12), Vector2(-55, -129), soot, 16)
	draw_line(Vector2(-56, -125), Vector2(43, -101), iron, 9)
	draw_line(Vector2(-49, -74), Vector2(15, -107), soot, 6)
	draw_line(Vector2(38, -100), Vector2(28, -50), Color("#aaa69a"), 2)
	draw_arc(Vector2(28, -48), 6, 0.1, 2.8, 8, iron, 3)
	var sleeve := PackedVector2Array([Vector2(-4, -15), Vector2(13, -31), Vector2(25, -46), Vector2(41, -38), Vector2(34, -22), Vector2(17, -10), Vector2(2, -7)])
	draw_colored_polygon(sleeve, Color("#bf975e"))
	for i: int in 3:
		draw_line(Vector2(20 - i * 5, -31 + i * 5), Vector2(31 - i * 5, -25 + i * 5), Color("#e6d9b8"), 4)
	draw_line(Vector2(-2, -12), Vector2(-17, -9), Color("#ba8b73"), 7)
	for i: int in 4:
		draw_line(Vector2(-14, -12 + i * 2), Vector2(-22 + absi(i - 1) * 2, -14 + i * 3), Color("#d5aa8b"), 2)


func _draw_case() -> void:
	# The survey satchel is propped against a snapped, orange-tagged line stake.
	draw_line(Vector2(-31, 0), Vector2(-42, -63), INK, 9.0)
	draw_line(Vector2(-39, -57), Vector2(-21, -54), Color("#d58253"), 6.0)
	var strap := PackedVector2Array([Vector2(-30, -14), Vector2(-26, -42), Vector2(-14, -51), Vector2(8, -49), Vector2(22, -27)])
	draw_polyline(strap, INK, 7.0)
	draw_polyline(strap, Color("#997755"), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(-36, -22), Vector2(-22, -35), Vector2(32, -32), Vector2(41, -11), Vector2(32, 0), Vector2(-27, 3)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-31, -22), Vector2(-12, -30), Vector2(28, -27), Vector2(33, -10), Vector2(26, -4), Vector2(-24, -2)]), Color("#815640"))
	draw_line(Vector2(-21, -18), Vector2(28, -19), Color("#3d342d"), 5.0)
	for x: int in [-15, 18]:
		draw_rect(Rect2(x, -25, 4, 15), Color("#d0ae7c"))
	var page := PackedVector2Array([Vector2(-13,-28), Vector2(10,-36), Vector2(18,-23), Vector2(-6,-19)])
	draw_colored_polygon(page, Color("#d7ccaa"))
	draw_line(Vector2(-5,-27), Vector2(8,-31), Color("#864c3b"), 2)


func _draw_receiver() -> void:
	# Mast, guy lines and a field desk give the radio a recognisable profile at camera scale.
	var mast := Vector2(35, -158)
	draw_line(mast, Vector2(82, 5), Color("#5d665c"), 2)
	draw_line(mast, Vector2(-36, 7), Color("#5d665c"), 2)
	draw_line(Vector2(36, 0), mast, INK, 6)
	draw_line(mast - Vector2(18, 0), mast + Vector2(19, -6), LIGHT, 3)
	draw_line(mast + Vector2(-18, 14), mast + Vector2(18, 9), LIGHT, 3)
	draw_line(Vector2(35, -109), Vector2(59, -105), Color("#d88756"), 6)
	for x: int in [-38, 40]:
		draw_line(Vector2(x, -36), Vector2(x - 4, 3), INK, 7)
	draw_rect(Rect2(-52, -45, 103, 10), Color("#423d32"))
	draw_rect(Rect2(-49, -45, 96, 3), Color("#a39675"))
	draw_rect(Rect2(-36, -82, 73, 37), INK)
	draw_rect(Rect2(-33, -78, 66, 29), Color("#515d4f"))
	draw_rect(Rect2(-29, -74, 26, 19), Color("#222e2b"))
	for i: int in 4:
		draw_line(Vector2(-27, -72 + i * 4), Vector2(-5, -72 + i * 4), Color("#768074"), 1)
	draw_rect(Rect2(3, -74, 24, 6), Color("#bdd58c") if lit else Color("#817f66"))
	for x: int in [8, 24]:
		draw_circle(Vector2(x, -58), 4, INK)
	draw_line(Vector2(-30, -82), Vector2(-44, -116), LIGHT, 2)
	draw_circle(mast, 4, Color("#d6edab") if lit else Color("#c07955"))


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
