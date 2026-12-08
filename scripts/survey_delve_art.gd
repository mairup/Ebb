extends Node2D

## Dry shale, dressed timber and old survey paint. Fixtures use the same symbols as the signs.
const DARK := Color("#121818")
const SHALE := Color("#434441")
const EDGE := Color("#696a5f")
const BONE := Color("#e1d4ae")
const RUST := Color("#ab6c57")
const SAGE := Color("#a6c4ac")
const BRASS := Color("#d3af70")
var _floor: Dictionary[Vector2i, bool]
var _marks: Dictionary[StringName, Vector2i]
var _cell: int
var _seed: int
var _ore: Color
var _depth: int
var _ration_taken := false
var _relic_taken := false


func setup(floor_cells: Dictionary[Vector2i, bool], marks: Dictionary[StringName, Vector2i], cell_size: int, seed_value: int, region: int, depth: int, empty_tin: bool, empty_case: bool) -> void:
	_floor = floor_cells
	material = preload("res://assets/gallery_shale.tres")
	_marks = marks
	_cell = cell_size
	_seed = seed_value
	_ore = [BRASS, Color("#81998a"), Color("#91b0bb"), Color("#ab9786"), Color("#bd8565")][clampi(region,0,4)]
	_depth = depth
	set_caches(empty_tin, empty_case)


func set_caches(tin_empty: bool, case_empty: bool) -> void:
	_ration_taken = tin_empty
	_relic_taken = case_empty
	queue_redraw()


func _point(id: StringName) -> Vector2:
	return (Vector2(_marks[id]) + Vector2(0.5, 0.5)) * _cell


func _draw() -> void:
	if _floor.is_empty():
		return
	draw_rect(Rect2(-5000,-5000,14000,14000), DARK)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for cell: Vector2i in _floor:
		var origin := Vector2(cell)*_cell
		var wash := SHALE.lerp(_ore, rng.randf_range(0.025,0.10)).darkened(rng.randf_range(0.05,0.14))
		draw_rect(Rect2(origin, Vector2.ONE*_cell), wash)
		_grain(origin, wash, rng)
	for cell: Vector2i in _floor:
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not _floor.has(cell+step):
				_seam(cell, step, rng)
				if step == Vector2i.UP and cell.x % 5 == 0:
					_shoring((Vector2(cell) + Vector2(0.5, 0.02))*_cell, rng)
	_old_line(rng)
	_rope(_point(&"rope"))
	_shaft(_point(&"shaft"))
	_tin(_point(&"ration"))
	_case(_point(&"relic"))
	var travel := signf(_point(&"shaft").x - _point(&"rope").x)
	var ration_branch := signf(_point(&"ration").y - _point(&"junction").y)
	var relic_branch := -ration_branch
	_sign(_point(&"junction") + Vector2(-travel*52, -38), "RATIONS", ration_branch, SAGE)
	_sign(_point(&"branch") + Vector2(-travel*52,-38), "SPECIMENS", relic_branch, RUST)
	for id: StringName in [&"junction", &"branch"]:
		var at := _point(id)
		var ahead := Vector2(travel,0)
		_chevron(at+ahead*106, ahead, BRASS)
		_chevron(at+ahead*129, ahead, BRASS)
	_label("SHAFT", _point(&"junction")+Vector2(travel*120-29,29), 16, BRASS)
	_label("ROPE", _point(&"rope")+Vector2(-20,101), 16, SAGE)


func _grain(origin: Vector2, wash: Color, rng: RandomNumberGenerator) -> void:
	for i: int in 6:
		var at := origin + Vector2(rng.randf_range(6,87),rng.randf_range(6,87))
		var size := rng.randf_range(2,8)
		draw_line(at, at+Vector2(size,-size*0.23), wash.lightened(rng.randf_range(0.07,0.16)), 2)
	if rng.randf() < 0.41:
		var at := origin + Vector2(rng.randf_range(12,56),rng.randf_range(15,76))
		var points := PackedVector2Array([at,at+Vector2(12,-5),at+Vector2(19,-4),at+Vector2(31,-13)])
		draw_polyline(points, wash.darkened(0.42), 1.8)
	if rng.randf() < 0.18:
		var at := origin + Vector2(rng.randf_range(16,71),rng.randf_range(14,79))
		draw_colored_polygon(PackedVector2Array([at,at+Vector2(9,-8),at+Vector2(20,-6),at+Vector2(15,1),at+Vector2(5,4)]), wash.darkened(0.24))
		draw_line(at, at+Vector2(9,-8), wash.lightened(0.16), 2)


