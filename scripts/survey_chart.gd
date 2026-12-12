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
const CHOICES := CountryIndex.CHOICES
const ROWS := CountryIndex.ROWS
const SELECTED_INK := CountryIndex.SELECTED_INK
const TRAIL_INK := Color("#465442")
const WASH := CountryIndex.PAPER
const PIN_BUTTON := Rect2(1295, 720, 468, 68)
const CLOSE_BUTTON := Rect2(1630, 76, 158, 54)
const ZOOM_BUTTON := Rect2(1030, 76, 205, 54)
const INK := FieldLedger.INK
const QUIET := FieldLedger.PENCIL
const RED_INK := FieldLedger.OXBLOOD
const PAPER := FieldLedger.CREAM
const PALETTE := [Color("#a3b184"), Color("#78a395"), Color("#adced3"), Color("#b7a99a"), Color("#cd9373")]
const REGIONS := ["Grasslands", "Swamp", "Ice", "Rocky", "Lava"]
const KIND_NAMES := {&"camp": "Base camp", &"refuge": "Survey refuge", &"relay": "Field relay", &"village": "Occupied village", &"den": "Creature den", &"ruin": "Survey ruin"}
const RISK := ["Shelter", "Light patrol", "Guarded", "High danger"]
const SHORT_KIND := {&"camp": "Camp", &"refuge": "Refuge", &"relay": "Relay", &"village": "Village", &"den": "Den", &"ruin": "Ruin"}
const BEARINGS := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]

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
## Previously encountered roadside stops on this sheet, each with position, title and spent.
var waypoints: Array[Dictionary] = []
## Short action notes from the field book, indexed by local site ID.
var errands: Dictionary = {}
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
var _order: Array[int] = []
var _rows: Array[int] = []
var _trails: Dictionary[Vector2i, PackedVector2Array] = {}
var _network := AStar2D.new()
var _trail_start: int = -1
var _passage_id: int = -1
var _route_on_paper := PackedVector2Array()
var _waypoint_hover: int = -1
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
	_waypoint_hover = -1
	if country_open:
		country.open()
	elif atlas != null:
		_focus_local(true)
	queue_redraw()


func open_chart() -> void:
	_waypoint_hover = -1
	if country_open:
		country.open()
	_opening = 0.0
	if atlas != null:
		_focus_local(false)
	queue_redraw()


# Match the compass when a local detour and a country bearing coexist.
func _focus_local(keep_selection: bool) -> void:
	_fit_chart()
	if _order.has(pinned):
		selected = pinned
	elif country.pin is Vector2i and country.passage.is_finite():
		selected = -1
	elif not keep_selection or not _order.has(selected):
		selected = _order.front() if not _order.is_empty() else -1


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
	var scale_next := minf((FRAME.size.x - 110) / area.size.x, (FRAME.size.y - 64) / area.size.y)
	if _map_center != area.get_center() or _scale_factor != scale_next:
		_printed_regions = -1
	_map_center = area.get_center()
	_scale_factor = scale_next
	_labels.clear()
	_waypoint_hover = -1
	_order.clear()
	for site: SurveySite in atlas.sites:
		if _is_known(site):
			_order.append(site.id)
	_order.sort_custom(_report_first)
	_rows = _order.filter(func(id: int) -> bool: return not _surveyed(atlas.sites[id]))
	if _rows.is_empty():
		_rows = _order.duplicate()
	_rows.resize(mini(ROWS, _rows.size()))
	_index_trails()
	country.measure_crossings(atlas, player_at)


func _report_first(a: int, b: int) -> bool:
	var first := atlas.sites[a]
	var second := atlas.sites[b]
	if _surveyed(first) != _surveyed(second):
		return not _surveyed(first)
	return player_at.distance_squared_to(first.position) < player_at.distance_squared_to(second.position)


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
	var caption := _caption(site)
	return "%s   ·   %s   ·   %d paces" % [caption, _bearing(offset), roundi(offset.length() / ExpeditionPlayer.STRIDE)]


func _to_world(at: Vector2) -> Vector2:
	return _map_center + (at - FRAME.get_center()) / _scale_factor


func _is_known(site: SurveySite) -> bool:
	return _surveyed(site) or rumors.has(site.id)


