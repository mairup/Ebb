extends Node2D

## A separate canvas item keeps the static rock face out of the animation loop.
const AQUA := Color("#89fff1")
var pools := PackedVector2Array()
var lights := PackedVector2Array()
var fault := Vector2.INF
var toward := Vector2.ZERO
var _time := 0.0
var _spark := Vector2.ZERO
var _tint := Color.WHITE
var _life := 0.0
var _glint := GradientTexture2D.new()


func _ready() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.14, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.6), Color(Color.WHITE, 0.12), Color.TRANSPARENT])
	_glint.gradient = gradient
	_glint.fill = GradientTexture2D.FILL_RADIAL
	_glint.fill_from = Vector2(0.5, 0.5)
	_glint.fill_to = Vector2(1.0, 0.5)
	_glint.width = 96
	_glint.height = 96
	z_index = 1


func burst(at: Vector2, color: Color) -> void:
	_spark = at
	_tint = color
	_life = 1.0


func _process(delta: float) -> void:
	_time += delta
	_life = maxf(0.0, _life - delta * 1.35)
	queue_redraw()


func _draw() -> void:
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect().get_center() - global_position
	var visible_area := Rect2(view - get_viewport_rect().size * 0.5, get_viewport_rect().size).grow(300)
	for at: Vector2 in pools:
		if visible_area.has_point(at):
			var phase := fposmod(_time * 0.49 + at.x * 0.027, 1.0)
			draw_set_transform(at, 0, Vector2(1,0.42))
			draw_arc(Vector2.ZERO, 3 + 41 * phase, 0.25, 5.2, 24, Color(AQUA, 0.5 * (1.0-phase)), 2)
	draw_set_transform(Vector2.ZERO)
	for at: Vector2 in lights:
		if visible_area.has_point(at):
			var pulse := sin(_time * 2.8 + at.x * 0.01)
			_halo(at, 62 + pulse * 8, Color("#ffde93",0.26))
			for i: int in 3:
				var age := fposmod(_time * 0.22 + i * 0.34 + at.x * 0.125, 1.0)
				var drift := Vector2(sin(4.0 * age + i * 7.7) * (31 + i * 6), 13 - age * 95)
				draw_circle(at + drift, 1.8, Color("#ffe4ac", sin(age * PI) * 0.91))
	if fault.is_finite() and visible_area.has_point(fault):
		for i: int in 6:
			var t := _time * (1.4 + i * 0.06) + i * 7.7
			var path := (1.0 + cos(t * 0.83)) * (27 + i * 13)
			var p := fault - toward * (22 + path) + Vector2(0, sin(t) * 54 - 22)
			_halo(p, 26, Color(AQUA,0.32))
			var wings := Vector2(2 + absf(cos(t*6)) * 6, -5)
			draw_line(p, p + wings, AQUA, 3)
			draw_line(p, p + Vector2(-wings.x, wings.y), Color("#e6fff6"), 3)
	if _life > 0.0:
		_halo(_spark, 162, Color(_tint, _life * 0.6))
		for i: int in 17:
			var p := _spark + Vector2.from_angle(i * 2.4) * sqrt(1.0 - _life) * (45 + i * 6)
			p.y -= sin(_life * PI) * 49
			draw_line(p, p + Vector2(3, -7), Color(_tint, _life), 3)


func _halo(at: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(_glint, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2), false, color)
