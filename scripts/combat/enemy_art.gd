extends Node2D

## World-space silhouettes for the encounter roster. Wolf poses share the field cast's pixel scale.

const FIELD_CAST: Texture2D = preload("res://assets/field_cast.png")
const OUTLAND: Texture2D = preload("res://assets/outland_creatures.png")
const INK := Color("#272a35")
const SHADOW := Color(0.08, 0.08, 0.13, 0.28)

var kind: StringName
var clock: float
var moving: bool
var facing_left: bool
var tensing: bool
var spreading: bool
var flash: float


func _draw() -> void:
	var boss: bool = kind in [&"lava_golem", &"fen_matriarch", &"fault_bellkeeper", &"glasswing", &"cinder_stag"]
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
		&"spider", &"arctic_spider", &"rocky_spider":
			var shell := Color.WHITE
			if kind == &"arctic_spider":
				shell = Color(1.28, 1.65, 1.9)
			elif kind == &"rocky_spider":
				shell = Color(1.5, 1.18, 0.88)
			_cast(2, 112.0, face, step, shell)
		&"marsh_flower": _flower()
		&"ice_spirit", &"lava_spirit": _spirit()
		&"rock_beetle": _cast(3, 118.0, face, step)
		&"dwarf_thief": _cast(0, 94.0, face, step)
		&"dwarf_pikeman": _cast(1, 128.0, face, step)
		&"reed_heron", &"fen_matriarch": _heron(step, kind == &"fen_matriarch")
		&"shale_moth": _moth()
		&"glasswing": _glasswing()
		&"cinder_stag": _stag(step)
		&"fault_bellkeeper": _bellkeeper(step)
		&"lava_golem": _golem(step)
	if flash > 0.0:
		draw_set_transform(Vector2.ZERO, 0.0)
		var glint := Color("#fff1cc")
		glint.a = flash / 0.13
		for i: int in 6:
			var ray: Vector2 = Vector2.RIGHT.rotated(TAU * i / 6 + 0.25)
			draw_line(ray * (size - 4.0), ray * (size + 8.0), glint, 3.5)


## Both atlas rows share a foot anchor. The lunge pose can be read from either direction.
func _cast(column: int, side: float, face: float, step: float, tint: Color = Color.WHITE) -> void:
	var lift := absf(step) * -2.0 if moving and not tensing else 0.0
	draw_set_transform(Vector2(0, 22 + lift), 0.0, Vector2(face, 1.0))
	var source := Rect2(column * 80, 80 if tensing else 0, 80, 80)
	draw_texture_rect_region(OUTLAND, Rect2(-side * 0.5, -side * 0.95, side, side), source, tint)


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


func _heron(step: float, matriarch: bool) -> void:
	var plumage := Color("#e8d1ab") if matriarch else Color("#a5c4ba")
	var mantle := Color("#5b4870") if matriarch else Color("#476968")
	var scale_factor := 1.35 if matriarch else 1.0
	draw_set_transform(Vector2(0, 20), 0.0, Vector2(-scale_factor if facing_left else scale_factor, scale_factor))
	for side: int in [-1, 1]:
		var hip := Vector2(side * 7, -34)
		var ankle := Vector2(side * 10 + step * side * 6, -12)
		var toe := Vector2(ankle.x - 3, -absf(step * side + 0.5) * 2)
		draw_polyline(PackedVector2Array([hip, ankle, toe, toe + Vector2(9, 0)]), Color("#583c30"), 4)
		draw_line(ankle, toe, Color("#d2a965"), 2)
	var head := Vector2(27, -67)
	if tensing:
		head = Vector2(42, -39) if not spreading else Vector2(21, -71)
	var neck := PackedVector2Array([Vector2(3, -36), Vector2(17, -45), head + Vector2(-10, 4), head])
	draw_polyline(neck, INK, 12, true)
	draw_polyline(neck, plumage, 8, true)
	var tail := Vector2(-43, -30)
	draw_colored_polygon(PackedVector2Array([tail, Vector2(-19,-50), Vector2(6,-53), Vector2(17,-45), Vector2(3,-31), Vector2(-16,-28)]), mantle)
	# Pale breast and layered tail keep the body readable at camp-camera scale.
	draw_colored_polygon(PackedVector2Array([Vector2(7,-51), Vector2(17,-45), Vector2(7,-33), Vector2(-4,-29), Vector2(1,-37)]), plumage.darkened(0.17))
	draw_polyline(PackedVector2Array([tail, Vector2(-25,-36), Vector2(-15,-38)]), mantle.lightened(0.35), 2)
	var wingtip := Vector2(-38, -40)
	if spreading:
		wingtip = Vector2(-30, -85)
	elif moving:
		wingtip.y += step * 3
	for i: int in 4:
		var base := Vector2(7 - i * 5, -46 + i * 3)
		var tip := wingtip + Vector2(i * 3, i * 4)
		var quill := base.direction_to(tip)
		var edge := quill.orthogonal()
		var middle := base.lerp(tip, 0.6)
		draw_colored_polygon(PackedVector2Array([base, middle + edge * 5, tip, middle - edge * 4, base - edge * 4]), plumage.darkened(i * 0.12))
		draw_line(base, tip - quill * 3, mantle.lightened(0.22), 1.7, true)
	draw_circle(head, 7, plumage)
	draw_colored_polygon(PackedVector2Array([head + Vector2(4,-2), head + Vector2(34,2), head + Vector2(3,5)]), Color("#c78d4d"))
	draw_line(head + Vector2(5,-2), head + Vector2(32,2), Color("#fbd699"), 2, true)
	draw_circle(head + Vector2(3,-2), 2.4, INK)
	draw_circle(head + Vector2(3.7,-2.7), 1, Color("#fff0b9"))
	if matriarch:
		for i: int in 3:
			draw_line(head + Vector2(-2, -4), head + Vector2(-23 + i * 4,-7 - i * 5), Color("#c77b5d"), 3)


