class_name ExpeditionHUD
extends Control

signal action_requested
signal pause_requested

enum Screen { TITLE, PLAY, PAUSE, DIALOGUE, VICTORY, DEFEAT }
const BASE := Vector2(1920, 1080)
const PAPER := Color("#e8e4cf")
const STOCK := Color("#d0cbb5")
const INK := Color("#171e1d")
const OLIVE := Color("#4c5349")
const RIM := Color("#647165")
const MUTE := Color("#b7c1af")
const GREEN := Color("#a9cf91")
const AMBER := Color("#e1b06d")
const RED := Color("#a34436")
const ALERT := Color("#fc9274")
const PANEL := Color(0.055, 0.079, 0.077, 0.95)
const REGIONS := ["Grasslands", "Swamp", "Ice", "Rocky", "Lava"]
const REGION_INKS := [Color("#acb788"), Color("#82a58e"), Color("#becfd1"), Color("#c1aa93"), Color("#d28a65")]
const FIELD_NOTES := [
	"You can wade through shallow water. Deep water forces you back to shore.",
	"Fog hides the far bank. Eating a carrot clears your sight for twelve seconds.",
	"Snow shortens a dodge. A frozen berry gives you twelve seconds of sure footing.",
	"Orange ribbons mark the quarry road. Painted arrows at the huts point back toward it.",
	"A darkening shadow marks a falling rock. Dragon fruit protects against one impact.",
]

var screen: Screen = Screen.TITLE
var hp: float = 100.0
var max_hp: float = 100.0
var region: int = 0
var visited_regions: int = 0
var stones: int = 0
var mission: String = "Find your lost arm"
var prompt: String = ""
var field_sign: String = ""
var sheltered: bool = false
var status: String = ""
var elapsed: float = 0.0
var kills: int = 0
var seed_value: int = 0
var damage_flash: float = 0.0
var journal_notes := PackedStringArray()
var _message: String = ""
var _message_time: float = 0.0
var _recovery_time: float = 0.0
var _speaker: String = ""
var _lines: String = ""
var _portrait: Texture2D
var _button := Button.new()
var _notes := RichTextLabel.new()
var _cover := TextureRect.new()
var _paper_grain: Texture2D
var _serif := SystemFont.new()
var _body := SystemFont.new()
var _mono := SystemFont.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_paper_grain = _print_grain()
	_serif.font_names = PackedStringArray(["Georgia", "Noto Serif", "DejaVu Serif"])
	_serif.font_weight = 700
	_body.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	_mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	_cover.texture = preload("res://assets/title_landscape.png")
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.show_behind_parent = true
	var negative := ShaderMaterial.new()
	negative.shader = preload("res://assets/field_negative.gdshader")
	_cover.material = negative
	add_child(_cover)
	_notes.add_theme_font_override("normal_font", _body)
	_notes.add_theme_font_size_override("normal_font_size", 27)
	_notes.add_theme_color_override("default_color", INK)
	_notes.add_theme_constant_override("line_separation", 3)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_notes)
	add_child(_button)
	_button.add_theme_font_override("font", _mono)
	_button.add_theme_font_size_override("font_size", 25)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(state, PAPER)
	_button.add_theme_stylebox_override("normal", _button_style(Color("#29312e"), RIM))
	_button.add_theme_stylebox_override("hover", _button_style(Color("#385040"), GREEN))
	_button.add_theme_stylebox_override("pressed", _button_style(INK, PAPER))
	var focus_style := StyleBoxFlat.new()
	focus_style.draw_center = false
	focus_style.set_border_width_all(2)
	focus_style.border_color = GREEN
	_button.add_theme_stylebox_override("focus", focus_style)
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.focus_mode = Control.FOCUS_ALL
	_button.pressed.connect(func() -> void: action_requested.emit())
	resized.connect(_layout)
	show_screen(Screen.TITLE)


