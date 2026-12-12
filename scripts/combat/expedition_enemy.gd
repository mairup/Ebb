extends Node2D

signal projectile_requested(kind: StringName, origin: Vector2, direction: Vector2)
signal strike(damage: float, knockback: Vector2, slow_seconds: float)
signal snatch_requested
signal windup_started

const Art := preload("res://scripts/combat/enemy_art.gd")
const TerrainMotion := preload("res://scripts/player_terrain.gd")
# Enemy nodes are centered on their torsos. Match the shadow used by their artwork.
const FOOT_OFFSET := Vector2(0, 22)
enum State { PURSUE, WINDUP, LUNGE, RECOVER, RETREAT }
enum Attack { BITE, CHARGE, CHILL, WEB, THORN, MAGMA, ERUPTION, SNATCH, CINDER, PIKE, FORK, BELL, CRYSTAL, ANTLERS }
const ERUPTION_RADIUS := 88.0 # A walking player can clear this circle mid-windup.
const FORK_ANGLE := 0.30 # The paired needles leave the locked center line open at range.
const BELL_INNER := 82.0 # Step under the lifted bell or retreat beyond its outer rim.
const BELL_OUTER := 220.0
const TELL_INK := Color("#392f39")
const TELL_LIGHT := Color("#ffe39a")
const BOSS_NAMES := {&"lava_golem": "Lava Golem", &"fen_matriarch": "Fen Matriarch", &"fault_bellkeeper": "Fault Bellkeeper",
	&"glasswing": "Glasswing", &"cinder_stag": "Cinder Stag"}

var kind: StringName
var home: Vector2
## Guards only leave their post for targets in the exposed lane.
var guard_radius: float = INF
var health: float
var max_health: float
var threat: int = 0
var damage_factor: float = 1.0
var hit_radius: float = 32.0
var engaged: bool = false
var art: Art
var state: State = State.PURSUE
var attack: Attack
var walk_speed: float
var reach: float
var state_time: float = 0.0
var windup: float
var recovery: float
var aimed_at: Vector2
var direction: Vector2 = Vector2.RIGHT
var rush_speed: float
var rush_damage: float
var boss_attack_count: int = 0
var impact_shown: bool = false
var animation_clock: float = 0.0
var stolen_item: Item
var retreat_goal: Vector2
var _ground: TerrainMotion
var frozen_left := 0.0
var ice_batch := -1
var ice_hits := 0


