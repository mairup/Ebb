class_name ExpeditionHUD
extends Control

signal action_requested
signal pause_requested

enum Screen { TITLE, PLAY, PAUSE, DIALOGUE, VICTORY, DEFEAT }
const BASE := Vector2(1920, 1080)
const PAPER := Color("#f3ebd7")
const MUTE := Color("#c1c6b7")
const GOLD := Color("#edbb77")
const INK := Color("#152524")
const PANEL := Color(0.055, 0.10, 0.105, 0.91)
const REGIONS := ["Grasslands", "Swamp", "Ice", "Rocky", "Lava"]
const DIRECTION_NAMES := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]

var screen: Screen = Screen.TITLE
var hp: float = 100.0
var max_hp: float = 100.0
var region: int = 0
var stones: int = 0
var destination: String = ""
var bearing: Vector2 = Vector2.RIGHT
var prompt: String = ""
var status: String = ""
var elapsed: float = 0.0
var kills: int = 0
var seed_value: int = 0
var damage_flash: float = 0.0
var _message: String = ""
var _message_time: float = 0.0
var _speaker: String = ""
var _lines: String = ""
var _button := Button.new()
var _serif := SystemFont.new()
var _body := SystemFont.new()
var _mono := SystemFont.new()
var _art: Texture2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_serif.font_names = PackedStringArray(["Georgia", "Noto Serif", "DejaVu Serif"])
	_serif.font_weight = 700
	_body.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	_mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	_art = load("res://assets/title_landscape.png") as Texture2D
	add_child(_button)
	_button.add_theme_font_override("font", _body)
	_button.add_theme_font_size_override("font_size", 29)
	_button.add_theme_color_override("font_color", INK)
	_button.add_theme_color_override("font_hover_color", INK)
	_button.add_theme_color_override("font_pressed_color", INK)
	_button.add_theme_color_override("font_focus_color", INK)
	_button.add_theme_stylebox_override("normal", _button_style(GOLD))
	_button.add_theme_stylebox_override("hover", _button_style(Color("#f4cd93")))
	_button.add_theme_stylebox_override("pressed", _button_style(Color("#e1a863")))
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(func() -> void: action_requested.emit())
	resized.connect(_layout_button)
	show_screen(Screen.TITLE)


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	return style


func _layout_button() -> void:
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	var origin := (size - BASE * k) * 0.5
	var top := 787.0 if screen == Screen.DIALOGUE else 686.0
	_button.position = origin + Vector2(118, top) * k
	_button.scale = Vector2.ONE * k
	_button.size = Vector2(310, 75)


func show_screen(next: Screen) -> void:
	screen = next
	_button.visible = screen != Screen.PLAY
	match screen:
		Screen.TITLE: _button.text = "Begin expedition   →"
		Screen.PAUSE: _button.text = "Resume trail   →"
		Screen.DIALOGUE: _button.text = "Back to the trail   →"
		Screen.VICTORY, Screen.DEFEAT: _button.text = "New expedition   →"
	_layout_button()
	queue_redraw()


func talk(speaker: String, words: String) -> void:
	_speaker = speaker
	_lines = words
	show_screen(Screen.DIALOGUE)


func notify(words: String) -> void:
	_message = words
	_message_time = 3.2


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE and screen in [Screen.PLAY, Screen.PAUSE, Screen.DIALOGUE]:
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif screen != Screen.PLAY and (key.keycode in [KEY_ENTER, KEY_KP_ENTER] or (screen == Screen.DIALOGUE and key.keycode == KEY_E)):
		get_viewport().set_input_as_handled()
		action_requested.emit()


func _process(delta: float) -> void:
	if screen == Screen.PLAY:
		_message_time = maxf(0, _message_time - delta)
		damage_flash = maxf(0, damage_flash - delta * 2.8)
	queue_redraw()


func _draw() -> void:
	if size.x < 1:
		return
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	draw_set_transform((size - BASE * k) * 0.5, 0, Vector2.ONE * k)
	match screen:
		Screen.PLAY: _draw_play()
		Screen.DIALOGUE:
			_draw_play()
			draw_rect(Rect2(0, 0, BASE.x, BASE.y), Color(0.04, 0.08, 0.09, 0.36))
			draw_rect(Rect2(78, 550, 1085, 350), PANEL)
			draw_rect(Rect2(78, 550, 6, 350), GOLD)
			_text(_speaker, Vector2(118, 621), 45, PAPER, _serif)
			_text(_lines, Vector2(118, 686), 30, MUTE, _body)
		_: _draw_cover()


