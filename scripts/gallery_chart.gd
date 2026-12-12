class_name GalleryChart
extends RefCounted

## A mine survey follows the excavated cells. The surface chart retains its own pin.
const INK := FieldLedger.INK
const RED := FieldLedger.OXBLOOD
const PAPER := FieldLedger.CREAM
const START := Vector2(135, 222)
const PITCH := 29.0
const CLOSE := Rect2(1594, 87, 190, 56)
const ROW := Rect2(1290, 301, 466, 77)
const LABELS := {&"rope": "Return rope", &"ration": "Ration tin", &"relic": "Specimen case",
	&"shaft": "Lower shaft", &"winch": "Winch", &"gift": "Counterweight"}
var mine: SurveyDelve
var selected := 0
var pinned := &""
var _stops: Array[StringName] = []
var _routes := AStarGrid2D.new()
var _feet := Vector2.ZERO
var _cell := Vector2i.ZERO
var _opened := false
var _line: Array[Vector2i] = []


func follow(floor_node: SurveyDelve, position: Vector2) -> void:
	var changed := mine != floor_node
	mine = floor_node
	if changed:
		pinned = &""
		_line.clear()
	if mine == null:
		return
	_feet = mine.to_local(position) / SurveyDelve.CELL
	var cell := Vector2i(_feet.floor())
	var rebuild := changed or _opened != mine.plan.opened
	if rebuild:
		_opened = mine.plan.opened
		_stops.assign([&"rope", &"ration", &"relic", &"shaft"])
		if mine.winch_depth > 1 and mine.marks.has(&"winch"):
			_stops.append(&"winch")
		if _opened:
			_stops.append(&"gift")
		_routes.region = Rect2i(Vector2i.ZERO, SurveyDelve.SIZE)
		_routes.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_routes.update()
		_routes.fill_solid_region(_routes.region, true)
		for tile: Vector2i in mine.floor_cells:
			_routes.set_point_solid(tile, false)
	if cell != _cell or rebuild:
		_cell = cell
		_trace()
	if pinned != &"" and _feet.distance_to(Vector2(mine.marks[pinned]) + Vector2.ONE * 0.5) <= SurveyDelve.REACH / SurveyDelve.CELL:
		pinned = &""
		_line.clear()


func open() -> void:
	selected = _stops.find(pinned) if pinned != &"" else (3 if mine.relic_taken else 2)


func move(step: int) -> void:
	selected = posmod(selected + step, _stops.size())


func choose() -> void:
	pinned = &"" if pinned == _stops[selected] else _stops[selected]
	_trace()


func _trace() -> void:
	_line.clear()
	if pinned != &"" and mine.floor_cells.has(_cell):
		_line = _routes.get_id_path(_cell, mine.marks[pinned])


func guidance() -> Vector2:
	if _line.size() < 2:
		return Vector2.ZERO
	return Vector2(_line[1]) + Vector2.ONE * 0.5 - _feet


func bearing() -> String:
	if _line.size() < 2:
		return ""
	var direction := SurveyCountry.bearing_name(guidance()).capitalize()
	var paces := ceili((_line.size() - 1) * SurveyDelve.CELL / ExpeditionPlayer.STRIDE)
	return "%s · %s · %d paces" % [LABELS[pinned], direction, paces]


func _row(index: int) -> Rect2:
	return Rect2(ROW.position + Vector2.DOWN * index * ROW.size.y, ROW.size)


func _point(cell: Vector2i) -> Vector2:
	return START + (Vector2(cell) + Vector2.ONE * 0.5) * PITCH


func click(at: Vector2) -> void:
	for i: int in _stops.size():
		if _row(i).has_point(at) or _point(mine.marks[_stops[i]]).distance_to(at) <= 23.0:
			selected = i
			choose()
			return


func _note(id: StringName) -> String:
	match id:
		&"rope": return "Surface"
		&"ration": return "Empty" if mine.ration_taken else "Provisions"
		&"relic": return "Logged" if mine.relic_taken else "Guarded"
		&"shaft": return "Floor %d" % (mine.depth + 1)
		&"winch": return "Floor %d" % mine.winch_depth
		_: return "Spent" if mine.choice != &"" else "Choose one"


