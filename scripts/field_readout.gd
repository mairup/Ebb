class_name FieldReadout
extends RefCounted

## Drawn in the dossier's 1920 × 1080 reference space. The dressing stays in
## view while the compass only comes out for a marked destination.
const DRESSING := preload("res://assets/dressing_tag.png")
const STRAP := preload("res://assets/compass_strap.png")
const INK := Color("#35251c")
const SOFT_INK := Color("#594931")
const BLOOD := Color("#973923")
const LINEN := Color("#fff1cc")
const BRASS := Color("#e0b678")
const SLIP := Color("#2a3023")
# The writing sits between the torn binding and the right seam of the linen.
const DRESSING_RECT := Rect2(18, 15, 318, 106)
const BLOOD_SWATCH := Rect2(162, 44, 148, 18)
# Keep the compass round, with space for a two-line bearing to its right.
const COMPASS_RECT := Rect2(1520, 10, 378, 115)
const BRUSH_EDGE: Array[Vector2] = [
	Vector2(0, 0.58), Vector2(0.03, 0.28), Vector2(0.14, 0.17), Vector2(0.30, 0.21),
	Vector2(0.48, 0.08), Vector2(0.68, 0.13), Vector2(0.83, 0.03), Vector2(0.96, 0.12),
	Vector2(0.87, 0.29), Vector2(1, 0.23), Vector2(0.95, 0.42), Vector2(0.82, 0.53),
	Vector2(0.97, 0.54), Vector2(0.91, 0.73), Vector2(0.74, 0.84), Vector2(0.58, 0.77),
	Vector2(0.38, 0.96), Vector2(0.22, 0.89), Vector2(0.08, 1), Vector2(0.01, 0.78)]
# Align all three shortcuts along the bottom seam of the pocket roll.
const MAP_TAG := Vector2(26, 1006)
const JOURNAL_TAG := Vector2(141, 1006)
const TRAINING_TAG := Vector2(287, 1006)
# Allow 45 ordinary characters on one line, wrapping wider words above the roll.
const PROMPT_WIDTH := 540.0
const WRAP := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
# Even a full locker receipt must clear the pocket description at the right.
const NOTICE_WIDTH := 1120.0
const TAG_SIZE := 22
const TAG_HEIGHT := 46.0
var prompt_rect := Rect2()
var secondary_rect := Rect2()

var _blood := -1.0
var _breath := -1.0
var _needle := NAN
var _site := ""
var _site_age := 5.0
var _region := ""
var _mission := ""
var _mission_age := 5.0
var _prompt := ""
var _prompt_age := 0.0


## Ease the live reserves and time brief notices for discoveries and new leads.
func advance(delta: float, blood: float, breath: float, bearing: Vector2, site: String, prompt: String, region: String = "", mission: String = "") -> void:
	if _blood < 0:
		_blood = blood
		_breath = breath
	var ease_amount := 1.0 - exp(-10.0 * delta)
	_blood = lerpf(_blood, blood, ease_amount)
	_breath = lerpf(_breath, breath, ease_amount)
	if bearing.is_zero_approx():
		_needle = NAN
	elif is_nan(_needle):
		_needle = bearing.angle()
	else:
		_needle = lerp_angle(_needle, bearing.angle(), 1.0 - exp(-6.0 * delta))
	_site_age = minf(5.0, _site_age + delta)
	if site != _site or region != _region:
		_site_age = 0.0 if not site.is_empty() or region != _region else 5.0
		_site = site
		_region = region
	if mission != _mission:
		# The cover and journal already establish the first objective.
		_mission_age = 5.0 if _mission.is_empty() else 0.0
		_mission = mission
	_mission_age = minf(5.0, _mission_age + delta)
	_prompt_age = minf(1.0, _prompt_age + delta) if _prompt == prompt else 0.0
	_prompt = prompt


## A single blood wash and ten backstitches share the original linen.
func condition(hud: Control, heading: Font, body: Font, hurt: float) -> void:
	var jostle := Vector2(2.4 * hurt * sin(hurt * TAU), 0)
	var dressing := Rect2(DRESSING_RECT.position + jostle, DRESSING_RECT.size)
	hud.draw_texture_rect(DRESSING, dressing, false)
	var blood_ink := BLOOD if _blood <= 0.25 else INK
	_text(hud, heading, Vector2(86, 61) + jostle, "Blood", 24, blood_ink)
	_blood_wash(hud, dressing, 1.0, Color("#6a483d58"))
	_blood_wash(hud, dressing, clampf(_blood, 0, 1), Color("#a83e32"))
	_text(hud, body, Vector2(86, 91) + jostle, "Breath", 22, INK)
	# Ten backstitches form a single olive thread. The empty needle holes remain visible.
	for stitch: int in 10:
		var start := Vector2(BLOOD_SWATCH.position.x + stitch * 15, 85 + sin(stitch * 1.1) * 1.5) + jostle
		var end := start + Vector2(11, -4 + cos(stitch * 1.7))
		hud.draw_line(start, end, Color("#71634a99"), 1.3, true)
		hud.draw_circle(start, 1.9, SOFT_INK, true, -1.0, true)
		var sewn := clampf(_breath * 10 - stitch, 0, 1)
		if sewn > 0.01:
			var tip := start.lerp(end, sewn)
			hud.draw_line(start, tip, Color("#36422c"), 5.0, true)
			hud.draw_line(start + Vector2.UP, tip + Vector2.UP, Color("#778460"), 1.4, true)


