extends Node2D

## A single expedition connects the streamed countryside, the three waystones and the final fight.
const STONE_NAMES := ["Reed Waystone", "Frost Waystone", "Flint Waystone"]
const INTERACT_RANGE := 164.0
enum Opening { FIND_MARA, FIND_FUSE, REPAIR_RECEIVER, ON_AIR }
const ENCOUNTERS := [
	[0, 0.37, 100, &"wolf"], [0, 0.48, -220, &"spider"],
	[1, 0.04, 240, &"marsh_flower"], [1, 0.35, -185, &"marsh_flower"],
	[2, -0.22, -90, &"ice_spirit"], [2, 0.16, -220, &"arctic_spider"],
	[2, 0.39, 200, &"arctic_wolf"], [3, -0.32, 90, &"rock_beetle"],
	[3, 0.12, -180, &"rocky_spider"], [3, 0.36, 180, &"rocky_wolf"],
]
const SUPPLIES := [
	[0, 0.12, -20, &"salted_jerky"], [0, 0.24, 28, &"soda_can"],
	[0, 0.46, 15, &"fresh_meat"], [1, -0.28, 54, &"wild_berries"],
	[1, 0.08, -48, &"fresh_meat"], [1, 0.30, 65, &"frozen_berry"],
	[2, -0.31, 56, &"red_button"], [2, 0.19, 21, &"salted_jerky"],
	[2, 0.46, -44, &"fresh_meat"], [3, -0.17, 44, &"soda_can"],
	[3, 0.17, 48, &"fresh_meat"], [3, 0.42, 32, &"red_button"],
	[4, -0.28, -12, &"fresh_meat"], [4, -0.14, 56, &"soda_can"],
]

@onready var player: ExpeditionPlayer = $Player
@onready var world: WorldStreamer = $WorldStreamer
@onready var hotbar: CanvasItem = $"User interface/InventoryScreen"
var combat := ExpeditionCombat.new()
var hud := ExpeditionHUD.new()
var sound := TrailAudio.new()
var atmosphere := TrailAtmosphere.new()
var _stones: Array[TrailLandmark] = []
var _caches: Array[TrailLandmark] = []
var _guide: TrailLandmark
var _medic: TrailLandmark
var _beacon: TrailLandmark
var _case: TrailLandmark
var _receiver: TrailLandmark
var _opening: Opening = Opening.FIND_MARA
var _marked: TrailLandmark
var _boss: Node2D
var _progress: int = 0
var _medic_supplied: bool = false
var _kills: int = 0
var _time: float = 0.0
var _last_hp: float = 100.0
var _encounter_rng: RandomNumberGenerator
var _loot_rng: RandomNumberGenerator


func _ready() -> void:
	_encounter_rng = world.world_seed.make_rng("expedition_encounters")
	_loot_rng = world.world_seed.make_rng("expedition_drops")
	player.seed_consumables(world.seed_value)
	hud.seed_value = world.seed_value
	player.global_position = ExpeditionRoute.point(0, world.seed_value)
	add_child(combat)
	combat.setup(player)
	combat.encounters_awake = false
	add_child(sound)
	sound.follow(player)
	add_child(atmosphere)
	atmosphere.setup(player, $Player/Camera2D)
	$"User interface".add_child(hud)
	hud.action_requested.connect(_menu_action)
	hud.pause_requested.connect(_toggle_pause)
	player.shot_fired.connect(_shoot)
	player.pulse_requested.connect(_pulse)
	player.died.connect(_finish.bind(false))
	player.notice.connect(hud.notify)
	combat.enemy_defeated.connect(_enemy_down)
	_populate()
	_update_hud()
	_set_screen(ExpeditionHUD.Screen.TITLE)


