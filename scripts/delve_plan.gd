extends RefCounted

## Coordinates are in 100-pixel cells. Carve the railway, side workings and secret
## separately so opening the seam can only add floor, never move an existing post.
const SIZE := Vector2i(37, 23)
const MARKS := [&"rope", &"ration", &"relic", &"shaft"]
enum Cut { DRIFT, SWITCHBACK, WHEEL, INCLINE }

var floor_cells: Dictionary[Vector2i, bool] = {}
var marks: Dictionary[StringName, Vector2i] = {}
var track: Array[Vector2i] = []
var cut: int = -1
var opened := false


## Rotate through four workings per mine. Jitter wall contours independently of the loot channel.
func survey(rng: RandomNumberGenerator, shape: Cut, depth: int) -> void:
	cut = shape
	# Keep five cells between the rails and the specimen so the watch can be bypassed.
	var hub := Vector2i(rng.randi_range(8, 10), rng.randi_range(10, 12))
	var branch := Vector2i(rng.randi_range(18, 22), rng.randi_range(10, 12))
	var join := Vector2i(rng.randi_range(27, 29), rng.randi_range(10, 12))
	var rope := Vector2i(3, hub.y)
	var shaft := Vector2i(33, join.y)
	var ration := Vector2i(hub.x + rng.randi_range(2, 5), 4)
	var relic := Vector2i(branch.x + rng.randi_range(2, 4), 18)
	match shape:
		Cut.DRIFT:
			# A long haul road with two loops around a pair of dry piers.
			branch.y = hub.y
			_track([rope, hub, branch, Vector2i(join.x, branch.y), join, shaft])
			ration.x = maxi(hub.x + 4, ration.x)
			_gallery(ration, Vector2i(ration.x, branch.y), false)
			_gallery(relic, join, true)
		Cut.SWITCHBACK:
			rope.y = 4
			shaft.y = 17
			branch.x = rng.randi_range(21, 24)
			branch.y = 9
			relic.x = branch.x - rng.randi_range(4, 7)
			var bend := rng.randi_range(14, 17)
			_track([rope, Vector2i(6, rope.y), Vector2i(6, hub.y), hub, Vector2i(bend, hub.y),
				Vector2i(bend, 9), branch, Vector2i(join.x, 9), join, Vector2i(join.x, shaft.y), shaft])
			_gallery(relic, Vector2i(hub.x, hub.y), true)
		Cut.WHEEL:
			# The unrailed chord winds around the other side of a broad stone island.
			branch = Vector2i(rng.randi_range(15, 17), hub.y)
			join.y = hub.y
			shaft.y = rng.randi_range(8, 12)
			relic.x = branch.x - rng.randi_range(3, 6)
			ration.x = hub.x + 2
			_track([rope, hub, branch, Vector2i(branch.x, 8), Vector2i(join.x, 8),
				join, Vector2i(shaft.x, join.y), shaft])
			_gallery(branch, Vector2i(join.x, 14), false)
			_gallery(Vector2i(join.x, 14), join, true)
			_chamber(Vector2i(join.x - 3, 14), 2)
		Cut.INCLINE:
			rope.y = 18
			shaft.y = 4
			branch.y = hub.y
			ration.x = hub.x + rng.randi_range(0, 2)
			_gallery(ration, Vector2i(4, 4), true)
			var bend := rng.randi_range(30, 32)
			_track([rope, Vector2i(hub.x, rope.y), hub, branch, Vector2i(join.x, branch.y),
				join, Vector2i(bend, join.y), Vector2i(bend, shaft.y), shaft])
			_gallery(relic, Vector2i(13, hub.y), true)
	marks = {&"rope": rope, &"ration": ration, &"relic": relic, &"shaft": shaft,
		&"junction": hub, &"branch": branch, &"join": join}
	_gallery(hub, ration, false)
	_gallery(branch, relic, false)
	for id: StringName in MARKS:
		_chamber(marks[id], 2)
	for post: Vector2i in [hub, branch, join]:
		_chamber(post, 2)
	if depth == 1:
		marks[&"winch"] = rope + Vector2i.DOWN * (3 if rope.y <= 11 else -3)
		_chamber(marks[&"winch"], 1)
	# Deeper workings sometimes have the fault on the far side of the sealed room.
	var far_side := depth > 1 and rng.randi_range(0, 1) == 1
	var far := Vector2i(join.x, 4)
	if far_side:
		_gallery(join, far, false)
		_chamber(far, 2)
	marks[&"seam"] = far + Vector2i.LEFT * 2 if far_side else ration + Vector2i.RIGHT * 2
	marks[&"far"] = far
	var axis := rng.randi_range(maxi(16, ration.x + 6), join.x - 6)
	marks[&"gift"] = Vector2i(axis - 2, 4)
	marks[&"print"] = Vector2i(axis + 2, 4)
	# Break up long straight walls without introducing disconnected pockets.
	for cell: Vector2i in floor_cells.keys():
		if cell.y < 8 or rng.randf() > 0.19:
			continue
		var step: Vector2i = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN][rng.randi_range(0, 3)]
		var ledge := cell + step
		if Rect2i(1, 1, SIZE.x - 2, SIZE.y - 2).has_point(ledge):
			floor_cells[ledge] = true
	_orient(rng.randi_range(0, 1) == 1, rng.randi_range(0, 1) == 1)


