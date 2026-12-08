extends Node2D

## World-space silhouettes for the encounter roster. Wolf poses share the field cast's pixel scale.

const FIELD_CAST: Texture2D = preload("res://assets/field_cast.png")
const INK := Color("#272a35")
const SHADOW := Color(0.08, 0.08, 0.13, 0.28)

var kind: StringName
var clock: float
var moving: bool
var facing_left: bool
var tensing: bool
var flash: float


func _draw() -> void:
	var boss: bool = kind == &"lava_golem"
	var size: float = 58.0 if boss else 32.0
	draw_set_transform(Vector2(0, size * 0.68), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, size, SHADOW)
	var step: float = sin(clock * 13.0) if moving else 0.0
	var face: float = -1.0 if facing_left else 1.0
	var stretch: Vector2 = Vector2(1.06, 0.89) if tensing else Vector2.ONE
	draw_set_transform(Vector2(0, absf(step) * -3.0), 0.0, Vector2(face, 1.0) * stretch)
	match kind:
		&"wolf", &"arctic_wolf", &"rocky_wolf":
			var coat := Color(1.65, 1.82, 1.96) if kind == &"arctic_wolf" else Color.WHITE
			if kind == &"rocky_wolf":
				coat = Color(1.23, 1.09, 0.96)
			var source := Rect2(192 if tensing else 128, 0, 64, 64)
			# The crouch drops the muzzle and stretches the forelegs; both poses keep their paws planted.
			var lift := absf(step) * -2.0 if moving and not tensing else 0.0
			draw_set_transform(Vector2(0, 22 + lift), 0.0, Vector2(face, 1.0))
			draw_texture_rect_region(FIELD_CAST, Rect2(-59, -112, 118, 118), source, coat)
		&"spider", &"arctic_spider", &"rocky_spider": _spider(step)
		&"marsh_flower": _flower()
		&"ice_spirit", &"lava_spirit": _spirit()
		&"rock_beetle": _beetle(step)
		&"dwarf_thief": _thief(step)
		&"lava_golem": _golem(step)
	if flash > 0.0:
		draw_set_transform(Vector2.ZERO, 0.0)
		var glint := Color("#fff1cc")
		glint.a = flash / 0.13
		for i: int in 6:
			var ray: Vector2 = Vector2.RIGHT.rotated(TAU * i / 6 + 0.25)
			draw_line(ray * (size - 4.0), ray * (size + 8.0), glint, 3.5)


func _spider(step: float) -> void:
	var shell := Color("#78586d")
	var marking := Color("#c18280")
	if kind == &"arctic_spider":
		shell = Color("#dbe9e6")
		marking = Color("#7db5d2")
	elif kind == &"rocky_spider":
		shell = Color("#a79984")
		marking = Color("#d5aa80")
	for side: int in [-1, 1]:
		for i: int in 4:
			var x: float = -18.0 + i * 10.0
			var gait: float = step * (3.0 if i % 2 == 0 else -3.0)
			var knee := Vector2(x * 1.45 + gait, side * (26.0 + absf(x) * 0.2))
			var foot := knee + Vector2(x * 0.5 - 4.0 - gait, side * 11.0)
			draw_polyline(PackedVector2Array([Vector2(x, side * 6), knee, foot]), INK, 5)
	draw_circle(Vector2(-9, -2), 21, INK)
	draw_circle(Vector2(-10, -5), 17, shell)
	draw_line(Vector2(-18, -10), Vector2(-4, -5), marking, 4)
	draw_line(Vector2(-17, 0), Vector2(-4, -5), marking, 4)
	draw_circle(Vector2(15, 2), 14, INK)
	draw_circle(Vector2(14, -1), 10, shell.darkened(0.22))
	for y: int in [-5, 4]:
		draw_circle(Vector2(22, y), 3.3, Color("#ffe4a3"))


