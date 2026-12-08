extends Node2D

## Each survey sheet is playable on foot from any bearing. The field log survives a change of sheet.
const SAVE_INTERVAL := 12.0
const DISCOVERY_RADIUS := 350.0
const REACH := 96.0
const TRANSFER := &"ebb_next_sheet"
@onready var player: ExpeditionPlayer = $Player
@onready var world: WorldStreamer = $WorldStreamer
@onready var hotbar: CanvasItem = $"User interface/InventoryScreen"
var hud := ExpeditionHUD.new()
var combat := ExpeditionCombat.new()
var groups := SurveyGroups.new()
var underground := SurveyUnderground.new()
var sound := TrailAudio.new()
var atmosphere := TrailAtmosphere.new()
var assignment := SurveyAssignment.new()
var atlas: SurveyAtlas
var discovered: Dictionary = {}
var rumors: Dictionary = {}
var catalogue: Dictionary = {}
var stock_used: Dictionary = {}
var _taken_stock: Dictionary = {}
var _browsing_locker := -1
var _shelf := -1
var posts: Dictionary[int, SurveyPost] = {}
var pin := -1
var chapter := 1
var _root_seed: int
var _initial: Dictionary = {}
var _clues: Dictionary = {}
var _donations: Dictionary = {}
var _kills := 0
var _time := 0.0
var _last_hp := 100.0
var _group_time := 0.0
var _save_time := 0.0
var _active := false
var _ephemeral := false
var _auto_start := false
var _offer_training := false
var _site: SurveySite
var _at_cache := false
var _at_lab := false
var _at_rope := false
var _in_reach := false
var _scout: TrailLandmark
var _seed_arg := ""


func _enter_tree() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--ephemeral":
			_ephemeral = true
		if argument.begins_with("--seed="):
			_seed_arg = argument.trim_prefix("--seed=")
	var root := get_tree().root
	if root.has_meta(TRANSFER):
		_initial = root.get_meta(TRANSFER)
		root.remove_meta(TRANSFER)
		_auto_start = true
	elif not _ephemeral:
		_initial = FieldLog.read_slot()
		if _seed_arg.is_valid_int() and _initial.get("root_seed", 0) != _seed_arg.to_int():
			_initial = {}
	if _initial.has("seed"):
		get_node("WorldStreamer").set_meta("expedition_seed", int(_initial.seed))