func _surveyed(site: SurveySite) -> bool:
	return discovered.has(site.id) or (site.kind == &"camp" and country.current == Vector2i.ZERO)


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
	if atlas == null or ZOOM_BUTTON.has_point(at):
		return -1
	if CHOICES.has_point(at):
		var row := floori((at.y - CHOICES.position.y) * ROWS / CHOICES.size.y)
		return _rows[row] if row < _rows.size() else -1
	if not FRAME.has_point(at):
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
	var stop := _waypoint_at(at)
	if _waypoint_hover != stop:
		_waypoint_hover = stop
		queue_redraw()
	if stop >= 0:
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
	if country.passage.is_finite() and project_to_map(country.passage).distance_to(at) < 21:
		selected = -1
		queue_redraw()
		return
	if _waypoint_at(at) >= 0:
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
	if selected < 0 and country.pin is Vector2i:
		country_requested.emit(country.pin)
		_focus_local(false)
		queue_redraw()
	elif _order.has(selected):
		pin_requested.emit(-1 if pinned == selected else selected)
		queue_redraw()


func move_selection(direction: Vector2, cycle: bool) -> void:
	if country_open:
		country.move(direction, cycle)
		queue_redraw()
		return
	if _order.is_empty():
		return
	_waypoint_hover = -1
	if cycle or not _order.has(selected):
		selected = _order[(_order.find(selected) + 1) % _order.size()]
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
		_text("Z   All sheets" if country.near else "Z   Nearby", ZOOM_BUTTON.position + Vector2(15,35), _body, 23, INK)
		FieldLedger.slip(self,Rect2(94,946,1122,57))
		_text("Arrows or Tab   Select a sheet      ·      Click or Enter   Set or lift bearing",Vector2(115,985),_body,23,INK)
		FieldLedger.turn_page(self, _opening)
		return
	_draw_terrain()
	var preview := _preview_trail()
	_draw_crossings()
	_draw_routes(preview)
	_draw_waypoints()
	_draw_marks()
	_draw_region_names()
	_draw_waypoint_note()
	FieldLedger.slip(self, ZOOM_BUTTON)
	_text("Z   Nearby" if _overview else "Z   Full sheet", ZOOM_BUTTON.position + Vector2(15,35), _body, 23, INK)
	_draw_map_keys()
	_draw_detail(preview)
	FieldLedger.turn_page(self, _opening)


## Cache the printed region wash. Unvisited districts keep their hatched paper.
func _draw_terrain() -> void:
	var regions := 0 if country.available else 1
	for site: SurveySite in atlas.sites:
		if discovered.has(site.id):
			regions |= 1 << site.region
	if _terrain == null or regions != _printed_regions:
		_printed_regions = regions
		var raster := Vector2i(384, 224)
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
				var color: Color = PAPER.lerp(PALETTE[district], 0.76 if known else 0.47)
				if ground != null:
					var tile := Vector2i((world_at / ExpeditionRoute.TILE_SIZE).floor())
					var contour := floori(ground.sample_effective_elevation(tile) * 12.0)
					if (x > 0 and last_contour != contour) or (y > 0 and contours[x] != contour):
						color = color.darkened(0.085 if known else 0.04)
					last_contour = contour
					contours[x] = contour
					if known:
						var surface := ground.sample_biome(tile)
						if surface in BiomeData.WET:
							color = Color("#709399") if surface == BiomeData.Biome.WATER else Color("#9cb8ad")
						elif surface == BiomeData.Biome.MOLTEN:
							color = Color("#a27d67")
				if not known and posmod(x + 2 * y, 13) == 0:
					color = color.darkened(0.065)
				if (left >= 0 and left != district) or (y > 0 and previous_row[x] != district):
					color = color.darkened(0.12)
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
	_text("10 paces", scale_end + Vector2(8, 6), _pencil, 20, INK)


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
		if not known or vector.is_zero_approx() or _order.size() > 8:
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
			draw_string_outline(_pencil, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 4, Color(WASH, 0.75))
			_text(words, at, _pencil, 21, QUIET)
			break


func _label_overlaps_site(box: Rect2) -> bool:
	if box.grow(15).has_point(project_to_map(player_at)) or box.intersects(Rect2(119, 213, 59, 74)):
		return true
	if country.passage.is_finite() and box.grow(28).has_point(project_to_map(country.passage)):
		return true
	for stop: Dictionary in waypoints:
		if box.grow(10).has_point(project_to_map(stop.position)):
			return true
	for i: int in range(1, _route_on_paper.size()):
		var segment := Rect2(_route_on_paper[i - 1], Vector2.ZERO).expand(_route_on_paper[i])
		if box.intersects(segment.grow(6)):
			return true
	for mark: int in _labels:
		if _labels[mark].grow(3).intersects(box):
			return true
	for site: SurveySite in atlas.sites:
		if _is_known(site) and box.grow(21).has_point(project_to_map(site.position)):
			return true
	return false


