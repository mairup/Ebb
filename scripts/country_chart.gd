extends RefCounted

## Country index. Coordinates represent whole district sheets, with north at the top.
## The index only knows sheets walked, directions at hand, and leads in the notebook.
const FRAME := Rect2(112, 203, 1112, 649)
const PLOT := Rect2(167, 274, 1002, 523)
const RED := FieldLedger.OXBLOOD
const INK := FieldLedger.INK
const PENCIL := FieldLedger.PENCIL
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var current := Vector2i.ZERO
var visited: Dictionary = {}
var leads: Array[Vector2i] = []
var pin: Variant
var label := ""
var passage := Vector2.INF
var arm_search := true
var available := false
var near := false
var selected := Vector2i.ZERO
var _center := Vector2.ZERO
var _spacing := 100.0
var _entries: Array[Vector2i] = []
var _tiles: Dictionary[Vector2i, ImageTexture] = {}
var _tile_seed: int
const WASH := [Color("#acb397"), Color("#92aba0"), Color("#b7c5c6"), Color("#bbad94"), Color("#ba9784")]


func set_data(cell: Vector2i, pages: Dictionary, known: Array[Vector2i], destination: Variant, caption: String, next_passage: Vector2, arm: bool) -> void:
	var moved := not available or cell != current
	current = cell
	visited = pages
	leads = known
	pin = destination
	label = caption
	passage = next_passage
	arm_search = arm
	available = true
	if moved:
		selected = current


func open() -> void:
	refresh()
	if pin is Vector2i and _entries.has(pin):
		selected = pin
		near = false
		fit()
	elif not _entries.has(selected):
		selected = current


func refresh() -> void:
	var known := {Vector2i.ZERO: true}
	known[current] = true
	for cell: Vector2i in visited:
		known[cell] = true
	for cell: Vector2i in leads:
		known[cell] = true
	for step: Vector2i in DIRECTIONS:
		known[current + step] = true
	_entries.assign(known.keys())
	if not _entries.has(selected):
		selected = current
	fit()


func fit() -> void:
	var bounds := Rect2(Vector2(current), Vector2.ZERO)
	if not near:
		for entry: Vector2i in _entries:
			bounds = bounds.expand(Vector2(entry))
	bounds = bounds.grow(2.2 if near else 0.9)
	_center = bounds.get_center()
	_spacing = minf(PLOT.size.x / bounds.size.x, PLOT.size.y / bounds.size.y)


func project(cell: Vector2i) -> Vector2:
	return PLOT.get_center() + (Vector2(cell) - _center) * _spacing


func toggle_zoom() -> void:
	near = not near
	fit()
	if not PLOT.has_point(project(selected)):
		selected = current


func hit(at: Vector2) -> Variant:
	if not PLOT.has_point(at):
		return null
	var nearest := Vector2i((_center + (at - PLOT.get_center()) / _spacing).round())
	if _entries.has(nearest) and project(nearest).distance_to(at) <= clampf(_spacing * 0.46, 9.0, 40.0):
		return nearest
	return null


func move(dir: Vector2, cycle: bool) -> void:
	if _entries.is_empty():
		return
	if cycle:
		for hop: int in range(1, _entries.size() + 1):
			var cell := _entries[posmod(_entries.find(selected) + hop, _entries.size())]
			if PLOT.has_point(project(cell)):
				selected = cell
				return
	else:
		var best := INF
		var next := selected
		for cell: Vector2i in _entries:
			var offset := Vector2(cell - selected)
			var facing := offset.normalized().dot(dir)
			if facing < 0.3 or not PLOT.has_point(project(cell)):
				continue
			var score := offset.length() / (facing * facing)
			if score < best:
				best = score
				next = cell
		selected = next


