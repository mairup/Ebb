class_name ExpeditionHUD
extends Control

signal action_requested
signal pause_requested
signal interaction_requested
signal secondary_requested
signal map_requested
signal site_pinned(site_id: int)
signal country_pinned(cell: Vector2i)
signal upgrade_chosen(index: int)
signal upgrades_requested
signal continue_requested
signal fresh_requested

enum Screen { TITLE, PLAY, PAUSE, DIALOGUE, VICTORY, DEFEAT, MAP, UPGRADE, TRAIN }
const BASE := Vector2(1920, 1080)
const ADVANCES := ["Blood reserve", "Stronger shot", "Quick hands", "Sure footing"]
const GAINS := ["Holds 5 more blood", "5% more shot damage", "5% faster firing", "3% more speed"]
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
	"Follow the bank to a ford. Pin an adjacent sheet in the country atlas to find a way across.",
	"Fog hides the far bank. Eating a carrot clears your sight for twelve seconds.",
	"Snow shortens a dodge. A frozen berry gives you twelve seconds of sure footing.",
	"Quarry beetles lower their heads before charging. Survey your approach from the edge of a settlement.",
	"A darkening shadow marks a falling rock. Dragon fruit protects against one impact.",
]

var screen: Screen = Screen.TITLE
var chapter: int = 1
var catalogue: Dictionary = {}
var salvage: bool = false
var has_resume: bool = false:
	set(value):
		has_resume = value
		if is_node_ready() and screen == Screen.TITLE:
			show_screen(screen)
var hp: float = 100.0
var max_hp: float = 100.0
var region: int = 0
var visited_regions: int = 0
var stones: int = 0
var mission: String = "Find your lost arm"
var prompt: String = ""
var secondary_prompt := ""
var field_sign: String = ""
var sheltered: bool = false
var status: String = ""
var elapsed: float = 0.0
var kills: int = 0
var seed_value: int = 0
var damage_flash: float = 0.0
var journal_notes := PackedStringArray()
var gallery := GalleryChart.new()
var train_route := ""
var travel_notes := PackedStringArray()
const MAIL_LINE := preload("res://assets/mail_line.png")
const BOARD := Rect2(1470, 847, 310, 74)
const STAY := Rect2(1470, 925, 310, 64)
var _field := FieldReadout.new()
var _message: String = ""
var _message_time: float = 0.0
var _level: int = 1
var _xp: int = 0
var _xp_needed: int = 24
var _points: int = 0
var _stamina: float = 100.0
var _stamina_max: float = 100.0
var _ranks := PackedInt32Array([0, 0, 0, 0])
var _upgrade_focus: int = 0
var _training_age: float = 1.0
var _chart := SurveyChart.new()
var _speaker: String = ""
var _lines: String = ""
var _portrait: Texture2D
var _button := Button.new()
var _notes := RichTextLabel.new()
var _page_age: float = 1.0
var _stamp_age: float = 2.0
var _stamp_pick: int = -1
var _stamp_rank: int = 0
const FRESH_LINK := Rect2(242, 804, 519, 58)
const JOURNAL_MAP := Rect2(574, 858, 290, 65)
const JOURNAL_TRAINING := Rect2(572, 632, 305, 44)
const BANK_POINT := Rect2(1438, 866, 280, 62)
var _paper_grain: Texture2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_paper_grain = _print_grain()
	_notes.add_theme_font_override("normal_font", FieldLedger.BODY)
	_notes.add_theme_font_size_override("normal_font_size", 26)
	_notes.add_theme_color_override("default_color", FieldLedger.INK)
	_notes.add_theme_constant_override("line_separation", 3)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_notes)
	add_child(_button)
	_button.add_theme_font_override("font", FieldLedger.BODY)
	_button.add_theme_font_size_override("font_size", 29)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(state, PAPER)
	_button.add_theme_stylebox_override("normal", _button_style(Color.WHITE))
	_button.add_theme_stylebox_override("hover", _button_style(Color(1.25, 1.18, 1.05)))
	_button.add_theme_stylebox_override("pressed", _button_style(Color("#c5b98f")))
	var focus_style := StyleBoxFlat.new()
	focus_style.draw_center = false
	focus_style.set_border_width_all(2)
	focus_style.border_color = Color("#eed6a0")
	_button.add_theme_stylebox_override("focus", focus_style)
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.focus_mode = Control.FOCUS_ALL
	_button.pressed.connect(_primary)
	_chart.setup(FieldLedger.HEADING, FieldLedger.BODY, FieldLedger.HAND, _paper_grain)
	add_child(_chart)
	_chart.pin_requested.connect(site_pinned.emit)
	_chart.country_requested.connect(country_pinned.emit)
	_chart.close_requested.connect(map_requested.emit)
	resized.connect(_layout)
	show_screen(Screen.TITLE)