# Split the closest mapped segment at the player's projection. Joining from here
# lets a mid-trail preview continue forward without doubling back to the last post.
func _index_trails() -> void:
	_network.clear()
	_trails.clear()
	_trail_start = -1
	for id: int in _order:
		_network.add_point(id, atlas.sites[id].position)
	for id: int in _order:
		for other: int in atlas.sites[id].neighbors:
			if id < other and _network.has_point(other):
				_trails[Vector2i(id, other)] = atlas.route_between(id, other)
	_passage_id = -1
	var next := atlas.sites.size()
	# Port roads also serve as the first trail on a new sheet. Only attach
	# them to the network once the inland post is in the player's notes.
	for road: PackedVector2Array in atlas.port_paths:
		var origin := _nearest_site(road[0])
		if origin < 0 or atlas.sites[origin].position != road[0]:
			continue
		var active := road[-1].is_equal_approx(country.passage)
		if active:
			_passage_id = next
		_network.add_point(next, road[-1])
		_trails[Vector2i(origin, next)] = road
		next += 1
	var distance := INF
	var closest := Vector2.ZERO
	var segment := Vector2i.ZERO
	for edge: Vector2i in _trails:
		var path := _trails[edge]
		var previous := edge.x
		for i: int in range(1, path.size()):
			var vertex := edge.y
			if i < path.size() - 1:
				vertex = next
				_network.add_point(vertex, path[i])
				next += 1
			_network.connect_points(previous, vertex)
			var join := Geometry2D.get_closest_point_to_segment(player_at, path[i - 1], path[i])
			if player_at.distance_squared_to(join) < distance:
				distance = player_at.distance_squared_to(join)
				closest = join
				segment = Vector2i(previous, vertex)
			previous = vertex
	# Independent witness marks can sit beyond the connected network.
	if _order.is_empty():
		return
	var nearest := _nearest_site(player_at)
	if player_at.distance_squared_to(atlas.sites[nearest].position) <= distance:
		_trail_start = nearest
	else:
		_trail_start = next
		_network.add_point(next, closest)
		_network.connect_points(next, segment.x)
		_network.connect_points(next, segment.y)


func _preview_trail() -> PackedVector2Array:
	var destination := selected if selected >= 0 else _passage_id
	if destination < 0 or _trail_start < 0 or not _network.has_point(destination):
		return PackedVector2Array()
	return _network.get_point_path(_trail_start, destination)


func _draw_routes(preview: PackedVector2Array) -> void:
	_route_on_paper.clear()
	for edge: Vector2i in _trails:
		if edge.y >= atlas.sites.size():
			continue
		var path := _trails[edge]
		var solid := discovered.has(edge.x) and discovered.has(edge.y)
		for i: int in range(1, path.size()):
			var a := project_to_map(path[i - 1])
			var b := project_to_map(path[i])
			if solid:
				draw_line(a, b, TRAIL_INK, 3.6, true)
			else:
				draw_dashed_line(a, b, Color(TRAIL_INK, 0.85), 2.6, 8, true, true)
	if preview.size() < 2:
		return
	var line := PackedVector2Array()
	for point: Vector2 in preview:
		var at := project_to_map(point)
		if FRAME.has_point(at) and (line.is_empty() or not line[-1].is_equal_approx(at)):
			line.append(at)
	if line.size() < 2:
		return
	_route_on_paper = line
	draw_polyline(line, WASH, 9.0, true)
	draw_polyline(line, SELECTED_INK, 4.5, true)
	var remaining := 65.0
	for i: int in range(1, line.size()):
		var length := line[i - 1].distance_to(line[i])
		var heading := line[i - 1].direction_to(line[i])
		while remaining < length:
			var tip := line[i - 1] + remaining * heading
			var base := tip - heading * 11.0
			var wing := heading.orthogonal() * 7.0
			draw_colored_polygon(PackedVector2Array([base + wing, tip, base - wing]), SELECTED_INK)
			remaining += 96.0
		remaining -= length


