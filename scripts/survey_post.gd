class_name SurveyPost
extends Node2D

## A location has one survey point and one supply cache, each with a separate foot anchor.
const BUILDINGS := preload("res://assets/survey_settlements.png")
const GEAR := preload("res://assets/field_equipment.png")
const RELIEF := preload("res://assets/backcountry_props.png")
const SHADOW := preload("res://assets/scenery_shadow.tres")
# Columns in each region's painted scenery row, in BiomeData.LAND order.
# Oak, hanging moss, fir, tilted slate, basalt columns.
const SKYLINE := [0, 4, 4, 6, 0]
# Ferns, cattails, frosted brush, loose shale, cooling slag.
const VERGE := [7, 2, 3, 3, 3]
const CACHE := Vector2(157, 86)
const LAB := Vector2(-155, 94)
const ROPE := Vector2(-105, -24)
const COVER := Vector2(95, 150)
var site: SurveySite
var stocked := true
var searched := false
var carries_sign := false
var sample_filed := false
var bearings := PackedVector2Array()
var _phase := 0.0


func configure(place: SurveySite, evidence: bool) -> void:
	site = place
	position = place.position
	carries_sign = evidence
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_phase = float(site.id)
	set_process(site.kind in [&"camp", &"den", &"village"] or (site.kind == &"ruin" and evidence))


func _process(delta: float) -> void:
	# Leave off-camera posts cached. Only the signal cloth, chimney or lantern moves.
	if get_viewport_rect().grow(350).has_point(get_global_transform_with_canvas().origin):
		_phase = fmod(_phase + delta * 2.4, TAU)
		queue_redraw()


func _draw() -> void:
	if site == null:
		return
	match site.kind:
		&"camp": _camp()
		&"relay": _building(2, Vector2(-30, -12), 226)
		&"refuge": _building(3, Vector2(-75, -10), 235)
		&"village": _village()
		&"den": _den()
		&"ruin": _ruin()
	if carries_sign and site.kind in [&"village", &"den"]:
		_gear(7, Vector2(-8, 12), 60)
		draw_line(Vector2(-13, -12), Vector2(13, -8), Color("#f0e2b9"), 5)
	_gear(5 if stocked else 6, CACHE, 72)
	if site.kind in [&"camp", &"refuge"]:
		_bench()
	var foot := Vector2(-32, 52)
	draw_line(foot, foot + Vector2(0, -24), Color("#352f26"), 4)
	draw_rect(Rect2(foot + Vector2(-5, -28), Vector2(15, 9)), Color("#c28555") if not searched else Color("#b4c0a3"))


func _camp() -> void:
	_relief(SKYLINE[site.region], Vector2(-114, -90), 256)
	_relief(VERGE[site.region], Vector2(174, -83), 105)
	_gear(0, Vector2(-133, -27), 200)
	_relief(VERGE[site.region], Vector2(-206, -12), 86)
	_building(2, Vector2(120, -78), 155)
	_lamplight(Vector2(-105, -97))
	# Keep the route arrows below the wind pennant, clear of the keeper.
	var post := Vector2(36, -37)
	var top := post + Vector2.UP * 165
	draw_line(post, top, Color("#36291f"), 8)
	draw_line(post + Vector2.LEFT, top + Vector2.LEFT, Color("#b48b5e"), 3)
	_pennant(top + Vector2.DOWN * 6)
	for i: int in bearings.size():
		var start := post + Vector2.UP * (96 - i * 10)
		var tip := start + bearings[i] * 33
		draw_line(start, tip, Color("#422f24"), 9)
		draw_line(start, tip, Color("#c79563"), 5)
		draw_line(tip - bearings[i].rotated(0.55) * 9, tip, Color("#f5d69c"), 4)


func _pennant(at: Vector2) -> void:
	var fold := at + Vector2(24, 3 + sin(_phase) * 4)
	var tail := at + Vector2(57, 8 + sin(_phase - 1.4) * 8)
	var cloth := PackedVector2Array([at, fold, tail, tail + Vector2(-13, 9),
		tail + Vector2(-3, 17), fold + Vector2(0, 21), at + Vector2(0, 24), at])
	draw_polyline(cloth, Color("#4b3025"), 4, true)
	draw_colored_polygon(cloth.slice(0, -1), Color("#bc532d"))
	draw_polyline(PackedVector2Array([at, fold, tail]), Color("#ffb260"), 2, true)
	draw_line(at + Vector2(8, 2), at + Vector2(8, 21), Color("#e6bc74"), 5)