func _seam(cell: Vector2i, side: Vector2i, rng: RandomNumberGenerator) -> void:
	var normal := Vector2(side)
	var tangent := Vector2(-side.y,side.x)
	var base := (Vector2(cell)+Vector2(0.5,0.5))*_cell + normal*_cell*0.5 - tangent*_cell*0.5
	var split := PackedFloat32Array([0,rng.randf_range(20,46),rng.randf_range(56,81),_cell])
	for i: int in split.size()-1:
		var a := base+tangent*split[i]
		var b := base+tangent*split[i+1]
		var lip := a.lerp(b,rng.randf_range(0.13,0.84)) - normal*rng.randf_range(0.5,8)
		var crest := a.lerp(b,rng.randf_range(0.11,0.88)) + normal*rng.randf_range(14,32)
		draw_colored_polygon(PackedVector2Array([a, lip-normal*7,b,b+normal*12,a+normal*12]), Color("#2a302e"))
		draw_colored_polygon(PackedVector2Array([a,lip,b,b+normal*13,crest,a+normal*13]), SHALE.darkened(rng.randf_range(0.08,0.32)))
		draw_polyline(PackedVector2Array([a,lip,b]), EDGE.darkened(rng.randf_range(0.08,0.35)), 2)
		if rng.randf() < 0.09:
			draw_line(lip, crest-tangent*3, _ore.darkened(0.14), 3)
			draw_line(lip+normal*5, lip+normal*9+tangent*7, _ore, 2)


func _old_line(rng: RandomNumberGenerator) -> void:
	# The surviving haulage track stitches the return rope to the next shaft;
	# both unrailed crosscuts loop back to it.
	var anchors: Array[StringName] = [&"rope", &"junction", &"branch", &"join", &"shaft"]
	for i: int in anchors.size()-1:
		var a := _point(anchors[i])
		var b := _point(anchors[i+1])
		var elbow := Vector2(a.x,b.y) if i == 3 else Vector2(b.x,a.y)
		var first := a.move_toward(elbow, 85.0) if i == 0 else a
		var finish := b.move_toward(elbow, 79.0) if i == 3 else b
		_rail(first,elbow,rng)
		_rail(elbow,finish,rng)


func _rail(a: Vector2, b: Vector2, rng: RandomNumberGenerator) -> void:
	var length := a.distance_to(b)
	if length < 20.0:
		return
	var direction := a.direction_to(b)
	var across := direction.orthogonal()
	for distance: int in range(20, int(length)-9, 47):
		var at := a+direction*distance
		draw_line(at-across*rng.randf_range(20,26), at+across*25+direction*rng.randf_range(-4,4), Color("#332e28"),7)
	for sign_value: int in [-1,1]:
		var start := a + across*16*sign_value
		var offset := 0.0
		while offset < length:
			var end := minf(length, offset+rng.randf_range(112,258))
			var p := start+offset*direction
			var q := start+end*direction
			draw_line(p,q,Color("#302c29"),4)
			draw_line(p+across,q+across,Color("#938170"),1.4)
			offset = end + rng.randf_range(3,10)


func _lamp(at: Vector2, color: Color) -> void:
	for size: int in [98,72,48,25]:
		draw_circle(at, size, Color(color,0.045))
	draw_circle(at+Vector2(2,4), 13, DARK)
	draw_rect(Rect2(at-Vector2(8,12), Vector2(16,21)), Color("#473d32"))
	draw_rect(Rect2(at-Vector2(5,9), Vector2(10,13)), color)
	draw_line(at-Vector2(10,12), at+Vector2(10,-12), BONE.darkened(0.36), 3)
	draw_line(at+Vector2(-8,5), at+Vector2(8,5), DARK, 3)


func _shoring(at: Vector2, rng: RandomNumberGenerator) -> void:
	# Hewn pit props interrupt long rock faces, with an iron tie and lamp on some bays.
	var lean := rng.randf_range(-6,6)
	var timber := Color("#6a5a48")
	draw_polyline(PackedVector2Array([at+Vector2(-42,-9),at+Vector2(8,6),at+Vector2(42,-3)]), DARK, 14)
	draw_line(at+Vector2(-42,-13),at+Vector2(45,-2),timber,11)
	draw_line(at+Vector2(lean,-4),at+Vector2(-6,38),timber.darkened(0.21),13)
	draw_line(at+Vector2(lean-3,-4),at+Vector2(-9,36),timber.lightened(0.10),2)
	draw_line(at+Vector2(-1,15),at+Vector2(7,16),EDGE,4)
	draw_circle(at+Vector2(7,-7),2,BONE.darkened(0.45))
	if rng.randf() < 0.28:
		_lamp(at+Vector2(30,11),BRASS.darkened(0.13))