func _button_style(fill: Color, outline: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_border_width_all(1)
	style.border_width_left = 5
	style.border_color = outline
	return style


func _print_grain() -> Texture2D:
	# A small fixed paper texture is shared by the folder and contact sheets.
	var grain := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 439
	for y: int in 96:
		for x: int in 96:
			grain.set_pixel(x, y, Color(0.10, 0.11, 0.08, rng.randf_range(0.0, 0.081)))
	return ImageTexture.create_from_image(grain)


func _layout() -> void:
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	var origin := (size - BASE * k) * 0.5
	_cover.position = origin
	_cover.size = BASE * k
	_notes.position = origin + Vector2(194, 486) * k
	_notes.scale = Vector2.ONE * k
	_notes.size = Vector2(842, 412)
	var corner := Vector2(128, 750)
	if screen == Screen.PAUSE:
		corner = Vector2(1185, 867)
	elif screen == Screen.DIALOGUE:
		corner = Vector2(1430, 827)
	_button.scale = Vector2.ONE * k
	_button.position = origin + corner * k
	_button.size = Vector2(322, 65)


func show_screen(next: Screen) -> void:
	screen = next
	if next == Screen.VICTORY:
		_recovery_time = 0.0
	_cover.visible = screen in [Screen.TITLE, Screen.VICTORY, Screen.DEFEAT]
	_notes.visible = screen == Screen.PAUSE
	_button.visible = screen != Screen.PLAY
	match screen:
		Screen.TITLE: _button.text = "Begin expedition    ›"
		Screen.PAUSE:
			_button.text = "Close journal    ›"
			var entries := journal_notes.duplicate()
			entries.reverse()
			_notes.text = "\n\n".join(entries) if not entries.is_empty() else "No observations yet."
			_notes.get_v_scroll_bar().value = 0.0
		Screen.DIALOGUE: _button.text = "Continue    ›"
		Screen.VICTORY, Screen.DEFEAT: _button.text = "New expedition    ›"
	_layout()
	queue_redraw()


func talk(speaker: String, words: String) -> void:
	_speaker = speaker
	_lines = words
	var file := ""
	var subject := speaker.to_lower()
	if "mara" in subject or "guide" in subject:
		file = "guide"
	elif "ivo" in subject or "medic" in subject:
		file = "medic"
	elif "receiver" in subject:
		file = "radio"
	var path := "res://assets/dispatch_%s.png" % file
	_portrait = load(path) as Texture2D if not file.is_empty() and ResourceLoader.exists(path) else null
	show_screen(Screen.DIALOGUE)


func notify(words: String) -> void:
	_message = words
	_message_time = 3.8


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if screen == Screen.PAUSE and key.keycode in [KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]:
		var amount := _notes.size.y * 0.85 if key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN] else 44.0
		_notes.get_v_scroll_bar().value += -amount if key.keycode in [KEY_UP, KEY_PAGEUP] else amount
		get_viewport().set_input_as_handled()
		return
	if key.echo:
		return
	var toggle_journal := key.keycode in [KEY_J, KEY_ESCAPE] and screen in [Screen.PLAY, Screen.PAUSE]
	if toggle_journal or (key.keycode == KEY_ESCAPE and screen == Screen.DIALOGUE):
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif screen != Screen.PLAY and (key.keycode in [KEY_ENTER, KEY_KP_ENTER] or (screen == Screen.DIALOGUE and key.keycode == KEY_E)):
		get_viewport().set_input_as_handled()
		action_requested.emit()


func _process(delta: float) -> void:
	if screen == Screen.PLAY:
		_message_time = maxf(0, _message_time - delta)
		damage_flash = maxf(0, damage_flash - delta * 2.8)
	elif screen == Screen.VICTORY:
		_recovery_time = minf(1.6, _recovery_time + delta)
	queue_redraw()


func _draw() -> void:
	if size.x < 1:
		return
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	draw_set_transform((size - BASE * k) * 0.5, 0, Vector2.ONE * k)
	match screen:
		Screen.PLAY: _draw_play()
		Screen.PAUSE: _draw_journal()
		Screen.DIALOGUE: _draw_dialogue()
		_: _draw_cover()


