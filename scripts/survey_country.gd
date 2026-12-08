class_name SurveyCountry
extends RefCounted

## Permanent country coordinates are separate from each sheet's small physics coordinates.
## Each report points to two plausible districts. Only one satisfies both observations.
var cell := Vector2i.ZERO
var goal_cell := Vector2i.ZERO
var job_cell := Vector2i.ZERO
var visited: Dictionary = {}
var pages: Dictionary = {}
var leads: Array[Vector2i] = []
var pin: Variant = null
var _reports := 0
var _struck: Dictionary = {}
var _possibilities: Array[Vector2i] = []
var _seed: int
var _ports: Dictionary[Vector3i, Vector2] = {}


func setup(master: int, state: Dictionary) -> void:
	_seed = master
	var rng := WorldSeed.new(master).make_rng("lost_winch_watershed")
	var heading := rng.randf_range(-PI, PI)
	# Even the near edge of a possible sheet lies over 30 minutes from camp at dodge speed.
	for i: int in 4:
		var angle := heading + (i - 1.5) * 0.21 + rng.randf_range(-0.035, 0.035)
		var center := Vector2.RIGHT.rotated(angle) * rng.randf_range(56.5, 59.5)
		_possibilities.append(Vector2i(center.round()))
	var chosen := rng.randi_range(0, 3)
	goal_cell = _possibilities[chosen]
	_possibilities[chosen] = _possibilities[0]
	_possibilities[0] = goal_cell
	cell = state.get("cell", Vector2i.ZERO)
	job_cell = state.get("job_cell", Vector2i.ZERO)
	visited = state.get("visited", {})
	pages = state.get("pages", {})
	_reports = state.get("reports", 0)
	_struck = state.get("struck", {})
	pin = state.get("pin")
	visited[cell] = true
	_update_leads()


func snapshot() -> Dictionary:
	return {"cell": cell, "job_cell": job_cell, "visited": visited, "pages": pages,
		"reports": _reports, "struck": _struck, "pin": pin}


## File loose surface gear by landing position. A throw can reach an unvisited sheet.
func file_surface_drops(drops: Array, archives: Dictionary) -> Array[Dictionary]:
	var local: Array[Dictionary] = []
	var incoming: Dictionary[Vector2i, Array] = {}
	for drop: Dictionary in drops:
		var shift := CountryGeography.from_local(drop.position)
		if shift == Vector2i.ZERO:
			local.append(drop)
		else:
			incoming.get_or_add(cell + shift, []).append({
				"kind": drop.kind, "position": CountryGeography.wrap_local(drop.position, shift)})
	for owner: Vector2i in incoming:
		# A save snapshot shares untouched archives with the live country.
		var page: Dictionary = archives.get(owner, {}).duplicate()
		var existing: Array = page.get("drops", [])
		page.drops = existing + incoming[owner]
		archives[owner] = page
	return local


func on_goal_sheet() -> bool:
	return cell == goal_cell


func possible_here() -> bool:
	return _possibilities.has(cell) and not _struck.has(cell) and (_reports == 0 or leads.has(cell))


func listen(radio: bool) -> void:
	_reports |= 1 if radio else 2
	_update_leads()


func rule_out_here() -> void:
	if _possibilities.has(cell) and not on_goal_sheet():
		_struck[cell] = true
		_update_leads()


func _update_leads() -> void:
	leads.clear()
	if _reports != 0:
		leads.append(goal_cell)
		if _reports != 3:
			var decoy := _possibilities[1 if _reports == 1 else 2]
			if not _struck.has(decoy):
				leads.append(decoy)
	# A stable cartographic order keeps the real destination from always appearing first.
	leads.sort()
	if pin != null and not can_pin(pin):
		pin = null


func broad_bearing() -> String:
	return bearing_name(Vector2(goal_cell))


static func bearing_name(offset: Vector2) -> String:
	var rose := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]
	return rose[posmod(roundi(offset.angle() / (PI / 4.0)), 8)]


static func grid_name(at: Vector2i) -> String:
	if at == Vector2i.ZERO:
		return "Home"
	return "%d%s · %d%s" % [absi(at.x), "W" if at.x < 0 else "E", absi(at.y), "N" if at.y < 0 else "S"]


func can_pin(at: Vector2i) -> bool:
	var steps := (at - cell).abs()
	return at != cell and (visited.has(at) or leads.has(at) or at == job_cell or steps.x + steps.y == 1)


## Pick the closer useful pass on either axis that advances toward the player's mark.
func next_pass(at: Vector2) -> Vector2:
	if pin == null or pin == cell:
		return Vector2.INF
	var remaining: Vector2i = pin - cell
	var best := Vector2.INF
	var distance := INF
	for dir: Vector2i in [Vector2i(signi(remaining.x), 0), Vector2i(0, signi(remaining.y))]:
		if dir == Vector2i.ZERO:
			continue
		for alternate: int in 2:
			var key := Vector3i(dir.x, dir.y, alternate)
			if not _ports.has(key):
				_ports[key] = CountryGeography.crossing(_seed, cell, dir, alternate)
			var passage := _ports[key]
			var cost := at.distance_squared_to(passage)
			if cost < distance:
				distance = cost
				best = passage
	return best