func _draw_crossings() -> void:
	if not country.available:
		return
	for road: PackedVector2Array in atlas.port_paths:
		var active := country.pin is Vector2i and country.passage.is_equal_approx(road[-1])
		if not active and not _overview:
			continue
		var point := project_to_map(road[-1])
		var origin := _nearest_site(road[0])
		var known := origin >= 0 and atlas.sites[origin].position == road[0]
		for step: int in range(1 if known else road.size() - 2, road.size()):
			var a := project_to_map(road[step - 1])
			var b := project_to_map(road[step])
			if FRAME.has_point(a) and FRAME.has_point(b):
				draw_dashed_line(a, b, RED_INK if active else Color("#494e4480"), 3.5 if active else 2.4, 8, true, true)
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


func _waypoint_at(at: Vector2) -> int:
	if not FRAME.has_point(at) or ZOOM_BUTTON.has_point(at) or waypoints.is_empty():
		return -1
	var nearest := -1
	var distance := 14.0
	for i: int in waypoints.size():
		var point := project_to_map(waypoints[i].position)
		var offset := point.distance_to(at)
		if offset < distance and FRAME.grow(-8).has_point(point):
			nearest = i
			distance = offset
	# An overlapping note must never steal a site's pin.
	var id := _hit(at)
	if id >= 0 and project_to_map(atlas.sites[id].position).distance_to(at) <= distance:
		return -1
	return nearest


func _draw_waypoints() -> void:
	for i: int in waypoints.size():
		var point := project_to_map(waypoints[i].position)
		if not FRAME.grow(-8).has_point(point) or ZOOM_BUTTON.has_point(point):
			continue
		var tint := QUIET if waypoints[i].spent else Color("#285452")
		var diamond := PackedVector2Array([point + Vector2.UP * 8, point + Vector2.RIGHT * 7,
			point + Vector2.DOWN * 8, point + Vector2.LEFT * 7])
		draw_circle(point, 8, WASH, true, -1, true)
		draw_colored_polygon(diamond, tint)
		if waypoints[i].spent:
			draw_circle(point, 3.5, WASH, true, -1, true)


func _draw_waypoint_note() -> void:
	if _waypoint_hover < 0 or _waypoint_hover >= waypoints.size():
		return
	var stop := waypoints[_waypoint_hover]
	var at := project_to_map(stop.position)
	var note := "%s  ·  %s" % [stop.title, "Spent" if stop.spent else "Roadside"]
	var width := minf(485.0, _body.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x)
	var x := clampf(at.x - width * 0.5, FRAME.position.x + 18, FRAME.end.x - width - 18)
	var y := at.y - 56 if at.y > ZOOM_BUTTON.end.y + 60 else at.y + 19
	var box := Rect2(x - 10, y, width + 20, 38)
	draw_rect(box, FieldLedger.MOSS)
	draw_string(_body, Vector2(x, y + 27), note, HORIZONTAL_ALIGNMENT_LEFT, width, 23, WASH)


func _draw_marks() -> void:
	_labels.clear()
	for site: SurveySite in atlas.sites:
		if not _is_known(site):
			continue
		var at := project_to_map(site.position)
		var confirmed := _surveyed(site)
		var tint := INK if confirmed else _risk_ink(site)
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
			draw_arc(at, 24, -1.32, 1.10, 19, RED_INK, 3.2, true)
			draw_arc(at, 24, 1.83, 4.19, 19, RED_INK, 3.2, true)
		draw_circle(at, 16, WASH, true, -1, true)
		draw_circle(at, 15, tint, false, 2.5, true)
		if confirmed:
			_site_symbol(site.kind, at, tint)
		else:
			_text("?", at + Vector2(-6, 8), _body, 24, tint)
		if errands.has(site.id):
			_request_mark(at + Vector2(-15, -15))
	var to_label: Array[int] = []
	for id: int in [selected, pinned]:
		if _order.has(id) and not to_label.has(id):
			to_label.append(id)
	for id: int in _order:
		if (errands.has(id) or candidates.has(id)) and not to_label.has(id):
			to_label.append(id)
	# Keep the territory legible as the district fills in.
	for id: int in _order:
		if to_label.size() >= 6:
			break
		if not to_label.has(id):
			to_label.append(id)
	for id: int in to_label:
		_draw_place_label(atlas.sites[id])
	if chalk_mark.is_finite():
		var chalk := project_to_map(chalk_mark)
		if FRAME.grow(-8).has_point(chalk):
			draw_line(chalk - Vector2(6,6), chalk + Vector2(6,6), INK, 3)
			draw_line(chalk + Vector2(6,-6), chalk + Vector2(-6,6), INK, 3)
	var where := project_to_map(player_at)
	# Clamp the position to the edge of the printed sheet when exploring beyond it.
	where = where.clamp(FRAME.position + Vector2.ONE * 12, FRAME.end - Vector2.ONE * 12)
	draw_circle(where, 11, WASH, true, -1, true)
	draw_circle(where, 8, RED_INK, true, -1, true)
	draw_circle(where, 3, WASH, true, -1, true)