func _flower() -> void:
	for side: int in [-1, 1]:
		var leaf := PackedVector2Array([Vector2(0, 24), Vector2(side * 33, 1), Vector2(side * 25, 28), Vector2(side * 9, 33)])
		draw_colored_polygon(leaf, Color("#335248"))
		draw_line(Vector2(side * 7, 24), Vector2(side * 26, 10), Color("#73a16b"), 3)
	draw_line(Vector2(0, 24), Vector2(0, -7), INK, 10)
	var bud := Vector2(sin(clock * 2.0) * 2.5, -12)
	for i: int in 7:
		var ray := Vector2.RIGHT.rotated(i * TAU / 7)
		var cross: Vector2 = ray.orthogonal()
		var petal := PackedVector2Array([bud, bud + ray * 20 + cross * 10, bud + ray * 37, bud + ray * 21 - cross * 9])
		draw_colored_polygon(petal, Color("#773f58"))
		draw_colored_polygon(PackedVector2Array([bud, bud + ray * 17 + cross * 7, bud + ray * 31, bud + ray * 21]), Color("#d88077"))
	draw_circle(bud, 12, INK)
	draw_circle(bud, 9, Color("#f1b966"))
	draw_circle(bud + Vector2(2, 0), 4, Color("#6a473d"))


func _spirit() -> void:
	var ember := kind == &"lava_spirit"
	var hover := Vector2(0, sin(clock * 4.0) * 4.0)
	var shell := PackedVector2Array([Vector2(-24, -4), Vector2(-17, -25), Vector2(-5, -37), Vector2(-4, -23), Vector2(8, -31), Vector2(26, -8), Vector2(17, 15), Vector2(6, 24), Vector2(-12, 38), Vector2(-8, 17), Vector2(-22, 23)])
	for i: int in shell.size():
		shell[i] += hover
	draw_colored_polygon(shell, Color("#b1553f") if ember else Color("#5093af"))
	draw_colored_polygon(PackedVector2Array([hover + Vector2(-15, -12), hover + Vector2(3, -23), hover + Vector2(17, -9), hover + Vector2(11, 12), hover + Vector2(-3, 21), hover + Vector2(-12, 7)]), Color("#ffd189") if ember else Color("#c2f6ec"))
	draw_colored_polygon(PackedVector2Array([hover + Vector2(-3, -4), hover + Vector2(15, -9), hover + Vector2(11, -1), hover + Vector2(1, 2)]), Color("#90402f") if ember else Color("#3d738c"))
	draw_circle(hover + Vector2(8, -5), 2.8, Color.WHITE)
	for i: int in 3:
		var angle: float = clock * 1.7 + i * TAU / 3
		draw_circle(hover + Vector2(cos(angle) * 31, sin(angle) * 20), 2.4, Color("#ffb665") if ember else Color("#e0ffff"))


func _beetle(step: float) -> void:
	for side: int in [-1, 1]:
		for i: int in 3:
			var x: float = -21.0 + i * 16.0
			var knee := Vector2(x - 6, side * 23)
			var foot := Vector2(x - 15 + step * (3.0 if i % 2 == 0 else -3.0), side * 33)
			draw_polyline(PackedVector2Array([Vector2(x, side * 10), knee, foot]), INK, 6)
	draw_colored_polygon(PackedVector2Array([Vector2(12, -9), Vector2(38, -15), Vector2(45, -24), Vector2(43, -6), Vector2(55, -4), Vector2(43, 4), Vector2(16, 8)]), Color("#c9aa83"))
	draw_colored_polygon(PackedVector2Array([Vector2(-36, -8), Vector2(-20, -27), Vector2(3, -26), Vector2(24, -12), Vector2(23, 12), Vector2(-2, 23), Vector2(-25, 18)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-31, -8), Vector2(-18, -22), Vector2(1, -22), Vector2(14, -13), Vector2(-11, -1)]), Color("#bb9b83"))
	draw_colored_polygon(PackedVector2Array([Vector2(-30, -5), Vector2(-11, 1), Vector2(14, -9), Vector2(9, 8), Vector2(-3, 18), Vector2(-24, 13)]), Color("#826d67"))
	draw_circle(Vector2(21, -6), 4.0, Color("#ffcd84"))