func _draw_cover() -> void:
	var black := Color("#0a0e0e")
	draw_rect(Rect2(0, 0, BASE.x, 61), black)
	draw_rect(Rect2(0, 922, BASE.x, 158), black)
	_wash(Rect2(0, 61, 1310, 861), Color(0.02, 0.035, 0.032, 0.96), Color(0.02, 0.035, 0.032, 0.0))
	draw_line(Vector2(82, 923), Vector2(1838, 923), RIM, 1)
	var title := "Ebb"
	var rubric := "THE LOST ARM"
	var copy := "Your arm is missing. Blood seeps through the bandage. Find it while you still have strength to walk."
	var title_size := 232
	match screen:
		Screen.VICTORY:
			title = "Arm recovered"
			rubric = "EXPEDITION COMPLETE"
			copy = "The cable goes slack. You wrap the sleeve and feel your pulse settle.\n" + _stats()
			title_size = 114
		Screen.DEFEAT:
			title = "Bled dry"
			rubric = "EXPEDITION ENDED"
			copy = "Your search ended in " + REGIONS[region] + ".\n" + _stats()
			title_size = 131
	if screen == Screen.VICTORY:
		# Two short beats settle into a steady trace on the field record.
		var beat := PackedVector2Array([Vector2(128, 259), Vector2(163, 259), Vector2(171, 254), Vector2(179, 263), Vector2(187, 237), Vector2(194, 273), Vector2(203, 259), Vector2(248, 259), Vector2(256, 254), Vector2(264, 262), Vector2(271, 243), Vector2(279, 268), Vector2(287, 259), Vector2(349, 259)])
		var count := clampi(2 + floori(_recovery_time / 1.6 * (beat.size() - 2)), 2, beat.size())
		draw_polyline(beat.slice(0, count), GREEN, 4)
	else:
		draw_rect(Rect2(128, 259, 49, 5), RED)
	_label(rubric, Vector2(128, 314), 25, GREEN, _mono)
	_label(title, Vector2(122, 551) + Vector2(4, 5), title_size, Color("#6a3027"), _serif)
	_label(title, Vector2(122, 551), title_size, PAPER, _serif)
	_paragraph(copy, Vector2(131, 619), 695, 33, PAPER, _body)
	_label("ENTER", Vector2(477, 792), 21, MUTE, _mono)
	if screen != Screen.TITLE:
		_label("Seed  %d" % seed_value, Vector2(129, 877), 21, MUTE, _mono)
	_label("MOVEMENT", Vector2(128, 971), 20, GREEN, _mono)
	_label("WASD / arrows   Shift run", Vector2(128, 1018), 25, PAPER, _mono)
	_label("COMBAT", Vector2(564, 971), 20, GREEN, _mono)
	_label("Stand still + click   Space dodge", Vector2(564, 1018), 25, PAPER, _mono)
	_label("FIELD CONTROLS", Vector2(1270, 971), 20, GREEN, _mono)
	_label("E  interact     J  journal", Vector2(1270, 1018), 27, PAPER, _mono)


