extends Node2D

## A single expedition connects the streamed countryside, the three waystones and the final fight.
const STONE_NAMES := ["Reed Waystone", "Frost Waystone", "Flint Waystone"]
const INTERACT_RANGE := 164.0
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
var _stones: Array[TrailLandmark] = []
var _caches: Array[TrailLandmark] = []
var _guide: TrailLandmark
var _medic: TrailLandmark
var _beacon: TrailLandmark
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
	add_child(sound)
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
	_guide = _landmark(TrailLandmark.Kind.GUIDE, player.global_position + Vector2(108, -40))
	for stage: int in range(1, 4):
		var stone := _landmark(TrailLandmark.Kind.STONE, ExpeditionRoute.point(stage, world.seed_value))
		stone.number = stage
		_stones.append(stone)
	_medic = _landmark(TrailLandmark.Kind.MEDIC, _stones[1].position + Vector2(-190, 96))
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
	if _last_hp - player.hp >= 4.0:
		hud.damage_flash = 1.0
		sound.cue(&"hurt")
	_last_hp = player.hp
	_update_hud()


func _update_hud() -> void:
	hud.hp = player.hp
	hud.max_hp = player.max_hp
	hud.region = player.region
	hud.stones = _progress
	hud.elapsed = _time
	hud.kills = _kills
	hud.status = player.get_status_text()
	var target: Node2D
	if _progress < _stones.size():
		target = _stones[_progress]
		hud.destination = STONE_NAMES[_progress]
	elif is_instance_valid(_boss):
		target = _boss
		hud.destination = "Defeat the Lava Golem"
	else:
		target = _beacon
		hud.destination = "Signal at the Lava Beacon"
	hud.bearing = target.global_position - player.global_position
	var near := _nearby()
	if near == _guide:
		hud.prompt = "E   ·   Talk to the trail guide"
	elif near == _medic:
		hud.prompt = "E   ·   Talk to the field medic"
	elif near == _beacon:
		hud.prompt = "E   ·   Signal the Lava Golem" if _progress == 3 else "The beacon needs three lit waystones"
	elif near != null and near.kind == TrailLandmark.Kind.CACHE:
		hud.prompt = "E   ·   Open field cache"
	elif near != null and not near.lit:
		hud.prompt = "E   ·   Light " + STONE_NAMES[_progress] if near == target else "Follow the compass to the earlier waystone"
	else:
		hud.prompt = ""


func _nearby() -> TrailLandmark:
	var nearest: TrailLandmark
	var closest := INTERACT_RANGE * INTERACT_RANGE
	var candidates: Array[TrailLandmark] = [_guide, _medic]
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
		_dialogue("Trail guide", "East, past the reeds. Wake each stone with E.\nSave some blood for the golem. You can outrun a wolf.")
	elif near == _medic:
		if not _medic_supplied:
			_medic_supplied = true
			player.inventory.spawn_pickup(&"fresh_meat", _medic.position + Vector2(66, 24))
			_dialogue("Field medic", "Fresh meat, beside my lantern. Take it for the climb.\nWhen the golem marks the ground, move first. Then shoot.")
		else:
			_dialogue("Field medic", "Watch the ground under your boots.\nThe golem shows where the rock will break through.")
	elif near.kind == TrailLandmark.Kind.CACHE:
		near.lit = true
		player.inventory.spawn_pickup(&"fresh_meat", near.position + Vector2(-40, 35))
		player.inventory.spawn_pickup(&"soda_can", near.position + Vector2(46, 22))
		hud.notify("Field cache opened")
		sound.cue(&"supply")
	elif _progress < 3 and near == _stones[_progress]:
		near.lit = true
		hud.notify(STONE_NAMES[_progress] + " lit")
		_progress += 1
		sound.cue(&"stone")
	elif near == _beacon and _progress == 3 and not is_instance_valid(_boss):
		_beacon.lit = true
		_boss = combat.spawn_enemy(&"lava_golem", _beacon.position + Vector2(370, -90))
		sound.cue(&"challenge")
		hud.notify("The golem stirs. Watch for glowing ground.")
	_update_hud()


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
	get_tree().paused = screen != ExpeditionHUD.Screen.PLAY
	hotbar.visible = screen == ExpeditionHUD.Screen.PLAY
	hud.show_screen(screen)


func _finish(won: bool) -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	_update_hud()
	sound.cue(&"win" if won else &"loss")
	_set_screen(ExpeditionHUD.Screen.VICTORY if won else ExpeditionHUD.Screen.DEFEAT)