## Uses playtest values in multiples of the base 18-damage blood shot.
func configure(enemy_kind: StringName, encounter_threat: int = 0) -> bool:
	kind = enemy_kind
	match kind:
		&"wolf", &"arctic_wolf", &"rocky_wolf":
			attack = Attack.BITE
			max_health = 36.0 if kind == &"wolf" else 54.0
			walk_speed = 146.0
			reach = 115.0
			windup = 0.68
			recovery = 1.45
			rush_speed = 365.0
			rush_damage = 8.0 if kind == &"wolf" else 10.0
		&"spider", &"arctic_spider", &"rocky_spider":
			attack = Attack.WEB
			max_health = 36.0 if kind == &"spider" else 54.0
			walk_speed = 62.0
			reach = 490.0
			windup = 0.93
			recovery = 2.45
		&"marsh_flower":
			attack = Attack.THORN
			max_health = 54.0
			walk_speed = 0.0
			reach = 455.0
			windup = 1.0
			recovery = 2.30
		&"ice_spirit":
			attack = Attack.CHILL
			max_health = 36.0
			walk_speed = 134.0
			reach = 170.0
			windup = 0.83
			recovery = 1.75
			rush_speed = 410.0
			rush_damage = 5.0
			hit_radius = 26.0
		&"rock_beetle":
			attack = Attack.CHARGE
			max_health = 72.0
			walk_speed = 103.0
			reach = 230.0
			windup = 1.05
			recovery = 1.90
			rush_speed = 465.0
			rush_damage = 10.0
		&"dwarf_thief":
			attack = Attack.SNATCH
			max_health = 54.0
			walk_speed = 153.0
			reach = 100.0
			windup = 0.62
			recovery = 1.35
			rush_speed = 340.0
		&"dwarf_pikeman":
			# A braced line thrust leaves the flanks open when the village patrol commits.
			attack = Attack.PIKE
			max_health = 54.0
			walk_speed = 110.0
			reach = 160.0
			windup = 0.94
			recovery = 1.55
			rush_damage = 11.0
		&"reed_heron", &"fen_matriarch":
			# The long bill is a stationary thrust. Move across the marked lane.
			var matriarch := kind == &"fen_matriarch"
			attack = Attack.PIKE
			max_health = 162.0 if matriarch else 36.0
			walk_speed = 97.0 if matriarch else 137.0
			reach = 250.0 if matriarch else 165.0
			windup = 0.93
			recovery = 1.80 if matriarch else 1.45
			rush_damage = 13.0 if matriarch else 8.0
			hit_radius = 46.0 if matriarch else 29.0
		&"shale_moth":
			attack = Attack.FORK
			max_health = 36.0
			walk_speed = 73.0
			reach = 380.0
			windup = 1.10
			recovery = 2.45
			hit_radius = 25.0
		&"fault_bellkeeper":
			attack = Attack.BELL
			max_health = 180.0
			walk_speed = 70.0
			reach = BELL_OUTER
			windup = 1.32
			recovery = 2.15
			hit_radius = 49.0
		&"glasswing":
			attack = Attack.CRYSTAL
			max_health = 144.0
			walk_speed = 78.0
			reach = 305.0
			windup = 1.28
			recovery = 1.90
			hit_radius = 42.0
		&"cinder_stag":
			attack = Attack.ANTLERS
			max_health = 162.0
			walk_speed = 94.0
			reach = 245.0
			windup = 1.36
			recovery = 2.0
			rush_speed = 385.0
			rush_damage = 10.0
			hit_radius = 46.0
		&"lava_spirit":
			attack = Attack.CINDER
			max_health = 36.0
			walk_speed = 143.0
			reach = 350.0
			windup = 0.9
			recovery = 2.4
		&"lava_golem":
			attack = Attack.MAGMA
			max_health = 216.0
			walk_speed = 86.0
			reach = 610.0
			windup = 1.05
			recovery = 1.85
			hit_radius = 55.0
		_:
			return false
	# Capped district pressure changes durability and impact, leaving all tells intact.
	threat = clampi(encounter_threat, 0, 5)
	max_health *= 1.0 + 0.16 * threat
	damage_factor = 1.0 + 0.09 * threat
	rush_damage *= damage_factor
	health = max_health
	z_index = 5
	art = Art.new()
	art.kind = kind
	add_child(art)
	return true


## Physical placement is owned by the district. Carry damage and any stolen supplies between visits.
func snapshot_state() -> Dictionary:
	return {"hp": health, "stolen": stolen_item.record_key() if stolen_item != null else "",
		"frozen": frozen_left, "ice_batch": ice_batch, "ice_hits": ice_hits,
		"retreat_offset": retreat_goal - global_position if stolen_item != null else Vector2.ZERO}


func restore_state(data: Dictionary) -> void:
	health = clampf(float(data.get("hp", max_health)), 0.0, max_health)
	frozen_left = maxf(0.0, float(data.get("frozen", 0.0)))
	ice_batch = int(data.get("ice_batch", -1))
	ice_hits = clampi(int(data.get("ice_hits", 0)), 0, 2)
	art.modulate = Color("#81cee2") if frozen_left > 0 else Color.WHITE
	if kind == &"dwarf_thief":
		stolen_item = Item.from_key(str(data.get("stolen", "")))
	if stolen_item != null:
		var offset: Vector2 = data.get("retreat_offset", Vector2.ZERO)
		retreat_goal = global_position + offset
		state = State.RETREAT
	queue_redraw()


func bind_ground(sample_surface: Callable, stay_on_land: bool = false) -> void:
	if not sample_surface.is_valid() or (not stay_on_land and kind in [&"ice_spirit", &"lava_spirit"]):
		return
	_ground = TerrainMotion.new()
	_ground.bind(sample_surface)
	global_position = _ground.settle(global_position + FOOT_OFFSET) - FOOT_OFFSET


func _move_by(motion: Vector2) -> void:
	if _ground == null:
		global_position += motion
	else:
		global_position += _ground.permitted_motion(global_position + FOOT_OFFSET, motion)


func frost_hit(batch: int) -> void:
	if ice_batch != batch:
		ice_batch = batch
		ice_hits = 0
	ice_hits += 1
	if ice_hits == 3:
		ice_hits = 0
		frozen_left = 2.0
		art.modulate = Color("#81cee2")


