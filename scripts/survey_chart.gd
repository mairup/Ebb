class_name SurveyChart
extends Control

## Field chart drawn in the same 1920 × 1080 reference space as the dossier.
## Terrain comes from the live atlas; the player's observations control the ink.
signal pin_requested(site_id: int)
signal country_requested(cell: Vector2i)
signal close_requested

const CountryIndex := preload("res://scripts/country_chart.gd")
const COUNTRY_TAB := Rect2(1263, 76, 325, 54)
const FRAME := Rect2(112, 203, 1112, 649)
const DETAILS_X := 1295.0
const PIN_BUTTON := Rect2(1295, 720, 468, 68)
const CLOSE_BUTTON := Rect2(1630, 76, 158, 54)
const ZOOM_BUTTON := Rect2(1002, 220, 205, 45)
const INK := FieldLedger.INK
const QUIET := FieldLedger.PENCIL
const RED_INK := FieldLedger.OXBLOOD
const PAPER := FieldLedger.CREAM
const PALETTE := [Color("#acb397"), Color("#92aba0"), Color("#b7c5c6"), Color("#bbad94"), Color("#ba9784")]
const REGIONS := ["Grasslands", "Swamp", "Ice", "Rocky", "Lava"]
const KIND_NAMES := {&"camp": "Base camp", &"refuge": "Survey refuge", &"relay": "Field relay", &"village": "Occupied village", &"den": "Creature den", &"ruin": "Survey ruin"}
const RISK := ["Quiet", "Light patrol", "Guarded", "High danger"]

var country := CountryIndex.new()
var country_open := false
var atlas: SurveyAtlas
var ground: ChunkGenerator
var discovered: Dictionary = {}
var rumors: Dictionary = {}
var candidates := PackedInt32Array()
var pinned: int = -1
var selected: int = -1
var player_at := Vector2.ZERO
var chalk_mark := Vector2.INF
var chapter: int = 1
var seed_value: int = 0
var _map_center := Vector2.ZERO
var _scale_factor: float = 1.0
var _paper_grain: Texture2D
var _serif: Font
var _body: Font
var _pencil: Font
var _terrain: ImageTexture
var _printed_regions: int = -1
var _overview: bool = false
var _known_count: int = -1
var _labels: Dictionary[int, Rect2] = {}
var _pin_age := 1.0
var _opening := 1.0
var _marked_id := -1


func setup(heading: Font, body: Font, hand: Font, paper_grain: Texture2D) -> void:
	_serif = heading
	_body = body
	_pencil = hand
	_paper_grain = paper_grain
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func set_data(next: SurveyAtlas, visited: Dictionary, reported: Dictionary, shortlist: PackedInt32Array, pin: int, position_world: Vector2) -> void:
	if atlas != next:
		atlas = next
		selected = -1
		_printed_regions = -1
		_terrain = null
		_overview = false
		_known_count = -1
	discovered = visited
	rumors = reported
	candidates = shortlist
	if pin != pinned:
		_marked_id = pin if pin >= 0 else pinned
		_pin_age = 0.0
	pinned = pin
	player_at = position_world
	if atlas != null and _known_count != discovered.size() + rumors.size():
		_known_count = discovered.size() + rumors.size()
		_fit_chart()
	if visible:
		queue_redraw()


func set_country(cell: Vector2i, visited_pages: Dictionary, leads: Array[Vector2i], bearing_cell: Variant, bearing_label: String, passage_at: Vector2, arm: bool) -> void:
	country.set_data(cell, visited_pages, leads, bearing_cell, bearing_label, passage_at, arm)
	if visible and country_open:
		country.refresh()
		queue_redraw()


func toggle_country() -> void:
	if not country.available:
		return
	country_open = not country_open
	_opening = 0.0
	if country_open:
		country.open()
	elif atlas != null:
		_fit_chart()
	queue_redraw()


func open_chart() -> void:
	if country_open:
		country.open()
	_opening = 0.0
	if atlas != null:
		_fit_chart()
		if pinned >= 0 and pinned < atlas.sites.size() and _is_known(atlas.sites[pinned]):
			selected = pinned
		elif selected < 0 or selected >= atlas.sites.size() or not _is_known(atlas.sites[selected]):
			selected = _nearest_site(player_at)
	queue_redraw()