func _golem(step: float) -> void:
	var lift: float = -8.0 if tensing else 0.0
	_rock(Vector2(-19, 32 + step * 3), Vector2(18, 19), Color("#5e5055"))
	_rock(Vector2(19, 32 - step * 3), Vector2(18, 19), Color("#60545b"))
	_rock(Vector2(0, -3), Vector2(39, 38), Color("#66565a"))
	_rock(Vector2(-43, -13 + lift), Vector2(21, 21), Color("#806967"))
	_rock(Vector2(42, -12 + lift), Vector2(22, 22), Color("#8d7168"))
	_rock(Vector2(-47, 13 + lift * 2), Vector2(16, 18), Color("#685459"))
	_rock(Vector2(49, 13 + lift * 2), Vector2(18, 19), Color("#70585c"))
	_rock(Vector2(1, -40), Vector2(24, 21), Color("#9b7a70"))
	for x: int in [-9, 8]:
		draw_line(Vector2(x - 4, -40), Vector2(x + 4, -39), Color("#ffe094"), 4)
	var crack := PackedVector2Array([Vector2(-12, -25), Vector2(-3, -13), Vector2(-10, -1), Vector2(5, 2), Vector2(-1, 19)])
	draw_polyline(crack, Color("#a54337"), 8)
	draw_polyline(crack, Color("#ffab54"), 3)


func _thief(step: float) -> void:
	# Cowl, square beard, and a cinched canvas sack give the snatcher a distinct profile.
	var leather := Color("#845744")
	var cloak := Color("#586e64")
	draw_line(Vector2(-12, 9), Vector2(-14 - 5 * step, 27), INK, 10)
	draw_line(Vector2(10, 8), Vector2(12 + 5 * step, 26), INK, 11)
	draw_circle(Vector2(-19, -1), 17, INK)
	draw_circle(Vector2(-21, -2), 13, Color("#b28756"))
	draw_line(Vector2(-28, -10), Vector2(-16, -12), Color("#e0c27b"), 3)
	var coat := PackedVector2Array([Vector2(-16,-19),Vector2(12,-18),Vector2(22,12),Vector2(10,20),Vector2(-20,17)])
	draw_colored_polygon(coat, cloak)
	draw_line(Vector2(-13,10), Vector2(16,6), leather, 6)
	draw_rect(Rect2(3,5,7,5), Color("#d7b86f"))
	draw_colored_polygon(PackedVector2Array([Vector2(-21,-13),Vector2(-24,-34),Vector2(-9,-42),Vector2(10,-38),Vector2(23,-22),Vector2(10,-8)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-19,-18),Vector2(-20,-32),Vector2(-9,-37),Vector2(5,-34),Vector2(15,-24),Vector2(-3,-27)]), cloak.lightened(0.16))
	draw_rect(Rect2(2,-24,14,9), Color("#b98765"))
	draw_line(Vector2(4,-22), Vector2(16,-23), INK, 3)
	draw_circle(Vector2(18,-16), 5, Color("#deae80"))
	draw_colored_polygon(PackedVector2Array([Vector2(-1,-16),Vector2(9,-10),Vector2(19,-13),Vector2(17,0),Vector2(8,6),Vector2(-3,-3)]), leather)
	draw_line(Vector2(6,-6), Vector2(8,0), Color("#c28b61"), 2)


func _rock(center: Vector2, extent: Vector2, color: Color) -> void:
	var face := PackedVector2Array([Vector2(-0.95, -0.5), Vector2(-0.48, -1), Vector2(0.55, -0.93), Vector2(1, -0.35), Vector2(0.85, 0.72), Vector2(0.3, 1), Vector2(-0.8, 0.8)])
	for i: int in face.size():
		face[i] = center + face[i] * extent
	draw_colored_polygon(face, color)
	draw_colored_polygon(PackedVector2Array([face[0], face[1], face[2], face[3], center + extent * Vector2(0.0, -0.4)]), color.lightened(0.19))
	draw_colored_polygon(PackedVector2Array([face[3], face[4], face[5], center + extent * Vector2(0.55, 0.2)]), color.darkened(0.22))