func _draw_play() -> void:
	var vital := _health_color()
	_plate(Rect2(36, 34, 366, 135))
	draw_rect(Rect2(36, 34, 5, 135), vital)
	_label("CONDITION", Vector2(58, 67), 20, MUTE, _mono)
	_label("%d / %d" % [ceili(hp), int(max_hp)], Vector2(243, 69), 27, PAPER, _mono)
	var display := Rect2(57, 84, 184, 61)
	draw_rect(display, Color("#17221d"))
	for i: int in range(1, 8):
		draw_line(display.position + Vector2(i * 23, 0), display.position + Vector2(i * 23, 61), Color("#29362d"), 1)
	for i: int in range(1, 4):
		draw_line(display.position + Vector2(0, i * 15), display.position + Vector2(184, i * 15), Color("#29362d"), 1)
	_ecg(display, vital)
	_label(_condition(), Vector2(252, 114), 25, vital, _mono)
	draw_rect(Rect2(252, 129, 128, 6), OLIVE)
	draw_rect(Rect2(252, 129, 128 * clampf(hp / max_hp, 0, 1), 6), vital)
	if not status.is_empty():
		_tag(status, Vector2(36, 182), GREEN)
	_plate(Rect2(1358, 34, 526, 99))
	draw_rect(Rect2(1381, 53, 6, 20), REGION_INKS[region])
	_label(REGIONS[region].to_upper(), Vector2(1399, 70), 22, MUTE, _mono)
	_label(mission, Vector2(1381, 111), 28, PAPER, _body)
	_plate(Rect2(36, 985, 249, 57))
	_keycap("J", Vector2(53, 998))
	_label("Field journal", Vector2(101, 1022), 22, PAPER, _mono)
	if _message_time > 0:
		_tag(_message, Vector2(36, 909), PAPER)
	if not field_sign.is_empty():
		var width := _body.get_string_size(field_sign, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 56
		var box := Rect2(roundf((BASE.x - width) * 0.5), 737 if not prompt.is_empty() else 805, width, 54)
		_plate(box)
		draw_rect(Rect2(box.position, Vector2(6, box.size.y)), AMBER)
		_label(field_sign, box.position + Vector2(24, 36), 25, PAPER, _body)
	if not prompt.is_empty():
		var line := prompt.trim_prefix("E   ·   ")
		var interactive := line != prompt
		var w := _body.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + (90.0 if interactive else 44.0)
		# Keep the shelter prompt clear of the survivor and the kiln crossing.
		var anchor := Vector2(36, 264) if sheltered else Vector2(roundf((BASE.x - w) * 0.5), 805)
		_plate(Rect2(anchor, Vector2(w, 62)))
		if interactive:
			_keycap("E", anchor + Vector2(14, 15))
		_label(line, anchor + Vector2(64.0 if interactive else 22.0, 41), 27, PAPER, _body)
	if damage_flash > 0:
		draw_rect(Rect2(Vector2.ZERO, BASE), Color(0.67, 0.14, 0.11, damage_flash * 0.14))


func _ecg(area: Rect2, color: Color) -> void:
	var line := PackedVector2Array()
	var period := 107.0 if hp > max_hp * 0.35 else 79.0
	for x: int in range(0, int(area.size.x) + 1, 2):
		var p := fposmod(x - elapsed * 42.0, period) / period
		var wave := _spike(p, 0.15, 0.055) * 2.8 - _spike(p, 0.37, 0.045) * 5.0
		wave += _spike(p, 0.43, 0.053) * 22.0 - _spike(p, 0.50, 0.052) * 11.0 + _spike(p, 0.74, 0.092) * 6.0
		line.append(area.position + Vector2(x, area.size.y * 0.54 - wave))
	draw_polyline(line, Color(color, 0.2), 5, true)
	draw_polyline(line, color, 2, true)


func _spike(phase: float, center: float, radius: float) -> float:
	return maxf(0, 1.0 - absf(phase - center) / radius)


func _health_color() -> Color:
	return GREEN if hp > max_hp * 0.55 else AMBER if hp > max_hp * 0.25 else ALERT


func _condition() -> String:
	return "Stable" if hp > max_hp * 0.55 else "Weak" if hp > max_hp * 0.25 else "Critical"


func _stone_record() -> String:
	return "1 waystone lit" if stones == 1 else "%d waystones lit" % stones


func _draw_journal() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), Color(0.023, 0.035, 0.034, 0.79))
	var page := Rect2(112, 80, 1696, 916)
	draw_rect(Rect2(127, 97, page.size.x, page.size.y), Color(0, 0, 0, 0.55))
	draw_rect(page, STOCK)
	draw_texture_rect(_paper_grain, page, true)
	draw_rect(Rect2(112, 80, 18, 916), Color("#6b6c5b"))
	draw_rect(Rect2(140, 80, 7, 916), Color("#a6a391"))
	draw_rect(Rect2(1115, 80, 693, 916), Color("#222b26"))
	draw_rect(Rect2(1105, 80, 10, 916), Color("#868674"))
	draw_colored_polygon(PackedVector2Array([Vector2(986, 80), Vector2(1027, 80), Vector2(1027, 169), Vector2(1007, 157), Vector2(986, 169)]), RED)
	for hole_y: float in [196.0, 539.0, 881.0]:
		draw_circle(Vector2(155, hole_y + 1), 6.5, Color("#efead5"), true, -1.0, true)
		draw_circle(Vector2(155, hole_y), 5.0, Color("#596052"), true, -1.0, true)
	_label("EXPEDITION RECORD", Vector2(194, 167), 23, OLIVE, _mono)
	_label("Field journal", Vector2(188, 274), 82, INK, _serif)
	draw_line(Vector2(194, 309), Vector2(1039, 309), OLIVE, 2)
	_label("PURPOSE", Vector2(194, 354), 21, OLIVE, _mono)
	_label(mission, Vector2(193, 402), 35, INK, _serif)
	_label("OBSERVATIONS", Vector2(194, 466), 22, OLIVE, _mono)
	draw_line(Vector2(194, 923), Vector2(1039, 923), OLIVE, 1)
	if stones > 0:
		_label(_stone_record(), Vector2(194, 961), 23, OLIVE, _mono)
	if _notes.get_v_scroll_bar().visible:
		_label("↑ / ↓   Scroll notes", Vector2(738, 961), 21, OLIVE, _mono)
	_label("TERRAIN UNDERFOOT", Vector2(1185, 167), 23, GREEN, _mono)
	_label(REGIONS[region], Vector2(1182, 245), 53, PAPER, _serif)
	_paragraph(FIELD_NOTES[region], Vector2(1185, 293), 555, 25, PAPER, _body)
	_label("GROUND COVERED", Vector2(1185, 397), 22, MUTE, _mono)
	var seen := 0
	for index: int in REGIONS.size():
		if visited_regions & (1 << index):
			var at := Vector2(1185 + (seen % 2) * 280, 442 + floori(seen / 2.0) * 41)
			draw_rect(Rect2(at + Vector2(0, -17), Vector2(11, 17)), REGION_INKS[index])
			_label(REGIONS[index], at + Vector2(23, 0), 24, PAPER, _body)
			seen += 1
	_label("FIELD CONTROLS", Vector2(1185, 587), 22, MUTE, _mono)
	_label("WASD / arrows   Shift   Run on land", Vector2(1185, 635), 24, PAPER, _mono)
	_label("Stop + click   Fire    Space   Dodge", Vector2(1185, 677), 24, PAPER, _mono)
	_label("E   Inspect       1–5   Select", Vector2(1185, 719), 25, PAPER, _mono)
	_label("F   Use       G   Drop     Q   Toss", Vector2(1185, 761), 25, PAPER, _mono)
	_label("Seed   %d" % seed_value, Vector2(1185, 819), 20, MUTE, _mono)
	_label("J / ESC", Vector2(1530, 908), 22, MUTE, _mono)