func _ready() -> void:
	atlas = world.generator.atlas
	chapter = _initial.get("chapter", 1)
	_root_seed = _initial.get("root_seed", world.seed_value)
	assignment.setup(atlas, world.world_seed, chapter, _initial.get("previous_job", -1))
	assignment.restore(_initial.get("assignment", {}))
	var below_site: int = _initial.get("delve_site", -1)
	player.position = atlas.sites[below_site].position if below_site >= 0 and below_site < atlas.sites.size() else _initial.get("position", atlas.camp)
	player.region = world.generator.region_at(player.position)
	player.bind_terrain(world.sample_surface, world.current_at)
	player.seed_consumables(world.seed_value)
	if _initial.has("player"):
		player.restore_progression(_initial.player)
		player.set_chalk_mark(_initial.get("chalk", Vector2.INF))
		_offer_training = player.upgrade_points > 0
	add_child(combat)
	combat.setup(player, world.sample_surface)
	groups.setup(atlas, world.world_seed, combat, chapter)
	groups.restore(_initial.get("groups", {}))
	groups.guard_fell.connect(_guard_fell)
	add_child(sound)
	sound.follow(player)
	add_child(atmosphere)
	atmosphere.setup(player, $Player / Camera2D, world.world_seed)
	atmosphere.rock_landed.connect(combat.rock_landed)
	if assignment.job == SurveyAssignment.Job.ARM:
		var kiln := EncounterRoom.new()
		kiln.exit = assignment.target.position
		kiln.hazard = kiln.exit + Vector2(-125, -25)
		kiln.shelter = kiln.exit + SurveyPost.COVER
		kiln.bounds = Rect2(kiln.exit - Vector2(310, 305), Vector2(620, 610))
		atmosphere.set_kiln(kiln)
	discovered = _initial.get("discovered", {0: true})
	catalogue = _initial.get("catalogue", {})
	rumors = _initial.get("rumors", {})
	for neighbor: int in atlas.sites[0].neighbors:
		rumors[neighbor] = true
	stock_used = _initial.get("stock", {})
	_taken_stock = _initial.get("taken_stock", {})
	_clues = _initial.get("clues", {})
	_donations = _initial.get("donations", {})
	pin = _initial.get("pin", -1)
	_kills = _initial.get("kills", 0)
	_time = _initial.get("time", 0.0)
	_last_hp = player.hp
	_build_posts()
	underground.setup(self, world, player, combat, groups, atmosphere)
	underground.floors = _initial.get("floors", {})
	underground.restore_drops(_initial.get("drops", []))
	$"User interface".add_child(hud)
	hud.chapter = chapter
	hud.salvage = chapter > 1
	hud.seed_value = world.seed_value
	hud.has_resume = _initial.has("player") and not _auto_start
	hud.journal_notes = _initial.get("notes", PackedStringArray())
	hud.visited_regions = _initial.get("regions", 1)
	hud.bind_chart_ground(world.generator)
	hud.action_requested.connect(_menu_action)
	hud.pause_requested.connect(_toggle_journal)
	hud.interaction_requested.connect(interact)
	hud.map_requested.connect(_toggle_map)
	hud.site_pinned.connect(_pin_site)
	hud.upgrades_requested.connect(_toggle_training)
	hud.upgrade_chosen.connect(_choose_upgrade)
	hud.continue_requested.connect(_continue_chart)
	hud.fresh_requested.connect(_fresh_chart)
	player.upgrade_available.connect(_training_earned)
	player.shot_fired.connect(_shoot)
	player.pulse_requested.connect(_pulse)
	player.notice.connect(hud.notify)
	player.died.connect(_finish.bind(false))
	underground.relic_recovered.connect(_relic_recovered)
	underground.guard_fell.connect(_cave_guard_fell)
	underground.changed.connect(_space_changed)
	if below_site >= 0 and below_site < atlas.sites.size():
		underground.enter(atlas.sites[below_site], maxi(1, _initial.get("depth", 1)))
		player.position = _initial.get("position", underground.floor_node.entry_position())
		player.reset_physics_interpolation()
		$Player / Camera2D.reset_smoothing()
	_update_hud()
	_screen(ExpeditionHUD.Screen.TITLE)
	if _auto_start:
		_menu_action()


func _build_posts() -> void:
	for site: SurveySite in atlas.sites:
		var post := SurveyPost.new()
		post.configure(site, site == assignment.target and assignment.job != SurveyAssignment.Job.RADIO)
		if site.id == 0:
			for next: int in site.neighbors:
				post.bearings.append(site.position.direction_to(atlas.sites[next].position))
		add_child(post)
		posts[site.id] = post
		_refresh_post(site)
		if site == assignment.target and assignment.job == SurveyAssignment.Job.ARM:
			var cuff := TrailLandmark.new()
			cuff.kind = TrailLandmark.Kind.CUFF
			cuff.position = Vector2(8, 6)
			post.add_child(cuff)
		if site.kind in [&"camp", &"refuge"]:
			var keeper := TrailLandmark.new()
			keeper.kind = TrailLandmark.Kind.GUIDE if site.id == 0 else TrailLandmark.Kind.MEDIC
			keeper.position = Vector2(-30, 22)
			post.add_child(keeper)
		if site.kind in [&"refuge", &"camp", &"relay"]:
			atmosphere.add_lamp(post, Vector2(-45, -35), 1.6, Color("#efc491"), 0.55)
	_scout = TrailLandmark.new()
	_scout.kind = TrailLandmark.Kind.MEDIC
	_scout.modulate = Color("#d0b38b")
	_scout.position = player.position + Vector2(-54, 0)
	add_child(_scout)
	_scout.visible = assignment.carrying and assignment.job == SurveyAssignment.Job.RESCUE


