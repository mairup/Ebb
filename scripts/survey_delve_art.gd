extends Node2D

## Painted shale and timber are static. Only the small moth and reflection layer redraws at rest.
const Plan := preload("res://scripts/delve_plan.gd")
const LivingLight := preload("res://scripts/delve_glow.gd")
const DARK := Color("#10191b")
const SHALE := Color("#465054")
const EDGE := Color("#81816c")
const BONE := Color("#ffedc5")
const RUST := Color("#fa956b")
const SAGE := Color("#b5efbb")
const BRASS := Color("#f3c678")
const VEIN := Color("#66ecdf")
const SIDES := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const TINT := [Color("#ac9364"), Color("#65977e"), Color("#86bbd6"), Color("#a38982"), Color("#bd7050")]
const BLOOM := [Color("#e59954"), Color("#a5d385"), Color("#acf1ff"), Color("#e0b0da"), Color("#fd8044")]
var _plan: Plan
var _floor: Dictionary[Vector2i, bool]
var _marks: Dictionary[StringName, Vector2i]
var _cell: int
var _seed: int
var _ore: Color
var _region: int
var _depth: int
var _winch: int
var _gift: StringName
var _print_xp: int
var _ration_taken := false
var _relic_taken := false
var _choice: StringName
var _initialized := false
var _glow := LivingLight.new()
var _atmosphere: TrailAtmosphere
var _fault_light: PointLight2D


func setup(plan: Plan, cell_size: int, seed_value: int, region: int, depth: int, winch: int, gift: StringName, print_xp: int) -> void:
	_plan = plan
	_floor = plan.floor_cells
	material = preload("res://assets/gallery_shale.tres")
	_marks = plan.marks
	_cell = cell_size
	_seed = seed_value
	_region = clampi(region, 0, 4)
	_ore = TINT[_region]
	_depth = depth
	_winch = winch
	_gift = gift
	_print_xp = print_xp
	add_child(_glow)
	if _marks.has(&"seam") and not _plan.opened:
		_glow.fault = _fault()
		_glow.toward = _point(&"gift").direction_to(_point(&"print"))
		if _marks[&"seam"].distance_to(_marks[&"far"]) < 3:
			_glow.toward *= -1


func light_with(atmosphere: TrailAtmosphere) -> void:
	_atmosphere = atmosphere
	atmosphere.add_lamp(self, _point(&"rope") + Vector2(-85,-57), 3.9, Color("#ffd88d"), 0.81)
	atmosphere.add_lamp(self, _point(&"shaft") + Vector2(80,-51), 3.5, BRASS, 0.86)
	atmosphere.add_lamp(self, _point(&"ration") + Vector2(-64,-56), 3.5, SAGE, 0.61)
	atmosphere.add_lamp(self, _point(&"relic") + Vector2(73,-39), 3.8, RUST, 0.62)
	for id: StringName in [&"junction", &"branch"]:
		atmosphere.add_lamp(self, _point(id) + Vector2(-44, -80), 3.1, BRASS, 0.52)
	if _plan.opened:
		_balance_lights()
	elif _marks.has(&"seam"):
		_fault_light = atmosphere.add_lamp(self, _fault(), 2.7, VEIN, 0.95)


func _balance_lights() -> void:
	if _atmosphere == null:
		return
	for id: StringName in [&"print", &"gift"]:
		_atmosphere.add_lamp(self, _point(id) + Vector2(0,-64), 4.6, VEIN if id == &"print" else BRASS, 0.82)


func reveal() -> void:
	if _fault_light != null:
		_fault_light.queue_free()
	_glow.burst(_fault(), VEIN)
	_glow.fault = Vector2.INF
	_balance_lights()
	queue_redraw()


func set_caches(tin_empty: bool, case_empty: bool, choice: StringName) -> void:
	if _initialized:
		if tin_empty and not _ration_taken:
			_glow.burst(_point(&"ration"), SAGE)
		if case_empty and not _relic_taken:
			_glow.burst(_point(&"relic"), RUST)
		if choice != &"" and choice != _choice:
			_glow.burst(_point(choice), BRASS if choice == &"gift" else VEIN)
	_ration_taken = tin_empty
	_relic_taken = case_empty
	_choice = choice
	_initialized = true
	queue_redraw()