func _village() -> void:
	var biome := BiomeData.LAND[site.region]
	_relief(SKYLINE[site.region], Vector2(-71, -133), 234)
	var hall := Vector2(-128, -47)
	match biome:
		BiomeData.Biome.SWAMP:
			# Raise the market above its timber piles.
			_pier(Vector2(-128, -52), 212)
			_pier(Vector2(111, -73), 151)
			hall.y -= 36
			_gear(1, Vector2(111, -109), 145)
		BiomeData.Biome.ICE:
			_relief(0, Vector2(122, -78), 216)
			_gear(1, Vector2(76, -73), 142)
			_relief(1, Vector2(145, -59), 90)
		BiomeData.Biome.ROCKY:
			_relief(5, Vector2(111, -106), 164)
			_gear(2, Vector2(107, -51), 133)
		BiomeData.Biome.LAVA:
			_relief(4, Vector2(152, -102), 162)
			_gear(0, Vector2(77, -56), 155)
		_:
			_gear(1, Vector2(98, -81), 149)
			_relief(2, Vector2(139, -45), 109)
	_building(0, hall, 232)
	_relief(VERGE[site.region], hall + Vector2(-78, 20), 98)
	_smoke(hall + Vector2(-54, -189))
	# An open ledger marks the freight table at the inspection point.
	_gear(7, Vector2(76, 11), 73)
	_table(Vector2(8, 8))
	draw_rect(Rect2(-13, -33, 37, 13), Color("#dbb97c"))
	draw_line(Vector2(3, -33), Vector2(4, -20), Color("#89623d"), 2)
	draw_line(Vector2(10, -28), Vector2(20, -27), Color("#90663e"), 2)


func _pier(foot: Vector2, width: float) -> void:
	for offset: float in [-0.42, 0.0, 0.42]:
		var base := foot + Vector2(offset * width, 0)
		var top := base + Vector2(0, -55)
		draw_line(base, top, Color("#35291f"), 14)
		draw_line(base + Vector2(-2, -4), top, Color("#956e43"), 6)
	draw_rect(Rect2(foot + Vector2(-width * 0.5, -39), Vector2(width, 12)), Color("#442d20"))
	draw_rect(Rect2(foot + Vector2(-width * 0.5, -39), Vector2(width, 4)), Color("#af8757"))


func _den() -> void:
	# Leave the mouth and its western rope clear of the flanking outcrops.
	var flank := Vector2(84, -56)
	_relief(SKYLINE[site.region], flank, 256)
	match BiomeData.LAND[site.region]:
		BiomeData.Biome.GRASS: _relief(6, Vector2(-158, -54), 156)
		BiomeData.Biome.SWAMP: _relief(1, Vector2(-142, -47), 172)
		BiomeData.Biome.ICE: _relief(1, Vector2(-122, -51), 211)
		BiomeData.Biome.ROCKY: _relief(0, Vector2(-116, -44), 235)
		BiomeData.Biome.LAVA: _relief(4, Vector2(-142, -60), 217)
	_building(1, Vector2(-25, -13), 255)
	if BiomeData.LAND[site.region] == BiomeData.Biome.ICE:
		_relief(2, Vector2(103, -6), 137)
	else:
		_relief(VERGE[site.region], Vector2(101, -11), 133)
	_lamplight(Vector2(-97, -99))
	var anchor := ROPE + Vector2(6, -58)
	var cord := PackedVector2Array([anchor, anchor + Vector2(-13, 22), ROPE, ROPE + Vector2(11, 12)])
	draw_polyline(cord, Color("#392718"), 9, true)
	draw_polyline(cord, Color("#edc383"), 4, true)
	for i: int in 3:
		var coil := ROPE + Vector2(0, 13 + 5 * i)
		draw_arc(coil, 12, 0, TAU, 20, Color("#412d1d"), 7, true)
		draw_arc(coil, 12, 0, TAU, 20, Color("#ecc27b"), 3, true)