func _draw_dialogue() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), Color(0.035, 0.05, 0.041, 0.34))
	draw_rect(Rect2(104, 626, 1712, 324), Color(0, 0, 0, 0.48))
	draw_rect(Rect2(96, 616, 1712, 324), STOCK)
	draw_texture_rect(_paper_grain, Rect2(96, 616, 1712, 324), true)
	draw_rect(Rect2(96, 616, 28, 324), Color("#6a705e"))
	draw_rect(Rect2(124, 616, 6, 324), Color("#a4a48d"))
	draw_line(Vector2(175, 686), Vector2(1742, 686), OLIVE, 1.5)
	var left := 175.0
	if _portrait != null:
		var image_rect := Rect2(159, 642, 264, 264)
		draw_rect(image_rect.grow(5), INK)
		var original := _portrait.get_size()
		var edge := minf(original.x, original.y)
		var crop := Rect2((original - Vector2.ONE * edge) / 2.0, Vector2.ONE * edge)
		draw_texture_rect_region(_portrait, image_rect, crop)
		left = 465.0
	_label(_speaker.to_upper(), Vector2(left, 662), 28, INK, _mono)
	var width := 1380.0 - left
	var font_size := 33
	while font_size > 23 and _body.get_multiline_string_size(_lines, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y > 203:
		font_size -= 1
	_paragraph(_lines, Vector2(left, 741), width, font_size, INK, _body)
	_label("E / ENTER", Vector2(1470, 794), 21, OLIVE, _mono)


func _stats() -> String:
	var seconds := floori(elapsed)
	var stats := "%d:%02d elapsed   ·   %d foes defeated" % [floori(seconds / 60.0), seconds % 60, kills]
	return stats + "   ·   " + _stone_record() if stones > 0 else stats


func _plate(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position + Vector2(3, 4), rect.size), Color(0, 0, 0, 0.28))
	draw_rect(rect, PANEL)
	draw_rect(rect, RIM, false, 1.4)


func _keycap(key: String, at: Vector2) -> void:
	draw_rect(Rect2(at, Vector2(31, 31)), GREEN)
	_label(key, at + Vector2(9, 23), 22, INK, _mono)


func _tag(words: String, at: Vector2, tint: Color) -> void:
	var width := _body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 38.0
	_plate(Rect2(at, Vector2(width, 46)))
	_label(words, at + Vector2(19, 31), 23, tint, _body)


func _wash(rect: Rect2, left: Color, right: Color) -> void:
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), PackedColorArray([left, right, right, left]))


func _label(words: String, pos: Vector2, font_size: int, color: Color, font: Font) -> void:
	draw_string(font, pos, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _paragraph(words: String, pos: Vector2, width: float, font_size: int, color: Color, font: Font) -> void:
	var breaks := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	draw_multiline_string(font, pos, words, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, color, breaks)