func _button_style(tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = FieldReadout.STRAP
	# Keep the stitched canvas and brass tip from the same strap used in the field.
	style.region_rect = Rect2(180, 19, 540, 191)
	style.texture_margin_right = 33.0
	style.modulate_color = tint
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
	var origin := (size - BASE * k) * 0.5 + Vector2.DOWN * _page_shift() * k
	_chart.position = origin
	_chart.scale = Vector2.ONE * k
	_notes.position = origin + Vector2(173, 440) * k
	_notes.scale = Vector2.ONE * k
	_notes.size = Vector2(710, 134)
	var corner := Vector2(164, 715)
	if screen == Screen.PAUSE:
		corner = Vector2(170, 858)
	elif screen == Screen.DIALOGUE:
		corner = Vector2(1404, 908)
	_button.scale = Vector2.ONE * k
	_button.position = origin + corner * k
	_button.size = Vector2(426 if screen in [Screen.TITLE, Screen.VICTORY] else 322, 65)
	if screen == Screen.DIALOGUE:
		_button.size = Vector2(218, 59)


func show_screen(next: Screen) -> void:
	if screen != next or not is_node_ready():
		_page_age = 0.0
	screen = next
	_notes.visible = screen == Screen.PAUSE
	_button.visible = screen in [Screen.TITLE, Screen.PAUSE, Screen.DIALOGUE, Screen.VICTORY, Screen.DEFEAT]
	_chart.visible = screen == Screen.MAP and gallery.mine == null
	match screen:
		Screen.TITLE: _button.text = "Resume expedition" if has_resume else "Set out"
		Screen.PAUSE:
			_button.text = "Close journal"
			var entries := journal_notes.duplicate()
			entries.reverse()
			entries = travel_notes + entries
			_notes.text = "\n\n".join(entries) if not entries.is_empty() else "Open the map with M. Pick a nearby trail with the arrow keys and press Enter to pin it."
			_notes.get_v_scroll_bar().value = 0.0
		Screen.DIALOGUE: _button.text = "Continue"
		Screen.VICTORY: _button.text = "Accept next survey"
		Screen.DEFEAT: _button.text = "Accept rescue"
		Screen.MAP:
			_chart.chapter = chapter
			_chart.seed_value = seed_value
			if gallery.mine == null:
				_chart.open_chart()
			else:
				gallery.open()
		Screen.UPGRADE:
			_upgrade_focus = 0
			_training_age = 0.0
	_layout()
	queue_redraw()


func set_chart(atlas: SurveyAtlas, discovered: Dictionary, rumors: Dictionary, candidates: PackedInt32Array, pin: int, player_at: Vector2, chart_chalk := Vector2.INF) -> void:
	_chart.chapter = chapter
	_chart.seed_value = seed_value
	_chart.chalk_mark = chart_chalk
	_chart.set_data(atlas, discovered, rumors, candidates, pin, player_at)


func set_country(current: Vector2i, visited: Dictionary, leads: Array[Vector2i], bearing_cell: Variant, bearing_label: String, passage_at: Vector2, is_arm: bool) -> void:
	_chart.set_country(current, visited, leads, bearing_cell, bearing_label, passage_at, is_arm)


func bind_chart_ground(generator: ChunkGenerator) -> void:
	_chart.ground = generator


func set_vitals(player: ExpeditionPlayer) -> void:
	hp = player.hp
	max_hp = player.max_hp
	_level = player.level
	_xp = player.xp
	_xp_needed = player.xp_needed
	_points = player.upgrade_points
	_stamina = player.stamina
	_stamina_max = player.stamina_max
	_ranks = player.upgrade_ranks


func _primary() -> void:
	if screen == Screen.VICTORY:
		continue_requested.emit()
	else:
		action_requested.emit()


func _fresh() -> void:
	if screen == Screen.VICTORY:
		action_requested.emit()
	else:
		fresh_requested.emit()


func talk(speaker: String, words: String, traveler: int = -1) -> void:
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
	if traveler >= 0:
		var portrait := AtlasTexture.new()
		portrait.atlas = WaysideArt.SHEET
		var frame: Rect2 = WaysideArt.FRAMES[traveler]
		portrait.region = Rect2(frame.position, Vector2.ONE * frame.size.x)
		_portrait = portrait
	show_screen(Screen.DIALOGUE)


func notify(words: String) -> void:
	_message = words
	_message_time = 3.8


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_event(event as InputEventMouse)
		return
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
	if screen == Screen.TRAIN:
		get_viewport().set_input_as_handled()
		if key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_primary()
		elif key.keycode in [KEY_ESCAPE, KEY_R]:
			pause_requested.emit()
		return
	if screen == Screen.MAP and gallery.mine != null:
		get_viewport().set_input_as_handled()
		match key.keycode:
			KEY_M, KEY_ESCAPE: map_requested.emit()
			KEY_ENTER, KEY_KP_ENTER: gallery.choose()
			KEY_LEFT, KEY_UP: gallery.move(-1)
			KEY_RIGHT, KEY_DOWN, KEY_TAB: gallery.move(1)
		return
	if screen == Screen.MAP:
		get_viewport().set_input_as_handled()
		match key.keycode:
			KEY_M, KEY_ESCAPE: map_requested.emit()
			KEY_ENTER, KEY_KP_ENTER: _chart.activate_selected()
			KEY_LEFT: _chart.move_selection(Vector2.LEFT, false)
			KEY_RIGHT: _chart.move_selection(Vector2.RIGHT, false)
			KEY_UP: _chart.move_selection(Vector2.UP, false)
			KEY_DOWN: _chart.move_selection(Vector2.DOWN, false)
			KEY_TAB: _chart.move_selection(Vector2.ZERO, true)
			KEY_Z: _chart.toggle_overview()
			KEY_C: _chart.toggle_country()
		return
	if screen == Screen.UPGRADE:
		get_viewport().set_input_as_handled()
		match key.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4: _select_upgrade(key.keycode - KEY_1)
			KEY_ENTER, KEY_KP_ENTER: _select_upgrade(_upgrade_focus)
			KEY_LEFT, KEY_UP: _upgrade_focus = posmod(_upgrade_focus - 1, 4)
			KEY_RIGHT, KEY_DOWN, KEY_TAB: _upgrade_focus = posmod(_upgrade_focus + 1, 4)
			KEY_U, KEY_ESCAPE: upgrades_requested.emit()
		return
	if key.keycode == KEY_M and screen in [Screen.PLAY, Screen.PAUSE]:
		get_viewport().set_input_as_handled()
		map_requested.emit()
		return
	if key.keycode == KEY_U and screen in [Screen.PLAY, Screen.PAUSE] and _points > 0:
		get_viewport().set_input_as_handled()
		upgrades_requested.emit()
		return
	if key.keycode == KEY_R and (screen == Screen.VICTORY or (screen == Screen.TITLE and has_resume)):
		get_viewport().set_input_as_handled()
		_fresh()
		return
	var toggle_journal := key.keycode in [KEY_J, KEY_ESCAPE] and screen in [Screen.PLAY, Screen.PAUSE]
	if toggle_journal:
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif screen != Screen.PLAY and (key.keycode in [KEY_ENTER, KEY_KP_ENTER] or (screen == Screen.DIALOGUE and key.keycode in [KEY_E, KEY_ESCAPE])):
		get_viewport().set_input_as_handled()
		_primary()


func _mouse_event(event: InputEventMouse) -> void:
	if not is_visible_in_tree() or size.x < 1:
		return
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	var at := (get_local_mouse_event_position(event) - (size - BASE * k) * 0.5) / k - Vector2.DOWN * _page_shift()
	var click := event as InputEventMouseButton
	var pressed := click != null and click.button_index == MOUSE_BUTTON_LEFT and click.pressed
	match screen:
		Screen.TRAIN:
			if pressed:
				get_viewport().set_input_as_handled()
				if BOARD.has_point(at):
					_primary()
				elif STAY.has_point(at):
					pause_requested.emit()
		Screen.MAP:
			if gallery.mine != null:
				if pressed:
					get_viewport().set_input_as_handled()
					if GalleryChart.CLOSE.has_point(at):
						map_requested.emit()
					else:
						gallery.click(at)
				return
			if event is InputEventMouseMotion:
				_chart.hover_at(at)
			elif pressed:
				get_viewport().set_input_as_handled()
				_chart.click_at(at)
		Screen.UPGRADE:
			for i: int in 4:
				if _card_rect(i).has_point(at):
					_upgrade_focus = i
					if pressed:
						get_viewport().set_input_as_handled()
						_select_upgrade(i)
					return
			if pressed and BANK_POINT.has_point(at):
				get_viewport().set_input_as_handled()
				upgrades_requested.emit()
		Screen.TITLE, Screen.VICTORY:
			if pressed and (has_resume or screen == Screen.VICTORY) and FRESH_LINK.has_point(at):
				get_viewport().set_input_as_handled()
				_fresh()
		Screen.PAUSE:
			if pressed and JOURNAL_MAP.has_point(at):
				get_viewport().set_input_as_handled()
				map_requested.emit()
			elif pressed and _points > 0 and JOURNAL_TRAINING.has_point(at):
				get_viewport().set_input_as_handled()
				upgrades_requested.emit()
		Screen.PLAY:
			if pressed and FieldReadout.tag_rect(FieldLedger.BODY, FieldReadout.MAP_TAG, "M", "Map", FieldReadout.TAG_SIZE).has_point(at):
				get_viewport().set_input_as_handled()
				map_requested.emit()
			elif pressed and FieldReadout.tag_rect(FieldLedger.BODY, FieldReadout.JOURNAL_TAG, "J", "Journal", FieldReadout.TAG_SIZE).has_point(at):
				get_viewport().set_input_as_handled()
				pause_requested.emit()
			elif pressed and _points > 0 and FieldReadout.tag_rect(FieldLedger.BODY, FieldReadout.TRAINING_TAG, "U", FieldReadout.training_label(_points), FieldReadout.TAG_SIZE).has_point(at):
				get_viewport().set_input_as_handled()
				upgrades_requested.emit()
			elif pressed and not secondary_prompt.is_empty() and _field.secondary_rect.has_point(at):
				get_viewport().set_input_as_handled()
				secondary_requested.emit()
			elif pressed and not prompt.is_empty() and _field.prompt_rect.has_point(at):
				get_viewport().set_input_as_handled()
				interaction_requested.emit()


func get_local_mouse_event_position(event: InputEventMouse) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * event.position


func _process(delta: float) -> void:
	if _page_age < 0.6:
		_page_age = minf(0.6, _page_age + delta)
		_layout()
	_stamp_age = minf(2.0, _stamp_age + delta)
	if screen == Screen.PLAY:
		var course := gallery.guidance() if gallery.mine != null else _chart.guidance_vector()
		_field.advance(delta, hp / maxf(max_hp, 1.0), _stamina / maxf(_stamina_max, 1.0), course, field_sign, prompt, REGIONS[region], mission)
		_message_time = maxf(0, _message_time - delta)
		damage_flash = maxf(0, damage_flash - delta * 2.8)
	elif screen == Screen.UPGRADE:
		_training_age = minf(1.0, _training_age + delta)
	queue_redraw()


func _draw() -> void:
	if size.x < 1:
		return
	_menu_transform()
	match screen:
		Screen.PLAY: _draw_play()
		Screen.PAUSE: _draw_journal()
		Screen.DIALOGUE: _draw_dialogue()
		Screen.TRAIN: _draw_train()
		Screen.MAP:
			if gallery.mine != null:
				gallery.paint(self)
		Screen.UPGRADE: _draw_upgrades()
		_: _draw_cover()
	if screen in [Screen.TITLE, Screen.PAUSE, Screen.VICTORY, Screen.DEFEAT, Screen.UPGRADE]:
		FieldLedger.turn_page(self, _page_age)
	if _stamp_age < 1.15 and _stamp_pick >= 0 and screen in [Screen.PLAY, Screen.UPGRADE]:
		_draw_training_stamp()


func _page_shift() -> float:
	if screen == Screen.PLAY:
		return 0.0
	var progress := clampf(_page_age / 0.36, 0.0, 1.0)
	return 32.0 * pow(1.0 - progress, 3.0)


func _menu_transform(at: Vector2 = Vector2.ZERO, rotation_rad: float = 0.0, zoom: float = 1.0) -> void:
	var k := minf(size.x / BASE.x, size.y / BASE.y)
	var origin := (size - BASE * k) * 0.5 + Vector2.DOWN * _page_shift() * k
	draw_set_transform(origin + at * k, rotation_rad, Vector2.ONE * k * zoom)


func _draw_cover() -> void:
	FieldLedger.book(self)
	var title := "Ebb"
	var caption := "Backcountry"
	var message := "Mara stopped the bleeding. Your arm is still out there. Pack food from the chest on your right and see who’s on the trail."
	var flourish := "Mara’s camp   ·   Survey %d" % chapter
	var heading_size := 193
	if has_resume:
		message = "Your field book is open where you left it. Check your notes with J or pick a nearby trail with M."
		flourish = "Saved expedition   ·   Survey %d" % chapter
	match screen:
		Screen.VICTORY:
			title = "Recovered" if chapter == 1 else "Survey filed"
			caption = "The missing arm" if chapter == 1 else "Commission complete"
			message = "Mara has another commission. Your field book, supplies and training carry on across the same country."
			flourish = "Filed in camp   ·   Survey %d" % chapter
			heading_size = 100
		Screen.DEFEAT:
			title = "Rescued"
			caption = "Mara’s recovery note"
			message = "The search party found you in %s. You wake at your last safe footing with meat and your field book. Your pack lies where you fell." % REGIONS[region]
			flourish = "From the infirmary   ·   Survey %d" % chapter
			heading_size = 94
	_label(flourish, Vector2(164, 196), 32, FieldLedger.OXBLOOD, FieldLedger.HAND)
	FieldLedger.rule(self, Vector2(163,224), Vector2(841,224))
	_label(title, Vector2(149, 430), heading_size, FieldLedger.INK, FieldLedger.HEADING)
	_label(caption, Vector2(165, 490), 47, FieldLedger.OXBLOOD, FieldLedger.HAND)
	_paragraph(message, Vector2(165, 553), 668, 30, FieldLedger.INK, FieldLedger.BODY)
	_label("Enter", Vector2(622, 757), 26, FieldLedger.PENCIL, FieldLedger.HAND)
	if screen == Screen.VICTORY or (screen == Screen.TITLE and has_resume):
		_label("R   Start a fresh expedition", FRESH_LINK.position + Vector2(3,40), 27, FieldLedger.INK, FieldLedger.BODY)
	elif screen == Screen.TITLE:
		_label("Field progress saves as you travel.", Vector2(245, 852), 26, FieldLedger.PENCIL, FieldLedger.HAND)
	FieldLedger.rule(self, Vector2(244,891), Vector2(839,891))
	if screen == Screen.TITLE:
		_label("WASD  Walk     E  Inspect     M  Map, then C  Atlas", Vector2(245,942), 24, FieldLedger.INK, FieldLedger.BODY)
	else:
		_label(_stats(), Vector2(245,934), 25, FieldLedger.PENCIL, FieldLedger.BODY)
		if screen == Screen.VICTORY:
			_label("%d of 12 catalogue records filed" % catalogue.size(), Vector2(245,974), 24, FieldLedger.PENCIL, FieldLedger.HAND)


func _draw_play() -> void:
	_field.condition(self, FieldLedger.HEADING, FieldLedger.BODY, damage_flash)
	var sheet := _chart.CountryIndex.address(_chart.country.current) if _chart.country.available else ""
	var bearing := gallery.bearing() if gallery.mine != null else _chart.pin_bearing()
	_field.course(self, FieldLedger.HEADING, FieldLedger.BODY, REGIONS[region], chapter, mission, bearing, sheet)
	_field.field_notes(self, FieldLedger.HEADING, FieldLedger.BODY, status, _points, _message, _message_time, sheltered, secondary_prompt)
	if damage_flash > 0.0:
		_wash(Rect2(0, 0, 315, BASE.y), Color(0.48, 0.12, 0.06, damage_flash * 0.36), Color.TRANSPARENT)
		_wash(Rect2(BASE.x - 315, 0, 315, BASE.y), Color.TRANSPARENT, Color(0.48, 0.12, 0.06, damage_flash * 0.36))


func _card_rect(index: int) -> Rect2:
	var reveal := clampf((_training_age - index * 0.045) / 0.30, 0.0, 1.0)
	var lift := -9.0 if _upgrade_focus == index else 0.0
	return Rect2(141 + index * 414, 291 + lift + (78.0 + index * 8) * pow(1.0-reveal, 2.5), 385, 535)


func _select_upgrade(index: int) -> void:
	var before := _ranks[index]
	upgrade_chosen.emit(index)
	if _ranks[index] > before:
		_stamp_age = 0.0
		_stamp_pick = index
		_stamp_rank = _ranks[index]


func _draw_upgrades() -> void:
	FieldLedger.book(self)
	_label("Level %d · Survey %d" % [_level,chapter], Vector2(151,149), 28, FieldLedger.OXBLOOD, FieldLedger.HAND)
	_label("Field training", Vector2(143,240), 83, FieldLedger.INK, FieldLedger.HEADING)
	FieldLedger.slip(self, Rect2(1330,122,436,93))
	_label("%d training point%s to spend" % [_points,"s" if _points != 1 else ""], Vector2(1354,178), 29, FieldLedger.INK, FieldLedger.BODY)
	FieldLedger.tack(self, Vector2(1740,140))
	var explanations := [
		"Make room for a deeper reserve. Food will fill it.",
		"Put more force behind every blood shot.",
		"Ready the next shot sooner. Each shot draws one blood.",
		"Walk, run and wade faster, up to the speed of a dodge.",
	]
	for i: int in 4:
		var card := _card_rect(i)
		var top := card.position
		var focused := i == _upgrade_focus
		FieldLedger.slip(self, card, Color("#eadcc0"))
		if focused:
			draw_rect(card.grow(-5), FieldLedger.OXBLOOD, false, 2.7)
		var corner := top + Vector2(38,40)
		if focused:
			draw_arc(corner+Vector2(0,-5),20,0.12,TAU-0.18,30,FieldLedger.OXBLOOD,2.4,true)
		_label(str(i+1), corner + Vector2(-7,4), 25, FieldLedger.OXBLOOD, FieldLedger.BODY)
		_label("Rank %d" % _ranks[i], top + Vector2(266,49), 23, FieldLedger.PENCIL, FieldLedger.HAND)
		var cell := FieldLedger.PLATES.get_size() * 0.5
		var source := Rect2(Vector2(i % 2, floori(i / 2.0)) * cell, cell)
		draw_texture_rect_region(FieldLedger.PLATES, Rect2(top + Vector2(75, 63), Vector2(236, 236)), source, Color(1.0, 0.97, 0.91))
		FieldLedger.rule(self, top+Vector2(25,317), top+Vector2(361,317))
		_label(ADVANCES[i], top+Vector2(23,365), 38, FieldLedger.INK, FieldLedger.HEADING)
		_label(GAINS[i], top+Vector2(24,412), 29, FieldLedger.OXBLOOD, FieldLedger.HAND)
		_paragraph(explanations[i], top+Vector2(24,453),338,24,FieldLedger.INK,FieldLedger.BODY)
	FieldLedger.slip(self,Rect2(139,865,1631,76))
	_label("1–4   Choose     ·     ←  →   Browse     ·     Enter   Confirm", Vector2(164,915), 25, FieldLedger.PENCIL, FieldLedger.BODY)
	_label("Esc   Keep the point", BANK_POINT.position + Vector2(8,46), 25, FieldLedger.INK, FieldLedger.HAND)


func _draw_training_stamp() -> void:
	var land := clampf(_stamp_age / 0.19, 0, 1)
	var fade := clampf((1.15 - _stamp_age) / 0.21, 0, 1)
	var bounce := sin(land * PI) * (1.0 - land)
	var center := Vector2(960, 242)
	if screen == Screen.UPGRADE:
		center = _card_rect(_stamp_pick).get_center()
	var stamp_scale := 0.78 if screen == Screen.PLAY else 1.0
	_menu_transform(center + Vector2.UP * (45.0 * (1.0 - land)), deg_to_rad(-4.5-6.0*(1.0-land)), stamp_scale * (1.0 + (1.0 - land)*0.45 - 0.08*bounce))
	var card := Rect2(-213,-63,426,126)
	draw_rect(Rect2(card.position+Vector2(4,5),card.size), Color(0.13,0.12,0.08,0.33*fade))
	draw_rect(card, Color(FieldLedger.CREAM,fade))
	draw_rect(card.grow(-6),Color(FieldLedger.OXBLOOD,fade),false,3)
	draw_rect(card.grow(-12),Color(FieldLedger.OXBLOOD,0.7*fade),false,1)
	var ink := Color(FieldLedger.OXBLOOD,fade)
	draw_arc(Vector2(-154,-1),26,0.11,TAU-0.24,32,ink,3.8,true)
	draw_polyline(PackedVector2Array([Vector2(-168,-2),Vector2(-156,12),Vector2(-136,-17)]),ink,4,true)
	_label(ADVANCES[_stamp_pick],Vector2(-105,-3),33,ink,FieldLedger.HEADING)
	_label("Training rank %d" % _stamp_rank,Vector2(-105,35),23,ink,FieldLedger.HAND)
	_menu_transform()


func _stone_record() -> String:
	return "1 waystone lit" if stones == 1 else "%d waystones lit" % stones


func _draw_journal() -> void:
	FieldLedger.book(self)
	var sheet := _chart.CountryIndex.address(_chart.country.current) if _chart.country.available else "Field notes"
	_label("Survey %d   ·   %s" % [chapter, sheet], Vector2(171, 137), 26, FieldLedger.OXBLOOD, FieldLedger.HAND)
	_label("Field journal", Vector2(164, 208), 65, FieldLedger.INK, FieldLedger.HEADING)
	FieldLedger.rule(self, Vector2(170, 226), Vector2(875, 226))
	_label(mission, Vector2(170, 273), 34, FieldLedger.INK, FieldLedger.HEADING)
	if _chart.country.arm_search:
		var route := "Help a traveler or collect a cave specimen for a mail train ticket.\nCheck the relay and refuge reports to confirm the district.\nPress R at camp or a relay to ride toward your arm."
		_paragraph(route, Vector2(172, 308), 700, 23, FieldLedger.INK, FieldLedger.BODY)
	else:
		_paragraph("Open M, then C for the atlas. Pin a district you’ve visited.\nPress R at camp or a relay to ride back for one ticket.", Vector2(172, 310), 700, 24, FieldLedger.INK, FieldLedger.BODY)
	_label("Observations",Vector2(172,425),25,FieldLedger.OXBLOOD,FieldLedger.HAND)
	if _notes.get_v_scroll_bar().visible:
		_label("↑ ↓  Turn notes",Vector2(711,425),20,FieldLedger.PENCIL,FieldLedger.BODY)
	FieldLedger.rule(self, Vector2(171,583), Vector2(875,583))
	_label("Blood   %d of %d" % [ceili(hp), roundi(max_hp)], Vector2(172,622), 26, FieldLedger.OXBLOOD, FieldLedger.HAND)
	_label("Breath   %d of %d" % [roundi(_stamina), roundi(_stamina_max)], Vector2(526,622), 26, FieldLedger.INK, FieldLedger.HAND)
	_label("Level %d   ·   %d of %d marks" % [_level, _xp, _xp_needed], Vector2(172, 661), 24, FieldLedger.PENCIL, FieldLedger.BODY)
	var training := "U   Skills at next level"
	if _points > 0:
		training = "U   Skills  ·  %d point%s" % [_points, "s" if _points != 1 else ""]
	draw_string(FieldLedger.HAND, JOURNAL_TRAINING.position + Vector2(0, 29), training, HORIZONTAL_ALIGNMENT_RIGHT, JOURNAL_TRAINING.size.x, 24, FieldLedger.OXBLOOD if _points > 0 else FieldLedger.PENCIL)
	FieldLedger.rule(self,Vector2(171,679),Vector2(875,679))
	_label("Field controls",Vector2(171,720),25,FieldLedger.OXBLOOD,FieldLedger.HAND)
	_label("WASD   Walk      Shift   Run      Space   Dodge",Vector2(173,760),25,FieldLedger.INK,FieldLedger.BODY)
	_label("Stand still + click   Shoot       E   Inspect",Vector2(173,795),25,FieldLedger.INK,FieldLedger.BODY)
	_label("1–5   Select      F   Use      G   Drop      Q   Throw",Vector2(251,830),25,FieldLedger.INK,FieldLedger.BODY)
	_label("M   Map, then C   Atlas",JOURNAL_MAP.position+Vector2(14,42),26,FieldLedger.INK,FieldLedger.HAND)
	FieldLedger.slip(self,Rect2(1019,153,731,784))
	FieldLedger.tack(self,Vector2(1045,174))
	FieldLedger.tack(self,Vector2(1724,175))
	_label("Terrain note",Vector2(1063,222),25,FieldLedger.OXBLOOD,FieldLedger.HAND)
	_label(REGIONS[region],Vector2(1060,280),46,FieldLedger.INK,FieldLedger.HEADING)
	_paragraph(FIELD_NOTES[region],Vector2(1064,321),637,26,FieldLedger.INK,FieldLedger.BODY)
	_draw_catalogue()


func _draw_catalogue() -> void:
	FieldLedger.rule(self,Vector2(1064,396),Vector2(1710,396))
	_label("Field catalogue",Vector2(1060,460),47,FieldLedger.INK,FieldLedger.HEADING)
	_label("%d of 12" % catalogue.size(),Vector2(1567,456),26,FieldLedger.OXBLOOD,FieldLedger.HAND)
	_label("Inspect the centre of a den, village or ruin.",Vector2(1063,500),24,FieldLedger.PENCIL,FieldLedger.BODY)
	var columns := [1334.0,1486.0,1638.0]
	for category: int in 3:
		var name_text: String = ["Den","Village","Ruin"][category]
		var width := FieldLedger.HAND.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		_label(name_text,Vector2(columns[category]-width/2.0,549),22,FieldLedger.PENCIL,FieldLedger.HAND)
	for district: int in range(1,REGIONS.size()):
		var y := 591.0 + (district-1) * 45.0
		FieldLedger.rule(self,Vector2(1063,y-28),Vector2(1708,y-28),Color("#8d704566"))
		_label(REGIONS[district],Vector2(1064,y+2),25,FieldLedger.INK,FieldLedger.BODY)
		for category: int in 3:
			var mark := Vector2(columns[category],y-6)
			if catalogue.has(Vector2i(district,category)):
				draw_arc(mark,13.0,-0.15,TAU-0.35,24,FieldLedger.OXBLOOD,1.8,true)
				draw_polyline(PackedVector2Array([mark+Vector2(-7,0),mark+Vector2(-1,6),mark+Vector2(11,-11)]),FieldLedger.OXBLOOD,3.8,true)
			else:
				draw_line(mark-Vector2(8,0),mark+Vector2(8,0),FieldLedger.EDGE,1.6,true)
	FieldLedger.rule(self,Vector2(1064,755),Vector2(1710,755))
	_label("Survey rewards",Vector2(1064,794),24,FieldLedger.OXBLOOD,FieldLedger.HAND)
	_label("3 records    Vampire Teeth at camp",Vector2(1065,831),23,FieldLedger.OXBLOOD if catalogue.size() >= 3 else FieldLedger.INK,FieldLedger.BODY)
	_label("6 records    Sickle Cell at camp",Vector2(1065,862),23,FieldLedger.OXBLOOD if catalogue.size() >= 6 else FieldLedger.INK,FieldLedger.BODY)
	_label("12 records   Full health on each new survey",Vector2(1065,893),23,FieldLedger.OXBLOOD if catalogue.size() >= 12 else FieldLedger.INK,FieldLedger.BODY)


func _draw_train() -> void:
	draw_rect(Rect2(-100,-100,2120,1280), Color("#181e1c"))
	draw_texture_rect(MAIL_LINE, Rect2(Vector2.ZERO, BASE), false)
	draw_rect(Rect2(0, 768, BASE.x, 312), Color("#101c1be0"))
	_label("The mountain mail", Vector2(135, 870), 68, FieldLedger.CREAM, FieldLedger.HEADING)
	_label(train_route, Vector2(139, 932), 35, Color("#f7cd8b"), FieldLedger.BODY)
	_label("One ticket takes you to the next stop on the kiln route." if chapter == 1 else "Return to a familiar camp for one ticket.", Vector2(139, 990), 30, FieldLedger.CREAM, FieldLedger.HAND)
	FieldLedger.slip(self, BOARD)
	draw_string(FieldLedger.BODY, BOARD.position + Vector2(0, 48), "Enter   Board", HORIZONTAL_ALIGNMENT_CENTER, BOARD.size.x, 32, FieldLedger.INK)
	draw_string(FieldLedger.HAND, STAY.position + Vector2(0, 45), "Esc   Stay here", HORIZONTAL_ALIGNMENT_CENTER, STAY.size.x, 28, FieldLedger.CREAM)


func _draw_dialogue() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), Color("#1e241d38"))
	# Keep short encounters low in the frame. Longer reports extend upward,
	# leaving the dismiss controls in the same place for every speaker.
	var left := 516.0 if _portrait != null else 304.0
	var width := 1616.0 - left
	var font_size := 27
	while font_size > 22 and FieldLedger.BODY.get_multiline_string_size(_lines, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y > 245:
		font_size -= 1
	var height := FieldLedger.BODY.get_multiline_string_size(_lines, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y
	var top := 817.0 - maxf(height, 68 if _portrait != null else 0)
	FieldLedger.slip(self, Rect2(266, top, 1388, 990 - top), Color("#edddbe"))
	if _portrait != null:
		var frame := Rect2(302, top + 34, 178, 178)
		draw_rect(frame.grow(5), FieldLedger.PENCIL)
		var original := _portrait.get_size()
		var edge := minf(original.x, original.y)
		draw_texture_rect_region(_portrait, frame, Rect2((original - Vector2.ONE * edge) * 0.5, Vector2.ONE * edge))
		FieldLedger.tack(self, frame.position + Vector2(10, 10))
	_label(_speaker, Vector2(left, top + 55), 41, FieldLedger.INK, FieldLedger.HEADING)
	FieldLedger.rule(self, Vector2(left, top + 68), Vector2(1616, top + 68))
	_paragraph(_lines, Vector2(left, top + 104), width, font_size, FieldLedger.INK, FieldLedger.BODY)
	_label("E or Enter", Vector2(1268, 946), 24, FieldLedger.PENCIL, FieldLedger.HAND)
	FieldLedger.tack(self, Vector2(1626, top + 24))


func _stats() -> String:
	var seconds := floori(elapsed)
	var stats := "%d:%02d elapsed   ·   %d foes defeated" % [floori(seconds / 60.0), seconds % 60, kills]
	return stats + "   ·   " + _stone_record() if stones > 0 else stats


func _wash(rect: Rect2, left: Color, right: Color) -> void:
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), PackedColorArray([left, right, right, left]))


func _label(words: String, pos: Vector2, font_size: int, color: Color, font: Font) -> void:
	draw_string(font, pos, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _paragraph(words: String, pos: Vector2, width: float, font_size: int, color: Color, font: Font) -> void:
	var breaks := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	draw_multiline_string(font, pos, words, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, color, breaks)