func _moth() -> void:
	var flap := 0.78 + sin(clock * 8.0) * 0.18 if not tensing else 1.15
	for side: int in [-1, 1]:
		var tip := Vector2(side * 34 * flap, -24)
		var wing := PackedVector2Array([Vector2(0,-12), tip, tip + Vector2(side * 3,14), Vector2(side * 18,9), Vector2(side * 7,5)])
		draw_colored_polygon(wing, Color("#4c4a60"))
		draw_polyline(wing, Color("#adaab2"), 2)
		draw_colored_polygon(PackedVector2Array([Vector2(0,0), Vector2(side * 18,9), Vector2(side * 5,26)]), Color("#847162"))
		var vein := tip + Vector2(-side * 8, 8)
		draw_colored_polygon(PackedVector2Array([Vector2(side * 4,-9), tip, vein]), Color("#77728a"))
		draw_line(Vector2(side * 5,-8), vein, Color("#d9c489"), 2.5)
		draw_line(vein, Vector2(side * 17,8), Color("#a49b92"), 2)
		var eyespot := Vector2(side * 18 * flap, -6)
		draw_circle(eyespot, 4.7, Color("#d9b685"))
		draw_circle(eyespot + Vector2(side,-0.5), 2.7, INK)
		draw_line(Vector2(side * 2,-12), Vector2(side * 9,-24), Color("#f0daae"), 2)
	draw_line(Vector2(0,12), Vector2(0,-12), INK, 7)
	draw_circle(Vector2(0,-12), 4, Color("#e1c281"))


func _glasswing() -> void:
	var lift := Vector2(0, -8 + 5.0 * sin(clock * 3.7))
	var span := 1.04 if tensing else 0.75 + 0.18 * cos(clock * 7.0)
	var gold := Color("#ffd386")
	for side: int in [-1, 1]:
		# Three overlapping panes on each side hinge from a common thorax.
		for i: int in [2, 1, 0]:
			var root := lift + Vector2(4 * side, -12 + i * 10)
			var tip := root + Vector2((72 - 10 * i) * side * span, -52 + 44 * i)
			var ridge := root.lerp(tip, 0.66) + Vector2(side * 9, 8)
			var lower := root.lerp(tip, 0.55) + Vector2(side * 6, 24)
			var edge := tip + Vector2(side * 6, 19)
			var pane := PackedVector2Array([root, tip, edge, lower, root])
			draw_colored_polygon(PackedVector2Array([root, tip, edge, lower]), Color("#1c475e"))
			draw_colored_polygon(PackedVector2Array([root, tip, ridge]), Color("#ace6df"))
			draw_colored_polygon(PackedVector2Array([ridge, edge, lower]), Color("#518a9c"))
			draw_polyline(pane, Color("#d0f9ee"), 1.6, true)
			draw_line(root, ridge, Color("#faf4ce"), 1.5, true)
			draw_circle(ridge, 5, INK)
			draw_circle(ridge, 3.3, gold if tensing else Color("#81cbc8"))
		var feeler := lift + Vector2(side * 21, -47)
		draw_line(lift + Vector2(0, -19), feeler, gold, 2, true)
		draw_circle(feeler, 3, gold)
	for i: int in range(5, -1, -1):
		var joint := lift + Vector2(sin(clock * 3.7 - i * 0.4) * i * 0.8, i * 10 - 17)
		_rock(joint, Vector2(12 - i, 9), Color("#233849"))
		draw_circle(joint + Vector2(0, -2), 5.0 - i * 0.62, gold if tensing else Color("#c7faf8"))