func paint(page: Control) -> void:
	FieldLedger.book(page)
	page.draw_string(FieldLedger.HEADING, Vector2(128, 156), "Gallery %d" % mine.depth, HORIZONTAL_ALIGNMENT_LEFT, -1, 70, INK)
	FieldLedger.slip(page, CLOSE)
	page.draw_string(FieldLedger.BODY, CLOSE.position + Vector2(31, 38), "M   Close", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, INK)
	var box := Rect2(START, Vector2(SurveyDelve.SIZE) * PITCH)
	FieldLedger.slip(page, box.grow(21))
	page.draw_rect(box, Color("#374039"))
	# Three ink washes follow the excavated edge. Overlapping discs soften the
	# corners of the square excavation grid without implying new passages.
	for band: int in 3:
		var tint: Color = [Color("#202b28"), Color("#967958"), Color("#e2ca9c")][band]
		for tile: Vector2i in mine.floor_cells:
			var roughness := sin(tile.x * 17.0 + tile.y * 11.0) * 1.65
			page.draw_circle(_point(tile), PITCH * 0.79 + roughness + (2 - band) * 4.0, tint, true, -1.0, true)
	var paper := FieldLedger.BOOK.get_size()
	page.draw_texture_rect_region(FieldLedger.BOOK, box, Rect2(paper * 0.1, paper * Vector2(0.33, 0.53)), Color(0.84, 0.79, 0.6, 0.19))
	page.draw_rect(box, INK, false, 3.0)
	for i: int in range(1, mine.plan.track.size()):
		var first := _point(mine.plan.track[i - 1])
		var last := _point(mine.plan.track[i])
		page.draw_dashed_line(first, last, Color("#816449"), 3, 10)
	var goal := _stops[selected]
	if mine.floor_cells.has(_cell):
		var path := _routes.get_id_path(_cell, mine.marks[goal])
		for i: int in range(1, path.size()):
			page.draw_line(_point(path[i - 1]), _point(path[i]), RED, 5, true)
	FieldLedger.slip(page, Rect2(1268, 201, 510, 706))
	page.draw_string(FieldLedger.HEADING, Vector2(1300, 271), "Mine workings", HORIZONTAL_ALIGNMENT_LEFT, -1, 43, INK)
	for i: int in _stops.size():
		var id := _stops[i]
		var point := _point(mine.marks[id])
		var area := _row(i)
		var ink := PAPER if i == selected else INK
		if i == selected:
			page.draw_rect(area, RED)
		var symbol := str(i + 1)
		page.draw_circle(point, 21, PAPER, true, -1.0, true)
		page.draw_circle(point, 18, RED if i == selected else INK, true, -1.0, true)
		page.draw_string(FieldLedger.BODY, point + Vector2(-7, 9), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, PAPER)
		page.draw_string(FieldLedger.BODY, area.position + Vector2(12, 48), symbol + "   " + LABELS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ink)
		page.draw_string(FieldLedger.HAND, area.position + Vector2(269, 48), _note(id), HORIZONTAL_ALIGNMENT_RIGHT, 179, 24, ink)
	var here := START + _feet * PITCH
	for id: StringName in _stops:
		if _point(mine.marks[id]).distance_to(here) < 30:
			page.draw_arc(here, 25, 0, TAU, 40, Color("#008a89"), 5, true)
			here += Vector2(21, 21)
			break
	page.draw_circle(here, 13, Color("#fff9df"), true, -1.0, true)
	page.draw_circle(here, 9, Color("#008a89"), true, -1.0, true)
	var action := "Lift pin" if pinned == goal else "Mark route"
	page.draw_string(FieldLedger.BODY, Vector2(1304, 851), "Enter     " + action, HORIZONTAL_ALIGNMENT_LEFT, -1, 31, RED)
	FieldLedger.slip(page, Rect2(113, 929, 1665, 76))
	page.draw_circle(Vector2(155, 970), 10, Color("#008a89"))
	page.draw_string(FieldLedger.BODY, Vector2(179, 980), "You       ·       Dashed rails lead to the shaft       ·       Tab or arrows to browse       ·       Click a stop to mark it", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, INK)