func _request_mark(at: Vector2) -> void:
	draw_circle(at, 10, WASH, true, -1, true)
	draw_circle(at, 9, RED_INK, true, -1, true)
	_text("!", at + Vector2(-3, 6), _body, 18, WASH)


func _draw_place_label(site: SurveySite) -> void:
	var name_text := _caption(site)
	var focus := site.id == selected
	var width := _body.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 16
	var mark := project_to_map(site.position)
	var left := Vector2(-width - 27, -16)
	var right := Vector2(27, -16)
	var side := mark.x >= FRAME.get_center().x
	var offsets := [right if side else left, left if side else right, Vector2(-width / 2, -60), Vector2(-width / 2, 27)]
	for offset: Vector2 in offsets:
		var box := Rect2(mark + offset, Vector2(width, 32))
		if not FRAME.grow(-4).encloses(box) or box.intersects(ZOOM_BUTTON) or _label_overlaps_site(box):
			continue
		if pinned >= 0 and _order.has(pinned) and box.grow(14).has_point(project_to_map(atlas.sites[pinned].position) + Vector2(18, -24)):
			continue
		_labels[site.id] = box
		draw_rect(box, SELECTED_INK if focus else Color(WASH, 0.91))
		_text(name_text, box.position + Vector2(8, 24), _body, 23, WASH if focus else INK)
		return


func _caption(site: SurveySite) -> String:
	if _surveyed(site):
		return site.title
	return "Field station" if site.kind == &"camp" else KIND_NAMES.get(site.kind, "Reported site")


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
	draw_circle(Vector2(x + 9, y - 8), 8, RED_INK, true, -1, true)
	draw_circle(Vector2(x + 9, y - 8), 3, WASH)
	_text("You", Vector2(x + 26, y), _body, 24, INK)
	_text("?   Report", Vector2(x + 112, y), _body, 24, INK)
	draw_dashed_line(Vector2(x + 264, y - 8), Vector2(x + 306, y - 8), TRAIL_INK, 3, 8)
	_text("Unwalked", Vector2(x + 318, y), _body, 24, INK)
	draw_line(Vector2(x + 478, y - 8), Vector2(x + 520, y - 8), SELECTED_INK, 4)
	_text("Route", Vector2(x + 534, y), _body, 24, INK)
	if not candidates.is_empty():
		draw_arc(Vector2(x + 664, y - 8), 11, 0, TAU, 30, RED_INK, 2, true)
		_text("Search", Vector2(x + 685, y), _body, 24, INK)
	elif country.available:
		_text("=   Ford", Vector2(x + 655, y), _body, 24, INK)
	if _order.any(func(id: int) -> bool: return errands.has(id)):
		_request_mark(Vector2(x + 851, y - 8))
		_text("Request", Vector2(x + 870, y), _body, 24, INK)
	elif not waypoints.is_empty():
		_text("◇   Roadside", Vector2(x + 840, y), _body, 24, INK)
	FieldLedger.slip(self, Rect2(94, 946, 1122, 57))
	_text("Tab   Next by distance      ·      Arrows   Browse      ·      Click or Enter   Pin or lift", Vector2(115, 985), _body, 23, INK)
	FieldLedger.slip(self, Rect2(1263, 946, 548, 57))
	var record := "%d surveyed" % discovered.size()
	if not candidates.is_empty():
		record = "%d possible %s" % [candidates.size(), "site" if candidates.size() == 1 else "sites"]
	_text("%s    ·    Seed %d" % [record, seed_value], Vector2(1283, 985), _pencil, 23, INK)


