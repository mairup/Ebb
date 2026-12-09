class_name FieldReadout
extends RefCounted

## Drawn in the dossier's 1920 × 1080 reference space. The compass and dressing
## stay on the edge of the view; ink, stitches and text are live game state.
const DRESSING := preload("res://assets/dressing_tag.png")
const STRAP := preload("res://assets/compass_strap.png")
const INK := Color("#35251c")
const SOFT_INK := Color("#594931")
const BLOOD := Color("#973923")
const LINEN := Color("#fff1cc")
const BRASS := Color("#e0b678")
const SLIP := Color("#2a3023")
const MAP_TAG := Vector2(35, 1002)
const JOURNAL_TAG := Vector2(182, 1002)
const TRAINING_TAG := Vector2(33, 214)
var prompt_rect := Rect2()

var _blood := -1.0
var _breath := -1.0
var _research := 0.0
var _level := -1
var _needle := NAN
var _site := ""
var _site_age := 0.0
var _prompt := ""
var _prompt_age := 0.0


func advance(delta: float, blood: float, breath: float, progress: float, level: int, bearing: Vector2, site: String, prompt: String) -> void:
	if _blood < 0:
		_blood = blood
		_breath = breath
	var ease_amount := 1.0 - exp(-10.0 * delta)
	_blood = lerpf(_blood, blood, ease_amount)
	_breath = lerpf(_breath, breath, ease_amount)
	_research = 0.0 if _level != level else lerpf(_research, progress, ease_amount)
	_level = level
	if bearing.is_zero_approx():
		_needle = NAN
	elif is_nan(_needle):
		_needle = bearing.angle()
	else:
		_needle = lerp_angle(_needle, bearing.angle(), 1.0 - exp(-6.0 * delta))
	_site_age = minf(6.0, _site_age + delta) if _site == site else 0.0
	_site = site
	_prompt_age = minf(1.0, _prompt_age + delta) if _prompt == prompt else 0.0
	_prompt = prompt


