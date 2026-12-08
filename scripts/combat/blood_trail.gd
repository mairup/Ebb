extends Node2D

## Only footprints from real movement stain the ground. Overlapping tracks do not stack.
const LIFETIME := 3.0
const WIDTH := 16.0
var starts := PackedVector2Array()
var ends := PackedVector2Array()
var expiry := PackedFloat64Array()
var clock := 0.0
var previous := Vector2.INF


func clear() -> void:
	starts.clear()
	ends.clear()
	expiry.clear()
	previous = Vector2.INF
	queue_redraw()


func advance(delta: float, feet: Vector2, carried: bool) -> void:
	clock += delta
	while not expiry.is_empty() and expiry[0] <= clock - delta:
		starts.remove_at(0)
		ends.remove_at(0)
		expiry.remove_at(0)
	if not carried:
		if previous.is_finite():
			clear()
		return
	if previous.is_finite() and previous.distance_squared_to(feet) > 160.0 * 160.0:
		previous = Vector2.INF
	if not previous.is_finite():
		previous = feet
	elif previous.distance_squared_to(feet) >= 8.0 * 8.0:
		starts.append(previous)
		ends.append(feet)
		expiry.append(clock - delta + LIFETIME)
		previous = feet
	queue_redraw()


func exposure(feet: Vector2, footprint: float, delta: float) -> float:
	var reach := (WIDTH + footprint) ** 2
	# The newest overlapping track gives the full overlap time even across expiry.
	for i: int in range(starts.size() - 1, -1, -1):
		if feet.distance_squared_to(Geometry2D.get_closest_point_to_segment(feet, starts[i], ends[i])) <= reach:
			return clampf(expiry[i] - (clock - delta), 0.0, delta)
	return 0.0


func _draw() -> void:
	for i: int in starts.size():
		var a := to_local(starts[i])
		var b := to_local(ends[i])
		var age := clampf((expiry[i] - clock) / LIFETIME, 0, 1)
		var ink := Color("#772c39")
		ink.a = 0.2 + 0.7 * age
		draw_line(a, b, ink, 5, true)
		var side := a.direction_to(b).orthogonal() * sin(b.dot(Vector2(0.13,0.07))) * 7.0
		draw_circle(b + side, 3.4, ink, true, -1.0, true)
