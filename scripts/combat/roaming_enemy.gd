extends "res://scripts/combat/expedition_enemy.gd"

## A forager leaves its find when startled. Shooting first turns it into a defender.
signal supply_dropped(kind: StringName, at: Vector2)

const NOTICE := 168.0 # Approach the animal itself, not just the centre of its run.
const BODY_RANGE := RoamingGround.RANGE - 32.0 # Keep even a charge inside the clearing.
var ground: RoamingGround
var rewarded := false
var _heading := 1
var _rest := 0.0
var _settling := true
var _tracks := PackedVector2Array()
var _last_step := 0.0


func snapshot_state() -> Dictionary:
	var data := super.snapshot_state()
	data.merge({"kind": kind, "threat": threat, "rewarded": rewarded,
		"heading": _heading, "rest": _rest, "clock": animation_clock})
	return data


func restore_state(data: Dictionary) -> void:
	super.restore_state(data)
	rewarded = data.get("rewarded", false)
	_heading = data.get("heading", 1)
	_rest = data.get("rest", 0.0)
	animation_clock = data.get("clock", 0.0)


## The same single supply can be earned by startling a forager or winning a fight.
func drop_supply() -> void:
	if not rewarded:
		rewarded = true
		supply_dropped.emit(ground.supply, global_position + FOOT_OFFSET)


## Roamers never follow a long-range hit back to camp. This also clips repulsion and lunges.
func _move_by(motion: Vector2) -> void:
	var start := global_position
	var dest := home + (start + motion - home).limit_length(BODY_RANGE)
	super._move_by(dest - start)
	# Sliding on just one axis along a bank can carry the body beyond the intended arc.
	if home.distance_squared_to(global_position) > (BODY_RANGE + 0.01) ** 2:
		global_position = start


## Peaceful on a close stream-in or resume until the player steps out or takes a shot.
func roam(delta: float, feet: Vector2, center: Vector2) -> void:
	var within := ground.feet.distance_squared_to(feet) <= guard_radius * guard_radius
	var close := (global_position + FOOT_OFFSET).distance_squared_to(feet) <= NOTICE * NOTICE
	if not within or engaged:
		_settling = false
	var shy := ground.shy and health == max_health
	if within and not _settling and not shy and (close or engaged):
		advance(delta, center)
		return
	# On withdrawal, abandon even a committed attack and resume the original patrol.
	engaged = false
	state = State.PURSUE
	art.tensing = false
	art.spreading = false
	art.flash = maxf(0.0, art.flash - delta)
	animation_clock += delta
	_rest = maxf(0.0, _rest - delta)
	var fleeing := shy and within and (close or rewarded)
	if fleeing:
		drop_supply()
		_rest = 0.0

	var before := global_position
	if _rest <= 0.0:
		var goal := home + ground.patrol * _heading
		if fleeing:
			# Scatter away from the visitor, including an approach from the side of the run.
			var away := feet.direction_to(before + FOOT_OFFSET)
			if not away.is_zero_approx():
				goal = before + away * BODY_RANGE
		else:
			# A shallow weave between the two dry endpoints breaks up straight patrols.
			var progress := clampf((before - home).dot(ground.patrol) / ground.patrol.length_squared(), -1.0, 1.0)
			var sway := sin(animation_clock * 1.65) * (1.0 - progress * progress)
			goal += ground.patrol.orthogonal() * 0.32 * sway
		var pace := walk_speed * (1.55 if fleeing else 0.54)
		_move_by((goal - before).limit_length(pace * delta))
		if not fleeing and (global_position.is_equal_approx(goal) or before.is_equal_approx(global_position)):
			_heading *= -1
			_rest = 0.55 if attack == Attack.BITE else 1.15
	art.moving = not before.is_equal_approx(global_position)
	var facing := global_position.x - before.x if art.moving else feet.x - ground.feet.x
	if absf(facing) > 0.01:
		art.facing_left = facing < 0
	if art.moving and attack in [Attack.BITE, Attack.PIKE, Attack.CHARGE, Attack.WEB]:
		if _tracks.is_empty() or _tracks[-1].distance_to(global_position) >= 26.0:
			_tracks.append(global_position)
			_last_step = animation_clock
			if _tracks.size() > 5:
				_tracks.remove_at(0)
	art.clock = animation_clock
	art.queue_redraw()
	queue_redraw()


func _draw() -> void:
	super._draw()
	if not engaged and not _tracks.is_empty():
		var fade := clampf(1.0 - (animation_clock - _last_step) / 1.6, 0.0, 1.0)
		for i: int in range(1, _tracks.size()):
			var forward := _tracks[i - 1].direction_to(_tracks[i])
			var side := forward.orthogonal()
			var paw := to_local(_tracks[i - 1]) + FOOT_OFFSET + side * (6 if i % 2 else -6)
			var ink := Color(0.13, 0.11, 0.11, 0.13 * i * fade)
			draw_circle(paw, 4.5, ink, true, -1, true)
			for toe: int in [-1, 0, 1]:
				draw_circle(paw + forward * 7 + side * toe * 4, 1.9, ink, true, -1, true)
	if ground == null or rewarded or not ground.shy or health < max_health:
		return
	# Fireflies rise clear of the silhouette, with warm edges that read against snow.
	for i: int in 3:
		var phase := animation_clock * 2.4 + i * TAU / 3.0
		var mote := Vector2(48 * cos(phase), -61 + 9 * sin(phase * 2.0) - 6 * i)
		draw_circle(mote, 11, Color("#ffc25c35"), true, -1, true)
		draw_circle(mote, 5, Color("#a95f20cf"), true, -1, true)
		draw_circle(mote, 3.6, Color("#ffda68"), true, -1, true)
		draw_line(mote - Vector2(0, 6), mote + Vector2(0, 6), Color("#fff5c3"), 1.8, true)
		draw_line(mote - Vector2(4, 0), mote + Vector2(4, 0), Color("#fff5c3"), 1.8, true)