func _refresh_post(site: SurveySite) -> void:
	var post := posts[site.id]
	post.stocked = stock_used.get(site.id, 0) < _stock(site).size()
	post.searched = assignment.searched.has(site.id) or _clues.has(site.id)
	post.sample_filed = _donations.has(site.id)
	post.queue_redraw()


func _stock(site: SurveySite) -> Array:
	var region_item: Array[StringName] = [&"salted_jerky", &"carrot", &"frozen_berry", &"red_button", &"dragon_fruit"]
	match site.kind:
		&"camp":
			var stores: Array[StringName] = [&"chalk", &"fresh_meat", &"salted_jerky"]
			if catalogue.size() >= 3:
				stores.append(&"vampire_teeth")
			if catalogue.size() >= 6:
				stores.append(&"sickle_cell")
			return stores
		&"refuge": return [&"fresh_meat", &"honeycomb", region_item[site.region]]
		&"relay": return [&"salted_jerky", &"red_button", region_item[site.region]]
		&"den":
			var den_cache := [&"wild_berries", region_item[site.region], &"vampire_teeth" if site.risk > 1 else &"honeycomb"]
			den_cache.append(&"ice_cube" if site.region in [1, 2] else &"cracked_mirror")
			return den_cache
		&"village":
			var trade_goods := [&"garlic", &"garlic", &"spare_battery", &"fridge_magnet", &"spare_battery"]
			return [&"gold_star", &"soda_can", &"fresh_meat", trade_goods[site.region]]
		_:
			var salvage := [&"fresh_meat", region_item[site.region]]
			if site.region == 3:
				salvage.append(&"blood_ring")
			elif site.region == 4:
				salvage.append(&"hemophilia")
			return salvage


func _physics_process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if underground.floor_node == null:
		player.region = world.generator.region_at(player.position)
		hud.visited_regions |= 1 << player.region
		_group_time -= delta
		if _group_time <= 0.0:
			_group_time = 0.22
			groups.update(player.position, player.level)
		_find_site()
		if _site != null and not discovered.has(_site.id):
			discovered[_site.id] = true
			for n: int in _site.neighbors:
				rumors[n] = true
			player.grant_xp(12)
			hud.notify("Surveyed " + _site.title + "   +12 XP")
			if pin == _site.id:
				pin = -1
	if _last_hp - player.hp >= 4.0:
		hud.damage_flash = 1.0
		sound.cue(&"hurt")
	_last_hp = player.hp
	if _scout.visible and _scout.position.distance_to(player.position) > 85.0:
		_scout.position = _scout.position.move_toward(player.position, delta * 275.0)
	_update_hud()
	if _offer_training and hud.screen == ExpeditionHUD.Screen.PLAY:
		_offer_training = false
		_screen(ExpeditionHUD.Screen.UPGRADE)
	_save_time += delta
	if _save_time >= SAVE_INTERVAL:
		_save_time = 0.0
		_save()


func _find_site() -> void:
	_site = null
	_at_cache = false
	_at_lab = false
	_at_rope = false
	_in_reach = false
	for site: SurveySite in atlas.sites:
		var delta := player.position - site.position
		if delta.length_squared() > DISCOVERY_RADIUS * DISCOVERY_RADIUS:
			continue
		_site = site
		var stock_distance := delta.distance_to(SurveyPost.CACHE)
		_at_cache = stock_distance <= 78.0 and stock_distance < delta.length()
		_at_lab = site.kind in [&"camp", &"refuge"] and delta.distance_to(SurveyPost.LAB) <= 68.0
		_at_rope = site.kind == &"den" and delta.distance_to(SurveyPost.ROPE) <= 48.0
		_in_reach = _at_cache or _at_lab or _at_rope or delta.length() <= REACH
		break
	if not _at_cache or _site.id != _browsing_locker:
		_browsing_locker = -1
		_shelf = -1