func _stag(step: float) -> void:
	var chest := Color("#513735")
	var coal := Color("#302831")
	var flame := Color("#fff1b3") if tensing else Color("#fa8a49")
	var brow := Vector2(6, -23 + (14 if tensing else 0) + 2.0 * sin(clock * 2.2))
	for side: int in [-1, 1]:
		for pair: int in 2:
			var knee := Vector2(side * (26 - pair * 10), 17 - 7 * pair)
			var toe := knee + Vector2(side * (pair * 8 - 3), 24 + step * side * (6 - pair * 12))
			draw_line(knee + Vector2(0, -18), toe, coal, 9, true)
			draw_line(knee, toe, chest.lightened(0.18), 4, true)
			_rock(toe, Vector2(7, 5), flame)
	_rock(Vector2(0,-3), Vector2(34, 30), chest)
	for side: int in [-1, 1]:
		var root := brow + Vector2(10 * side, -8)
		var fork := root + Vector2(side * 32, -19)
		var tip := fork + Vector2(side * 15, -29)
		var branch := PackedVector2Array([root, fork, tip])
		draw_polyline(branch, coal, 11, true)
		draw_polyline(branch, Color("#bd5630"), 7, true)
		draw_polyline(branch, flame, 2, true)
		for tine: int in 3:
			var start := root.lerp(fork, (tine + 1) / 3.0)
			var end := start + Vector2(side * (tine * 6 - 9), -17 - tine * 8)
			draw_line(start, end, Color("#a4482a"), 6, true)
			draw_line(start, end, flame, 2, true)
			if tensing:
				var age := fposmod(clock * 1.7 + tine * 0.36, 1.0)
				draw_circle(end + Vector2(sin(clock * 4 + tine) * 5, -age * 21), 3 * (1.0 - age), flame)
	_rock(brow, Vector2(22,20), Color("#754938"))
	_rock(brow + Vector2(4,17), Vector2(13,17), coal)
	for side: int in [-1, 1]:
		var eye := brow + Vector2(side * 13, 3)
		draw_line(eye, eye + Vector2(side * 7, -4), flame, 4, true)
		draw_line(brow + Vector2(side * 4 + 4, 25), brow + Vector2(side * 8 + 4, 29), flame, 2, true)


func _bellkeeper(step: float) -> void:
	var lift := -11.0 if tensing else 0.0
	var frame := Color("#564b4a")
	for side: int in [-1, 1]:
		_rock(Vector2(side * 25, 16 + step * side * 4), Vector2(12, 16), frame)
		_rock(Vector2(side * 32, -4 + lift * 0.5), Vector2(11, 19), Color("#86776b"))
		draw_line(Vector2(side * 34,-20 + lift * 0.5), Vector2(side * 19,-45 + lift), frame, 8)
	draw_line(Vector2(-23,-43 + lift), Vector2(23,-43 + lift), frame, 9)
	var top := Vector2(0, -37 + lift)
	var bell := PackedVector2Array([top + Vector2(-12,0), top + Vector2(11,0), top + Vector2(20,25), top + Vector2(31,36), top + Vector2(27,41), top + Vector2(-29,41), top + Vector2(-32,35), top + Vector2(-20,25)])
	draw_colored_polygon(bell, Color("#987b50"))
	draw_colored_polygon(PackedVector2Array([top + Vector2(-12,1), top + Vector2(-6,2), top + Vector2(-9,28), top + Vector2(-28,36), top + Vector2(-19,25)]), Color("#696657"))
	draw_polyline(bell, INK, 3, true)
	draw_colored_polygon(PackedVector2Array([top + Vector2(1,3), top + Vector2(9,3), top + Vector2(18,30), top + Vector2(7,28)]), Color("#d6b66e"))
	draw_polyline(PackedVector2Array([top + Vector2(-15,13), top + Vector2(-3,15), top + Vector2(15,13)]), Color("#654d3e"), 2.5, true)
	draw_ellipse(top + Vector2(-2,24), 5, 6, Color("#6a513e"))
	draw_line(top + Vector2(-2,20), top + Vector2(0,25), Color("#e3c88a"), 2, true)
	draw_line(top + Vector2(-27,35), top + Vector2(27,35), Color("#e1c887"), 4)
	draw_circle(top + Vector2(sin(clock * 4.0) * 4.0,43), 6, Color("#4c3940"))


func _rock(center: Vector2, extent: Vector2, color: Color) -> void:
	var face := PackedVector2Array([Vector2(-0.95, -0.5), Vector2(-0.48, -1), Vector2(0.55, -0.93), Vector2(1, -0.35), Vector2(0.85, 0.72), Vector2(0.3, 1), Vector2(-0.8, 0.8)])
	for i: int in face.size():
		face[i] = center + face[i] * extent
	draw_colored_polygon(face, color)
	draw_colored_polygon(PackedVector2Array([face[0], face[1], face[2], face[3], center + extent * Vector2(0.0, -0.4)]), color.lightened(0.19))
	draw_colored_polygon(PackedVector2Array([face[3], face[4], face[5], center + extent * Vector2(0.55, 0.2)]), color.darkened(0.22))
