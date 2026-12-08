extends Node2D

## Evidence along the survey line is optional. Only recovering the arm ends the search.
const STONE_NAMES := ["Reed Waystone", "Frost Waystone", "Flint Waystone"]
const INTERACT_RANGE := 164.0
const ENCOUNTERS := [
	[0, 0.37, 100, &"wolf"], [0, 0.48, -220, &"spider"],
	[1, 0.04, 240, &"marsh_flower"], [1, 0.35, -185, &"marsh_flower"],
	[2, -0.22, -90, &"ice_spirit"], [2, 0.16, -220, &"arctic_spider"],
	[2, 0.39, 200, &"arctic_wolf"], [3, -0.32, 90, &"rock_beetle"],
	[3, 0.12, -180, &"rocky_spider"], [3, 0.36, 180, &"rocky_wolf"],
	[4, -0.32, 235, &"lava_spirit"],
]
const SUPPLIES := [
	[0, 0.12, -20, &"salted_jerky"], [0, 0.24, 28, &"soda_can"],
	[0, 0.46, 15, &"fresh_meat"], [1, -0.28, 54, &"carrot"],
	[1, 0.08, -48, &"fresh_meat"], [1, 0.30, 65, &"frozen_berry"],
	[2, -0.31, 56, &"red_button"], [2, 0.19, 21, &"salted_jerky"],
	[2, 0.46, -44, &"fresh_meat"], [3, -0.17, 44, &"soda_can"],
	[3, 0.17, 48, &"fresh_meat"], [3, 0.42, 32, &"red_button"],
	[3, 0.41, -48, &"dragon_fruit"], [4, -0.28, -12, &"fresh_meat"], [4, -0.22, 65, &"dragon_fruit"], [4, -0.14, 56, &"soda_can"],
]

@onready var player: ExpeditionPlayer = $Player
@onready var world: WorldStreamer = $WorldStreamer
@onready var hotbar: CanvasItem = $"User interface/InventoryScreen"
var combat := ExpeditionCombat.new()
var hud := ExpeditionHUD.new()
var sound := TrailAudio.new()
var atmosphere := TrailAtmosphere.new()
var field := ExpeditionField.new()
var _kiln: EncounterRoom
var _stones: Array[TrailLandmark] = []
var _caches: Array[TrailLandmark] = []
var _guide: TrailLandmark
var _medic: TrailLandmark
var _remains: TrailLandmark
var _case: TrailLandmark
var _receiver: TrailLandmark
var _shelters: Dictionary[Vector2i, SurveyShelter] = {}
var _remaining_provisions: Dictionary[Vector2i, int] = {}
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
	player.bind_terrain(world.sample_surface, world.current_at)
	add_child(combat)
	combat.setup(player, world.sample_surface)
	combat.encounters_awake = false
	add_child(sound)
	sound.follow(player)
	add_child(atmosphere)
	atmosphere.setup(player, $Player/Camera2D, world.world_seed)
	atmosphere.rock_landed.connect(combat.rock_landed)
	$"User interface".add_child(hud)
	hud.action_requested.connect(_menu_action)
	hud.pause_requested.connect(_toggle_pause)
	player.shot_fired.connect(_shoot)
	player.pulse_requested.connect(_pulse)
	player.died.connect(_finish.bind(false))
	player.notice.connect(hud.notify)
	combat.enemy_defeated.connect(_enemy_down)
	_populate()
	world.chunk_loaded.connect(_load_shelter)
	world.chunk_unloaded.connect(_unload_shelter)
	for coord: Vector2i in world.get_loaded_chunks():
		_load_shelter(coord)
	_update_hud()
	_set_screen(ExpeditionHUD.Screen.TITLE)