func _update_hud() -> void:
	hud.catalogue = catalogue
	hud.region = player.region
	hud.elapsed = _time
	hud.kills = _kills
	hud.status = player.get_status_text()
	hud.mission = assignment.purpose()
	hud.set_vitals(player)
	if underground.floor_node != null:
		hud.set_chart(atlas, discovered, rumors, assignment.candidates, pin, underground.mouth.position, underground.surface_chalk)
		hud.field_sign = "%s   ·   Cave floor %d" % [underground.mouth.title, underground.floor_node.depth]
		hud.prompt = underground.floor_node.prompt()
		hud.sheltered = true
		return
	hud.set_chart(atlas, discovered, rumors, assignment.candidates, pin, player.position, player.chalk_mark)
	atmosphere.under_roof = false
	hud.field_sign = ""
	hud.prompt = ""
	if _site != null:
		var site := _site
		var delta := player.position - site.position
		atmosphere.under_roof = (site.kind in [&"camp", &"refuge", &"relay"] and delta.length() < 125.0) or (site.kind == &"ruin" and delta.distance_to(SurveyPost.COVER) < 82.0)
		var count := groups.remaining_at(site.id)
		hud.field_sign = site.title
		if site.kind in [&"den", &"village"]:
			hud.field_sign += "   ·   %d on watch" % count if count > 0 else "   ·   Camp quiet"
		if _in_reach:
			var prompt := _site_action(site)
			if _at_cache:
				prompt = "Pack supplies   ·   R Browse" if posts[site.id].stocked else ""
				if _browsing_locker == site.id and _shelf >= 0:
					var item_name: String = Item.SUPPLIES[_stock(site)[_shelf]][1]
					prompt = "Take %s   ·   R Next" % item_name
			elif _at_rope:
				prompt = "Lower yourself into the den"
			elif _at_lab:
				prompt = "Give 8 HP for 12 research XP" if not _donations.has(site.id) else ""
			hud.prompt = "E   ·   " + prompt if not prompt.is_empty() else ""
	hud.sheltered = atmosphere.under_roof


func _site_action(site: SurveySite) -> String:
	if assignment.carrying and site.kind == &"refuge":
		return "Hand the case to Ivo" if assignment.job == SurveyAssignment.Job.MEDICINE else "Bring the scout to shelter"
	match site.kind:
		&"camp": return "Talk to Mara"
		&"relay": return "Service the transmitter" if assignment.job == SurveyAssignment.Job.RADIO else "Listen for a bearing"
		&"refuge": return "Ask Ivo about the tracks"
		&"den": return "Survey the cave mouth · rope to the west"
		&"village": return "Inspect the freight table"
		_: return "Free the sleeve from the winch" if site == assignment.target and assignment.job == SurveyAssignment.Job.ARM else "Inspect the old winch"


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	if event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		interact()
	elif event.keycode == KEY_R and underground.floor_node == null:
		_find_site()
		if _at_cache:
			get_viewport().set_input_as_handled()
			_browse_cache(_site)
			_update_hud()


func interact() -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	if underground.floor_node != null:
		underground.floor_node.interact()
		_save()
		return
	_find_site()
	if _site == null or not _in_reach:
		return
	var site := _site
	if _at_rope:
		underground.enter(site)
		_save()
		return
	if not _at_cache and not _at_lab:
		_file_specimen(site)
	if _at_cache:
		_search_cache(site)
	elif _at_lab:
		if not _donations.has(site.id):
			if player.hp <= 8.0:
				hud.notify("Too little blood to give a sample.")
			else:
				_donations[site.id] = true
				player.hp -= 8.0
				player.stamina = minf(player.stamina, player.stamina_max)
				player.grant_xp(12)
				hud.notify("Blood sample filed   +12 XP")
	elif assignment.carrying and site.kind == &"refuge":
		_finish(true)
	elif assignment.job == SurveyAssignment.Job.RADIO and site.kind == &"relay":
		if not assignment.searched.has(site.id):
			assignment.searched[site.id] = true
			assignment.candidates.erase(site.id)
			_record(site.title + " is transmitting.")
			player.grant_xp(12)
			if assignment.candidates.is_empty():
				_finish(true)
			else:
				for other: int in assignment.candidates:
					rumors[other] = true
				hud.notify("First mast online. The other station is on your chart.")
		else:
			hud.notify("This mast is already transmitting.")
	elif site == assignment.target and assignment.job != SurveyAssignment.Job.RADIO:
		if assignment.job == SurveyAssignment.Job.ARM:
			_finish(true)
		elif not assignment.carrying:
			assignment.carrying = true
			assignment.searched[site.id] = true
			_scout.visible = assignment.job == SurveyAssignment.Job.RESCUE
			_scout.position = player.position
			assignment.candidates.clear()
			for other: SurveySite in atlas.sites:
				if other.kind == &"refuge":
					rumors[other.id] = true
					assignment.candidates.append(other.id)
			_record("The return addresses are on the field chart. Either refuge can take us in.")
			hud.notify("Refuges marked on your chart")
	elif site.kind in [&"relay", &"refuge"]:
		_read_clue(site)
	elif site.kind == &"camp":
		_talk("Mara", "Four parties left by different trails. Open your field map with M and pin a bearing. The radio operators took readings. Ivo knows what the search parties saw. Either can help you choose where to spend your blood.")
	else:
		if not assignment.searched.has(site.id):
			assignment.searched[site.id] = true
			assignment.candidates.erase(site.id)
			var note := site.title + " has already been searched."
			_record(note)
			hud.notify(note)
		else:
			hud.notify("You have already searched here.")
	_refresh_post(site)
	_update_hud()
	_save()


