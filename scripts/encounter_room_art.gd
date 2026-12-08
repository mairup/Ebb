class_name EncounterRoomArt
extends Node2D

## Physical trail signs and survey equipment reconstructed from the same world positions
## as each room's terrain, hazards and supplies. Foot anchors are world pixel coordinates.
const INK := Color("#272c29")
const WOOD := Color("#635348")
const TIMBER_LIGHT := Color("#a28969")
const PALE := Color("#e8dfb8")
const RUST := Color("#c47748")
const STEEL := Color("#85908a")
const SHADOW := Color("#202b2b65")
const EQUIPMENT: Texture2D = preload("res://assets/field_equipment.png")
var room: EncounterRoom
var depleted: bool = false:
	set(value):
		depleted = value
		queue_redraw()


func configure(layout: EncounterRoom) -> void:
	room = layout
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _draw() -> void:
	if room == null:
		return
	_mark_lanes()
	match room.kind:
		&"reed_ford":
			_equipment(4, room.hazard + Vector2(-82, -41), 86)
			_equipment(4, room.hazard + Vector2(91, 48), 76)
		&"supply_hut":
			# The scattered freight advertises the thief's lane from the road.
			_equipment(7, room.hazard + Vector2(-55, -29), 91)
			_equipment(7, room.hazard + Vector2(48, 36), 72)
		&"quarry_yard":
			_equipment(2, room.hazard + Vector2(19, -36), 107)
			_equipment(2, room.hazard + Vector2(122, -36), 107)
		&"ruined_kiln":
			_kiln_evidence()
	_equipment(1 if room.kind == &"supply_hut" else 0, room.shelter + Vector2(0, 20), 210)
	_equipment(6 if depleted else 5, room.supply + Vector2(0, 10), 66)
	_fingerboard(room.entrance + Vector2(-12, -43))
	_waypost(room.exit + Vector2(36, -44), room.kind == &"ruined_kiln")


func _mark_lanes() -> void:
	# Both routes share an entrance and exit. White bands and paired orange ribbons
	# continue around the safe loop. The short track carries local terrain traces.
	var last_post := Vector2.INF
	for i: int in range(1, room.safe_path.size()):
		var start := room.safe_path[i - 1]
		var end := room.safe_path[i]
		var tangent := start.direction_to(end)
		var outer := tangent.orthogonal() * room.safe_side
		var steps := maxi(1, ceili(start.distance_to(end) / 176.0))
		for j: int in steps:
			var at := start.lerp(end, (j + 0.5) / steps)
			var post := at + outer * 55.0
			if room.kind == &"reed_ford" and last_post.is_finite():
				var lift := Vector2(0, -21)
				var rope := PackedVector2Array([last_post + lift, last_post.lerp(post, 0.5) + lift * 0.64, post + lift])
				draw_polyline(rope, INK, 4)
				draw_polyline(rope, TIMBER_LIGHT, 2)
			_waypost(post, false)
			last_post = post
	for i: int in range(1, room.short_path.size()):
		var start := room.short_path[i - 1]
		var end := room.short_path[i]
		var tangent := start.direction_to(end)
		var steps := maxi(1, ceili(start.distance_to(end) / 58.0))
		for j: int in steps:
			var at := start.lerp(end, (j + 0.5) / steps)
			draw_set_transform(at.round(), tangent.angle())
			match room.kind:
				&"quarry_yard", &"ruined_kiln":
					draw_rect(Rect2(-5, -24, 9, 48), WOOD)
					for side: int in [-1, 1]:
						var half := start.distance_to(end) * 0.5 / steps
						draw_line(Vector2(-half, side * 16), Vector2(half, side * 16), INK, 4)
						draw_line(Vector2(-half, side * 16 - 1), Vector2(half, side * 16 - 1), STEEL, 1.5)
				&"supply_hut":
					for side: int in [-1, 1]:
						draw_line(Vector2(-20, side * 19), Vector2(18, side * 19 + 1), SHADOW, 3)
				&"reed_ford":
					draw_colored_polygon(PackedVector2Array([Vector2(-13, 9), Vector2(-7, 3), Vector2(10, 2), Vector2(14, 7), Vector2(8, 11)]), Color("#8f9179"))
					draw_line(Vector2(-8, 5), Vector2(3, 3), Color("#c2bda6"), 2)
	draw_set_transform(Vector2.ZERO)


func _waypost(at: Vector2, white: bool) -> void:
	draw_set_transform(at.round())
	draw_line(Vector2.ZERO, Vector2(16, 5), SHADOW, 6)
	draw_rect(Rect2(-3, -34, 6, 34), INK)
	draw_rect(Rect2(-2, -33, 2, 32), TIMBER_LIGHT)
	draw_rect(Rect2(-4, -26, 7, 4), PALE)
	draw_colored_polygon(PackedVector2Array([Vector2(-3, -34), Vector2(6, -34), Vector2(18, -30), Vector2(24, -33), Vector2(19, -25), Vector2(5, -28), Vector2(-3, -27)]), PALE if white else RUST)
	draw_set_transform(Vector2.ZERO)