func _populate() -> void:
	add_child(field)
	field.setup(world)
	_kiln = world.generator.rooms.back()
	atmosphere.set_kiln(_kiln)
	var survey_line := SurveyLine.new()
	add_child(survey_line)
	survey_line.setup(world.seed_value, world.generator.rooms)
	_guide = _landmark(TrailLandmark.Kind.GUIDE, player.global_position + Vector2(-72, -45))
	var report_x := world.generator.rooms[0].exit.x + 125.0
	_case = _landmark(TrailLandmark.Kind.FIELD_CASE, Vector2(report_x, ExpeditionRoute.center_y(report_x, world.seed_value) + 32.0))
	_receiver = _landmark(TrailLandmark.Kind.RECEIVER, _trail_position(1, -0.26, -40))
	for stage: int in range(1, 4):
		var stone := _landmark(TrailLandmark.Kind.STONE, ExpeditionRoute.point(stage, world.seed_value))
		stone.number = stage
		_stones.append(stone)
	_medic = _landmark(TrailLandmark.Kind.MEDIC, _trail_position(2, -0.22, 50))
	_remains = _landmark(TrailLandmark.Kind.REMAINS, _kiln.exit)
	for room: EncounterRoom in world.generator.rooms:
		var foe: StringName
		match room.kind:
			&"reed_ford": foe = &"wolf" if room == world.generator.rooms.front() else &"marsh_flower"
			&"supply_hut": foe = &"dwarf_thief"
			&"quarry_yard":
				foe = &"rock_beetle"
				# The abandoned trolley has a ward for the kiln. The beetle patrols it.
				var cart := room.hazard.move_toward(room.exit, 82.0)
				player.inventory.spawn_pickup(&"dragon_fruit", cart)
			_: continue
		combat.spawn_enemy(foe, room.guard_post - ExpeditionCombat.Enemy.FOOT_OFFSET, 255.0)
	for entry: Array in ENCOUNTERS:
		var at := _trail_position(entry[0], entry[1], entry[2])
		at += Vector2(_encounter_rng.randf_range(-100, 100), _encounter_rng.randf_range(-65, 65))
		if not _near_room(at, 600.0) and at.x < _kiln.entrance.x:
			combat.spawn_enemy(entry[3], at)
	for entry: Array in SUPPLIES:
		var at := _trail_position(entry[0], entry[1], entry[2])
		if not _near_room(at, 60.0) and at.x < _kiln.entrance.x:
			player.inventory.spawn_pickup(entry[3], at)
	_place_caches()


func _near_room(at: Vector2, margin: float) -> bool:
	for room: EncounterRoom in world.generator.rooms:
		if room.bounds.grow(margin).has_point(at):
			return true
	return false


func _place_caches() -> void:
	var rng := world.world_seed.make_rng("field_caches")
	for stage: int in [0, 3]:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var at := _trail_position(stage, rng.randf_range(0.26, 0.38), side * rng.randf_range(295.0, 460.0))
		# Try a short run of sites on both banks before falling back to a known trail station.
		var station := ExpeditionRoute.point(stage, world.seed_value)
		for step: int in 10:
			if world.sample_surface(at) not in BiomeData.WET and world.sample_surface(at) != BiomeData.Biome.MOLTEN:
				break
			at = at.move_toward(station, 80.0)
		if world.sample_surface(at) in BiomeData.WET or world.sample_surface(at) == BiomeData.Biome.MOLTEN:
			at = station + Vector2(0, 100)
		_caches.append(_landmark(TrailLandmark.Kind.CACHE, at))
		if not _near_room(at, 300.0):
			combat.spawn_enemy(&"dwarf_thief", at + Vector2(40, side * 155), 300.0)


func _landmark(kind: TrailLandmark.Kind, at: Vector2) -> TrailLandmark:
	var mark := TrailLandmark.new()
	mark.kind = kind
	mark.position = at
	add_child(mark)
	if kind in [TrailLandmark.Kind.GUIDE, TrailLandmark.Kind.MEDIC]:
		mark.signal_lamp = atmosphere.add_lamp(mark, Vector2(32, -49), 1.65, Color("#ffd18b"), 0.54)
	elif kind in [TrailLandmark.Kind.STONE, TrailLandmark.Kind.RECEIVER]:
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
	if not combat.encounters_awake and player.position.distance_to(ExpeditionRoute.SPAWN) > 225.0:
		combat.encounters_awake = true
	if _last_hp - player.hp >= 4.0:
		hud.damage_flash = 1.0
		sound.cue(&"hurt")
	_last_hp = player.hp
	_update_hud()