func _process(delta: float) -> void:
	if visible and (_opening < 0.4 or _pin_age < 0.65):
		_opening = minf(0.4, _opening + delta)
		_pin_age = minf(0.65, _pin_age + delta)
		queue_redraw()


func project_to_map(at: Vector2) -> Vector2:
	return FRAME.get_center() + (at - _map_center) * _scale_factor


func _fit_chart() -> void:
	var area := atlas.bounds
	if not _overview:
		area = Rect2(atlas.camp if _is_known(atlas.sites[0]) else player_at, Vector2.ZERO).grow(850)
		for site: SurveySite in atlas.sites:
			if _is_known(site):
				area = area.expand(site.position)
		area = area.grow(640)
	area = area.expand(player_at)
	if country.passage.is_finite():
		area = area.expand(country.passage)
	if _overview:
		for road: PackedVector2Array in atlas.port_paths:
			area = area.expand(road[-1])
	_map_center = area.get_center()
	_scale_factor = minf((FRAME.size.x - 110) / area.size.x, (FRAME.size.y - 64) / area.size.y)
	_printed_regions = -1
	_labels.clear()


func toggle_overview() -> void:
	if country_open:
		country.toggle_zoom()
		queue_redraw()
		return
	if atlas != null:
		_overview = not _overview
		_fit_chart()
		queue_redraw()


func guidance_vector() -> Vector2:
	if atlas != null and pinned >= 0 and pinned < atlas.sites.size() and _is_known(atlas.sites[pinned]):
		return atlas.sites[pinned].position - player_at
	if country.pin is Vector2i and country.passage.is_finite():
		return country.passage - player_at
	return Vector2.ZERO


func pin_bearing() -> String:
	if atlas == null or pinned < 0 or pinned >= atlas.sites.size():
		if country.pin is Vector2i and country.passage.is_finite():
			var offset := country.passage - player_at
			return "%s · %s · %d paces" % [country.label if not country.label.is_empty() else "Crossing", _bearing(offset), roundi(offset.length() / ExpeditionPlayer.STRIDE)]
		return ""
	var site := atlas.sites[pinned]
	if not _is_known(site):
		return ""
	var offset := site.position - player_at
	var caption: String = site.title if discovered.has(site.id) else KIND_NAMES.get(site.kind, "Reported site")
	return "%s   ·   %s   ·   %d paces" % [caption, _bearing(offset), roundi(offset.length() / ExpeditionPlayer.STRIDE)]


func _to_world(at: Vector2) -> Vector2:
	return _map_center + (at - FRAME.get_center()) / _scale_factor


func _is_known(site: SurveySite) -> bool:
	return discovered.has(site.id) or rumors.has(site.id) or (site.kind == &"camp" and country.current == Vector2i.ZERO)


func _nearest_site(at: Vector2) -> int:
	var best := -1
	var distance := INF
	for site: SurveySite in atlas.sites:
		var delta := at.distance_squared_to(site.position)
		if _is_known(site) and delta < distance:
			best = site.id
			distance = delta
	return best


func _hit(at: Vector2) -> int:
	if atlas == null or not FRAME.has_point(at):
		return -1
	var id := _nearest_site(_to_world(at))
	if id >= 0 and at.distance_to(project_to_map(atlas.sites[id].position)) < 30:
		return id
	for mark: int in _labels:
		if _labels[mark].has_point(at):
			return mark
	return -1


func hover_at(at: Vector2) -> void:
	if country_open:
		var cell: Variant = country.hit(at)
		if cell is Vector2i and country.selected != cell:
			country.selected = cell
			queue_redraw()
		return
	var id := _hit(at)
	if id >= 0 and selected != id:
		selected = id
		queue_redraw()


func click_at(at: Vector2) -> void:
	if CLOSE_BUTTON.has_point(at):
		close_requested.emit()
		return
	if ZOOM_BUTTON.has_point(at):
		toggle_overview()
		return
	if COUNTRY_TAB.has_point(at):
		toggle_country()
		return
	if country_open:
		var cell: Variant = country.hit(at)
		if cell is Vector2i:
			country.selected = cell
		if cell is Vector2i or PIN_BUTTON.has_point(at):
			activate_selected()
		return
	var id := _hit(at)
	if id >= 0:
		selected = id
	if id >= 0 or PIN_BUTTON.has_point(at):
		activate_selected()