static func address(cell: Vector2i) -> String:
	if cell == Vector2i.ZERO:
		return "Camp sheet"
	var axes := PackedStringArray()
	if cell.x: axes.append("%d%s" % [absi(cell.x), "W" if cell.x < 0 else "E"])
	if cell.y: axes.append("%d%s" % [absi(cell.y), "N" if cell.y < 0 else "S"])
	return "Sheet " + " · ".join(axes)


func paint(c: Control, heading: Font, body: Font, pencil: Font, grain: Texture2D, master_seed: int) -> void:
	if master_seed != _tile_seed:
		_tiles.clear()
		_tile_seed = master_seed
	c.draw_rect(FRAME, Color("#dad3b8"))
	c.draw_texture_rect(grain, FRAME, true)
	var stride := maxi(1, ceili(43.0 / _spacing))
	var line_pitch := _spacing * stride
	var origin := project(Vector2i.ZERO)
	var x := PLOT.position.x + fposmod(origin.x - PLOT.position.x + _spacing * 0.5, line_pitch)
	while x < PLOT.end.x:
		c.draw_line(Vector2(x, PLOT.position.y), Vector2(x, PLOT.end.y), Color("#79745255"), 1.4, true)
		x += line_pitch
	var y := PLOT.position.y + fposmod(origin.y - PLOT.position.y + _spacing * 0.5, line_pitch)
	while y < PLOT.end.y:
		c.draw_line(Vector2(PLOT.position.x, y), Vector2(PLOT.end.x, y), Color("#79745255"), 1.4, true)
		y += line_pitch
	var tick_step := stride * maxi(1, ceili(125.0 / line_pitch))
	var first := _center + (PLOT.position - PLOT.get_center()) / _spacing
	var cell_x := ceili(first.x / tick_step) * tick_step
	var cell_y := ceili(first.y / tick_step) * tick_step
	while project(Vector2i(cell_x, current.y)).x < PLOT.end.x - 12:
		var col := project(Vector2i(cell_x, current.y)).x
		var mark := str(absi(cell_x)) + ("W" if cell_x < 0 else "E" if cell_x > 0 else "")
		_words(c, pencil, Vector2(col - 9, PLOT.position.y - 5), mark, 16, PENCIL)
		cell_x += tick_step
	while project(Vector2i(current.x, cell_y)).y < PLOT.end.y - 6:
		var row := project(Vector2i(current.x, cell_y)).y
		var mark := str(absi(cell_y)) + ("N" if cell_y < 0 else "S" if cell_y > 0 else "")
		_words(c, pencil, Vector2(PLOT.position.x - 39, row + 5), mark, 16, PENCIL)
		cell_y += tick_step
	c.draw_rect(FRAME, PENCIL, false, 2.0)
	_rose(c, Vector2(151, 244))
	_words(c, pencil, Vector2(187, 252), "North    /    Expedition sheets", 24, PENCIL)
	_words(c, pencil, Vector2(143, 834), "%d sheet%s per grid square" % [stride, "" if stride == 1 else "s"], 21, PENCIL)
	if _spacing >= 22.0:
		for cell: Vector2i in visited:
			var paper := Rect2(project(cell) - Vector2.ONE * (_spacing * 0.47), Vector2.ONE * _spacing * 0.94)
			if PLOT.encloses(paper):
				c.draw_texture_rect(_plate(cell), paper, false)
				c.draw_rect(paper, PENCIL, false, 1)
	if pin is Vector2i and pin != current and PLOT.has_point(project(pin)) and PLOT.has_point(project(current)):
		c.draw_dashed_line(project(current), project(pin), Color("#934731aa"), 2, 8, true, true)
	for cell: Vector2i in _entries:
		var p := project(cell)
		if PLOT.has_point(p):
			_mark(c, cell, p)
	if _spacing >= 82.0:
		for i: int in DIRECTIONS.size():
			var cell: Vector2i = current + DIRECTIONS[i]
			if cell != selected and not visited.has(cell):
				var point := project(cell) + Vector2(0, 27)
				if PLOT.has_point(point):
					c.draw_string(pencil, point - Vector2(45, 0), ["North", "East", "South", "West"][i], HORIZONTAL_ALIGNMENT_CENTER, 90, 19, PENCIL)
	if _spacing < 36.0:
		var underfoot := project(current)
		if PLOT.has_point(underfoot):
			c.draw_circle(underfoot, 9.0, FieldLedger.CREAM, true, -1, true)
			c.draw_circle(underfoot, 6.0, RED, true, -1, true)
			if current != selected:
				var you := "You · Camp" if current == Vector2i.ZERO else "You"
				var at := underfoot + Vector2(17, 18)
				if at.x + 113 > PLOT.end.x: at.x -= 123
				if at.y > PLOT.end.y: at.y -= 25
				_map_label(c, body, at, you)
		var home := project(Vector2i.ZERO)
		if current != Vector2i.ZERO and selected != Vector2i.ZERO and home.distance_to(underfoot) > 100 and PLOT.has_point(home):
			_map_label(c, body, Vector2(clampf(home.x + 15, PLOT.position.x, PLOT.end.x - 110), clampf(home.y + 9, PLOT.position.y+18, PLOT.end.y)), "Camp")
	var focus := project(selected)
	if PLOT.has_point(focus):
		c.draw_arc(focus, 22, -1.32, 1.15, 20, RED, 2.2, true)
		c.draw_arc(focus, 22, 1.82, 4.13, 20, RED, 2.2, true)
		var a := focus + Vector2(28, -10)
		var note := address(selected)
		_map_label(c, body, a, note)
	var k := Vector2(120, 898)
	_words(c, body, k, "●   Current sheet       □   Travelled       ?   Report       +   Across a border", 24, INK)
	_words(c, pencil, Vector2(1295, 245), "Backcountry index", 29, RED)
	_words(c, heading, Vector2(1295, 306), address(selected), 42, INK)
	FieldLedger.rule(c, Vector2(1295, 332), Vector2(1774, 332))
	var title := "Unsurveyed border"
	var desc := "Choose this bearing to explore. The compass points to a pass or ford. Follow the bank if the channel is deep."
	if selected == Vector2i.ZERO:
		title = "Mara’s camp"
		desc = "Pack food from the camp locker. Mark a + across any border, then follow your compass to a ford."
	elif leads.has(selected):
		title = "Witness lead" if arm_search else "Commission sheet"
		desc = "A witness marked this sheet in pencil. Search its ruins to test the report. Other sheets are still open to you." if arm_search else "Mara logged the new commission on this sheet. Cross into the district and open the local map for your field notes."
	elif visited.has(selected) or selected == current:
		title = "Travelled ground"
		desc = "You have walked this sheet. Return to find its local notes, surveyed shelters and marked trails."
	_words(c, pencil, Vector2(1295, 386), "Underfoot" if current == selected else "In the field book", 25, PENCIL)
	_words(c, heading, Vector2(1295, 452), title, 39, INK)
	c.draw_multiline_string(body, Vector2(1295, 520), desc, HORIZONTAL_ALIGNMENT_LEFT, 470, 28, 4, INK)
	var button := Rect2(1295, 720, 468, 68)
	var actionable: bool = selected != current or pin == selected
	c.draw_rect(button, FieldLedger.MOSS if actionable else PENCIL)
	var action := "Lift bearing" if pin == selected else ("Set bearing" if actionable else "On this sheet")
	_words(c, body, button.position + Vector2(20, 45), action, 29, FieldLedger.CREAM)
	if actionable: _words(c, pencil, button.position + Vector2(369, 43), "Enter", 22, FieldLedger.CREAM)
	_words(c, body, Vector2(1295, 850), "%d travelled    ·    %d reported" % [visited.size(), leads.size()], 23, PENCIL)