func _update_hud() -> void:
	hud.hp = player.hp
	hud.max_hp = player.max_hp
	hud.region = player.region
	hud.visited_regions |= 1 << player.region
	hud.stones = _progress
	hud.elapsed = _time
	hud.kills = _kills
	hud.status = player.get_status_text()
	hud.mission = "Find your missing arm"
	hud.field_sign = field.arrival_hint(player.position)
	var shelter := _local_shelter()
	atmosphere.under_roof = shelter != null or field.is_sheltered(player.position)
	hud.sheltered = atmosphere.under_roof
	var store := field.room_at_store(player.position)
	if store != null:
		hud.prompt = "E   ·   Take rations from the locker" if field.supplies_left(store) > 0 else "Locker empty"
		return
	if shelter != null and not shelter.searched:
		hud.prompt = "E   ·   Search the abandoned shelter"
		return
	var near := _nearby()
	if near == null:
		hud.prompt = ""
		return
	match near.kind:
		TrailLandmark.Kind.GUIDE: hud.prompt = "E   ·   Speak to Mara"
		TrailLandmark.Kind.MEDIC: hud.prompt = "E   ·   Talk to Ivo"
		TrailLandmark.Kind.FIELD_CASE: hud.prompt = "E   ·   Read the field report"
		TrailLandmark.Kind.RECEIVER: hud.prompt = "E   ·   Tune the field receiver"
		TrailLandmark.Kind.REMAINS: hud.prompt = "E   ·   Free your arm from the winch"
		TrailLandmark.Kind.CACHE: hud.prompt = "E   ·   Open field cache"
		TrailLandmark.Kind.STONE: hud.prompt = "E   ·   Light the " + STONE_NAMES[near.number - 1]


func _nearby() -> TrailLandmark:
	var closest := INTERACT_RANGE * INTERACT_RANGE
	var nearest: TrailLandmark
	var candidates: Array[TrailLandmark] = [_guide, _medic, _receiver, _case, _remains]
	candidates.append_array(_stones)
	candidates.append_array(_caches)
	for landmark: TrailLandmark in candidates:
		if landmark.lit and landmark.kind in [TrailLandmark.Kind.STONE, TrailLandmark.Kind.CACHE]:
			continue
		var distance := player.global_position.distance_squared_to(landmark.global_position)
		if landmark == _remains and distance > 85.0 * 85.0:
			continue
		if distance < closest:
			nearest = landmark
			closest = distance
	return nearest


func _load_shelter(coord: Vector2i) -> void:
	var site := SurveyShelter.site_for(world, coord)
	if not site.is_finite() or _near_room(site, 110.0):
		return
	var shelter := SurveyShelter.new()
	shelter.position = to_local(site)
	shelter.searched = _remaining_provisions.get(coord, 3) == 0
	shelter.coord = coord
	var region := ExpeditionRoute.region_at(site, world.seed_value)
	shelter.facade = 2 if region == 2 else posmod(coord.x + coord.y, 2)
	shelter.trail_to_south = site.y < ExpeditionRoute.center_y(site.x, world.seed_value)
	shelter.explorer = player
	add_child(shelter)
	_shelters[coord] = shelter


func _unload_shelter(coord: Vector2i) -> void:
	var shelter: SurveyShelter = _shelters.get(coord)
	if shelter != null:
		_shelters.erase(coord)
		shelter.queue_free()


func _local_shelter() -> SurveyShelter:
	var point := world.dual_grid.to_local(player.global_position)
	var tile := ChunkGenerator.world_pos_to_tile(point, world.dual_grid.tile_set.tile_size)
	var coord := ChunkGenerator.tile_to_chunk(tile, world.chunk_size)
	var shelter: SurveyShelter = _shelters.get(coord)
	if shelter != null and shelter.contains(player.global_position):
		return shelter
	return null


func _record(note: String) -> void:
	if not hud.journal_notes.has(note):
		hud.journal_notes.append(note)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_E and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		interact()


