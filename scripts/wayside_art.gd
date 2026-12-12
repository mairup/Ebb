class_name WaysideArt
extends Node2D

## The painted objects have different baselines and silhouettes on the same sheet.
const SHEET := preload("res://assets/wayside.png")
const FRAMES := [
	Rect2(54, 6, 228, 307), Rect2(355, 1, 216, 312), Rect2(655, 3, 235, 310), Rect2(981, 1, 201, 312),
	Rect2(46, 319, 240, 331), Rect2(371, 318, 211, 331), Rect2(653, 316, 243, 339), Rect2(963, 318, 242, 332),
	Rect2(24, 663, 277, 265), Rect2(331, 655, 276, 270), Rect2(631, 658, 291, 268), Rect2(993, 654, 220, 280),
	Rect2(5, 951, 306, 288), Rect2(376, 932, 229, 313), Rect2(633, 972, 277, 263), Rect2(957, 944, 281, 302)
]
const HEIGHTS := [73, 78, 71, 72, 76, 69, 78, 72, 57, 46, 52, 81, 113, 96, 43, 76]
const Kind := TrailCompany.Kind
var company: TrailCompany
var _phase := 0.0


func setup(crew: TrailCompany, atmosphere: TrailAtmosphere) -> void:
	company = crew
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for point: Vector2 in crew.camps:
		atmosphere.add_lamp(self, point + Vector2(-40, -28), 1.65, Color("#ffd086"), 0.64)


func _process(delta: float) -> void:
	if visible:
		_phase = fmod(_phase + delta, TAU * 10.0)
		queue_redraw()


func _draw() -> void:
	var world_rect := get_canvas_transform().affine_inverse() * get_viewport_rect().grow(220.0)
	for stop: TrailCompany.Stop in company.stops:
		if not world_rect.has_point(stop.position):
			continue
		var point := stop.position
		var phase := _phase + fmod(point.x, TAU)
		if stop.kind < Kind.HIVE:
			var prop: int = [Kind.SCOPE, Kind.SIGN, Kind.FLOWERS, Kind.MAIL, Kind.HIVE, Kind.FIRE, Kind.TENT, Kind.SCOPE][stop.kind]
			_sprite(prop, point + Vector2(-66, -8), 0.86)
			_sprite(stop.kind, point, 1.0 + 0.012 * sin(phase * 2.4))
			if not stop.spent:
				_glint(point + Vector2(0, -89), phase, Color("#ffde8a"))
		elif not stop.spent:
			_sprite(stop.kind, point, 1.0)
			if stop.kind in [Kind.TENT, Kind.FIRE]:
				for i: int in 4:
					var heat := fposmod(phase * 0.6 + i * 0.25, 1.0)
					var drift := Vector2(9 * sin(phase * 2.0 + i) + 10 * heat, -23 - 63 * heat)
					draw_circle(point + drift, 1.7 * (1.0 - heat), Color(1.0, 0.76, 0.32, 1.0 - heat))
			else:
				_glint(point + Vector2(6, -HEIGHTS[stop.kind] * 0.84), phase, Color("#fff1ba"))
		elif stop.kind in [Kind.TENT, Kind.SIGN, Kind.SCOPE, Kind.HIVE, Kind.FIRE]:
			_sprite(stop.kind, point, 1.0, Color("#978f84"))


func _sprite(index: int, foot: Vector2, scale_y: float, tint: Color = Color.WHITE) -> void:
	var frame: Rect2 = FRAMES[index]
	var size := frame.size * (float(HEIGHTS[index]) / frame.size.y)
	size.y *= scale_y
	draw_set_transform(foot, 0.0, Vector2(1, 0.26))
	draw_circle(Vector2.ZERO, size.x * 0.48, Color("#140e0973"))
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(SHEET, Rect2(foot - Vector2(size.x * 0.5, size.y - 3), size), frame, tint)


func _glint(center: Vector2, phase: float, tint: Color) -> void:
	var pulse := pow(0.5 + 0.5 * sin(phase * 2.2), 3.0)
	var radius := 3.0 + 4.0 * pulse
	draw_circle(center, radius * 1.8, Color(tint, 0.12 * pulse))
	draw_circle(center, 2.9, Color("#442707"))
	for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(center - direction * radius, center + direction * radius, tint, 1.6, true)
	draw_circle(center, 1.9, Color.WHITE)