func _populate() -> void:
	var survey_line := SurveyLine.new()
	add_child(survey_line)
	survey_line.setup(world.seed_value)
	_guide = _landmark(TrailLandmark.Kind.GUIDE, player.global_position + Vector2(108, -40))
	_case = _landmark(TrailLandmark.Kind.FUSE_CASE, _trail_position(0, 0.17, 35))
	_receiver = _landmark(TrailLandmark.Kind.RECEIVER, _trail_position(0, 0.38, -40))
	for stage: int in range(1, 4):
		var stone := _landmark(TrailLandmark.Kind.STONE, ExpeditionRoute.point(stage, world.seed_value))
		stone.number = stage
		_stones.append(stone)
	_medic = _landmark(TrailLandmark.Kind.MEDIC, _trail_position(2, -0.22, 50))
	_beacon = _landmark(TrailLandmark.Kind.BEACON, ExpeditionRoute.point(4, world.seed_value))
	for entry: Array in ENCOUNTERS:
		var at := _trail_position(entry[0], entry[1], entry[2])
		at += Vector2(_encounter_rng.randf_range(-100, 100), _encounter_rng.randf_range(-65, 65))
		combat.spawn_enemy(entry[3], at)
	for entry: Array in SUPPLIES:
		player.inventory.spawn_pickup(entry[3], _trail_position(entry[0], entry[1], entry[2]))
	_place_caches()


func _place_caches() -> void:
	var rng := world.world_seed.make_rng("field_caches")
	for stage: int in [0, 3]:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var at := _trail_position(stage, rng.randf_range(0.26, 0.38), side * rng.randf_range(295.0, 460.0))
		# Move a cache toward the dry trail if the seed places a lake on its site.
		var trail_y := ExpeditionRoute.center_y(at.x, world.seed_value)
		while world.generator.sample_biome(Vector2i((at / ExpeditionRoute.TILE_SIZE).floor())) == BiomeData.Biome.WATER:
			at.y = move_toward(at.y, trail_y, 64.0)
		_caches.append(_landmark(TrailLandmark.Kind.CACHE, at))
		combat.spawn_enemy(&"dwarf_thief", at + Vector2(40, side * 155))


func _landmark(kind: TrailLandmark.Kind, at: Vector2) -> TrailLandmark:
	var mark := TrailLandmark.new()
	mark.kind = kind
	mark.position = at
	add_child(mark)
	if kind in [TrailLandmark.Kind.GUIDE, TrailLandmark.Kind.MEDIC]:
		mark.signal_lamp = atmosphere.add_lamp(mark, Vector2(32, -49), 1.65, Color("#ffd18b"), 0.54)
	elif kind in [TrailLandmark.Kind.STONE, TrailLandmark.Kind.BEACON, TrailLandmark.Kind.RECEIVER]:
		mark.signal_lamp = atmosphere.add_lamp(mark, Vector2(0, -55), 2.4, Color("#e8bf83"), 0.62)
		mark.signal_lamp.enabled = false
	return mark


func _trail_position(stage: int, fraction: float, side: float) -> Vector2:
	var from := ExpeditionRoute.point(stage, world.seed_value)
	var next_stage := stage + (1 if fraction >= 0 else -1)
	var to := ExpeditionRoute.point(next_stage, world.seed_value)
	var x := lerpf(from.x, to.x, absf(fraction))
	return Vector2(x, ExpeditionRoute.center_y(x, world.seed_value) + side)


func _physics_process(delta: float) -> void:
	_time += delta
	player.region = ExpeditionRoute.region_at(player.global_position, world.seed_value)
	# The camp is quiet while the player learns the controls. The wilderness beyond it is live.
	if not combat.encounters_awake and player.position.distance_to(_receiver.position) > 720 and player.position.x > _receiver.position.x:
		combat.encounters_awake = true
	if _last_hp - player.hp >= 4.0:
		hud.damage_flash = 1.0
		sound.cue(&"hurt")
	_last_hp = player.hp
	_update_hud()


func _objective() -> Node2D:
	match _opening:
		Opening.FIND_MARA: return _guide
		Opening.FIND_FUSE: return _case
		Opening.REPAIR_RECEIVER: return _receiver
	if _progress == 1 and not _medic_supplied:
		return _medic
	if _progress < _stones.size():
		return _stones[_progress]
	return _boss if is_instance_valid(_boss) else _beacon


func _lead(target: Node2D) -> String:
	if target == _guide: return "Speak to Mara"
	if target == _case: return "Find the brass fuse"
	if target == _receiver: return "Repair the field receiver"
	if target == _medic: return "Find Ivo's snow shelter"
	if target == _beacon: return "Call the kiln crew"
	if target == _boss: return "Defeat the Lava Golem"
	return "Light the " + STONE_NAMES[_progress]