func _ruin() -> void:
	_relief(SKYLINE[site.region], Vector2(95, -82), 252)
	_relief(VERGE[site.region], Vector2(-130, -40), 151)
	_gear(3, Vector2(0, -5), 255)
	_relief(VERGE[site.region], Vector2(87, 2), 79)
	_gear(0, COVER, 130)
	var line := PackedVector2Array([Vector2(-238, -55), Vector2(-171, -14), Vector2(-124, -21), Vector2(-55, 4), Vector2(13, -49)])
	var stake := line[0] + Vector2(13, 51)
	draw_line(stake, line[0] + Vector2(-5, -18), Color("#3d2c20"), 12)
	draw_line(stake + Vector2.LEFT * 2, line[0] + Vector2(-6, -15), Color("#986541"), 5)
	draw_polyline(line, Color("#332e28"), 6)
	draw_polyline(line, Color("#b2ac93"), 2)
	if carries_sign:
		for i: int in range(1, 4):
			var p := line[i]
			var flutter := Vector2(sin(_phase - i) * 4, 0)
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(11, -1), p + Vector2(17, 15) + flutter,
				p + Vector2(8, 10) + flutter, p + Vector2(4, 17) + flutter]), Color("#fff1cc"))


func _table(foot: Vector2) -> void:
	_shadow(foot, 83)
	for x: int in [-22, 22]:
		draw_line(foot + Vector2(x, -2), foot + Vector2(x, -25), Color("#432f23"), 7)
	draw_rect(Rect2(foot + Vector2(-34, -35), Vector2(68, 22)), Color("#3f2c20"))
	draw_rect(Rect2(foot + Vector2(-32, -34), Vector2(64, 15)), Color("#a37648"))
	draw_line(foot + Vector2(-31, -19), foot + Vector2(31, -19), Color("#d0ab71"), 2)


func _bench() -> void:
	_table(LAB)
	draw_rect(Rect2(LAB.x - 15, LAB.y - 46, 11, 15), Color("#e2cead"))
	draw_rect(Rect2(LAB.x - 13, LAB.y - 39, 7, 6), Color("#8b493b") if sample_filed else Color("#729290"))
	draw_rect(Rect2(LAB.x + 4, LAB.y - 35, 18, 4), Color("#d4ccad"))


func _lamplight(at: Vector2) -> void:
	var flicker := 1.0 + 0.09 * sin(_phase * 3) + 0.05 * sin(_phase * 7)
	for radius: int in [31, 23, 16, 10]:
		draw_circle(at, radius * flicker, Color("#ff912621"), true, -1, true)
	draw_circle(at, 4 * flicker, Color("#ffe4a0"), true, -1, true)


func _smoke(chimney: Vector2) -> void:
	for i: int in 6:
		var age := fposmod(_phase / TAU + i / 6.0, 1.0)
		var drift := Vector2(43 * age * age + 6 * sin(_phase + i) * age, -71 * age)
		draw_circle(chimney + drift, 7 + 12 * age, Color(0.90, 0.85, 0.75, 0.3 * (1.0 - age)), true, -1, true)


func _shadow(foot: Vector2, width: float) -> void:
	draw_texture_rect(SHADOW, Rect2(foot - Vector2(width * 0.55, width * 0.17), Vector2(width * 1.1, width * 0.28)), false)


func _relief(column: int, foot: Vector2, width: float) -> void:
	_shadow(foot, width)
	var cell := Vector2(176, 176)
	draw_texture_rect_region(RELIEF, Rect2(foot - Vector2(0.5, 0.97) * width, Vector2.ONE * width),
		Rect2(Vector2(column, site.region) * cell, cell))


func _building(index: int, foot: Vector2, width: float) -> void:
	_shadow(foot, width)
	var src := Rect2((index % 2) * 192, floori(index / 2.0) * 192, 192, 192)
	draw_texture_rect_region(BUILDINGS, Rect2(foot - Vector2(width * 0.5, width * 0.98), Vector2.ONE * width), src)


func _gear(index: int, foot: Vector2, width: float) -> void:
	_shadow(foot, width)
	var src := Rect2((index % 4) * 128, floori(index / 4.0) * 128, 128, 128)
	draw_texture_rect_region(GEAR, Rect2(foot - Vector2(width * 0.5, width * 0.969), Vector2.ONE * width), src)