func _sign(at: Vector2, title: String, branch: float, color: Color) -> void:
	draw_rect(Rect2(at+Vector2(-4,-2), Vector2(8,44)), Color("#50463a"))
	draw_rect(Rect2(at+Vector2(-75,-27), Vector2(150,36)), DARK)
	draw_rect(Rect2(at+Vector2(-73,-25), Vector2(146,32)), color.darkened(0.79))
	draw_rect(Rect2(at+Vector2(-73,-25), Vector2(146,32)), color.darkened(0.35), false, 2)
	_chevron(at+Vector2(-55,-10), Vector2(0,branch), color)
	_label(title, at+Vector2(-38,-2), 17, color)


func _label(words: String, at: Vector2, size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _chevron(at: Vector2, direction: Vector2, color: Color) -> void:
	var ortho := direction.orthogonal()
	draw_polyline(PackedVector2Array([at-direction*7+ortho*7, at+direction*4, at-direction*7-ortho*7]), color, 3)


func _rope(at: Vector2) -> void:
	_lamp(at+Vector2(-72,-55),SAGE)
	draw_rect(Rect2(at+Vector2(-48,-81),Vector2(96,15)), DARK)
	draw_rect(Rect2(at+Vector2(-44,-82),Vector2(88,10)), Color("#8d7457"))
	for x: int in [-37,37]:
		draw_line(at+Vector2(x,-69), at+Vector2(x,10), Color("#655440"), 10)
		draw_circle(at+Vector2(x,-76),3,BONE)
	var rope := PackedVector2Array([at+Vector2(5,-78),at+Vector2(7,-58),at+Vector2(-1,-30),at+Vector2(2,-4),at+Vector2(12,15),at+Vector2(26,21)])
	draw_polyline(rope,DARK,9)
	draw_polyline(rope,BRASS,5)
	for i: int in 4:
		draw_arc(at+Vector2(25,27), 7+i*4, -PI*0.8, PI*1.1, 26, BRASS.darkened(i*0.065),2)
	draw_arc(at, 52, PI*0.20, PI*0.82, 25, SAGE.darkened(0.31), 3)


func _shaft(at: Vector2) -> void:
	var mouth := PackedVector2Array([at+Vector2(-60,-29),at+Vector2(-40,-63),at+Vector2(31,-67),at+Vector2(62,-36),at+Vector2(53,16),at+Vector2(23,36),at+Vector2(-39,29)])
	draw_colored_polygon(mouth, Color("#101616"))
	draw_polyline(mouth, EDGE, 5)
	for x: int in [-19,19]:
		draw_line(at+Vector2(x,-60),at+Vector2(x+8,15),BRASS.darkened(0.27),5)
	for y: int in range(-52,15,12):
		var x := (y+52)*0.105
		draw_line(at+Vector2(x-16,y),at+Vector2(x+18,y),BRASS.darkened((y+52)*0.006),4)
	for x: int in range(-52,60,16):
		draw_line(at+Vector2(x,48),at+Vector2(x+8,41),BRASS,3)
	_lamp(at+Vector2(80,-51),BRASS)
	_label("LOWER " + str(_depth+1), at+Vector2(-44,78), 17, BRASS)


func _tin(at: Vector2) -> void:
	_lamp(at+Vector2(-53,-35), SAGE)
	draw_rect(Rect2(at+Vector2(-31,-13),Vector2(63,39)), DARK)
	draw_rect(Rect2(at+Vector2(-32,-22),Vector2(61,41)), Color("#65766b"))
	draw_rect(Rect2(at+Vector2(-27,-17),Vector2(51,30)), DARK if _ration_taken else SAGE.darkened(0.32))
	if _ration_taken:
		draw_rect(Rect2(at+Vector2(-31,-43),Vector2(60,17)), SAGE.darkened(0.48))
	else:
		draw_line(at+Vector2(-11,-1),at+Vector2(11,-1),BONE,5)
		draw_line(at+Vector2(0,-12),at+Vector2(0,10),BONE,5)
	_label("RATIONS", at+Vector2(-33,55), 16, SAGE)


func _case(at: Vector2) -> void:
	_lamp(at+Vector2(73,-39), RUST)
	draw_rect(Rect2(at+Vector2(-42,-30),Vector2(84,58)), DARK)
	draw_rect(Rect2(at+Vector2(-40,-38),Vector2(80,57)), Color("#77665a"))
	draw_rect(Rect2(at+Vector2(-33,-33),Vector2(66,46)), Color("#342e2c"))
	for x: int in [-30,27]:
		draw_rect(Rect2(at+Vector2(x,-33),Vector2(4,45)), RUST.darkened(0.20))
	if not _relic_taken:
		draw_circle(at+Vector2(0,-8),12,RUST)
		draw_circle(at+Vector2(0,-8),7,Color("#372d2b"))
		draw_line(at+Vector2(-6,-2),at+Vector2(6,-14),BONE,2)
	draw_arc(at, 66, PI*0.18, PI*0.82, 24, RUST.darkened(0.28), 4)
	_label("SPECIMEN", at+Vector2(-42,88), 17, RUST)