func _space_changed() -> void:
	_site = null
	var outside := underground.floor_node == null
	for post: SurveyPost in posts.values():
		post.visible = outside
	_scout.visible = outside and assignment.carrying and assignment.job == SurveyAssignment.Job.RESCUE
	if _scout.visible:
		_scout.position = player.position
	_update_hud()


func _relic_recovered(depth: int) -> void:
	player.grant_xp(12)
	_record("%s · recovered the relic on floor %d." % [underground.mouth.title, depth])
	hud.notify("Relic filed   +12 XP")


func _cave_guard_fell(_kind: StringName, _at: Vector2, by_player: bool) -> void:
	if by_player:
		_kills += 1
		player.grant_xp(12, true)


func _read_clue(site: SurveySite) -> void:
	if assignment.job == SurveyAssignment.Job.RADIO:
		for id: int in assignment.candidates:
			rumors[id] = true
		_talk("Ivo", "Both repeaters are marked on your chart. You can reach them in either order.")
		return
	if assignment.carrying:
		_talk("Field receiver", "The evacuation frequencies are clear. Either refuge can take the delivery.")
		return
	assignment.narrow(site.kind == &"relay")
	var names := PackedStringArray()
	for id: int in assignment.candidates:
		rumors[id] = true
		names.append(atlas.sites[id].title)
	var observation := "The radio echo fits " if site.kind == &"relay" else "The tracks in Ivo's report fit "
	var note := observation + " or ".join(names) + "."
	if not _clues.has(site.id):
		_clues[site.id] = true
		player.grant_xp(8)
	_record(note)
	_talk("Field receiver" if site.kind == &"relay" else "Ivo", note + " The bearings are pencilled on your map.")


func _taken_at(site: SurveySite) -> PackedInt32Array:
	if _taken_stock.has(site.id):
		return _taken_stock[site.id]
	# Early field logs stored only the number packed from the front of the shelf.
	return PackedInt32Array(range(int(stock_used.get(site.id, 0))))


func _browse_cache(site: SurveySite) -> void:
	var size := _stock(site).size()
	var taken := _taken_at(site)
	for step: int in range(1, size + 1):
		var next := posmod(_shelf + step, size)
		if not taken.has(next):
			_browsing_locker = site.id
			_shelf = next
			return
	_browsing_locker = -1
	_shelf = -1


func _search_cache(site: SurveySite) -> void:
	var contents := _stock(site)
	var taken := _taken_at(site)
	var loot := PackedStringArray()
	var browsing := site.id == _browsing_locker
	for i: int in contents.size():
		if taken.has(i) or (browsing and i != _shelf):
			continue
		var item := Item.supply(contents[i])
		if not player.inventory.add_item(item):
			break
		taken.append(i)
		loot.append(item.item_name)
	_taken_stock[site.id] = taken
	stock_used[site.id] = taken.size()
	if not loot.is_empty():
		hud.notify("Packed " + ", ".join(loot))
		if browsing:
			_browse_cache(site)
	elif taken.size() == contents.size():
		hud.notify("Locker empty")
	else:
		hud.notify("Pack full. Supplies stay here.")