func interact() -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	var store := field.room_at_store(player.position)
	if store != null:
		if field.supplies_left(store) > 0:
			hud.notify(field.take_provisions(store, player.inventory))
			_update_hud()
		return
	var shelter := _local_shelter()
	if shelter != null and not shelter.searched:
		_take_provisions(shelter)
		_update_hud()
		return
	var near := _nearby()
	if near == null:
		return
	match near.kind:
		TrailLandmark.Kind.GUIDE:
			_record("Mara follows orange ropes to shelter. Pale gravel under water means I can wade.")
			_dialogue("Mara", "The animal went east with your arm. See the pale gravel? You can wade there. When the road forks, follow the orange tags for shelter. Both trails meet again on the far side.")
		TrailLandmark.Kind.FIELD_CASE:
			_record("The field report shows a ruined kiln with a broken winch. Bandage scraps snagged on its cable.")
			_dialogue("Field report", "A surveyor sketched a sheared winch on a brick kiln. The cable runs down the approach. Several strands caught in it match the cloth on your shoulder.")
		TrailLandmark.Kind.RECEIVER:
			_light(near)
			var side := "north" if _kiln.exit.y < ExpeditionRoute.center_y(_kiln.exit.x, world.seed_value) else "south"
			var bearing := "%s, %s of the survey road" % [_kiln.approach_name, side]
			_record("The radio places the kiln at " + bearing + ". Follow the frayed cable off the road.")
			_dialogue("Field receiver", "The last call repeats. “Winch crew, last sighting at %s. Follow the frayed cable. There's a sleeve still hanging off the drum.”" % bearing)
		TrailLandmark.Kind.MEDIC:
			if not _medic_supplied:
				_medic_supplied = true
				player.inventory.spawn_pickup(&"fresh_meat", near.position + Vector2(66, 24))
			_record("Ivo watches the shadows on the kiln floor. Cross after the rock lands, or take the covered siding.")
			_dialogue("Ivo", "Hear the stone roll off the kiln roof? It lands in the same cut. Watch the shadow, wait for the dust, then cross. The crew used the covered siding to carry patients. Take some meat for the bleeding.")
		TrailLandmark.Kind.CACHE:
			_light(near)
			player.inventory.spawn_pickup(&"fresh_meat", near.position + Vector2(-40, 35))
			player.inventory.spawn_pickup(&"soda_can", near.position + Vector2(46, 22))
			hud.notify("Field cache opened")
			sound.cue(&"supply")
		TrailLandmark.Kind.STONE:
			_light(near)
			_progress += 1
			var stone_name: String = STONE_NAMES[near.number - 1]
			_record(stone_name + " is lit. I can recognise this crossing on my way back.")
			hud.notify(stone_name + " lit")
			sound.cue(&"stone")
		TrailLandmark.Kind.REMAINS:
			_record("I recognised my sleeve at the ruined kiln. The search is over.")
			_finish(true)
			return
	_update_hud()


## Two slots belong to each locker. Only changed lockers need state outside loaded chunks.
func _take_provisions(shelter: SurveyShelter) -> void:
	var remaining: int = _remaining_provisions.get(shelter.coord, 3)
	var region := ExpeditionRoute.region_at(shelter.global_position, world.seed_value)
	var regional: Array[StringName] = [&"salted_jerky", &"carrot", &"frozen_berry", &"dragon_fruit", &"soda_can"]
	var stores := world.world_seed.make_chunk_rng("shelter_provisions", shelter.coord)
	var food: StringName = &"fresh_meat" if stores.randf() < 0.6 else &"wild_berries"
	var contents: Array[StringName] = [regional[region], food]
	var packed := PackedStringArray()
	for slot: int in contents.size():
		var bit := 1 << slot
		if remaining & bit:
			var supply := Item.supply(contents[slot])
			if player.inventory.add_item(supply):
				remaining &= ~bit
				packed.append(supply.item_name)
	if packed.is_empty():
		hud.notify("Pack full. The supplies will keep here.")
		return
	_remaining_provisions[shelter.coord] = remaining
	shelter.searched = remaining == 0
	shelter.queue_redraw()
	_record("Survey huts have food. The painted arrow by each door points back toward the survey road.")
	hud.notify("Packed " + " and ".join(packed))
	sound.cue(&"supply")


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
	if kind != &"dwarf_thief" and _loot_rng.randf() < 0.56:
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