func activate_selected() -> void:
	if country_open:
		if country.selected != country.current or country.pin == country.selected:
			country_requested.emit(country.selected)
		queue_redraw()
		return
	if atlas != null and selected >= 0 and _is_known(atlas.sites[selected]):
		pin_requested.emit(-1 if pinned == selected else selected)
		queue_redraw()


func move_selection(direction: Vector2, cycle: bool) -> void:
	if country_open:
		country.move(direction, cycle)
		queue_redraw()
		return
	if atlas == null or atlas.sites.is_empty():
		return
	if selected < 0:
		selected = _nearest_site(player_at)
	if selected < 0:
		return
	if cycle:
		for i: int in range(1, atlas.sites.size() + 1):
			var j := posmod(selected + i, atlas.sites.size())
			if _is_known(atlas.sites[j]):
				selected = j
				break
	else:
		var center := atlas.sites[selected].position
		var score := INF
		var next := selected
		for site: SurveySite in atlas.sites:
			var to := site.position - center
			var facing := to.normalized().dot(direction)
			if site.id == selected or not _is_known(site) or facing < 0.3:
				continue
			var weight := to.length() / (facing * facing)
			if weight < score:
				next = site.id
				score = weight
		selected = next
	queue_redraw()


func _draw() -> void:
	if _pencil == null:
		return
	FieldLedger.book(self)
	_text("Country atlas" if country_open else "District survey",Vector2(120,155),_serif,69,INK)
	_text(CountryIndex.address(country.current) if country.available else "Map sheet %d" % chapter,Vector2(671,142),_pencil,31,RED_INK)
	if country.available:
		FieldLedger.slip(self, COUNTRY_TAB)
		_text("C   Local field sheet" if country_open else "C   Country atlas", COUNTRY_TAB.position + Vector2(18,36), _body, 25, INK)
	FieldLedger.slip(self, CLOSE_BUTTON)
	_text("M  Close", CLOSE_BUTTON.position + Vector2(17,35), _body, 24, INK)
	if atlas == null:
		return
	FieldLedger.slip(self,Rect2(92,185,1152,744),Color("#dfd5b6"))
	FieldLedger.slip(self,Rect2(1263,179,548,720))
	FieldLedger.tack(self,Vector2(1787,201))
	if country_open:
		country.paint(self, _serif, _body, _pencil, _paper_grain, atlas.country.root_seed if atlas.country != null else seed_value)
		FieldLedger.slip(self, ZOOM_BUTTON)
		_text("Z   All sheets" if country.near else "Z   Nearby", ZOOM_BUTTON.position + Vector2(15,30), _body, 23, INK)
		FieldLedger.slip(self,Rect2(94,946,1122,57))
		_text("Arrows or Tab   Select a sheet      ·      Click or Enter   Set or lift bearing",Vector2(115,985),_body,23,INK)
		FieldLedger.turn_page(self, _opening)
		return
	_draw_terrain()
	_draw_routes()
	_draw_marks()
	_draw_region_names()
	_draw_crossings()
	FieldLedger.slip(self, ZOOM_BUTTON)
	_text("Z   Nearby" if _overview else "Z   Full sheet", ZOOM_BUTTON.position + Vector2(15,30), _body, 23, INK)
	_draw_map_keys()
	_draw_detail()
	FieldLedger.turn_page(self, _opening)