func _record(note: String) -> void:
	if not hud.journal_notes.has(note):
		hud.journal_notes.append(note)


func _file_specimen(site: SurveySite) -> void:
	var category := [&"den", &"village", &"ruin"].find(site.kind)
	if category < 0:
		return
	var index := Vector2i(site.region, category)
	if catalogue.has(index):
		return
	catalogue[index] = site.title
	player.grant_xp(8)
	var name_for_record: String = ["wildlife signs", "settlement survey", "ruin sketch"][category]
	var line := "%s %s filed · %d/12" % [ExpeditionHUD.REGIONS[site.region], name_for_record, catalogue.size()]
	if catalogue.size() == 3:
		line += ". Mara stocked Vampire Teeth at camp."
	elif catalogue.size() == 6:
		line += ". Sickle Cell is now available in the camp locker."
	elif catalogue.size() == 12:
		line += ". The atlas is complete. Future commissions fully restore your health at departure."
	_record(line)
	_refresh_post(atlas.sites[0])


func _talk(speaker: String, words: String) -> void:
	_screen(ExpeditionHUD.Screen.DIALOGUE)
	hud.talk(speaker, words)


func _guard_fell(_kind: StringName, at: Vector2, by_player: bool, cleared: bool) -> void:
	if by_player:
		_kills += 1
		player.grant_xp(12, true)
	if cleared:
		player.inventory.spawn_pickup(&"fresh_meat", at)
		player.inventory.spawn_pickup(&"honeycomb", at + Vector2(32, 12))
		hud.notify("The last guard fell. The camp has provisions.")


func _shoot(origin: Vector2, direction: Vector2) -> void:
	combat.fire_player(origin, direction)
	sound.cue(&"shot")


func _pulse(center: Vector2) -> void:
	combat.clear_nearby_projectiles(center, 360.0)
	sound.cue(&"supply")


func _training_earned() -> void:
	_offer_training = true


func _choose_upgrade(index: int) -> void:
	if hud.screen == ExpeditionHUD.Screen.UPGRADE and player.apply_upgrade(index):
		_update_hud()
		if player.upgrade_points == 0:
			_screen(ExpeditionHUD.Screen.PLAY)
		_save()


func _toggle_training() -> void:
	if hud.screen == ExpeditionHUD.Screen.UPGRADE:
		_screen(ExpeditionHUD.Screen.PLAY)
	elif player.upgrade_points > 0 and hud.screen in [ExpeditionHUD.Screen.PLAY, ExpeditionHUD.Screen.PAUSE, ExpeditionHUD.Screen.MAP]:
		_offer_training = false
		_screen(ExpeditionHUD.Screen.UPGRADE)


func _pin_site(id: int) -> void:
	if id == -1 or (id >= 0 and id < atlas.sites.size() and (discovered.has(id) or rumors.has(id))):
		pin = id
		_update_hud()
		_save()


func _toggle_map() -> void:
	_screen(ExpeditionHUD.Screen.PLAY if hud.screen == ExpeditionHUD.Screen.MAP else ExpeditionHUD.Screen.MAP)


func _toggle_journal() -> void:
	_screen(ExpeditionHUD.Screen.PLAY if hud.screen == ExpeditionHUD.Screen.PAUSE else ExpeditionHUD.Screen.PAUSE)


func _menu_action() -> void:
	if hud.screen == ExpeditionHUD.Screen.TITLE:
		_active = true
		if assignment.finished:
			_screen(ExpeditionHUD.Screen.VICTORY)
		elif player.hp <= 0.0 or _initial.get("fallen", false):
			_screen(ExpeditionHUD.Screen.DEFEAT)
		else:
			_screen(ExpeditionHUD.Screen.PLAY)
			_save()
	elif hud.screen == ExpeditionHUD.Screen.DEFEAT:
		_recover_at_camp()
	elif hud.screen == ExpeditionHUD.Screen.VICTORY:
		_fresh_chart()
	else:
		_screen(ExpeditionHUD.Screen.PLAY)