func _update_hud() -> void:
	hud.hp = player.hp
	hud.max_hp = player.max_hp
	hud.region = player.region
	hud.stones = _progress
	hud.elapsed = _time
	hud.kills = _kills
	hud.status = player.get_status_text()
	var target := _objective()
	var marker := target as TrailLandmark
	if marker != _marked:
		if _marked != null:
			_marked.is_objective = false
		_marked = marker
		if _marked != null:
			_marked.is_objective = true
	hud.mission = "Bring the two kiln survivors home" if _opening == Opening.ON_AIR else "Find the missing survey crew"
	hud.destination = _lead(target)
	hud.bearing = target.global_position - player.global_position
	var near := _nearby()
	if near == _guide:
		hud.prompt = "E   ·   Speak to Mara"
	elif near == _case:
		hud.prompt = "E   ·   Search the technician's case"
	elif near == _receiver:
		hud.prompt = "E   ·   Fit brass fuse" if _opening == Opening.REPAIR_RECEIVER else "E   ·   Examine receiver"
	elif near == _medic:
		hud.prompt = "E   ·   Talk to Ivo"
	elif near == _beacon:
		hud.prompt = "E   ·   Call the kiln crew" if _progress == 3 else "The beacon needs three lit waystones"
	elif near != null and near.kind == TrailLandmark.Kind.CACHE:
		hud.prompt = "E   ·   Open field cache"
	elif near != null and not near.lit:
		hud.prompt = "E   ·   Light " + STONE_NAMES[_progress] if near == target else hud.destination
	else:
		hud.prompt = ""


func _nearby() -> TrailLandmark:
	var closest := INTERACT_RANGE * INTERACT_RANGE
	var objective := _objective() as TrailLandmark
	if objective != null and player.position.distance_squared_to(objective.position) < closest:
		return objective
	var nearest: TrailLandmark
	var candidates: Array[TrailLandmark] = [_guide, _medic, _receiver]
	if not _case.lit:
		candidates.append(_case)
	if not is_instance_valid(_boss):
		candidates.append(_beacon)
	for stone: TrailLandmark in _stones:
		if not stone.lit:
			candidates.append(stone)
	for cache: TrailLandmark in _caches:
		if not cache.lit:
			candidates.append(cache)
	for landmark: TrailLandmark in candidates:
		var distance := player.global_position.distance_squared_to(landmark.global_position)
		if distance < closest:
			nearest = landmark
			closest = distance
	return nearest


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_E and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		interact()


