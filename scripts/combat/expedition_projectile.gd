extends Node2D

var kind: StringName
var motion: Vector2
var damage: float
var life: float
var radius: float


func _draw() -> void:
	match kind:
		&"blood":
			draw_colored_polygon(PackedVector2Array([Vector2(-28, 0), Vector2(-1, -6), Vector2(7, 0), Vector2(-1, 6)]), Color("#8f2549"))
			draw_circle(Vector2.ZERO, 6, Color("#f15075"))
			draw_circle(Vector2(2, -2), 2.5, Color("#ffe4ac"))
		&"web", &"heavy_web":
			draw_circle(Vector2.ZERO, 12, Color("#284052"), false, 4)
			draw_arc(Vector2.ZERO, 10, 0, TAU, 7, Color("#e6f4e3"), 2)
			draw_arc(Vector2.ZERO, 5, 0, TAU, 7, Color("#e6f4e3"), 2)
			for i: int in 6:
				draw_line(Vector2.ZERO, Vector2.RIGHT.rotated(i * TAU / 6) * 13, Color("#f7ffff"), 1.7)
		&"thorn":
			draw_colored_polygon(PackedVector2Array([Vector2(-19, -6), Vector2(14, 0), Vector2(-19, 6), Vector2(-12, 0)]), Color("#352634"))
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -3), Vector2(11, 0), Vector2(-14, 3)]), Color("#f7dca0"))
		&"magma":
			draw_colored_polygon(PackedVector2Array([Vector2(-32, -5), Vector2(-8, -9), Vector2(3, 0), Vector2(-10, 9)]), Color("#bc4330"))
			draw_circle(Vector2.ZERO, 13, Color("#812c2e"))
			draw_circle(Vector2.ONE * -1, 10, Color("#ff9042"))
			draw_circle(Vector2(2, -2), 5, Color("#ffdf88"))