func _point(id: StringName) -> Vector2:
	return _center(_marks[id])


func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * _cell


func _fault() -> Vector2:
	var gate := _point(&"seam")
	return gate + gate.direction_to(_point(&"print")) * 48.0


func _draw() -> void:
	if _floor.is_empty():
		return
	draw_rect(Rect2(-5000, -5000, 14000, 14000), DARK)
	var rng := RandomNumberGenerator.new()
	# Large blocks behind the lip keep the drop into unlit rock irregular.
	for cell: Vector2i in _floor:
		rng.seed = _seed ^ hash(cell)
		for step: Vector2i in SIDES:
			if not _floor.has(cell + step):
				var at := _center(cell) + Vector2(step) * rng.randf_range(70, 104)
				_stone(at, Vector2(rng.randf_range(63, 117), rng.randf_range(45, 98)), DARK.lerp(_ore, rng.randf_range(0.04, 0.12)))
	rng.seed = _seed + 1
	for cell: Vector2i in _floor:
		var origin := Vector2(cell) * _cell
		var shade := 0.5 + 0.25 * sin(origin.x * 0.007 + _seed % 32) + 0.25 * cos(origin.y * 0.01)
		var wash := SHALE.lerp(_ore, shade * 0.22).darkened(0.18 - shade * 0.13)
		draw_rect(Rect2(origin, Vector2.ONE * _cell), wash)
		_grain(origin, wash, rng)
	_glow.pools.clear()
	_glow.lights.clear()
	# Opening a passage removes edges. Do not reroll unrelated walls, pools or lamps.
	for cell: Vector2i in _floor:
		rng.seed = (_seed + 2) ^ hash(cell)
		for step: Vector2i in SIDES:
			if not _floor.has(cell + step):
				_seam(cell, step, rng)
	for cell: Vector2i in _floor:
		rng.seed = (_seed + 3) ^ hash(cell)
		_dress(cell, rng)
	rng.seed = _seed + 4
	_old_line(rng)
	_rope(_point(&"rope") + Vector2(-55,-5))
	_shaft(_point(&"shaft"))
	_tin(_point(&"ration") + Vector2(-53,-12))
	_case(_point(&"relic"))
	var travel := signf(_point(&"shaft").x - _point(&"rope").x)
	var ration_branch := signf(_point(&"ration").y - _point(&"junction").y)
	_sign(_point(&"junction") + Vector2(-travel * 56, -72), "RATIONS", ration_branch, SAGE)
	var case_sign := "WATCH" if _depth % 3 == 0 else "SPECIMEN"
	_sign(_point(&"branch") + Vector2(-travel * 56, -72), case_sign, -ration_branch, RUST)
	if _marks.has(&"winch"):
		_winch_drum(_point(&"winch"))
	if _plan.opened:
		_balance()
	elif _marks.has(&"seam"):
		_fissure(_fault(), _glow.toward)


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


func _stone(at: Vector2, size: Vector2, shade: Color) -> void:
	var a := at + size * Vector2(-1, 0.19)
	var b := at + size * Vector2(-0.67, -0.55)
	var c := at + size * Vector2(0.27, -0.97)
	var d := at + size * Vector2(0.95, -0.24)
	var e := at + size * Vector2(0.78, 0.56)
	var f := at + size * Vector2(-0.26, 0.9)
	var ridge := at + size * Vector2(0.18, 0.13)
	draw_colored_polygon(PackedVector2Array([a,b,c,d,e,f]), shade.darkened(0.23))
	draw_colored_polygon(PackedVector2Array([a,b,c,d,ridge]), shade)
	draw_colored_polygon(PackedVector2Array([ridge,d,e]), shade.darkened(0.39))
	draw_line(b,c,shade.lightened(0.055),2)