func thaw(delta: float) -> float:
	var frozen_time := minf(delta, frozen_left)
	frozen_left -= frozen_time
	if frozen_time > 0.0 and frozen_left <= 0.0:
		art.modulate = Color.WHITE
	return delta - frozen_time


func repel(center: Vector2, distance: float) -> void:
	var outward := center.direction_to(global_position)
	if outward.is_zero_approx():
		outward = -direction
	_move_by(outward * maxf(0.0, distance - center.distance_to(global_position)))
	if state in [State.WINDUP, State.LUNGE]:
		_recover()


func advance(delta: float, target: Vector2) -> void:
	engaged = true
	animation_clock += delta
	art.flash = maxf(0.0, art.flash - delta)
	var offset: Vector2 = target - global_position
	var moved: bool = false
	state_time = maxf(0.0, state_time - delta)
	match state:
		State.PURSUE:
			if offset.length_squared() <= reach * reach:
				_begin_windup(target)
			else:
				_move_by(offset.normalized() * walk_speed * delta)
				moved = walk_speed > 0.0
			if absf(offset.x) > 4.0:
				art.facing_left = offset.x < 0.0
		State.WINDUP:
			if state_time <= 0.0:
				_release(target)
		State.LUNGE:
			var start: Vector2 = global_position
			_move_by(direction * rush_speed * delta)
			var contact: Vector2 = Geometry2D.get_closest_point_to_segment(target, start, global_position)
			if contact.distance_squared_to(target) <= (hit_radius + 22.0) ** 2:
				_recover()
				if attack == Attack.SNATCH:
					snatch_requested.emit()
				else:
					var shove: Vector2 = direction * 360.0 if attack == Attack.CHARGE else Vector2.ZERO
					strike.emit(rush_damage, shove, 1.5 if attack == Attack.CHILL else 0.0)
			elif state_time <= 0.0:
				_recover()
			moved = true
		State.RECOVER:
			if state_time <= 0.0:
				state = State.PURSUE
		State.RETREAT:
			moved = not global_position.is_equal_approx(retreat_goal)
			var before := global_position
			_move_by((retreat_goal - global_position).limit_length(walk_speed * delta))
			if before.is_equal_approx(global_position):
				retreat_goal = global_position
				moved = false
	art.moving = moved
	art.clock = animation_clock
	art.tensing = state == State.WINDUP
	art.spreading = art.tensing and attack == Attack.FORK
	art.queue_redraw()
	queue_redraw()


## Abandons an interrupted attack before returning to the spawn point.
func disengage(delta: float) -> void:
	if stolen_item != null:
		# The thief stays within one screen of where the player lost the item.
		advance(delta, retreat_goal)
		engaged = not global_position.is_equal_approx(retreat_goal)
		return
	state = State.PURSUE
	art.tensing = false
	art.spreading = false
	art.flash = 0.0
	var before := global_position
	_move_by((home - global_position).limit_length(maxf(100.0, walk_speed) * delta))
	if global_position.is_equal_approx(home) or before.is_equal_approx(global_position):
		engaged = false
	art.moving = false
	art.queue_redraw()
	queue_redraw()


func flee_with(item: Item, victim_center: Vector2) -> void:
	stolen_item = item
	state = State.RETREAT
	var away: Vector2 = victim_center.direction_to(global_position)
	if away.is_zero_approx():
		away = -direction
	retreat_goal = global_position + away * 300.0
	art.facing_left = away.x < 0.0
	queue_redraw()


func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
	art.flash = 0.13
	art.queue_redraw()
	queue_redraw()


func _begin_windup(target: Vector2) -> void:
	match kind:
		&"lava_golem":
			attack = Attack.MAGMA if boss_attack_count % 2 == 0 else Attack.ERUPTION
			windup = 1.40 if attack == Attack.ERUPTION else 1.05
		&"fen_matriarch":
			attack = Attack.FORK if boss_attack_count % 2 == 0 else Attack.PIKE
			windup = 1.15 if attack == Attack.FORK else 0.93
		&"fault_bellkeeper":
			attack = Attack.BELL if boss_attack_count % 2 == 0 else Attack.ERUPTION
			windup = 1.32 if attack == Attack.BELL else 1.40
		&"cinder_stag":
			attack = Attack.ANTLERS if boss_attack_count % 2 == 0 else Attack.CHARGE
			windup = 1.36 if attack == Attack.ANTLERS else 1.1
	if BOSS_NAMES.has(kind):
		boss_attack_count += 1
	impact_shown = false
	state = State.WINDUP
	state_time = windup
	aimed_at = target
	direction = global_position.direction_to(target)
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	windup_started.emit()