func _blood_wash(hud: Control, dressing: Rect2, amount: float, tint: Color) -> void:
	if BLOOD_SWATCH.size.x * amount < 1:
		return
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for edge: Vector2 in BRUSH_EDGE:
		var on_cloth := BLOOD_SWATCH.position - DRESSING_RECT.position + BLOOD_SWATCH.size * Vector2(edge.x * amount, edge.y)
		points.append(dressing.position + on_cloth)
		uv.append(on_cloth / dressing.size)
	# Sample the original cloth at each point so folds and threads continue through the ink.
	hud.draw_polygon(points, PackedColorArray([tint]), uv, DRESSING)


## Sites and fresh reports fade. A pin keeps its name, direction and distance.
func course(hud: Control, heading: Font, body: Font, region_name: String, chapter: int, mission: String, bearing: String, sheet: String = "") -> void:
	if _site_age < 4.0:
		var location := _site.replace("   ·   ", "  ·  ")
		if location.is_empty():
			location = "%s  ·  %s" % [region_name, sheet if not sheet.is_empty() else "Survey %d" % chapter]
		_announcement(hud, heading, location, 85, _site_age)
	if _mission_age < 4.0:
		_announcement(hud, body, mission, 140, _mission_age)
	if bearing.is_empty():
		return

	var r := COMPASS_RECT
	hud.draw_texture_rect(STRAP, r, false)
	var pivot := r.position + r.size * Vector2(0.116, 0.564)
	for i: int in 8:
		var out := Vector2.UP.rotated(i * TAU / 8.0)
		hud.draw_line(pivot + out * 22, pivot + out * (26 if i % 2 == 0 else 24), BRASS, 1.5, true)
	if not is_nan(_needle):
		var along := Vector2.RIGHT.rotated(_needle)
		var side := along.orthogonal() * 5.0
		hud.draw_colored_polygon(PackedVector2Array([pivot + along * 24, pivot + side, pivot - side]), Color("#ff9362"))
		hud.draw_colored_polygon(PackedVector2Array([pivot - along * 17, pivot + side, pivot - side]), LINEN)
	hud.draw_circle(pivot, 3.1, BRASS, true, -1.0, true)
	# Both map layers format the final two fields as direction and paces.
	var parts := bearing.rsplit("·", true, 2)
	var name_at := r.position + Vector2(94, 55)
	if parts.size() == 3:
		_fitted(hud, heading, name_at, parts[0].strip_edges(), 27, 255, LINEN)
		var distance := "%s  ·  %s" % [parts[1].strip_edges(), parts[2].strip_edges()]
		if is_nan(_needle):
			distance = "You’re here"
		_fitted(hud, body, name_at + Vector2(0, 29), distance, 23, 255, BRASS)
	else:
		_fitted(hud, heading, name_at + Vector2(0, 14), bearing, 25, 255, LINEN)


func _announcement(hud: Control, font: Font, words: String, baseline: float, age: float) -> void:
	var alpha := smoothstep(0.0, 0.24, age) * (1.0 - smoothstep(3.0, 4.0, age))
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
	var pen := Vector2((1920.0 - width) * 0.5, baseline + 8.0 * (1.0 - alpha))
	hud.draw_string_outline(font, pen, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, 6, Color(Color("#26291e"), alpha * 0.92))
	_text(hud, font, pen, words, 29, Color(LINEN, alpha))
	var half := minf(104.0, width * 0.36) * smoothstep(0.0, 0.40, age)
	hud.draw_line(Vector2(960 - half, pen.y + 11), Vector2(960 + half, pen.y + 11), Color(BRASS, alpha), 1.6)