## A coloured proof of the real watershed is printed only once the player has walked it.
func _plate(cell: Vector2i) -> ImageTexture:
	if not _tiles.has(cell):
		var terrain := CountryGeography.new(_tile_seed, cell)
		var resolution := 32
		var image := Image.create_empty(resolution, resolution, false, Image.FORMAT_RGB8)
		for y: int in resolution:
			for x: int in resolution:
				var uv := (Vector2(x, y) + Vector2.ONE * 0.5) / resolution - Vector2.ONE * 0.5
				var at := ExpeditionRoute.SPAWN + uv * CountryGeography.SIDE
				var tint: Color = WASH[terrain.region_at(at)]
				var shore := terrain.border_surface(at)
				if shore in BiomeData.WET:
					tint = Color("#849e96")
				image.set_pixel(x, y, tint)
		_tiles[cell] = ImageTexture.create_from_image(image)
	return _tiles[cell]


func _rose(c: Control, p: Vector2) -> void:
	c.draw_arc(p, 14, 0, TAU, 30, PENCIL, 1.3, true)
	for i: int in 4:
		var axis := Vector2.UP.rotated(i * PI * 0.5)
		var wing := axis.orthogonal() * 4.5
		c.draw_colored_polygon(PackedVector2Array([p + axis * (24 if i == 0 else 17), p + wing, p - wing]), RED if i == 0 else PENCIL)
	c.draw_circle(p, 3.2, FieldLedger.GOLD, true, -1, true)