func _draw_detail(preview: PackedVector2Array) -> void:
	if selected < 0 and country.pin is Vector2i and country.passage.is_finite():
		_text("Pinned   ·   %s" % CountryIndex.address(country.pin), Vector2(DETAILS_X, 232), _pencil, 25, RED_INK)
		_text(country.label, Vector2(DETAILS_X, 286), _serif, 41, INK)
		var offset := country.passage - player_at
		_text("%s · %d paces to the ford" % [_bearing(offset), roundi(offset.length() / ExpeditionPlayer.STRIDE)], Vector2(DETAILS_X, 329), _body, 25, INK)
		_text("Follow pale stones across the water.", Vector2(DETAILS_X, 370), _body, 25, INK)
		_text("Dark channels are too deep to wade.", Vector2(DETAILS_X, 405), _body, 25, INK)
		_draw_actions("Lift bearing")
		_text("The compass follows a local pin first.", Vector2(DETAILS_X, 842), _pencil, 25, INK)
		return
	if not _order.has(selected):
		_text("No reports here yet", Vector2(DETAILS_X, 274), _serif, 39, INK)
		_text("Walk a trail to find the next post.", Vector2(DETAILS_X, 332), _body, 26, INK)
		return
	var site := atlas.sites[selected]
	var status := "Surveyed" if _surveyed(site) else "Reported"
	if pinned == selected:
		status = "Pinned"
	elif candidates.has(selected):
		status = "Search area"
	elif selected == _order.front() and not _surveyed(site):
		status = "Nearest report"
	_text("%s   ·   %s" % [status, REGIONS[site.region]], Vector2(DETAILS_X, 232), _pencil, 25, RED_INK)
	_draw_vignette(site.kind)
	var title := _caption(site)
	var width := _serif.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 41).x
	_text(title, Vector2(DETAILS_X, 286), _serif, mini(41, floori(41 * 351 / width)), INK)
	var offset := site.position - player_at
	var paces := roundi(offset.length() / ExpeditionPlayer.STRIDE)
	var bearing := "You are here" if paces == 0 else "%s · %d paces" % [_bearing(offset), paces]
	_text(bearing, Vector2(DETAILS_X, 329), _body, 25, INK)
	var danger: String = "Exposed" if site.kind == &"ruin" else RISK[clampi(site.risk, 0, 3)]
	draw_string(_body, Vector2(1545, 329), danger, HORIZONTAL_ALIGNMENT_RIGHT, 218, 25, _risk_ink(site))
	draw_multiline_string(_body, Vector2(DETAILS_X, 370), _site_detail(site), HORIZONTAL_ALIGNMENT_LEFT, 475, 25, 2, INK)
	_draw_actions("Remove pin" if pinned == selected else "Pin to compass")
	if errands.has(selected):
		_request_mark(Vector2(DETAILS_X + 11, 834))
		draw_string(_body, Vector2(DETAILS_X + 33, 842), str(errands[selected]), HORIZONTAL_ALIGNMENT_LEFT, 440, 26, RED_INK)
	else:
		_text(_trail_note(site, preview), Vector2(DETAILS_X, 842), _pencil, 25, INK)


func _draw_actions(action: String) -> void:
	FieldLedger.rule(self, Vector2(DETAILS_X, 423), Vector2(1763, 423))
	if not _rows.is_empty():
		_draw_choices()
	draw_rect(Rect2(PIN_BUTTON.position + Vector2(2, 3), PIN_BUTTON.size), Color("#61462d80"))
	draw_rect(PIN_BUTTON, FieldLedger.MOSS)
	_text(action, PIN_BUTTON.position + Vector2(21, 44), _body, 29, WASH)
	_text("Enter", PIN_BUTTON.position + Vector2(369, 43), _pencil, 23, WASH)


func _draw_vignette(kind: StringName) -> void:
	var area := Rect2(1640, 201, 115, 105)
	if kind in [&"camp", &"ruin"]:
		var source := Rect2(384 if kind == &"ruin" else 0, 0, 128, 128)
		draw_texture_rect_region(SurveyPost.GEAR, area, source)
	else:
		var index := [&"village", &"den", &"relay", &"refuge"].find(kind)
		var source := Rect2(index % 2 * 192, 192 if index >= 2 else 0, 192, 192)
		draw_texture_rect_region(SurveyPost.BUILDINGS, area, source)


func _risk_ink(site: SurveySite) -> Color:
	return RED_INK if site.kind in [&"village", &"den"] else TRAIL_INK