func condition(hud: Control, heading: Font, body: Font, hp: float, maximum: float, stamina: float, ceiling: float, level: int, xp: int, needed: int, hurt: float) -> void:
	var jostle := Vector2(2.4 * hurt * sin(hurt * TAU), 0)
	hud.draw_texture_rect(DRESSING, Rect2(Vector2(17, 15) + jostle, Vector2(463, 191)), false)
	var x := 109.0 + jostle.x
	_text(hud, heading, Vector2(x, 77), "Blood", 29, INK)
	var digits := "%d / %d" % [ceili(hp), roundi(maximum)]
	_fitted(hud, heading, Vector2(x + 101, 77), digits, 37, 225, BLOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	_stroke(hud, Vector2(x, 92), 327, 14, maxf(0, _blood), BLOOD)
	_text(hud, body, Vector2(x, 133), "Stamina", 24, INK)
	_stroke(hud, Vector2(x + 100, 120), 123, 7, maxf(0, _breath), Color("#4c6048"))
	hud.draw_string(body, Vector2(x + 230, 132), "%d/%d" % [roundi(stamina), roundi(ceiling)], HORIZONTAL_ALIGNMENT_RIGHT, 96, 22, SOFT_INK)
	_text(hud, heading, Vector2(x, 162), "Level %d" % level, 24, INK)
	_stroke(hud, Vector2(x + 100, 151), 123, 6, _research, Color("#966126"))
	hud.draw_string(body, Vector2(x + 222, 161), "%d/%d XP" % [xp, needed], HORIZONTAL_ALIGNMENT_RIGHT, 104, 20, SOFT_INK)


func _stroke(hud: Control, p: Vector2, w: float, h: float, amount: float, color: Color) -> void:
	# Two strokes of dry pigment sit on the cloth. Short tick marks survive a low reserve.
	hud.draw_line(p + Vector2(1, h * 0.5), p + Vector2(w, h * 0.5 - 1), Color("#7963497f"), h)
	var n := w * clampf(amount, 0.0, 1.0)
	if n >= 1.0:
		hud.draw_line(p + Vector2(0, h * 0.49), p + Vector2(n, h * 0.45), color, h)
		hud.draw_line(p + Vector2(0, 2), p + Vector2(n, 1), color.lightened(0.18), 1.0)
	for i: int in range(1, 5):
		var tick := p + Vector2(w * float(i) / 5.0, h + 1)
		hud.draw_line(tick, tick + Vector2(0, 3), SOFT_INK, 1)


func course(hud: Control, heading: Font, body: Font, region_name: String, chapter: int, mission: String, bearing: String, sheet: String = "") -> void:
	var r := Rect2(1384, 12, 513, 157)
	hud.draw_texture_rect(STRAP, r, false)
	var pivot := r.position + r.size * Vector2(0.116, 0.585)
	for i: int in 8:
		var out := Vector2.UP.rotated(i * TAU / 8.0)
		hud.draw_line(pivot + out * 30, pivot + out * (35 if i % 2 == 0 else 32), BRASS, 1.3, true)
	hud.draw_string(body, pivot + Vector2(-13, -32), "N", HORIZONTAL_ALIGNMENT_CENTER, 26, 15, LINEN)
	if not is_nan(_needle):
		var along := Vector2.RIGHT.rotated(_needle)
		var side := along.orthogonal()
		hud.draw_colored_polygon(PackedVector2Array([pivot + along * 27, pivot + side * 4.5, pivot - side * 4.5]), Color("#e18d63"))
		hud.draw_colored_polygon(PackedVector2Array([pivot - along * 22, pivot + side * 4.5, pivot - side * 4.5]), LINEN)
	hud.draw_circle(pivot, 3.1, BRASS)
	var left := r.position.x + 123.0
	_fitted(hud, body, Vector2(left, 64), "%s   ·   %s" % [region_name, sheet if not sheet.is_empty() else "Survey %d" % chapter], 21, 365, BRASS)
	_fitted(hud, heading, Vector2(left, 104), mission, 33, 359, LINEN)
	var direction := bearing if not bearing.is_empty() else "No pin · M to choose a destination"
	_fitted(hud, body, Vector2(left, 135), direction, 20, 365, Color("#e9dbb9"))


func field_notes(hud: Control, heading: Font, body: Font, status: String, points: int, message: String, message_left: float, sheltered: bool) -> void:
	var status_y := TRAINING_TAG.y
	if points > 0:
		_slip(hud, heading, body, TRAINING_TAG, "U", "Choose training", 24)
		status_y += 52.0
	if not status.is_empty():
		var extent := body.get_multiline_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, 590, 23)
		var r := Rect2(33, status_y, minf(590, extent.x) + 32, extent.y + 14)
		_ribbon(hud, r)
		hud.draw_multiline_string(body, r.position + Vector2(15, 27), status, HORIZONTAL_ALIGNMENT_LEFT, 591, 23, -1, LINEN)
		status_y = r.end.y + 11
	if not _site.is_empty() and _site_age < 5.0:
		var alpha := smoothstep(0.0, 0.24, _site_age) * (1.0 - smoothstep(4.0, 5.0, _site_age))
		var trimmed := _site.replace("   ·   ", "  ·  ")
		var w := heading.get_string_size(trimmed, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
		var pen := Vector2((1920.0 - w) * 0.5, 151 + 8.0 * (1.0 - alpha))
		hud.draw_string_outline(heading, pen, trimmed, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, 6, Color(Color("#26291e"), alpha * 0.92))
		_text(hud, heading, pen, trimmed, 29, Color(LINEN, alpha))
		var half := minf(104.0, w * 0.36) * smoothstep(0.0, 0.40, _site_age)
		hud.draw_line(Vector2(960 - half, pen.y + 11), Vector2(960 + half, pen.y + 11), Color(BRASS, alpha), 1.6)
	prompt_rect = Rect2()
	if not _prompt.is_empty():
		var words := _prompt.trim_prefix("E   ·   ")
		var key := "E" if _prompt != words else ""
		var w := body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + (78 if not key.is_empty() else 34)
		var p := Vector2(38, maxf(status_y + 12, 325)) if sheltered else Vector2((1920.0 - w) * 0.5, 810)
		p.y += 8.0 * (1.0 - smoothstep(0, 0.18, _prompt_age))
		var bounds := _slip(hud, heading, body, p, key, words, 27)
		if not key.is_empty():
			prompt_rect = bounds
	if message_left > 0:
		var edge := minf(smoothstep(0, 0.25, 3.8 - message_left), smoothstep(0, 0.25, message_left))
		var message_at := Vector2(40, 912 + 9 * (1.0 - edge))
		hud.draw_string_outline(body, message_at, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 7, Color(Color("#1e251f"), edge))
		_text(hud, body, message_at, message, 26, Color(LINEN, edge))
	_slip(hud, heading, body, MAP_TAG, "M", "Map", 22)
	_slip(hud, heading, body, JOURNAL_TAG, "J", "Journal", 22)


static func tag_rect(body: Font, at: Vector2, key: String, words: String, pixels: int) -> Rect2:
	var left := 56.0 if not key.is_empty() else 17.0
	var width := body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + left + 22
	return Rect2(at, Vector2(width, 46))


func _slip(hud: Control, heading: Font, body: Font, at: Vector2, key: String, words: String, pixels: int) -> Rect2:
	var bounds := tag_rect(body, at, key, words, pixels)
	_ribbon(hud, bounds)
	if not key.is_empty():
		hud.draw_circle(at + Vector2(29, 23), 14, Color("#b5a078"))
		hud.draw_circle(at + Vector2(29, 23), 11.6, Color("#ddc59b"))
		hud.draw_string(heading, at + Vector2(16, 29), key, HORIZONTAL_ALIGNMENT_CENTER, 26, 20, INK)
	_text(hud, body, at + Vector2(56 if not key.is_empty() else 17, 31), words, pixels, LINEN)
	return bounds


func _ribbon(hud: Control, r: Rect2) -> void:
	# Reuse the actual dark canvas, without its compass. The clipped end reads as a cut strap.
	var points := PackedVector2Array([r.position + Vector2(1, 4), r.position + Vector2(r.size.x - 7, 0), Vector2(r.end.x, r.position.y + 7), r.end - Vector2(3, 3), Vector2(r.position.x + 7, r.end.y)])
	hud.draw_colored_polygon(points, SLIP)
	var uv := PackedVector2Array([Vector2(0.34, 0.30), Vector2(0.92, 0.30), Vector2(0.94, 0.35), Vector2(0.94, 0.89), Vector2(0.34, 0.89)])
	hud.draw_polygon(points, PackedColorArray([Color.WHITE]), uv, STRAP)
	hud.draw_line(r.position + Vector2(7, r.size.y - 5), r.end - Vector2(8, 6), Color("#b18a5569"), 1.3)


func _text(hud: Control, font: Font, at: Vector2, words: String, pixels: int, color: Color) -> void:
	hud.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _fitted(hud: Control, font: Font, at: Vector2, words: String, preferred: int, width: float, color: Color, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var pixels := preferred
	while pixels > 17 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	hud.draw_string(font, at, words, alignment, width, pixels, color)