## Keep interaction cues close to the player, clear of the locker and sample bench.
func field_notes(hud: Control, heading: Font, body: Font, status: String, points: int, message: String, message_left: float, sheltered: bool, secondary: String = "") -> void:
	if not status.is_empty():
		var extent := body.get_multiline_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, 530, 22)
		var r := Rect2(26, 124, minf(530, extent.x) + 32, extent.y + 14)
		_ribbon(hud, r)
		hud.draw_multiline_string(body, r.position + Vector2(15, 27), status, HORIZONTAL_ALIGNMENT_LEFT, 530, 22, -1, LINEN)
	prompt_rect = Rect2()
	secondary_rect = Rect2()
	if not _prompt.is_empty():
		var words := _prompt.trim_prefix("E   ·   ").replace("   ·   ", "  ·  ")
		var key := "E" if _prompt.begins_with("E   ·   ") else ""
		var pixels := 26
		while pixels > 22 and body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > PROMPT_WIDTH:
			pixels -= 1
		var bounds := tag_rect(body, Vector2.ZERO, key, words, pixels)
		bounds.position = Vector2((1920.0 - bounds.size.x) * 0.5, 751 if sheltered else 790)
		bounds.position.y += 7.0 * (1.0 - smoothstep(0, 0.18, _prompt_age))
		if not secondary.is_empty():
			secondary_rect = tag_rect(body, Vector2.ZERO, "R", secondary, pixels)
			bounds.position.x -= (secondary_rect.size.x + 12.0) * 0.5
			secondary_rect.position = Vector2(bounds.end.x + 12.0, bounds.position.y)
			_slip(hud, heading, body, secondary_rect, "R", secondary, pixels)
		_slip(hud, heading, body, bounds, key, words, pixels)
		if not key.is_empty():
			prompt_rect = bounds
	if message_left > 0:
		var edge := minf(smoothstep(0, 0.25, 3.8 - message_left), smoothstep(0, 0.25, message_left))
		var height := body.get_multiline_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, NOTICE_WIDTH, 24, -1, WRAP).y
		var at := Vector2(32, 1010 - height + 8 * (1.0 - edge))
		hud.draw_multiline_string_outline(body, at, message, HORIZONTAL_ALIGNMENT_LEFT, NOTICE_WIDTH, 24, -1, 6, Color(Color("#1e251f"), edge), WRAP)
		hud.draw_multiline_string(body, at, message, HORIZONTAL_ALIGNMENT_LEFT, NOTICE_WIDTH, 24, -1, Color(LINEN, edge), WRAP)
	_shortcut(hud, heading, body, MAP_TAG, "M", "Map")
	_shortcut(hud, heading, body, JOURNAL_TAG, "J", "Journal")
	if points > 0:
		_shortcut(hud, heading, body, TRAINING_TAG, "U", training_label(points))


## The HUD uses the same text for drawing and hit testing.
static func training_label(points: int) -> String:
	return "Skills  ·  %d" % points


static func tag_rect(body: Font, at: Vector2, key: String, words: String, pixels: int) -> Rect2:
	var padding := 66.0 if not key.is_empty() else 32.0
	var extent := body.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, PROMPT_WIDTH, pixels, -1, WRAP)
	return Rect2(at, Vector2(ceilf(extent.x) + padding, maxf(TAG_HEIGHT, extent.y + 11)))


func _shortcut(hud: Control, heading: Font, body: Font, at: Vector2, key: String, words: String) -> void:
	_slip(hud, heading, body, tag_rect(body, at, key, words, TAG_SIZE), key, words, TAG_SIZE)


func _slip(hud: Control, heading: Font, body: Font, bounds: Rect2, key: String, words: String, pixels: int) -> void:
	_ribbon(hud, bounds)
	if not key.is_empty():
		var tab := Rect2(bounds.position.x + 10, bounds.get_center().y - 14, 30, 28)
		hud.draw_texture_rect_region(DRESSING, tab, Rect2(256, 91, 54, 46))
		hud.draw_line(tab.position + Vector2(1, 3), tab.position + Vector2(5, 1), SOFT_INK, 1.4, true)
		hud.draw_line(tab.end - Vector2(5, 1), tab.end - Vector2(1, 4), SOFT_INK, 1.4, true)
		hud.draw_string(heading, tab.position + Vector2(0, 21), key, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 23, INK)
	var pen := bounds.position + Vector2(49 if not key.is_empty() else 16, 5 + body.get_ascent(pixels))
	hud.draw_multiline_string(body, pen, words, HORIZONTAL_ALIGNMENT_LEFT, PROMPT_WIDTH, pixels, -1, BRASS if key == "U" else LINEN, WRAP)


func _ribbon(hud: Control, r: Rect2) -> void:
	# Reuse the actual dark canvas, without its compass. The clipped end reads as a cut strap.
	var points := PackedVector2Array([r.position + Vector2(1, 4), r.position + Vector2(r.size.x - 7, 0), Vector2(r.end.x, r.position.y + 7), r.end - Vector2(3, 3), Vector2(r.position.x + 7, r.end.y)])
	hud.draw_colored_polygon(points, SLIP)
	var uv := PackedVector2Array([Vector2(0.34, 0.30), Vector2(0.92, 0.30), Vector2(0.94, 0.35), Vector2(0.94, 0.89), Vector2(0.34, 0.89)])
	hud.draw_polygon(points, PackedColorArray([Color.WHITE]), uv, STRAP)
	hud.draw_line(r.position + Vector2(7, r.size.y - 5), r.end - Vector2(8, 6), Color("#b18a5569"), 1.3)


func _text(hud: Control, font: Font, at: Vector2, words: String, pixels: int, color: Color) -> void:
	hud.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _fitted(hud: Control, font: Font, at: Vector2, words: String, preferred: int, width: float, color: Color) -> void:
	var pixels := preferred
	while pixels > 17 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	hud.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, width, pixels, color)