## Cache the printed region wash. Unvisited districts keep their hatched paper.
func _draw_terrain() -> void:
	var regions := 0 if country.available else 1
	for site: SurveySite in atlas.sites:
		if discovered.has(site.id):
			regions |= 1 << site.region
	if _terrain == null or regions != _printed_regions:
		_printed_regions = regions
		var raster := Vector2i(264, 154)
		var layer := Image.create_empty(raster.x, raster.y, false, Image.FORMAT_RGB8)
		var previous_row := PackedInt32Array()
		previous_row.resize(raster.x)
		var contours := PackedInt32Array()
		contours.resize(raster.x)
		for y: int in raster.y:
			var left := -1
			var last_contour := -1
			for x: int in raster.x:
				var uv := (Vector2(x, y) + Vector2.ONE * 0.5) / Vector2(raster)
				var world_at := _to_world(FRAME.position + FRAME.size * uv)
				if atlas.country != null and not atlas.bounds.has_point(world_at):
					layer.set_pixel(x, y, Color("#dcd5bb") if posmod(x + 2 * y, 16) != 0 else Color("#d1c9ad"))
					left = -1
					previous_row[x] = -1
					continue
				var district := atlas.region_at(world_at)
				var known := (regions & (1 << district)) != 0
				var color: Color = PAPER.lerp(PALETTE[district], 0.71 if known else 0.22)
				if ground != null:
					var tile := Vector2i((world_at / ExpeditionRoute.TILE_SIZE).floor())
					var contour := floori(ground.sample_effective_elevation(tile) * 12.0)
					if (x > 0 and last_contour != contour) or (y > 0 and contours[x] != contour):
						color = color.darkened(0.15 if known else 0.045)
					last_contour = contour
					contours[x] = contour
					if known:
						var surface := ground.sample_biome(tile)
						if surface in BiomeData.WET:
							color = Color("#849e96") if surface == BiomeData.Biome.WATER else Color("#abb9a7")
						elif surface == BiomeData.Biome.MOLTEN:
							color = Color("#a27d67")
				if not known and posmod(x + 2 * y, 13) == 0:
					color = color.darkened(0.09)
				if (left >= 0 and left != district) or (y > 0 and previous_row[x] != district):
					color = color.darkened(0.18)
				layer.set_pixel(x, y, color)
				left = district
				previous_row[x] = district
		_terrain = ImageTexture.create_from_image(layer)
	draw_texture_rect(_terrain, FRAME, false)
	draw_texture_rect(_paper_grain, FRAME, true)
	for fold: float in [0.34,0.68]:
		var x := FRAME.position.x + FRAME.size.x * fold
		draw_line(Vector2(x,FRAME.position.y),Vector2(x-3,FRAME.end.y),Color("#76694d40"),1.4,true)
		draw_line(Vector2(x+2,FRAME.position.y),Vector2(x-1,FRAME.end.y),Color("#fff6d74d"),1.8,true)
	draw_rect(FRAME, QUIET, false, 2)
	var compass := FRAME.position + Vector2(38, 57)
	_text("N", compass + Vector2(-7, -20), _body, 21, INK)
	for i: int in 4:
		var ray := Vector2.UP.rotated(i * PI/2)
		var tip := compass + ray * (21.0 if i == 0 else 15.0)
		var wing := ray.orthogonal() * 4.5
		draw_colored_polygon(PackedVector2Array([tip,compass+wing,compass-wing]),RED_INK if i == 0 else QUIET)
	draw_circle(compass,3.8,FieldLedger.GOLD,true,-1,true)
	var scale_start := Vector2(FRAME.position.x + 23, FRAME.end.y - 23)
	var scale_end := scale_start + Vector2(10.0 * ExpeditionPlayer.STRIDE * _scale_factor, 0)
	draw_line(scale_start, scale_end, INK, 3)
	for point: Vector2 in [scale_start, scale_end]:
		draw_line(point + Vector2(0, -4), point + Vector2(0, 4), INK, 2)
	_text("10 paces", scale_end + Vector2(7, 5), _pencil, 17, QUIET)


func _draw_region_names() -> void:
	# Place each district name beyond its first bearing, clear of the camp symbols.
	var labelled: Array[Rect2] = []
	for region: int in range(0 if atlas.country != null else 1, REGIONS.size()):
		var vector := Vector2.ZERO
		var known := false
		var anchors := PackedVector2Array()
		for site: SurveySite in atlas.sites:
			if site.region == region:
				vector += site.position - atlas.camp
				known = known or _is_known(site)
				if _is_known(site): anchors.append(project_to_map(site.position))
		if not known or vector.is_zero_approx():
			continue
		var offset := vector.normalized() * Vector2(FRAME.size.x * 0.33, FRAME.size.y * 0.42)
		var words: String = REGIONS[region]
		var width := _pencil.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		var anchor := FRAME.get_center() + offset - Vector2(width * 0.5, 0)
		var positions := PackedVector2Array()
		for adjustment: Vector2 in [Vector2.ZERO, Vector2(0,-37), Vector2(0,37), Vector2(-60,0), Vector2(60,0)]:
			positions.append(anchor + adjustment)
		for point: Vector2 in anchors:
			positions.append(point + Vector2(-width * 0.5,-48))
			positions.append(point + Vector2(-width * 0.5, 65))
		for at: Vector2 in positions:
			if atlas.country != null and atlas.region_at(_to_world(at + Vector2(width * 0.5,-10))) != region:
				continue
			var box := Rect2(at - Vector2(5, 21), Vector2(width + 10, 25))
			if not FRAME.grow(-6).encloses(box) or box.intersects(ZOOM_BUTTON) or _label_overlaps_site(box):
				continue
			var collision := false
			for occupied: Rect2 in labelled:
				if occupied.intersects(box): collision = true
			if collision: continue
			labelled.append(box)
			draw_rect(box, Color("#dcd6bdc2"))
			_text(words, at, _pencil, 21, QUIET)
			break


