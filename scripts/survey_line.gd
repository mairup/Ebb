class_name SurveyLine
extends Node2D

## Surveyors tied double orange streamers to the trail-side posts on their way east.
var _posts := PackedVector2Array()
var _lean := PackedFloat32Array()


func setup(seed_value: int) -> void:
	var rng := WorldSeed.new(seed_value).make_rng("survey_line")
	for leg: int in 4:
		var start := ExpeditionRoute.point(leg, seed_value)
		var end := ExpeditionRoute.point(leg + 1, seed_value)
		for i: int in range(1, 8):
			var t := (i + rng.randf_range(-0.2, 0.2)) / 8.0
			var x := lerpf(start.x, end.x, t)
			var y := ExpeditionRoute.center_y(x, seed_value) - rng.randf_range(89.0, 126.0)
			_posts.append(Vector2(x, y).round())
			_lean.append(rng.randf_range(-7.0, 6.0))
	z_index = 2
	queue_redraw()


func _draw() -> void:
	for i: int in _posts.size():
		var foot := _posts[i]
		var top := foot + Vector2(_lean[i], -54.0 if i % 4 == 0 else -35.0)
		draw_line(foot, foot + Vector2(18, 5), Color("#26322e75"), 5.0)
		draw_line(foot, top, Color("#292f2b"), 5)
		draw_line(foot - Vector2(1, 2), top - Vector2(1, 0), Color("#938774"), 1.5)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-4, 3), top + Vector2(15, 5), top + Vector2(22, 1), top + Vector2(15, 10), top + Vector2(-4, 8)]), Color("#db8b58"))
		draw_line(top + Vector2(-2, 11), top + Vector2(6, 14), Color("#f0bd83"), 2.0)
