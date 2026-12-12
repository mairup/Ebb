extends RefCounted

## Country index. Coordinates represent whole district sheets, with north at the top.
## The index only knows sheets walked, directions at hand, and leads in the notebook.
const FRAME := Rect2(112, 203, 1112, 649)
const PLOT := Rect2(167, 274, 1002, 523)
# The two sheets share four selectable lines above the compass action.
const CHOICES := Rect2(1295, 477, 468, 216)
const ROWS := 4
const SELECTED_INK := Color("#8e3223")
const PAPER := Color("#f5e9c9")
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
var _passes: Dictionary[Vector2i, float] = {}
var _choices: Array[Vector2i] = []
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
	_choices.clear()
	for report: Vector2i in leads:
		if report != current and PLOT.has_point(project(report)) and not _choices.has(report):
			_choices.append(report)
	for direction: Vector2i in DIRECTIONS:
		var cell := current + direction
		if not _choices.has(cell):
			_choices.append(cell)
	_choices.resize(ROWS)


## Read the two actual passes on each border. A distant report can use
## either axis, just as the field compass chooses the nearer useful crossing.
func measure_crossings(atlas: SurveyAtlas, player_at: Vector2) -> void:
	_passes.clear()
	for dir: Vector2i in DIRECTIONS:
		for alternate: int in 2:
			var road := atlas.port_route(dir, alternate)
			if not road.is_empty():
				var distance := player_at.distance_to(road[-1])
				_passes[dir] = minf(distance, _passes.get(dir, INF))


func _next_border(cell: Vector2i) -> Vector2i:
	var step := cell - current
	var best := Vector2i.ZERO
	for direction: Vector2i in DIRECTIONS:
		if Vector2(step).dot(Vector2(direction)) > 0 and _passes.get(direction, INF) < _passes.get(best, INF):
			best = direction
	return best


func project(cell: Vector2i) -> Vector2:
	return PLOT.get_center() + (Vector2(cell) - _center) * _spacing


func toggle_zoom() -> void:
	near = not near
	fit()
	if not PLOT.has_point(project(selected)):
		selected = current


func hit(at: Vector2) -> Variant:
	if CHOICES.has_point(at) and not _choices.is_empty():
		var row := floori((at.y - CHOICES.position.y) * ROWS / CHOICES.size.y)
		return _choices[row]
	if not PLOT.has_point(at):
		return null
	var nearest := Vector2i((_center + (at - PLOT.get_center()) / _spacing).round())
	if _entries.has(nearest) and PLOT.has_point(project(nearest)) and project(nearest).distance_to(at) <= clampf(_spacing * 0.49, 9.0, 56.0):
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
	_words(c, pencil, Vector2(187, 248), "North", 23, INK)
	_words(c, pencil, Vector2(143, 834), "%d sheet%s per grid square" % [stride, "" if stride == 1 else "s"], 21, PENCIL)
	if _spacing >= 22.0:
		for cell: Vector2i in visited:
			var paper := Rect2(project(cell) - Vector2.ONE * (_spacing * 0.47), Vector2.ONE * _spacing * 0.94)
			if PLOT.encloses(paper):
				c.draw_texture_rect(_plate(cell), paper, false)
				c.draw_rect(paper, PENCIL, false, 1)
	if _spacing >= 82.0:
		for dir: Vector2i in DIRECTIONS:
			var a := project(current) + Vector2(dir) * _spacing * 0.46
			var b := project(current + dir)
			if PLOT.has_point(b):
				c.draw_dashed_line(a, b, Color("#554735a6"), 2.4, 7, true, true)
	var target: Vector2i = selected if selected != current else (pin if pin is Vector2i else current)
	if target != current and PLOT.has_point(project(target)):
		c.draw_dashed_line(project(current), project(target), SELECTED_INK, 3.5, 10, true, true)
	for cell: Vector2i in _entries:
		var p := project(cell)
		if PLOT.has_point(p):
			_mark(c, cell, p)
	if _spacing >= 82.0:
		for i: int in DIRECTIONS.size():
			var cell: Vector2i = current + DIRECTIONS[i]
			if not visited.has(cell) and not leads.has(cell):
				var point := project(cell) + Vector2(0, 39)
				if PLOT.has_point(point):
					c.draw_string(body, point - Vector2(45, 0), ["North", "East", "South", "West"][i], HORIZONTAL_ALIGNMENT_CENTER, 90, 22, INK)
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
		if _spacing < 82.0:
			var note := address(selected)
			var width := body.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
			var label_x := 29.0 if focus.x + width + 40 < PLOT.end.x else -width - 29.0
			_map_label(c, body, focus + Vector2(label_x, -10), note)
	_words(c, body, Vector2(120, 898), "●   You       □   Travelled       ?   Report       +   New district", 24, INK)
	_draw_detail(c, heading, body, pencil)