func _seam(cell: Vector2i, side: Vector2i, rng: RandomNumberGenerator) -> void:
	var normal := Vector2(side)
	var tangent := Vector2(-side.y,side.x)
	var base := _center(cell) + (normal - tangent) * _cell * 0.5
	var split := PackedFloat32Array([0,rng.randf_range(20,46),rng.randf_range(56,81),_cell])
	var rim := SHALE.lerp(_ore, 0.32)
	# Top walls have an exposed face. The lower lip throws its shadow away from the floor.
	var height := 47.0 if side == Vector2i.UP else 24.0
	for i: int in split.size()-1:
		var a := base + tangent * split[i]
		var b := base + tangent * split[i+1]
		var lip := a.lerp(b, rng.randf_range(0.21, 0.74)) - normal * rng.randf_range(1, 11)
		var crest := lip + normal * rng.randf_range(height, height + 27)
		var shade := rim.lightened(rng.randf_range(0.01, 0.14))
		var low := shade.darkened(rng.randf_range(0.40, 0.63))
		draw_colored_polygon(PackedVector2Array([a, lip-normal*25, b, b+normal*6, a+normal*6]), Color(DARK,0.36))
		draw_colored_polygon(PackedVector2Array([a, lip, b, b+normal*height, crest, a+normal*height]), low)
		draw_colored_polygon(PackedVector2Array([a, lip, crest, a+normal*height]), low.lightened(0.07))
		draw_colored_polygon(PackedVector2Array([a+normal*height, crest, b+normal*height, lip+normal*height*0.68]), shade)
		draw_polyline(PackedVector2Array([a,lip,b]), rim, 1.8)
		if rng.randf() < 0.17:
			draw_line(lip, crest, _ore.darkened(0.14), 2)
			draw_line(lip+normal*5, lip+normal*9+tangent*7, _ore, 2)


func _dress(cell: Vector2i, rng: RandomNumberGenerator) -> void:
	var north := not _floor.has(cell + Vector2i.UP)
	var south := not _floor.has(cell + Vector2i.DOWN)
	if not north and not south:
		return
	var at := _center(cell) + Vector2(0, -42 if north else 42)
	# Leave working space around doors, signs and guard posts.
	for mark: StringName in _marks:
		if at.distance_squared_to(_point(mark)) < 145.0 * 145.0:
			return
	var roll := rng.randf()
	if north and cell.x % 5 == 0:
		_shoring(at, rng)
	elif roll < 0.24:
		_growth(at, rng)
	elif roll < 0.39 and _region != 4:
		_pool(at + Vector2(0, 27 if north else -27), rng)
	elif roll < 0.66:
		for i: int in 4:
			var size := rng.randf_range(6, 21)
			var p := at + Vector2(rng.randf_range(-42, 42), rng.randf_range(-10, 14))
			_stone(p, Vector2(size, size * 0.76), _ore.darkened(rng.randf_range(0.31, 0.65)))


func _growth(at: Vector2, rng: RandomNumberGenerator) -> void:
	var color: Color = BLOOM[_region]
	var fungi := _region in [0, 1] and _depth % 3 != 0
	_glow.lights.append(at - Vector2(0, 19))
	for i: int in rng.randi_range(4, 8):
		var angle := rng.randf_range(-0.86, 0.86)
		var base := at + Vector2(rng.randf_range(-22, 22), rng.randf_range(-3, 10))
		var peak := base + Vector2.UP.rotated(angle) * rng.randf_range(16, 49)
		var tint := color.darkened(rng.randf_range(0.0, 0.32))
		if fungi:
			draw_line(base, peak, BONE.darkened(0.45), 3)
			var cap := rng.randf_range(5, 12)
			draw_arc(peak, cap * 0.6, PI, TAU, 10, tint.darkened(0.21), cap)
			draw_line(peak - Vector2(cap,0), peak + Vector2(cap,0), tint, 3)
			draw_circle(peak - Vector2(3,5), 1.6, BONE)
		else:
			var across := Vector2.RIGHT.rotated(angle) * 7
			var mid := base.lerp(peak, 0.63)
			draw_colored_polygon(PackedVector2Array([base-across,mid-across,peak,mid+across,base+across]), tint.darkened(0.47))
			draw_colored_polygon(PackedVector2Array([base,mid-across,peak]), tint)
			draw_line(mid-across, peak, tint.lightened(0.33), 2)