func _recover_at_camp() -> void:
	combat.clear_projectiles()
	for slot: int in player.inventory.inventory_array.size():
		var item := player.inventory.inventory_array[slot]
		if item != null:
			player.inventory.place_item(item, player.position + Vector2.RIGHT.rotated(TAU * slot / 5.0) * 50.0)
			player.inventory.remove_item(slot)
	if underground.floor_node != null:
		underground.leave()
	player.position = atlas.camp
	player.reset_physics_interpolation()
	$Player / Camera2D.reset_smoothing()
	player.hp = player.max_hp * 0.70
	player.stamina = player.stamina_max
	player.inventory.add_item(Item.supply(&"fresh_meat"))
	if assignment.carrying:
		assignment.carrying = false
		assignment.searched.erase(assignment.target.id)
		assignment.candidates = PackedInt32Array([assignment.target.id])
		_scout.hide()
	_initial.erase("fallen")
	_screen(ExpeditionHUD.Screen.PLAY)
	_record("Mara carried me home. My supplies lie where I fell.")
	_save()


func _screen(which: ExpeditionHUD.Screen) -> void:
	get_tree().paused = which != ExpeditionHUD.Screen.PLAY
	hotbar.visible = which == ExpeditionHUD.Screen.PLAY
	sound.set_exploring(which == ExpeditionHUD.Screen.PLAY)
	hud.show_screen(which)


func _finish(won: bool) -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	assignment.finished = won
	if won:
		player.grant_xp(24)
	_update_hud()
	sound.cue(&"win" if won else &"loss")
	_screen(ExpeditionHUD.Screen.VICTORY if won else ExpeditionHUD.Screen.DEFEAT)
	_save()


func _continue_chart() -> void:
	if hud.screen != ExpeditionHUD.Screen.VICTORY:
		return
	var next_player := player.snapshot_progression()
	next_player.hp = player.max_hp if catalogue.size() >= 12 else minf(player.max_hp, player.hp + 35.0)
	next_player.stamina = ExpeditionPlayer.stamina_capacity(next_player.hp)
	next_player.exhausted = false
	next_player.recovery = 0.0
	if player.region == 4:
		next_player.ward = false
	var seed_rng := world.world_seed.make_rng("next_sheet_%d" % chapter)
	var data := {"seed": seed_rng.randi(), "root_seed": _root_seed, "chapter": chapter + 1, "previous_job": int(assignment.job), "player": next_player, "catalogue": catalogue.duplicate()}
	_transfer(data)


func _fresh_chart() -> void:
	var seed_value := WorldSeed.random().master_seed
	_transfer({"seed": seed_value, "root_seed": seed_value, "chapter": 1})


func _transfer(data: Dictionary) -> void:
	_active = false
	get_tree().root.set_meta(TRANSFER, data)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _save() -> void:
	if not _active or _ephemeral:
		return
	var below := underground.floor_node != null
	var drops := underground.surface_drops if below else underground.collect_drops()
	var data := {"seed": world.seed_value, "root_seed": _root_seed, "chapter": chapter, "position": player.position,
		"player": player.snapshot_progression(), "chalk": underground.surface_chalk if below else player.chalk_mark, "assignment": assignment.snapshot(),
		"groups": groups.snapshot(), "discovered": discovered, "rumors": rumors, "notes": hud.journal_notes, "catalogue": catalogue,
		"regions": hud.visited_regions, "stock": stock_used, "taken_stock": _taken_stock, "clues": _clues, "donations": _donations, "pin": pin, "time": _time,
		"previous_job": _initial.get("previous_job", -1),
		"floors": underground.snapshot(), "delve_site": underground.mouth.id if below else -1,
		"depth": underground.floor_node.depth if below else 0,
		"kills": _kills, "fallen": player.hp <= 0.0, "drops": drops}
	if not FieldLog.write_slot(data):
		hud.notify("Field log could not be saved.")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_save()