func _draw_detail(c: Control, heading: Font, body: Font, pencil: Font) -> void:
	var offset := (selected - current).abs()
	var count := offset.x + offset.y
	var heading_note := "%d borders away" % count if count > 1 else "Across the border"
	if count == 0:
		heading_note = "You are here"
	if selected == pin:
		heading_note += "   ·   Pinned"
	_words(c, pencil, Vector2(1295, 232), heading_note, 25, RED)
	_words(c, heading, Vector2(1295, 286), address(selected), 41, INK)
	var detail := "Uncharted ground"
	var desc := "Follow pale stones across the water. Dark channels are too deep to wade."
	if leads.has(selected):
		detail = "Witness report" if arm_search else "Commission"
		desc = "Search the kilns for the lost sleeve. Look for pale cloth on a winch." if arm_search else "Open the local survey on this sheet to pick up the trail."
	elif selected == Vector2i.ZERO:
		detail = "Mara’s camp"
		desc = "Compare a radio fix with a refuge report to locate the lost sleeve." if arm_search else "Check the camp locker and choose a border to explore."
	elif visited.has(selected) or selected == current:
		detail = "Travelled ground"
		desc = "Open the district survey here to find your recorded shelters and trails."
	var border := _next_border(selected)
	if border != Vector2i.ZERO:
		var name := SurveyCountry.bearing_name(Vector2(border)).capitalize()
		detail = "%s ford   ·   %d paces" % [name, roundi(_passes[border] / ExpeditionPlayer.STRIDE)]
	_words(c, body, Vector2(1295, 329), detail, 26, FieldLedger.MOSS)
	c.draw_multiline_string(body, Vector2(1295, 370), desc, HORIZONTAL_ALIGNMENT_LEFT, 475, 25, 2, INK)
	FieldLedger.rule(c, Vector2(1295, 423), Vector2(1763, 423))
	var has_reports := _choices.any(func(cell: Vector2i) -> bool: return leads.has(cell))
	_words(c, heading, Vector2(1295, 462), "Reports & crossings" if has_reports else "Border crossings", 29, INK)
	c.draw_string(pencil, Vector2(1570, 462), "To ford", HORIZONTAL_ALIGNMENT_RIGHT, 183, 23, PENCIL)
	var height := CHOICES.size.y / ROWS
	for i: int in _choices.size():
		var cell := _choices[i]
		var origin := CHOICES.position + Vector2(0, i * height)
		var active := cell == selected
		var ink := PAPER if active else INK
		if active:
			c.draw_rect(Rect2(origin, Vector2(CHOICES.size.x, height)), SELECTED_INK)
		else:
			c.draw_line(origin, origin + Vector2.RIGHT * CHOICES.size.x, Color(PENCIL, 0.28), 1.3)
		var dir := _next_border(cell)
		var report := leads.has(cell)
		var title := address(cell) if report else SurveyCountry.bearing_name(Vector2(cell - current)).capitalize()
		var icon := "?" if report else ("□" if visited.has(cell) else "+")
		_words(c, body, origin + Vector2(14, 35), icon, 23, ink)
		_words(c, body, origin + Vector2(45, 35), title, 23, ink)
		var status := "Lead" if report else ("Return" if visited.has(cell) else "Explore")
		_words(c, pencil, origin + Vector2(232, 35), status, 23, PAPER if active else PENCIL)
		if dir != Vector2i.ZERO:
			var distance := "%d paces" % roundi(_passes[dir] / ExpeditionPlayer.STRIDE)
			c.draw_string(body, origin + Vector2(337, 35), distance, HORIZONTAL_ALIGNMENT_RIGHT, 118, 22, ink)
	var button := Rect2(1295, 720, 468, 68)
	var actionable: bool = selected != current or pin == selected
	c.draw_rect(button, FieldLedger.MOSS if actionable else PENCIL)
	var action := "Lift bearing" if pin == selected else ("Set bearing" if actionable else "Choose a crossing")
	_words(c, body, button.position + Vector2(20, 45), action, 29, PAPER)
	if actionable:
		_words(c, pencil, button.position + Vector2(369, 43), "Enter", 23, PAPER)
	var note := "%d travelled    ·    %d reported" % [visited.size(), leads.size()]
	if pin is Vector2i:
		note = "C    Trace the crossing on your map"
	_words(c, pencil, Vector2(1295, 842), note, 25, INK)


## A coloured proof of the real watershed is printed only once the player has walked it.
func _plate(cell: Vector2i) -> ImageTexture:
	if not _tiles.has(cell):
		var terrain := CountryGeography.new(_tile_seed, cell)
		var resolution := 64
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
		c.draw_circle(p, r + 2, PAPER, true, -1, true)
		c.draw_circle(p, r + 2, PENCIL, false, 2, true)
		c.draw_line(p - Vector2(r * 0.55, 0), p + Vector2(r * 0.55, 0), INK, 2.8)
		c.draw_line(p - Vector2(0, r * 0.55), p + Vector2(0, r * 0.55), INK, 2.8)
	if cell == Vector2i.ZERO and r >= 6:
		c.draw_polyline(PackedVector2Array([p + Vector2(-r * 0.7, r * 0.47), p + Vector2(0, -r * 0.7), p + Vector2(r * 0.7, r * 0.47)]), INK, 2, true)
	if leads.has(cell):
		c.draw_circle(p, maxf(13, r + 1), FieldLedger.CREAM)
		c.draw_arc(p, maxf(14, r + 3), 0.12, TAU - 0.13, 28, RED, 2, true)
		c.draw_string(FieldLedger.HAND, p + Vector2(-5.3, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, RED)
	if cell == current:
		c.draw_circle(p, clampf(r * 0.45, 3.0, 6.0), RED, true, -1, true)
	if pin == cell:
		c.draw_line(p, p + Vector2(4, -26), PENCIL, 2.0, true)
		c.draw_colored_polygon(PackedVector2Array([p+Vector2(4,-26),p+Vector2(22,-23),p+Vector2(4,-14)]),RED)


func _words(c: Control, font: Font, at: Vector2, words: String, pixels: int, tint: Color) -> void:
	c.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)