func _pool(at: Vector2, rng: RandomNumberGenerator) -> void:
	var edge := PackedVector2Array()
	for i: int in 22:
		edge.append(at + Vector2.from_angle(i * TAU / 22) * Vector2(70, 32) * rng.randf_range(0.82, 1.12))
	var water := Color("#163039").lerp(_ore, 0.16)
	draw_colored_polygon(edge, water)
	draw_polyline(edge.slice(0, 11), water.lightened(0.20), 2)
	draw_polyline(edge.slice(11), DARK, 4)
	for i: int in 5:
		var p := at + Vector2(rng.randf_range(-44, 44), rng.randf_range(-16, 16))
		draw_line(p, p + Vector2(rng.randf_range(6, 19), -1), water.lightened(0.24), 1.7)
	_glow.pools.append(at)


func _old_line(rng: RandomNumberGenerator) -> void:
	for i: int in _plan.track.size()-1:
		var a := _center(_plan.track[i])
		var b := _center(_plan.track[i+1])
		var ahead := a.direction_to(b)
		var start := a + ahead * 82 if i == 0 else a
		var finish := b - ahead * 75 if i == _plan.track.size()-2 else b
		_rail(start, finish, rng)
		if a.distance_to(b) >= 300.0:
			var center := a.lerp(b, 0.54)
			_chevron(center, ahead, BRASS)
			_chevron(center + ahead * 22, ahead, BRASS)
		if i > 0 and a.direction_to(_center(_plan.track[i-1])) != -ahead:
			draw_circle(a, 21, DARK)
			draw_arc(a, 17, 0, TAU, 20, EDGE, 2)
			_chevron(a, ahead, BRASS)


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
	_glow.lights.append(at)
	for size: int in [65,40,25]:
		draw_circle(at, size, Color(color,0.051))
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
	if rng.randf() < 0.46:
		_lamp(at+Vector2(30,11),BRASS.darkened(0.13))


func _sign(at: Vector2, title: String, branch: float, color: Color) -> void:
	draw_rect(Rect2(at+Vector2(-4,-2), Vector2(8,44)), Color("#50463a"))
	_lamp(at + Vector2(91,-9), color)
	draw_rect(Rect2(at+Vector2(-75,-27), Vector2(150,36)), DARK)
	draw_rect(Rect2(at+Vector2(-73,-25), Vector2(146,32)), color.darkened(0.79))
	draw_rect(Rect2(at+Vector2(-73,-25), Vector2(146,32)), color.darkened(0.35), false, 2)
	_chevron(at+Vector2(-55,-10), Vector2(0,branch), color)
	_label(title, at+Vector2(-41,-2), 18, color)