# Telegraph and release share the same locked bearings. Glasswing opens a gap
# on the player's original line every second turn. The stag always leaves one.
func _fan() -> PackedVector2Array:
	var rays := PackedVector2Array()
	if attack == Attack.CRYSTAL:
		var turn := PI / 6.0 if boss_attack_count % 2 == 0 else 0.0
		for i: int in 6:
			rays.append(direction.rotated(turn + i * PI / 3.0))
	else:
		for angle: float in [-0.88, -0.36, 0.36, 0.88]:
			rays.append(direction.rotated(angle))
	return rays


func _release(target: Vector2) -> void:
	match attack:
		Attack.BITE, Attack.CHILL, Attack.CHARGE, Attack.SNATCH:
			state = State.LUNGE
			state_time = (global_position.distance_to(aimed_at) + 52.0) / rush_speed
			return
		Attack.WEB, Attack.THORN:
			var shot_kind: StringName = &"web" if attack == Attack.WEB else &"thorn"
			if attack == Attack.WEB and kind != &"spider":
				shot_kind = &"heavy_web"
			projectile_requested.emit(shot_kind, global_position + direction * hit_radius, direction)
		Attack.CRYSTAL, Attack.ANTLERS:
			var kind_of_shot := &"web" if attack == Attack.CRYSTAL else &"magma"
			for ray: Vector2 in _fan():
				projectile_requested.emit(kind_of_shot, global_position + ray * hit_radius, ray)
		Attack.CINDER:
			projectile_requested.emit(&"magma", global_position + direction * hit_radius, direction)
		Attack.FORK:
			for spread: float in [-FORK_ANGLE, FORK_ANGLE]:
				var heading := direction.rotated(spread)
				projectile_requested.emit(&"thorn", global_position + heading * hit_radius, heading)
		Attack.PIKE:
			var tip := global_position + direction * (reach + 20.0)
			var nearest := Geometry2D.get_closest_point_to_segment(target, global_position, tip)
			if nearest.distance_squared_to(target) <= 30.0 * 30.0:
				strike.emit(rush_damage, direction * 105.0, 0.0)
		Attack.MAGMA:
			for spread: float in [-0.23, 0.0, 0.23]:
				var heading: Vector2 = direction.rotated(spread)
				projectile_requested.emit(&"magma", global_position + heading * hit_radius, heading)
		Attack.ERUPTION:
			if aimed_at.distance_squared_to(target) <= ERUPTION_RADIUS * ERUPTION_RADIUS:
				strike.emit(15.0 * damage_factor, direction * 200.0, 0.0)
		Attack.BELL:
			var distance := global_position.distance_to(target)
			if distance >= BELL_INNER and distance <= BELL_OUTER:
				strike.emit(12.0 * damage_factor, global_position.direction_to(target) * 145.0, 0.0)
	impact_shown = true
	_recover()


func _recover() -> void:
	state = State.RECOVER
	state_time = recovery
	art.tensing = false
	art.spreading = false
	art.queue_redraw()
	queue_redraw()


## Paired strokes keep the tell legible on snow, quarry walls and shaded ground.
func _tell_arc(center: Vector2, radius: float, progress: float, color: Color = TELL_LIGHT) -> void:
	var end := -PI * 0.5 + TAU * progress
	draw_arc(center, radius, -PI * 0.5, end, 64, TELL_INK, 7, true)
	draw_arc(center, radius, -PI * 0.5, end, 64, color, 3, true)


func _tell_line(heading: Vector2, distance: float) -> void:
	var start := heading * hit_radius
	var tip := heading * maxf(hit_radius + 7, distance)
	draw_dashed_line(start, tip, TELL_INK, 6, 12, true, true)
	draw_dashed_line(start, tip, TELL_LIGHT, 2.5, 12, true, true)
	draw_circle(tip, 5, TELL_INK, true, -1, true)
	draw_circle(tip, 2.7, TELL_LIGHT, true, -1, true)