func _label_overlaps_site(box: Rect2) -> bool:
	for mark: int in _labels:
		if _labels[mark].grow(3).intersects(box):
			return true
	for site: SurveySite in atlas.sites:
		if _is_known(site) and box.grow(21).has_point(project_to_map(site.position)):
			return true
	return false


func _draw_routes() -> void:
	for route: PackedVector2Array in atlas.links:
		if route.size() < 2:
			continue
		var start := _nearest_endpoint(route[0])
		var end := _nearest_endpoint(route[-1])
		if start == null or end == null or not _is_known(start) or not _is_known(end):
			continue
		var confirmed := discovered.has(start.id) and discovered.has(end.id)
		for i: int in range(1, route.size()):
			var a := project_to_map(route[i-1])
			var b := project_to_map(route[i])
			if confirmed:
				draw_line(a, b, QUIET, 4, true)
			else:
				draw_dashed_line(a, b, Color("#6a6d59"), 2, 6, true, true)


func _draw_crossings() -> void:
	if not country.available:
		return
	for road: PackedVector2Array in atlas.port_paths:
		var active := country.pin is Vector2i and country.passage.is_equal_approx(road[-1])
		if not active and not _overview:
			continue
		var point := project_to_map(road[-1])
		for step: int in range(1, road.size()):
			var a := project_to_map(road[step - 1])
			var b := project_to_map(road[step])
			if FRAME.has_point(a) and FRAME.has_point(b):
				draw_dashed_line(a, b, RED_INK if active else Color("#67665290"), 2, 5, true, true)
		if FRAME.has_point(point):
			draw_circle(point, 8, PAPER)
			draw_line(point + Vector2(-5, -4), point + Vector2(5, -4), QUIET, 2.4)
			draw_line(point + Vector2(-5, 3), point + Vector2(5, 3), QUIET, 2.4)
	if country.pin is Vector2i and country.passage.is_finite():
		var p := project_to_map(country.passage)
		if FRAME.has_point(p):
			draw_arc(p, 14, 0.12, TAU-0.1, 25, RED_INK, 2, true)
			draw_line(p, p + Vector2(5,-25), INK, 2, true)
			draw_colored_polygon(PackedVector2Array([p+Vector2(5,-25),p+Vector2(26,-22),p+Vector2(6,-13)]),RED_INK)


func _nearest_endpoint(at: Vector2) -> SurveySite:
	var best: SurveySite
	var distance := INF
	for site: SurveySite in atlas.sites:
		var delta := site.position.distance_squared_to(at)
		if delta < distance:
			distance = delta
			best = site
	return best