func interact() -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	var near := _nearby()
	if near == null:
		return
	if near == _guide:
		if _opening == Opening.FIND_MARA:
			_opening = Opening.FIND_FUSE
			hud.journal_notes.append("Mara heard two voices. Look for a fuse in the tagged case.")
		match _opening:
			Opening.FIND_FUSE:
				_dialogue("Mara", "Two of my crew never came back. Last night I heard knocking on the line. Follow the orange tags east. There's a brass fuse in the technician's case. Fit it to the receiver by the tall aerial.")
			Opening.REPAIR_RECEIVER:
				_dialogue("Mara", "That's the fuse. Take it to the receiver under the crooked aerial. I'll listen from here.")
			Opening.ON_AIR:
				_dialogue("Mara", "I heard them too. Keep the line open. Your field journal has the last lead.")
	elif near == _case:
		if _opening == Opening.FIND_FUSE:
			_opening = Opening.REPAIR_RECEIVER
			near.lit = true
			hud.journal_notes.append("Brass fuse recovered. Fit it to the field receiver.")
			sound.cue(&"supply")
			_dialogue("Technician's case", "One fuse is still wrapped in wax paper. You tuck it into your coat. A wire runs east from this case to the receiver with the crooked aerial.")
		else:
			_dialogue("Technician's case", "A brass fuse rattles inside. The owner stitched Mara's name into the flap. Her lantern is burning back at camp.")
	elif near == _receiver:
		if _opening == Opening.REPAIR_RECEIVER:
			_opening = Opening.ON_AIR
			_light(near)
			combat.encounters_awake = true
			hud.journal_notes.append("Two survivors at the kiln. The Reed Waystone is first.")
			sound.cue(&"stone")
			_dialogue("Field receiver", "The fuse catches. Two voices cut through the hiss. “We're in the kiln. The thing outside follows the beacon. Light the three waystones so we can see a way out.” The first lamp on the dial reads REED.")
		elif _opening == Opening.ON_AIR:
			_dialogue("Field receiver", "The kiln crew are still on the line. Each lit waystone carries the signal farther east.")
		else:
			_dialogue("Field receiver", "The fuse socket is empty. Follow the orange tags back toward Mara and the technician's case.")
	elif near == _medic:
		if _progress == 1 and not _medic_supplied:
			_medic_supplied = true
			player.inventory.spawn_pickup(&"fresh_meat", _medic.position + Vector2(66, 24))
			hud.journal_notes.append("Ivo gave you the shutter key. Unlock the Frost Waystone.")
			_dialogue("Ivo", "I locked the frost lamp when the glass began to crack. Take my shutter key. The lamp stands just east of here. There's meat beside my lantern if you need it.")
		elif not _medic_supplied:
			_dialogue("Ivo", "I've watched this line all night. When the Reed light comes on, I'll know the kiln crew can hear us.")
		else:
			_dialogue("Ivo", "When something moves under the ash, watch your boots. The ground glows just before the rock comes through.")
	elif near.kind == TrailLandmark.Kind.CACHE:
		near.lit = true
		player.inventory.spawn_pickup(&"fresh_meat", near.position + Vector2(-40, 35))
		player.inventory.spawn_pickup(&"soda_can", near.position + Vector2(46, 22))
		hud.notify("Field cache opened")
		sound.cue(&"supply")
	elif _progress < 3 and near == _stones[_progress] and near == _objective():
		_light(near)
		_progress += 1
		match _progress:
			1:
				hud.journal_notes.append("Reed is lit. Find Ivo at the shelter before Frost.")
				hud.notify("Reed answers. A medic's lamp burns in the snow.")
			2:
				hud.notify("The shutter swings open. Follow the tags into the quarry.")
			3:
				hud.journal_notes.append("All three lights are up. Call the crew at the Lava Beacon.")
				hud.notify("Three lights. Take the line to the kiln.")
		sound.cue(&"stone")
	elif near == _beacon and _progress == 3 and not is_instance_valid(_boss):
		_light(_beacon)
		_boss = combat.spawn_enemy(&"lava_golem", _beacon.position + Vector2(370, -90))
		sound.cue(&"challenge")
		hud.notify("The golem stirs. Watch for glowing ground.")
	_update_hud()


func _light(landmark: TrailLandmark) -> void:
	landmark.lit = true
	if landmark.signal_lamp != null:
		landmark.signal_lamp.enabled = true
	landmark.queue_redraw()


func _shoot(origin: Vector2, direction: Vector2) -> void:
	combat.fire_player(origin, direction)
	sound.cue(&"shot")


func _pulse(center: Vector2) -> void:
	combat.clear_nearby_projectiles(center, 360.0)
	sound.cue(&"supply")


func _enemy_down(kind: StringName, at: Vector2) -> void:
	_kills += 1
	if kind == &"lava_golem":
		_finish(true)
	elif kind != &"dwarf_thief" and _loot_rng.randf() < 0.56:
		player.inventory.spawn_pickup(&"fresh_meat" if _loot_rng.randf() < 0.68 else &"wild_berries", at)


func _dialogue(speaker: String, words: String) -> void:
	_set_screen(ExpeditionHUD.Screen.DIALOGUE)
	hud.talk(speaker, words)


func _toggle_pause() -> void:
	_set_screen(ExpeditionHUD.Screen.PAUSE if hud.screen == ExpeditionHUD.Screen.PLAY else ExpeditionHUD.Screen.PLAY)


func _menu_action() -> void:
	if hud.screen in [ExpeditionHUD.Screen.DEFEAT, ExpeditionHUD.Screen.VICTORY]:
		get_tree().paused = false
		get_tree().reload_current_scene()
	else:
		_set_screen(ExpeditionHUD.Screen.PLAY)


func _set_screen(screen: ExpeditionHUD.Screen) -> void:
	sound.set_exploring(screen == ExpeditionHUD.Screen.PLAY)
	get_tree().paused = screen != ExpeditionHUD.Screen.PLAY
	hotbar.visible = screen == ExpeditionHUD.Screen.PLAY
	hud.show_screen(screen)


func _finish(won: bool) -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	_update_hud()
	sound.cue(&"win" if won else &"loss")
	_set_screen(ExpeditionHUD.Screen.VICTORY if won else ExpeditionHUD.Screen.DEFEAT)