func _draw() -> void:
	if art == null:
		return
	if state == State.WINDUP:
		var progress: float = 1.0 - state_time / windup
		if attack == Attack.ERUPTION:
			var mark := to_local(aimed_at)
			draw_circle(mark, ERUPTION_RADIUS, Color(0.5, 0.14, 0.06, 0.32))
			_tell_arc(mark, ERUPTION_RADIUS, 1)
			_tell_arc(mark, maxf(2.0, ERUPTION_RADIUS * (1 - progress)), 1, Color("#ff9964"))
		elif attack == Attack.BELL:
			_tell_arc(Vector2.ZERO, BELL_INNER, 1)
			_tell_arc(Vector2.ZERO, BELL_OUTER, 1)
			_tell_arc(Vector2.ZERO, lerpf(BELL_INNER, BELL_OUTER, progress), 1, Color("#dfa572"))
		else:
			_tell_arc(Vector2.ZERO, hit_radius + 9.0, progress)
			var line_end: float = minf(reach, global_position.distance_to(aimed_at))
			if attack in [Attack.CRYSTAL, Attack.ANTLERS]:
				for ray: Vector2 in _fan():
					_tell_line(ray, reach)
			elif attack == Attack.FORK:
				for spread: float in [-FORK_ANGLE, FORK_ANGLE]:
					var heading := direction.rotated(spread)
					_tell_line(heading, reach)
			else:
				if attack == Attack.PIKE:
					line_end = reach + 20.0
				_tell_line(direction, line_end)
	elif impact_shown and attack == Attack.BELL and state == State.RECOVER and state_time > recovery - 0.28:
		var ring_fade := clampf((state_time - recovery + 0.28) / 0.28, 0.0, 1.0)
		draw_arc(Vector2.ZERO, BELL_OUTER, 0, TAU, 72, Color(0.94, 0.81, 0.57, ring_fade), 7, true)
	elif impact_shown and attack == Attack.ERUPTION and state == State.RECOVER and state_time > recovery - 0.36:
		var mark := to_local(aimed_at)
		var fade := Color("#ffac53")
		fade.a = 1.0 - (recovery - state_time) / 0.36
		for i: int in 8:
			var p: Vector2 = mark + Vector2.RIGHT.rotated(TAU * i / 8) * 55.0
			draw_colored_polygon(PackedVector2Array([p + Vector2(-14, 3), p + Vector2(6, -42), p + Vector2(15, 3)]), fade)
	if health < max_health or (engaged and (BOSS_NAMES.has(kind) or threat > 0)):
		var width: float = 104.0 if BOSS_NAMES.has(kind) else 46.0
		var bar_pos := Vector2(-width * 0.5, -hit_radius - 27.0)
		if kind in [&"fen_matriarch", &"cinder_stag", &"glasswing"]:
			bar_pos.y = -107.0 # Clear the crown and raised primaries.
		if BOSS_NAMES.has(kind):
			var title: String = BOSS_NAMES[kind]
			var font := FieldLedger.HEADING
			var label_width := ceilf(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x) + 16
			var plate := Rect2(-label_width * 0.5, bar_pos.y - 32, label_width, 28)
			draw_rect(plate, Color("#29252a"))
			draw_rect(plate, Color("#b29266"), false, 1.5)
			draw_string(font, Vector2(plate.position.x, plate.end.y - 6), title, HORIZONTAL_ALIGNMENT_CENTER, label_width, 21, Color("#fff3d4"))
		draw_rect(Rect2(bar_pos - Vector2(2, 2), Vector2(width + 4, 9)), Color("#1e2730"))
		draw_rect(Rect2(bar_pos, Vector2(width * health / max_health, 5)), Color("#ff8b6f"))
		for i: int in threat:
			draw_rect(Rect2(bar_pos + Vector2(6 * i, -5), Vector2(4, 2)), Color("#e0aa63"))
	if stolen_item != null:
		var marker := Vector2(0, -hit_radius - 48.0)
		draw_circle(marker, 17.0, Color("#24332f"))
		draw_arc(marker, 17.0, 0.0, TAU, 28, Color("#f4cd76"), 2.5, true)
		var icon: Texture2D = get_node("/root/ItemIcons").get_icon(stolen_item.item_ID)
		if icon != null:
			var fitted: Vector2 = icon.get_size() * (27.0 / maxf(icon.get_width(), icon.get_height()))
			draw_texture_rect(icon, Rect2(marker - fitted * 0.5, fitted), false)