func _draw_marks() -> void:
	_labels.clear()
	for site: SurveySite in atlas.sites:
		if not _is_known(site):
			continue
		var at := project_to_map(site.position)
		var confirmed := discovered.has(site.id) or (site.kind == &"camp" and country.current == Vector2i.ZERO)
		var tint := INK if confirmed else QUIET
		if candidates.has(site.id):
			draw_arc(at, 21, 0.12, TAU - 0.09, 35, RED_INK, 2, true)
		if pinned == site.id:
			var drop := clampf(_pin_age/0.22,0,1)
			var head := at + Vector2(8,-28-35.0*pow(1.0-drop,2.0))
			draw_line(head, at + Vector2(1,-8), FieldLedger.PENCIL, 2.4,true)
			draw_colored_polygon(PackedVector2Array([head,head+Vector2(23,3),head+Vector2(16,12),head+Vector2(0,9)]), RED_INK)
			FieldLedger.tack(self,head,4.0)
		if _marked_id == site.id and _pin_age < 0.6:
			var pulse := clampf(_pin_age / 0.60,0,1)
			draw_arc(at,18+24*pulse,-0.5,-0.48+TAU*pulse,32,Color(RED_INK,0.78*(1-pulse)),2.4,true)
		if selected == site.id:
			draw_arc(at+Vector2(-1,1),24,-1.32,1.10,19,RED_INK,2.8,true)
			draw_arc(at+Vector2(1,1),24,1.83,4.19,19,RED_INK,2.1,true)
		draw_circle(at, 13, PAPER)
		draw_circle(at, 13, tint, false, 2, true)
		if confirmed:
			_site_symbol(site.kind, at, tint)
		else:
			_text("?", at+Vector2(-5.5,6.5),_body,20,tint)
	var to_label := PackedInt32Array()
	var known_sites := 0
	for mark: int in [selected, pinned]:
		if mark >= 0 and not to_label.has(mark):
			to_label.append(mark)
	for site: SurveySite in atlas.sites:
		if _is_known(site):
			known_sites += 1
		if discovered.has(site.id) and not to_label.has(site.id):
			to_label.append(site.id)
	if known_sites <= 8:
		for site: SurveySite in atlas.sites:
			if _is_known(site) and not to_label.has(site.id):
				to_label.append(site.id)
	for id: int in to_label:
		if id < atlas.sites.size() and _is_known(atlas.sites[id]):
			_draw_place_label(atlas.sites[id])
	if chalk_mark.is_finite():
		var chalk := project_to_map(chalk_mark)
		if FRAME.grow(-8).has_point(chalk):
			draw_line(chalk - Vector2(6,6), chalk + Vector2(6,6), INK, 3)
			draw_line(chalk + Vector2(6,-6), chalk + Vector2(-6,6), INK, 3)
	var where := project_to_map(player_at)
	# Clamp the position to the edge of the printed sheet when exploring beyond it.
	where = where.clamp(FRAME.position + Vector2.ONE * 12, FRAME.end - Vector2.ONE * 12)
	draw_circle(where, 8, PAPER)
	draw_circle(where, 5, RED_INK)
	draw_arc(where, 11, 0.2, TAU-0.2, 24, RED_INK, 2, true)


func _draw_place_label(site: SurveySite) -> void:
	var name_text: String = site.title if discovered.has(site.id) else KIND_NAMES.get(site.kind, "Reported site")
	var width := _body.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	var mark := project_to_map(site.position)
	var left := Vector2(-width - 32, -13)
	var right := Vector2(23, -13)
	var side := 1 if mark.x >= FRAME.get_center().x - 55 else -1
	for offset: Vector2 in [right if side == 1 else left, left if side == 1 else right, Vector2(-width/2,-51), Vector2(-width/2,24)]:
		var box := Rect2(mark + offset, Vector2(width + 8, 25))
		if FRAME.grow(-4).encloses(box) and not box.intersects(ZOOM_BUTTON) and not _label_overlaps_site(box):
			_labels[site.id] = box
			draw_rect(box, Color("#e1dcc5ed"))
			_text(name_text, box.position + Vector2(4,20), _body, 21, INK)
			return


func _site_symbol(kind: StringName, p: Vector2, tint: Color) -> void:
	match kind:
		&"camp", &"den":
			draw_polyline(PackedVector2Array([p+Vector2(-8,5),p+Vector2(0,-7),p+Vector2(8,5),p+Vector2(-8,5)]),tint,1.7,true)
			if kind == &"den": draw_circle(p+Vector2(0,3),3.0,tint)
		&"village", &"ruin":
			draw_rect(Rect2(p+Vector2(-5,-1),Vector2(10,8)),tint,false,1.7)
			draw_polyline(PackedVector2Array([p+Vector2(-8,0),p+Vector2(0,-7),p+Vector2(8,0)]),tint,1.8,true)
			if kind == &"ruin": draw_line(p+Vector2(3,-2),p+Vector2(5,-9),tint,2)
		&"relay":
			draw_line(p+Vector2(0,-8),p+Vector2(0,7),tint,2)
			draw_line(p+Vector2(-5,-3),p+Vector2(5,-3),tint,1.8)
			draw_line(p+Vector2(0,-4),p+Vector2(-5,7),tint,1.8)
		_:
			draw_line(p+Vector2(-6,0),p+Vector2(6,0),tint,2.5)
			draw_line(p+Vector2(0,-6),p+Vector2(0,6),tint,2.5)