## The sealed room doubles as a shortcut from the ration cache to the far rail.
func open_passage() -> void:
	if opened or cut < 0:
		return
	opened = true
	_gallery(marks[&"ration"], marks[&"far"], true)
	_gallery(marks[&"far"], marks[&"join"], false)
	for id: StringName in [&"gift", &"print", &"far"]:
		_chamber(marks[id], 2)


func _track(points: Array[Vector2i]) -> void:
	for point: Vector2i in points:
		if not track.is_empty():
			if track[-1] == point:
				continue
			_gallery(track[-1], point, true)
		track.append(point)


func _orient(flip_x: bool, flip_y: bool) -> void:
	var direction := Vector2i(-1 if flip_x else 1, -1 if flip_y else 1)
	var offset := Vector2i(SIZE.x - 1 if flip_x else 0, SIZE.y - 1 if flip_y else 0)
	var oriented: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in floor_cells:
		oriented[cell * direction + offset] = true
	floor_cells = oriented
	for id: StringName in marks:
		marks[id] = marks[id] * direction + offset
	for i: int in track.size():
		track[i] = track[i] * direction + offset


## Recreate an unversioned save, including its original loot and roster RNG position.
func legacy(rng: RandomNumberGenerator) -> void:
	var hand := 1 if rng.randi_range(0,1) else -1
	var near_y := rng.randi_range(9,13)
	var hub := Vector2i(rng.randi_range(8,11), rng.randi_range(10,12))
	var branch := Vector2i(rng.randi_range(18,21), hub.y + rng.randi_range(-1,1))
	var join := Vector2i(rng.randi_range(26,29), hub.y + rng.randi_range(-2,2))
	marks[&"rope"] = Vector2i(3, near_y)
	marks[&"ration"] = Vector2i(rng.randi_range(13,17), 11 + hand*rng.randi_range(6,8))
	marks[&"relic"] = Vector2i(rng.randi_range(21,25), 11 - hand*rng.randi_range(6,8))
	marks[&"shaft"] = Vector2i(33, rng.randi_range(8,14))
	marks[&"junction"] = hub
	marks[&"branch"] = branch
	marks[&"join"] = join
	_track([marks[&"rope"], Vector2i(hub.x, near_y), hub, Vector2i(branch.x, hub.y), branch,
		Vector2i(join.x, branch.y), join, Vector2i(join.x, marks[&"shaft"].y), marks[&"shaft"]])
	_gallery(hub, marks[&"ration"], false)
	_gallery(marks[&"ration"], branch, true)
	_gallery(branch, marks[&"relic"], false)
	_gallery(marks[&"relic"], join, true)
	for id: StringName in MARKS:
		_chamber(marks[id], 2)
	_chamber(hub, 2)
	_chamber(branch, 2)
	_orient(rng.randi_range(0,1) == 1, false)


func _gallery(start: Vector2i, end: Vector2i, horizontal_first: bool) -> void:
	var elbow := Vector2i(end.x, start.y) if horizontal_first else Vector2i(start.x, end.y)
	for waypoint: Vector2i in [elbow, end]:
		var direction := (waypoint - start).sign()
		_chamber(start, 1)
		while start != waypoint:
			start += direction
			_chamber(start, 1)


func _chamber(center: Vector2i, radius: int) -> void:
	for x: int in range(-radius, radius+1):
		for y: int in range(-radius, radius+1):
			if radius == 2 and absi(x) + absi(y) == 4:
				continue
			floor_cells[center + Vector2i(x,y)] = true
