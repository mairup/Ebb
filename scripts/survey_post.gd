class_name SurveyPost
extends Node2D

## A location has one survey point and one supply cache, each with a separate foot anchor.
const BUILDINGS := preload("res://assets/survey_settlements.png")
const GEAR := preload("res://assets/field_equipment.png")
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


func configure(place: SurveySite, evidence: bool) -> void:
	site = place
	position = place.position
	carries_sign = evidence
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	if site == null:
		return
	match site.kind:
		&"camp":
			_gear(0, Vector2(-133, -27), 200)
			_building(2, Vector2(120, -78), 155)
			var post := Vector2(41, -37)
			draw_line(post, post + Vector2.UP * 74, Color("#4f3e30"), 6)
			for i: int in bearings.size():
				var start := post + Vector2.UP * (66 - i * 8)
				var tip := start + bearings[i] * 33
				draw_line(start, tip, Color("#c79563"), 5)
				draw_line(tip - bearings[i].rotated(0.55) * 9, tip, Color("#e2cd9e"), 4)
		&"relay": _building(2, Vector2(-30, -12), 226)
		&"refuge": _building(3, Vector2(-75, -10), 235)
		&"village":
			_building(0, Vector2(-133, -42), 227)
			_building(0, Vector2(95, -107), 153)
			_gear(7, Vector2(58, 16), 88)
			for i: int in 4:
				var p := Vector2(-168 + i * 22, 48 + i * 2)
				draw_line(p, p + Vector2(-3, -34), Color("#614c38"), 5)
				draw_line(p + Vector2(-3, -34), p + Vector2(-2, -24), Color("#d4b68a"), 2)
		&"den":
			_building(1, Vector2(-25, -13), 255)
			_gear(7, Vector2(93, 20), 77)
			for i: int in 6:
				var p := Vector2(-104 + i * 16, 105 - i * 11)
				draw_line(p, p + Vector2(7, -3), Color("#a99b73"), 3)
			var anchor := ROPE - Vector2(18, 30)
			draw_line(anchor, ROPE, Color("#40372e"), 7)
			draw_line(anchor, ROPE, Color("#ddbd83"), 3)
			draw_arc(ROPE + Vector2(0, 2), 7.0, 0, TAU, 12, Color("#cba566"), 3)
		&"ruin":
			_gear(3, Vector2(0, -5), 255)
			_gear(0, COVER, 130)
			var line := PackedVector2Array([Vector2(-238, -55), Vector2(-171, -14), Vector2(-124, -21), Vector2(-55, 4), Vector2(13, -49)])
			draw_polyline(line, Color("#332e28"), 6)
			draw_polyline(line, Color("#b2ac93"), 2)
			if carries_sign:
				for i: int in range(1, 4):
					var p := line[i]
					draw_colored_polygon(PackedVector2Array([p, p + Vector2(11, -1), p + Vector2(17, 10), p + Vector2(8, 7), p + Vector2(4, 13)]), Color("#efe3b8"))
	if carries_sign and site.kind in [&"village", &"den"]:
		_gear(7, Vector2(-8, 12), 60)
		draw_line(Vector2(-13, -12), Vector2(13, -8), Color("#f0e2b9"), 5)
	_gear(5 if stocked else 6, CACHE, 72)
	if site.kind in [&"camp", &"refuge"]:
		draw_rect(Rect2(LAB.x - 29, LAB.y - 7, 65, 11), Color("#252e26aa"))
		for x: int in [-22, 22]:
			draw_line(LAB + Vector2(x, -2), LAB + Vector2(x, -25), Color("#514837"), 5)
		draw_rect(Rect2(LAB.x - 32, LAB.y - 32, 64, 10), Color("#8b795d"))
		draw_rect(Rect2(LAB.x - 15, LAB.y - 46, 11, 15), Color("#e2cead"))
		draw_rect(Rect2(LAB.x - 13, LAB.y - 39, 7, 6), Color("#8b493b") if sample_filed else Color("#729290"))
		draw_rect(Rect2(LAB.x + 4, LAB.y - 35, 18, 4), Color("#d4ccad"))
	var foot := Vector2(-32, 52)
	draw_line(foot, foot + Vector2(0, -24), Color("#352f26"), 4)
	draw_rect(Rect2(foot + Vector2(-5, -28), Vector2(15, 9)), Color("#c28555") if not searched else Color("#b4c0a3"))


func _building(index: int, foot: Vector2, width: float) -> void:
	var src := Rect2((index%2) * 192, floori(index / 2.0) * 192, 192, 192)
	draw_texture_rect_region(BUILDINGS, Rect2(foot - Vector2(width * 0.5, width * 0.98), Vector2.ONE * width), src)


func _gear(index: int, foot: Vector2, width: float) -> void:
	var src := Rect2((index%4) * 128, floori(index / 4.0) * 128, 128, 128)
	draw_texture_rect_region(GEAR, Rect2(foot - Vector2(width * 0.5, width * 0.969), Vector2.ONE * width), src)