func _map_label(c: Control, body: Font, at: Vector2, words: String) -> void:
	var w := body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	at.x = clampf(at.x, PLOT.position.x, PLOT.end.x - w - 10)
	at.y = clampf(at.y, PLOT.position.y + 20, PLOT.end.y - 2)
	c.draw_rect(Rect2(at - Vector2(4, 20), Vector2(w + 9, 25)), Color("#e6dfc7ec"))
	_words(c, body, at, words, 21, INK)


func _mark(c: Control, cell: Vector2i, p: Vector2) -> void:
	if _spacing < 25.0 and not (cell == current or visited.has(cell) or leads.has(cell) or cell == pin):
		return
	var r := clampf(_spacing * 0.3, 3.0, 14.0)
	if visited.has(cell) or cell == current or cell == Vector2i.ZERO:
		var square := Rect2(p - Vector2.ONE * r, Vector2.ONE * 2.0 * r)
		c.draw_rect(square, Color("#a8b19a"))
		c.draw_rect(square, PENCIL, false, 1.8)
	else:
		c.draw_line(p - Vector2(r * 0.55, 0), p + Vector2(r * 0.55, 0), PENCIL, 1.8)
		c.draw_line(p - Vector2(0, r * 0.55), p + Vector2(0, r * 0.55), PENCIL, 1.8)
	if cell == Vector2i.ZERO and r >= 6:
		c.draw_polyline(PackedVector2Array([p + Vector2(-r * 0.7, r * 0.47), p + Vector2(0, -r * 0.7), p + Vector2(r * 0.7, r * 0.47)]), INK, 2, true)
	if leads.has(cell):
		c.draw_circle(p, maxf(13, r + 1), FieldLedger.CREAM)
		c.draw_arc(p, maxf(14, r + 3), 0.12, TAU - 0.13, 28, RED, 2, true)
		c.draw_string(ThemeDB.fallback_font, p + Vector2(-5.3, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, RED)
	if cell == current:
		c.draw_circle(p, clampf(r * 0.45, 3.0, 6.0), RED, true, -1, true)
	if pin == cell:
		c.draw_line(p, p + Vector2(4, -26), PENCIL, 2.0, true)
		c.draw_colored_polygon(PackedVector2Array([p+Vector2(4,-26),p+Vector2(22,-23),p+Vector2(4,-14)]),RED)


func _words(c: Control, font: Font, at: Vector2, words: String, pixels: int, tint: Color) -> void:
	c.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)
