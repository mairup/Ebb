class_name LavaRockfall
extends Node2D

signal rock_landed(at: Vector2, footprint: Vector2, damage: float)

## A foot-level shadow gives the player time to walk clear before each impact.
const WARNING_TIME: float = 1.55
const DUST_TIME: float = 0.38
const FOOTPRINT := Vector2(78.0, 47.0)
const ROCK_DAMAGE: float = 13.0
const OUTLINE := Color("#392f30")

var under_roof: bool = false
var fixed_site := Vector2.INF
var kiln_area: Rect2
var _player: ExpeditionPlayer
var _rng: RandomNumberGenerator
var _warning_left: float = 0.0
var _dust_left: float = 0.0
var _wait_left: float = 2.8
var _rock_shape := PackedVector2Array([Vector2(-20, -8), Vector2(-12, -23), Vector2(6, -26), Vector2(22, -9), Vector2(16, 8), Vector2(-9, 14), Vector2(-23, 3)])


func setup(player: ExpeditionPlayer, rng: RandomNumberGenerator) -> void:
	_player = player
	_rng = rng
	z_index = 8
	hide()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	var staged := fixed_site.is_finite()
	var inside_kiln := kiln_area.has_point(_player.global_position)
	var active := inside_kiln if staged else _player.region == 4 and not under_roof and not inside_kiln
	if not active or _player.hp <= 0.0 or _player.fly_mode:
		_warning_left = 0.0
		_dust_left = 0.0
		_wait_left = 0.15 if staged else 2.8
		hide()
		return
	if _warning_left > 0.0:
		_warning_left = maxf(0.0, _warning_left - delta)
		if _warning_left <= 0.0:
			_dust_left = DUST_TIME
			var footprint := FOOTPRINT * scale
			rock_landed.emit(global_position, footprint, ROCK_DAMAGE)
			var offset := (_player.global_position - global_position) / footprint
			if not under_roof and offset.length_squared() <= 1.0:
				_player.take_rock_hit(ROCK_DAMAGE)
		queue_redraw()
	elif _dust_left > 0.0:
		_dust_left = maxf(0.0, _dust_left - delta)
		queue_redraw()
		if _dust_left <= 0.0:
			hide()
	else:
		_wait_left -= delta
		if _wait_left <= 0.0:
			# The landing site stays fixed from the moment its shadow appears.
			if staged:
				global_position = fixed_site
			else:
				var scatter := Vector2.RIGHT.rotated(_rng.randf_range(0.0, TAU)) * _rng.randf_range(0.0, 29.0)
				global_position = _player.global_position + _player.velocity.limit_length(180.0) * 0.34 + scatter
			_warning_left = WARNING_TIME
			_wait_left = 2.25 if staged else _rng.randf_range(3.4, 5.9)
			show()
			queue_redraw()


func _draw() -> void:
	var progress := 1.0 - _warning_left / WARNING_TIME
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, FOOTPRINT.y / FOOTPRINT.x))
	if _warning_left > 0.0:
		draw_circle(Vector2.ZERO, FOOTPRINT.x, Color(0.11, 0.08, 0.09, 0.23 + progress * 0.29))
		draw_arc(Vector2.ZERO, FOOTPRINT.x, 0.0, TAU, 48, Color("#f0ad79"), 3.0, true)
		draw_circle(Vector2.ZERO, lerpf(8.0, 34.0, progress), Color("#302831ba"))
		draw_set_transform(Vector2(0.0, -205.0 * (1.0 - progress * progress) - 6.0), progress * 0.6)
		draw_colored_polygon(_rock_shape, OUTLINE)
		draw_colored_polygon(PackedVector2Array([Vector2(-16, -8), Vector2(-10, -20), Vector2(4, -22), Vector2(14, -10), Vector2(3, -3)]), Color("#9c7160"))
		draw_line(Vector2(-4, 6), Vector2(8, -8), Color("#d28a5c"), 2.5)
	elif _dust_left > 0.0:
		var dust := 1.0 - _dust_left / DUST_TIME
		draw_arc(Vector2.ZERO, FOOTPRINT.x * (0.42 + dust * 0.75), 0.0, TAU, 35, Color(0.88, 0.69, 0.47, 1.0 - dust), 4.0, true)
		for i: int in 7:
			var debris := Vector2.RIGHT.rotated(TAU * i / 7.0) * FOOTPRINT.x * (0.28 + dust * 0.9)
			draw_circle(debris, (1.0 - dust) * 5.0 + 1.0, Color(0.40, 0.31, 0.29, 1.0 - dust))