func _draw_cover() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), INK)
	if _art != null:
		var source := _art.get_size()
		var crop := BASE / maxf(BASE.x / source.x, BASE.y / source.y)
		draw_texture_rect_region(_art, Rect2(Vector2.ZERO, BASE), Rect2((source - crop) * 0.5, crop))
	# A dark ink wash maintains contrast over the illustrated ridgeline.
	var wash := PackedVector2Array([Vector2.ZERO, Vector2(1250, 0), Vector2(1250, 1080), Vector2(0, 1080)])
	draw_polygon(wash, PackedColorArray([Color(0.04, 0.08, 0.08, 0.75), Color.TRANSPARENT, Color.TRANSPARENT, Color(0.04, 0.08, 0.08, 0.75)]))
	var heading := "Ebb"
	var overline := "T H E   W A Y S T O N E   T R A I L"
	var words := "Light three waystones. Face the Lava Golem.\nEvery shot and dodge spends a little of your life."
	match screen:
		Screen.PAUSE:
			overline = "E B B    /    T H E   W A Y S T O N E   T R A I L"
			heading = "Trail paused"
			words = "Next stop: " + destination + "\n" + _run_stats()
		Screen.VICTORY:
			overline = "E X P E D I T I O N   C O M P L E T E"
			heading = "Dawn returns"
			words = "The golem has fallen. The beacons burn again.\n" + _run_stats()
		Screen.DEFEAT:
			overline = "E X P E D I T I O N   E N D E D"
			heading = "Blood runs dry"
			words = "Your trail ended in " + REGIONS[region] + ".\n" + _run_stats()
	_text(overline, Vector2(122, 308), 24, GOLD, _mono)
	_text(heading, Vector2(111, 510), 203 if screen == Screen.TITLE else 99, PAPER, _serif)
	_text(words, Vector2(120, 578), 34, PAPER, _body)
	_text("ENTER", Vector2(449, 733), 21, MUTE, _mono)
	if screen != Screen.TITLE:
		_text("World seed   %d" % seed_value, Vector2(120, 830), 23, MUTE, _mono)
	draw_line(Vector2(118, 928), Vector2(1802, 928), Color(PAPER, 0.38), 1.5)
	_text("WASD / arrows   Move       Mouse   Aim & fire       Space   Dodge", Vector2(118, 972), 23, PAPER, _mono)
	_text("E   Interact       1–5   Select       F   Use       G   Drop       Esc   Pause", Vector2(118, 1010), 23, PAPER, _mono)


func _run_stats() -> String:
	var seconds := floori(elapsed)
	return "%d:%02d on the trail    ·    %d/3 waystones    ·    %d foes defeated" % [floori(seconds / 60.0), seconds % 60, stones, kills]


func _draw_play() -> void:
	draw_rect(Rect2(38, 35, 348, 108), PANEL)
	draw_rect(Rect2(38, 35, 5, 108), Color("#e67367"))
	_text("V I T A L I T Y", Vector2(61, 71), 19, MUTE, _mono)
	_text("%d / %d" % [ceili(hp), int(max_hp)], Vector2(247, 74), 23, PAPER, _mono)
	draw_rect(Rect2(62, 95, 300, 18), Color("#464647"))
	var fraction := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	draw_rect(Rect2(62, 95, 300 * fraction, 18), Color("#ee7969") if hp > 25 else Color("#ff514f"))
	for i: int in range(1, 5):
		draw_line(Vector2(62 + i * 60, 95), Vector2(62 + i * 60, 113), INK, 2)
	if not status.is_empty():
		_tag(status, Vector2(38, 155), GOLD)
	draw_rect(Rect2(1384, 35, 498, 120), PANEL)
	_text(REGIONS[region].to_upper() + "   /   %d OF 3 LIT" % stones, Vector2(1406, 69), 21, GOLD, _mono)
	_text(destination, Vector2(1406, 106), 30, PAPER, _serif)
	var d := DIRECTION_NAMES[posmod(roundi(bearing.angle() / (PI / 4.0)), 8)] as String
	_text("%s   %d m" % [d, ceili(bearing.length() / 64.0)], Vector2(1407, 136), 19, MUTE, _mono)
	var compass := Vector2(1835, 102)
	draw_arc(compass, 23, 0.0, TAU, 30, Color(MUTE, 0.6), 2, true)
	var dir := bearing.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	draw_colored_polygon(PackedVector2Array([compass + dir * 16, compass - dir * 9 + dir.orthogonal() * 7, compass - dir * 4, compass - dir * 9 - dir.orthogonal() * 7]), GOLD)
	if _message_time > 0:
		_tag(_message, Vector2(38, 901), PAPER)
	if not prompt.is_empty():
		var width := _body.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 40
		_tag(prompt, Vector2((BASE.x - width) / 2.0, 819), GOLD, 28)
	if damage_flash > 0:
		draw_rect(Rect2(0, 0, BASE.x, BASE.y), Color(0.67, 0.14, 0.11, damage_flash * 0.12))


func _tag(words: String, pos: Vector2, color: Color, font_size: int = 23) -> void:
	var width := _body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 40
	draw_rect(Rect2(pos, Vector2(width, font_size + 24)), PANEL)
	_text(words, pos + Vector2(20, font_size + 5), font_size, color, _body)


func _text(words: String, pos: Vector2, font_size: int, color: Color, font: Font) -> void:
	for line: String in words.split("\n"):
		draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		pos.y += font_size * 1.38