func _draw_map_keys() -> void:
	var x := FRAME.position.x
	var y := 902.0
	draw_circle(Vector2(x+7,y-7),6,RED_INK)
	_text("You",Vector2(x+24,y),_body,25,INK)
	_text("?   Report",Vector2(x+123,y),_body,25,INK)
	draw_arc(Vector2(x+322,y-7),11,0,TAU,30,RED_INK,2,true)
	_text("Search area",Vector2(x+345,y),_body,25,INK)
	draw_line(Vector2(x+548,y-8),Vector2(x+588,y-8),QUIET,3)
	_text("Surveyed trail",Vector2(x+603,y),_body,25,INK)
	if country.available:
		_text("=   Border ford",Vector2(x+847,y),_body,24,INK)
	FieldLedger.slip(self,Rect2(94,946,1122,57))
	_text("Arrows or Tab   Select a site      ·      Click or Enter   Pin or remove",Vector2(115,985),_body,23,INK)
	FieldLedger.slip(self,Rect2(1263,923,382,62))
	_text("World seed  %d" % seed_value,Vector2(1283,966),_pencil,23,QUIET)


func _draw_detail() -> void:
	_text("Search record",Vector2(DETAILS_X,244),_pencil,28,RED_INK)
	var clue_copy := "%d possible sites" % candidates.size() if candidates.size() != 1 else "One possible site"
	if candidates.is_empty():
		clue_copy = "Field observations"
	_text(clue_copy,Vector2(DETAILS_X,302),_serif,39,INK)
	FieldLedger.rule(self,Vector2(DETAILS_X,330),Vector2(1774,330))
	if selected < 0:
		return
	var site := atlas.sites[selected]
	var confirmed := discovered.has(site.id) or (site.kind == &"camp" and country.current == Vector2i.ZERO)
	_text("%s   ·   %s" % [REGIONS[site.region],"Surveyed" if confirmed else "Reported"],Vector2(DETAILS_X,383),_pencil,25,QUIET)
	var title: String = site.title if confirmed else KIND_NAMES.get(site.kind,"Field report")
	draw_multiline_string(_serif,Vector2(DETAILS_X,449),title,HORIZONTAL_ALIGNMENT_LEFT,483,42,2,INK)
	var paces := roundi(player_at.distance_to(site.position)/ExpeditionPlayer.STRIDE)
	var bearing := "You are here" if paces == 0 else "%s · about %d paces" % [_bearing(site.position-player_at),paces]
	_text(bearing,Vector2(DETAILS_X,550),_body,28,RED_INK)
	draw_multiline_string(_body,Vector2(DETAILS_X,607),_site_detail(site),HORIZONTAL_ALIGNMENT_LEFT,470,27,3,INK)
	draw_rect(Rect2(PIN_BUTTON.position+Vector2(2,3),PIN_BUTTON.size),Color("#61462d80"))
	draw_rect(PIN_BUTTON,FieldLedger.MOSS)
	_text("Remove pin" if pinned == selected else "Mark this site",PIN_BUTTON.position+Vector2(21,44),_body,29,FieldLedger.CREAM)
	_text("Enter",PIN_BUTTON.position+Vector2(369,43),_pencil,22,FieldLedger.CREAM)
	var surveyed := "%d site%s surveyed" % [discovered.size(),"s" if discovered.size() != 1 else ""]
	var risk: String = RISK[clampi(site.risk,0,3)] if confirmed else "Risk unknown"
	_text("%s   ·   %s" % [risk,surveyed],Vector2(DETAILS_X,850),_body,23,QUIET)


func _site_detail(site: SurveySite) -> String:
	match site.kind:
		&"camp": return "Mara keeps the base camp. Open the country atlas to choose a border." if country.current == Vector2i.ZERO else "A field station. Restock here and choose which border to cross next."
		&"ruin":
			return "Evidence points here. Inspect the ruin to test the lead." if candidates.has(site.id) else "Inspect the ruin for supplies and traces of the last crew."
		&"relay": return "Listen to the transmitter for evidence that narrows the search."
		&"den": return "Look for signs of wildlife before approaching the cave."
		&"village": return "Look for supplies and watch the occupied approaches."
		_: return "A sheltered place to check for provisions before going farther."


func _bearing(offset: Vector2) -> String:
	var bearings := ["East", "Southeast", "South", "Southwest", "West", "Northwest", "North", "Northeast"]
	return bearings[posmod(roundi(offset.angle() / (PI * 0.25)), 8)]


func _text(words: String, at: Vector2, font: Font, pixels: int, color: Color) -> void:
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)