func _draw_choices() -> void:
	var revisits := _surveyed(atlas.sites[_rows.front()])
	_text("Nearby places" if revisits else "Nearest reports", Vector2(DETAILS_X, 462), _serif, 29, INK)
	draw_string(_pencil, Vector2(1570, 462), "Paces", HORIZONTAL_ALIGNMENT_RIGHT, 183, 23, QUIET)
	var height := CHOICES.size.y / ROWS
	for i: int in _rows.size():
		var id := _rows[i]
		var site := atlas.sites[id]
		var origin := CHOICES.position + Vector2(0, i * height)
		var active := selected == id
		var ink := WASH if active else INK
		if active:
			draw_rect(Rect2(origin, Vector2(CHOICES.size.x, height)), SELECTED_INK)
		else:
			draw_line(origin, origin + Vector2.RIGHT * CHOICES.size.x, Color(QUIET, 0.28), 1.3)
		var center := origin + Vector2(22, height / 2)
		if errands.has(id):
			_request_mark(center)
		else:
			_site_symbol(site.kind, center, WASH if active else _risk_ink(site))
		var title: String = site.title if revisits else SHORT_KIND[site.kind]
		_text(title, origin + Vector2(45, 35), _body, 23, ink)
		if not revisits:
			_text(_reward(site), origin + Vector2(150, 35), _pencil, 23, WASH if active else QUIET)
		var delta := site.position - player_at
		var direction: String = BEARINGS[posmod(roundi(delta.angle() / (PI * 0.25)), 8)]
		var distance := roundi(delta.length() / ExpeditionPlayer.STRIDE)
		_text(direction if distance else "–", origin + Vector2(352, 35), _body, 21, ink)
		draw_string(_body, origin + Vector2(399, 35), str(distance), HORIZONTAL_ALIGNMENT_RIGHT, 56, 23, ink)


func _trail_note(site: SurveySite, preview: PackedVector2Array) -> String:
	var leads := 0
	for id: int in site.neighbors:
		if not _is_known(atlas.sites[id]):
			leads += 1
	var note := "%d surveyed" % discovered.size()
	if preview.size() > 1:
		var length := 0.0
		for i: int in range(1, preview.size()):
			length += preview[i - 1].distance_to(preview[i])
		note = "%d paces by trail" % roundi(length / ExpeditionPlayer.STRIDE)
		if preview[0].distance_to(player_at) > SurveyAtlas.TRAIL_RADIUS:
			note = "Join the marked trail"
	elif player_at.distance_to(site.position) > SurveyAtlas.TRAIL_RADIUS:
		note = "No trail mapped"
	if leads > 0:
		return "%s   ·   %d new %s" % [note, leads, "lead" if leads == 1 else "leads"]
	return "%s   ·   %d trails meet here" % [note, site.neighbors.size()]


func _reward(site: SurveySite) -> String:
	if candidates.has(site.id):
		return "Search here"
	match site.kind:
		&"relay": return "Radio fix"
		&"refuge": return "Food & shelter"
		&"den": return "Specimens"
		&"village": return "Gold Star"
		&"ruin": return "Salvage"
		_: return "Supplies"


func _site_detail(site: SurveySite) -> String:
	if candidates.has(site.id):
		match site.kind:
			&"relay": return "Restore the mast. Both relays on this sheet must be transmitting."
			&"refuge": return "Bring the delivery here. Either refuge can take you in."
			&"village": return "Check the freight table for medicine. Watch for a thief."
			&"den": return "Look for the missing scout at the cave mouth. Watch the approach."
			&"ruin": return "Look for a pale sleeve on the winch. Take cover if rocks fall."
	match site.kind:
		&"camp": return "Pack meat and jerky at the locker. Return here for shelter."
		&"ruin": return "Inspect the old winch for a field record. Check the locker for salvage."
		&"relay": return "Read the radio fix. A refuge has the matching freight report."
		&"refuge": return "Read the freight report and restock. This shelter sets your rescue point."
		&"den": return "Take the rope down for specimens. Watch for guards at the mouth."
		&"village": return "The Gold Star earns extra combat XP. A thief can steal your gear."
		_: return "Follow the marked trail to the post."


func _bearing(offset: Vector2) -> String:
	var bearings := ["East", "Southeast", "South", "Southwest", "West", "Northwest", "North", "Northeast"]
	return bearings[posmod(roundi(offset.angle() / (PI * 0.25)), 8)]


func _text(words: String, at: Vector2, font: Font, pixels: int, color: Color) -> void:
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)