func _label(words: String, at: Vector2, size: int, color: Color) -> void:
	draw_string_outline(FieldLedger.BODY, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, DARK)
	draw_string(FieldLedger.BODY, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _chevron(at: Vector2, direction: Vector2, color: Color) -> void:
	var ortho := direction.orthogonal()
	draw_polyline(PackedVector2Array([at-direction*7+ortho*7, at+direction*4, at-direction*7-ortho*7]), color, 3)


func _rope(at: Vector2) -> void:
	_lamp(at+Vector2(-66,-55),BRASS)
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
	_label("ROPE", at+Vector2(-23,83), 18, SAGE)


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


func _winch_drum(at: Vector2) -> void:
	var active := _winch > 1
	var brass := BRASS if active else EDGE
	for x: int in [-42,42]:
		draw_line(at + Vector2(x,11), at + Vector2(x,-68), Color("#796048"), 14)
		draw_line(at + Vector2(x+2,11), at + Vector2(x+2,-68), DARK, 2)
	draw_line(at + Vector2(-63,-63), at + Vector2(63,-63), DARK, 16)
	draw_line(at + Vector2(-60,-65), at + Vector2(61,-65), Color("#916b44"), 10)
	draw_line(at + Vector2(-50,-18), at + Vector2(61,-18), DARK, 12)
	for x: int in range(-23,26,6):
		draw_line(at + Vector2(x,-39), at + Vector2(x-3,1), brass.darkened(0.24), 5)
	var wheel := at + Vector2(46,-18)
	draw_circle(wheel, 29, DARK)
	draw_arc(wheel, 23, 0, TAU, 30, brass, 4)
	for i: int in 6:
		draw_line(wheel, wheel + Vector2.from_angle(i * TAU / 6) * 22, brass, 3)
	draw_circle(wheel, 6, BONE)
	if active:
		_lamp(at + Vector2(-54,-70), BRASS)
		_label("LIFT  ·  %d" % _winch, at + Vector2(-34,44), 19, BRASS)


func _fissure(at: Vector2, toward: Vector2) -> void:
	var crack := PackedVector2Array()
	for p: Vector2 in [Vector2(4,-74),Vector2(-9,-42),Vector2(6,-26),Vector2(-15,1),Vector2(3,30),Vector2(-7,60)]:
		crack.append(at + p)
	draw_polyline(crack, DARK, 12)
	draw_polyline(crack, VEIN.darkened(0.34), 4)
	draw_polyline(crack.slice(1,4), VEIN, 2)
	draw_line(crack[3], crack[3] - toward * 28 + Vector2(0,22), VEIN, 2)
	for i: int in 3:
		var chip := at - toward * (45 + i * 36) + Vector2(0, 27 + sin(3.8 * i) * 21)
		_stone(chip, Vector2(10,6), VEIN.darkened(0.25 + 0.10 * i))


func _balance() -> void:
	# Offset the pans toward the outside so the player can see both at the interaction points.
	var outward := _point(&"print").direction_to(_point(&"gift")) * 56
	var gift := _point(&"gift") + outward
	var rubbing := _point(&"print") - outward
	var center := (gift + rubbing) * 0.5
	# Two pans hang from the same beam. The unused offering sinks when the other is taken.
	var empty := _choice != &""
	var tilt := 0 if not empty else (-30 if _choice == &"gift" else 30)
	draw_line(center + Vector2(0,16), center + Vector2(0,-149), DARK, 19)
	draw_line(center + Vector2(-3,6), center + Vector2(-3,-149), Color("#847054"), 10)
	var left := gift + Vector2(0,-119+tilt)
	var right := rubbing + Vector2(0,-119-tilt)
	draw_line(left,right,DARK,17)
	draw_line(left,right,BRASS.darkened(0.36),8)
	draw_circle(center + Vector2(0,-119), 19, DARK)
	draw_arc(center + Vector2(0,-119), 15, 0, TAU, 22, BRASS, 3)
	for hook: Vector2 in [left,right]:
		var pan := hook + Vector2(0,104)
		for side: int in [-1,1]:
			draw_line(hook, pan + Vector2(side*59,0), BONE.darkened(0.23), 2)
		draw_arc(pan - Vector2(0,78), 99, PI*0.299, PI*0.701, 32, DARK, 12)
		draw_arc(pan - Vector2(0,78), 99, PI*0.299, PI*0.701, 32, BRASS.darkened(0.25), 6)
	if empty:
		return
	var item_id: int = Item.SUPPLIES[_gift][0]
	var icon: Texture2D = get_node("/root/ItemIcons").get_icon(item_id)
	if icon != null:
		draw_texture_rect(icon, Rect2(gift-Vector2(28,66), Vector2(56,56)), false)
	var title: String = Item.SUPPLIES[_gift][1]
	var width := FieldLedger.BODY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_label(title, gift + Vector2(-width * 0.5, 52), 20, BRASS)
	var page := rubbing - Vector2(0,39)
	draw_rect(Rect2(page-Vector2(27,34),Vector2(54,68)), DARK)
	draw_rect(Rect2(page-Vector2(23,30),Vector2(46,60)), Color("#58998f"))
	draw_arc(page, 16, 0, TAU, 26, VEIN, 2)
	for i: int in 3:
		var spoke := Vector2.UP.rotated(i * TAU / 3)
		draw_line(page, page + spoke * 22, BONE, 2)
	_label("+%d XP" % _print_xp, rubbing + Vector2(-30,52), 20, VEIN)