func _fingerboard(at: Vector2) -> void:
	draw_set_transform(at.round())
	draw_line(Vector2(-4, 0), Vector2(30, 8), SHADOW, 7)
	draw_rect(Rect2(-5, -98, 10, 98), INK)
	draw_rect(Rect2(-3, -96, 4, 95), TIMBER_LIGHT)
	for row: int in 2:
		var y := -88.0 + row * 33.0
		draw_rect(Rect2(-30, y, 65, 29), INK)
		draw_rect(Rect2(-28, y + 2, 61, 24), WOOD)
		draw_rect(Rect2(-28, y + 2, 61, 2), TIMBER_LIGHT)
		if row == 0:
			draw_polyline(PackedVector2Array([Vector2(-23, y + 14), Vector2(-14, y + 6), Vector2(-4, y + 14)]), PALE, 3)
			draw_rect(Rect2(-20, y + 14, 13, 9), PALE)
			draw_rect(Rect2(-16, y + 16, 5, 7), WOOD)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(-23, y + 21), Vector2(-14, y + 5), Vector2(-4, y + 21)]), RUST)
			draw_line(Vector2(-14, y + 11), Vector2(-14, y + 15), INK, 2)
			draw_rect(Rect2(-15, y + 17, 3, 2), INK)
		var dy := room.safe_side * 6.0 if row == 0 else 0.0
		var tip := Vector2(26, y + 14 + dy)
		var direction := Vector2(13, dy).normalized()
		var cross := direction.orthogonal()
		draw_line(Vector2(5, y + 14 - dy), tip, PALE, 3.5)
		draw_polyline(PackedVector2Array([tip - direction * 8 + cross * 5, tip, tip - direction * 8 - cross * 5]), PALE, 3)
	draw_set_transform(Vector2.ZERO)


func _equipment(index: int, feet: Vector2, width: float) -> void:
	var source := Rect2((index % 4) * 128, floori(index / 4.0) * 128, 128, 128)
	var dest := Rect2(feet - Vector2(width * 0.5, width * 0.969), Vector2.ONE * width)
	draw_texture_rect_region(EQUIPMENT, dest, source)


func _kiln_evidence() -> void:
	# The survey report and radio describe this line. Sag the cable away from the straight rails,
	# stripe its twisted iron, and catch linen along it before it reaches the broken drum.
	match room.approach_name:
		"Quarry Gate":
			for side: int in [-1, 1]:
				var foot := room.entrance + Vector2(61, side * 67)
				draw_rect(Rect2(foot - Vector2(8, 63), Vector2(16, 63)), WOOD)
				draw_rect(Rect2(foot - Vector2(7, 61), Vector2(5, 58)), TIMBER_LIGHT)
				draw_rect(Rect2(foot - Vector2(9, 49), Vector2(18, 8)), RUST)
		"Ash Switchback":
			var turn := room.short_path[0].lerp(room.short_path[1], 0.18)
			for i: int in 4:
				draw_rect(Rect2(turn + Vector2(i * 19, -46 - i * 6), Vector2(18, 9)), Color("#846e63"))
		"Cinder Shelf":
			var ledge := room.entrance + Vector2(72, -56)
			draw_colored_polygon(PackedVector2Array([ledge, ledge + Vector2(16, -16), ledge + Vector2(66, -22), ledge + Vector2(82, -7), ledge + Vector2(58, 2)]), Color("#655952"))
			draw_line(ledge + Vector2(16, -16), ledge + Vector2(65, -22), TIMBER_LIGHT, 3)
	for i: int in range(1, room.short_path.size()):
		var start := room.short_path[i - 1] + Vector2(0, -44)
		var end := room.short_path[i] + Vector2(0, -44)
		if i == room.short_path.size() - 1:
			end = room.exit + Vector2(16, -46)
		var spans := maxi(2, ceili(start.distance_to(end) / 115.0))
		for j: int in spans:
			var a := start.lerp(end, float(j) / spans)
			var b := start.lerp(end, float(j + 1) / spans)
			var mid := a.lerp(b, 0.54) + Vector2(0, 14)
			var rope := PackedVector2Array([a, mid, b])
			draw_polyline(rope, INK, 7)
			draw_polyline(rope, Color("#b2a689"), 3)
			draw_line(a.lerp(mid, 0.32), a.lerp(mid, 0.36) + Vector2(1, 2), PALE, 3)
			if j % 3 == 0:
				draw_set_transform(mid.round())
				draw_colored_polygon(PackedVector2Array([Vector2(-4, -4), Vector2(5, -4), Vector2(9, 3), Vector2(22, 8), Vector2(15, 11), Vector2(21, 17), Vector2(4, 9)]), PALE)
				draw_rect(Rect2(-4, -3, 5, 7), Color("#9b644e"))
				draw_set_transform(Vector2.ZERO)
