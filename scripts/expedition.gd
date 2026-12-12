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
var trail := TrailCompany.new()
var wayside := WaysideArt.new()
var underground := SurveyUnderground.new()
var sound := TrailAudio.new()
var atmosphere := TrailAtmosphere.new()
var assignment := SurveyAssignment.new()
var country := SurveyCountry.new()
var _rescue_pos := ExpeditionRoute.SPAWN
var _reached_shelter := false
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
	if _initial.has("root_seed"):
		_root_seed = int(_initial.root_seed)
	elif _seed_arg.is_valid_int():
		_root_seed = _seed_arg.to_int()
	else:
		_root_seed = WorldSeed.random().master_seed
	country.setup(_root_seed, _initial.get("country", {}))
	var streamer := get_node("WorldStreamer")
	streamer.set_meta("country_seed", _root_seed)
	streamer.set_meta("country_cell", country.cell)
	streamer.set_meta("expedition_seed", CountryGeography.page_seed(_root_seed, country.cell))
	# Stream the arrival bank immediately. Cave space is loaded by the cave controller.
	get_node("Player").position = _initial.get("mouth_entry", ExpeditionRoute.SPAWN) if _initial.get("delve_site", -1) >= 0 else _initial.get("position", ExpeditionRoute.SPAWN)


func _ready() -> void:
	atlas = world.generator.atlas
	chapter = _initial.get("chapter", 1)
	assignment.setup(atlas, world.world_seed, chapter, _initial.get("previous_job", -1), _initial.get("job", -1))
	if _initial.get("mission_chapter", 0) == chapter:
		assignment.restore(_initial.get("assignment", {}))
	if not _on_job_sheet() and not (assignment.job == SurveyAssignment.Job.ARM and country.possible_here()):
		assignment.candidates.clear()
	assignment.carrying = _initial.get("carrying", false)
	if assignment.carrying:
		_mark_delivery_stations()
	_rescue_pos = _initial.get("rescue_pos", _initial.get("position", atlas.camp))
	if _initial.has("reached_shelter"):
		_reached_shelter = _initial.reached_shelter
	else:
		# Older logs used the same field for a shelter and the arrival bank.
		for site: SurveySite in atlas.sites:
			if site.kind in [&"camp", &"refuge"] and _rescue_pos.distance_to(site.position) <= REACH:
				_reached_shelter = true
				break
	if _initial.has("entry_dir") and not _reached_shelter:
		_rescue_pos = _initial.position
	var below_site: int = _initial.get("delve_site", -1)
	player.position = _initial.get("mouth_entry", atlas.sites[below_site].position) if below_site >= 0 and below_site < atlas.sites.size() else _initial.get("position", atlas.camp)
	player.region = world.generator.region_at(player.position)
	player.bind_terrain(world.sample_surface, world.current_at)
	player.seed_consumables(world.seed_value)
	if _initial.has("player"):
		player.restore_progression(_initial.player)
		player.set_chalk_mark(_initial.get("chalk", Vector2.INF))
	add_child(combat)
	combat.setup(player, world.sample_surface)
	trail.setup(world.generator, _initial)
	groups.safe_camps = trail.camps
	groups.setup(atlas, world.world_seed, combat, chapter)
	groups.restore(_initial.get("groups", {}))
	groups.guard_fell.connect(_guard_fell)
	add_child(sound)
	sound.follow(player)
	combat.hostile_windup.connect(sound.cue.bind(&"hostile_windup"))
	add_child(atmosphere)
	atmosphere.setup(player, $Player / Camera2D, world.world_seed)
	atmosphere.rock_landed.connect(combat.rock_landed)
	if assignment.job == SurveyAssignment.Job.ARM and country.on_goal_sheet():
		var kiln := EncounterRoom.new()
		kiln.exit = assignment.target.position
		kiln.hazard = kiln.exit + Vector2(-125, -25)
		kiln.shelter = kiln.exit + SurveyPost.COVER
		kiln.bounds = Rect2(kiln.exit - Vector2(310, 305), Vector2(620, 610))
		atmosphere.set_kiln(kiln)
	discovered = _initial.get("discovered", {0: true} if country.cell == Vector2i.ZERO else {})
	catalogue = _initial.get("catalogue", {})
	rumors = _initial.get("rumors", {})
	if _initial.has("train_arrival"):
		discovered[0] = true
		_rescue_pos = atlas.camp
		_reached_shelter = true
	if discovered.has(0):
		for neighbor: int in atlas.sites[0].neighbors:
			rumors[neighbor] = true
	elif _initial.has("entry_dir"):
		var side: Vector2i = _initial.entry_dir
		var second := CountryGeography.crossing(_root_seed, country.cell, side, 1)
		var first := CountryGeography.crossing(_root_seed, country.cell, side, 0)
		var alternate := int(player.position.distance_squared_to(second) < player.position.distance_squared_to(first))
		rumors[atlas.port_origin(side, alternate)] = true
	if assignment.carrying:
		for id: int in assignment.candidates:
			rumors[id] = true
	stock_used = _initial.get("stock", {})
	_taken_stock = _initial.get("taken_stock", {})
	_clues = _initial.get("clues", {}) if _initial.get("mission_chapter", 0) == chapter else {}
	_donations = _initial.get("donations", {})
	pin = -1 if _initial.has("entry_dir") and country.pin != null else _initial.get("pin", -1)
	_kills = _initial.get("kills", 0)
	_time = _initial.get("time", 0.0)
	_last_hp = player.hp
	_build_posts()
	add_child(wayside)
	wayside.setup(trail, atmosphere)
	underground.setup(self, world, player, combat, groups, atmosphere)
	underground.floors = _initial.get("floors", {})
	underground.restore_drops(_initial.get("drops", []))
	$"User interface".add_child(hud)
	hud.chapter = chapter
	hud.salvage = chapter > 1
	hud.seed_value = _root_seed
	hud.has_resume = _initial.has("player") and not _auto_start
	hud.journal_notes = _initial.get("notes", PackedStringArray())
	hud.visited_regions = _initial.get("regions", 1)
	hud.bind_chart_ground(world.generator)
	hud.action_requested.connect(_menu_action)
	hud.pause_requested.connect(_toggle_journal)
	hud.interaction_requested.connect(interact)
	hud.secondary_requested.connect(_secondary_action)
	hud.map_requested.connect(_toggle_map)
	hud.site_pinned.connect(_pin_site)
	hud.country_pinned.connect(_pin_country)
	hud.upgrades_requested.connect(_toggle_training)
	hud.upgrade_chosen.connect(_choose_upgrade)
	hud.continue_requested.connect(_continue_chart)
	hud.fresh_requested.connect(_fresh_chart)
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
		if _initial.has("train_arrival"):
			hud.notify("Mail train · %s · %d tickets left" % [atlas.sites[0].title, trail.tickets])
			sound.cue(&"arrival")


func _on_job_sheet() -> bool:
	return country.on_goal_sheet() if assignment.job == SurveyAssignment.Job.ARM else country.cell == country.job_cell


func _mark_delivery_stations() -> void:
	assignment.candidates.clear()
	for other: SurveySite in atlas.sites:
		if other.kind == &"refuge":
			assignment.candidates.append(other.id)
			rumors[other.id] = true


func _build_posts() -> void:
	for site: SurveySite in atlas.sites:
		var post := SurveyPost.new()
		post.configure(site, _on_job_sheet() and site == assignment.target and assignment.job != SurveyAssignment.Job.RADIO)
		if site.id == 0:
			for next: int in site.neighbors:
				post.bearings.append(site.position.direction_to(atlas.sites[next].position))
		add_child(post)
		posts[site.id] = post
		_refresh_post(site)
		if country.on_goal_sheet() and site == assignment.target and assignment.job == SurveyAssignment.Job.ARM:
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
		var step := CountryGeography.from_local(player.position)
		if step != Vector2i.ZERO:
			_cross_page(step)
			return
		player.region = world.generator.region_at(player.position)
		hud.visited_regions |= 1 << player.region
		_group_time -= delta
		if _group_time <= 0.0:
			_group_time = 0.22
			groups.update(player.position, player.level)
		_find_site()
		if _site != null and _site.kind in [&"camp", &"refuge"] and player.position.distance_to(_site.position) <= REACH:
			_rescue_pos = player.position
			_reached_shelter = true
		if _site != null and not discovered.has(_site.id):
			discovered[_site.id] = true
			for n: int in _site.neighbors:
				rumors[n] = true
			player.grant_xp(12)
			hud.notify(_site.title + " added to the field book.")
		if _site != null and pin == _site.id:
			pin = -1
	if _last_hp - player.hp >= 4.0:
		hud.damage_flash = 1.0
		sound.cue(&"hurt")
	_last_hp = player.hp
	if _scout.visible and _scout.position.distance_to(player.position) > 85.0:
		_scout.position = _scout.position.move_toward(player.position, delta * 275.0)
	_update_hud()
	_save_time += delta
	if _save_time >= SAVE_INTERVAL:
		_save_time = 0.0
		_save()


func _find_site() -> void:
	trail.observe(player.position)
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
	if assignment.job == SurveyAssignment.Job.ARM and country.leads.is_empty():
		hud.mission = "Find a relay and a refuge"
	if assignment.job == SurveyAssignment.Job.ARM and country.leads.size() == 1:
		var destination := country.leads[0]
		hud.mission = "Search the local kilns" if destination == country.cell else "Reach %s" % SurveyCountry.grid_name(destination)
	elif assignment.job == SurveyAssignment.Job.ARM and country.leads.size() == 2:
		hud.mission = "Compare relay and refuge reports"
	elif assignment.job == SurveyAssignment.Job.RADIO and not _on_job_sheet():
		hud.mission = "Restore the relays on %s" % SurveyCountry.grid_name(country.job_cell)
	var surface_at := underground.mouth.position if underground.floor_node != null else player.position
	var crossing := country.next_pass(surface_at)
	var bearing_name := ""
	if crossing.is_finite():
		var radial := crossing - ExpeditionRoute.SPAWN
		var axis := Vector2(signf(radial.x), 0) if absf(radial.x) >= absf(radial.y) else Vector2(0, signf(radial.y))
		bearing_name = SurveyCountry.bearing_name(axis).capitalize() + " crossing"
	var chart_leads: Array[Vector2i] = []
	if assignment.job == SurveyAssignment.Job.ARM:
		chart_leads = country.leads
	else:
		chart_leads.append(country.job_cell)
	hud.set_country(country.cell, country.visited, chart_leads, country.pin, bearing_name, crossing, assignment.job == SurveyAssignment.Job.ARM)
	hud.set_vitals(player)
	hud.secondary_prompt = ""
	hud.gallery.follow(underground.floor_node, player.position)
	if underground.floor_node != null:
		hud.set_chart(atlas, discovered, rumors, assignment.candidates, pin, underground.mouth.position, underground.surface_chalk)
		hud.field_sign = "%s   ·   Cave floor %d" % [underground.mouth.title, underground.floor_node.depth]
		hud.prompt = underground.floor_node.prompt()
		hud.sheltered = true
		return
	hud.set_chart(atlas, discovered, rumors, assignment.candidates, pin, player.position, player.chalk_mark)
	atmosphere.under_roof = trail.sheltered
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
				var errand := trail.at_site(site.id)
				prompt = ""
				if posts[site.id].stocked:
					prompt = "Pack supplies"
					hud.secondary_prompt = "Browse"
					if _browsing_locker == site.id and _shelf >= 0:
						var item_name: String = Item.SUPPLIES[_stock(site)[_shelf]][1]
						prompt = "Take %s" % item_name
						hud.secondary_prompt = "Next"
				elif errand != null and errand.accepted and not errand.spent and errand.trigger() == &"locker":
					prompt = "Inspect the empty locker for " + errand.person
			elif _at_rope:
				prompt = "Lower yourself into the den"
			elif _at_lab:
				prompt = "Give 8 blood for 12 training marks" if not _donations.has(site.id) else ""
			hud.prompt = "E   ·   " + prompt if not prompt.is_empty() else ""
			if _can_ride():
				hud.secondary_prompt = "Mail train · 1 ticket"
	elif trail.nearby != null:
		hud.field_sign = trail.nearby.title()
		hud.prompt = "E   ·   " + trail.nearby.action()
	hud.sheltered = atmosphere.under_roof


func _site_action(site: SurveySite) -> String:
	if assignment.carrying and site.kind == &"refuge":
		return "Hand the case to Ivo" if assignment.job == SurveyAssignment.Job.MEDICINE else "Bring the scout to shelter"
	match site.kind:
		&"camp": return "Talk to Mara" if country.cell == Vector2i.ZERO else "Read the surveyor’s route book"
		&"relay": return "Service the transmitter" if _on_job_sheet() and assignment.job == SurveyAssignment.Job.RADIO else "Listen for a bearing"
		&"refuge": return "Ask Ivo about the tracks"
		&"den": return "Survey the cave mouth · rope to the west"
		&"village": return "Inspect the freight table"
		_: return "Free the sleeve from the winch" if country.on_goal_sheet() and site == assignment.target and assignment.job == SurveyAssignment.Job.ARM else "Inspect the old winch"


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	if event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		interact()
	elif event.keycode == KEY_R and underground.floor_node == null:
		get_viewport().set_input_as_handled()
		_secondary_action()


func _secondary_action() -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY or underground.floor_node != null:
		return
	_find_site()
	if _at_cache:
		_browse_cache(_site)
		_update_hud()
	elif _can_ride():
		hud.train_route = "%s   →   %s      ·      Tickets left after boarding   %d" % [
			SurveyCountry.grid_name(country.cell), SurveyCountry.grid_name(_next_station()), trail.tickets - 1]
		_screen(ExpeditionHUD.Screen.TRAIN)


func interact() -> void:
	if hud.screen != ExpeditionHUD.Screen.PLAY:
		return
	if underground.floor_node != null:
		underground.floor_node.interact()
		_save()
		return
	_find_site()
	if trail.nearby != null:
		_visit_wayside(trail.nearby)
		trail.observe(player.position)
		_update_hud()
		_save()
		return
	if _site == null or not _in_reach:
		return
	var site := _site
	var previous_entries := catalogue.size()
	if _at_rope:
		underground.enter(site)
		_save()
		return
	if not _at_cache and not _at_lab:
		_file_specimen(site)
	if _at_cache:
		_search_cache(site)
		_complete_request(site, &"locker")
	elif _at_lab:
		if not _donations.has(site.id):
			if player.hp <= 8.0:
				hud.notify("Too little blood to give a sample.")
			else:
				_donations[site.id] = true
				player.hp -= 8.0
				player.stamina = minf(player.stamina, player.stamina_max)
				player.grant_xp(12)
				hud.notify("Blood sample collected.")
	elif assignment.carrying and site.kind == &"refuge":
		_finish(true)
	elif _on_job_sheet() and assignment.job == SurveyAssignment.Job.RADIO and site.kind == &"relay":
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
	elif _on_job_sheet() and site == assignment.target and assignment.job != SurveyAssignment.Job.RADIO:
		if assignment.job == SurveyAssignment.Job.ARM:
			_finish(true)
		elif not assignment.carrying:
			assignment.carrying = true
			assignment.searched[site.id] = true
			_scout.visible = assignment.job == SurveyAssignment.Job.RESCUE
			_scout.position = player.position
			_mark_delivery_stations()
			_record("The return addresses are on the field chart. Either refuge can take us in.")
			hud.notify("Refuges marked on your chart")
	elif site.kind in [&"relay", &"refuge"]:
		_read_clue(site)
	elif site.kind == &"camp":
		var speaker := "Mara" if country.cell == Vector2i.ZERO else "Route book"
		if assignment.job == SurveyAssignment.Job.ARM:
			_talk(speaker, "The salvage train took your arm %s. Follow a trail. Speak to the travelers and compare a relay signal with a refuge report. A favor or a cave specimen buys a seat on the mail train. Press R here or at a relay once you know where to go." % country.broad_bearing())
		else:
			_talk(speaker, "Your commission was logged in %s. The country map keeps your way back. Survey camps and refuges carry provisions." % SurveyCountry.grid_name(country.job_cell))
	else:
		if not assignment.searched.has(site.id):
			assignment.searched[site.id] = true
			assignment.candidates.erase(site.id)
			var note := "Freight manifest copied · check the crates"
			if site.kind == &"den":
				note = "Fresh tracks · take the rope on the left"
			if catalogue.size() > previous_entries:
				note += " · +8 marks"
			if assignment.job == SurveyAssignment.Job.ARM and site.kind == &"ruin":
				if not _on_job_sheet() and country.possible_here() and _searched_all_kilns():
					country.rule_out_here()
					note = "All four kilns here are empty. This district is ruled out."
				else:
					note = "Empty winch at %s. No sign of the sleeve." % site.title
			_record(note)
			hud.notify(note)
		else:
			hud.notify("You have already searched here.")
	if not _at_cache and not _at_lab:
		_complete_request(site)
	_refresh_post(site)
	_update_hud()
	_save()


func _visit_wayside(stop: TrailCompany.Stop) -> void:
	if stop.kind < TrailCompany.Kind.HIVE:
		var site := atlas.sites[stop.target]
		if stop.spent:
			_talk(stop.title(), stop.resolution() + " Safe travels.", stop.kind)
			return
		stop.accepted = true
		rumors[site.id] = true
		if stop.trigger() == &"watch" and groups.remaining_at(site.id) == 0:
			_complete_request(site, &"watch")
			_talk(stop.title(), stop.resolution(), stop.kind)
			return
		if pin < 0:
			pin = site.id
		var words := stop.request(site.title)
		_talk(stop.title(), words + " I’ve marked your map. The mail train owes you a ride when it’s done.", stop.kind)
		return
	var note := ""
	match stop.kind:
		TrailCompany.Kind.HIVE:
			if not player.inventory.add_item(Item.supply(&"honeycomb")):
				hud.notify("Honeycomb here · free a pocket first")
				return
			note = "Packed wild honeycomb"
		TrailCompany.Kind.FLOWERS:
			if player.hp >= player.max_hp - 1.0:
				hud.notify("Save these leaves for a wound.")
				return
			player.hp = minf(player.max_hp, player.hp + 16.0)
			note = "Flax dressing · bleeding stopped for 30s"
			player.jerky_left = maxf(player.jerky_left, 30.0)
		TrailCompany.Kind.FIRE:
			player.hp = minf(player.max_hp, player.hp + 25.0)
			player.stamina = player.stamina_max
			player.jerky_left = maxf(player.jerky_left, 45.0)
			note = "Hot stew · 45s without blood loss"
		TrailCompany.Kind.TENT:
			_rescue_pos = player.position
			_reached_shelter = true
			player.stamina = player.stamina_max
			player.hp = minf(player.max_hp, player.hp + 12.0)
			note = "Rested · rescue will bring you here"
		TrailCompany.Kind.AMBER:
			trail.amber += 1
			note = "Sun amber · %d/3 for a train ticket" % trail.amber
			if trail.amber >= 3:
				trail.amber -= 3
				_earn_ticket()
				note = "Sun amber · earned a train ticket"
		TrailCompany.Kind.MAIL, TrailCompany.Kind.SCOPE, TrailCompany.Kind.SIGN:
			var kinds: Array = [&"den"]
			if stop.kind == TrailCompany.Kind.MAIL:
				kinds = [&"relay", &"refuge"]
			elif stop.kind == TrailCompany.Kind.SIGN:
				kinds = [&"village", &"ruin"]
			note = _reveal_local(stop.position, kinds)
	stop.spent = true
	player.grant_xp(4)
	sound.cue(&"supply")
	hud.notify(note)


func _reveal_local(at: Vector2, kinds: Array) -> String:
	var choice: SurveySite
	var best := INF
	for site: SurveySite in atlas.sites:
		if site.kind not in kinds or discovered.has(site.id):
			continue
		var cost := at.distance_squared_to(site.position)
		if cost < best:
			best = cost
			choice = site
	if choice == null:
		player.grant_xp(8)
		return "Survey complete · 8 bonus marks"
	rumors[choice.id] = true
	var direction := SurveyCountry.bearing_name(choice.position - at)
	var note := "%s · %s" % [choice.title, direction]
	_record("%s of the find · %s" % [direction.capitalize(), choice.title])
	if pin == -1:
		pin = choice.id
		return "Pinned %s" % note
	return "%s · added to map" % note


func _complete_request(site: SurveySite, event: StringName = &"inspect") -> void:
	var stop := trail.at_site(site.id)
	if stop == null or not stop.accepted or stop.spent:
		return
	if stop.trigger() != event:
		return
	stop.spent = true
	if pin == site.id:
		pin = -1
	player.grant_xp(16)
	_earn_ticket()
	var name_tag := stop.person
	_record("%s · %s" % [name_tag, stop.resolution()])
	hud.notify("%s · +16 marks and a train ticket" % name_tag)
	sound.cue(&"stone")


func _earn_ticket() -> void:
	trail.tickets += 1
	if assignment.job == SurveyAssignment.Job.ARM:
		_record("Mail train · Confirm the district at a relay and a refuge. Press R at a camp or relay to ride toward the kiln.")
	else:
		_record("Mail train · Pin a visited district in the atlas. Press R at a camp or relay to ride back.")


func _can_ride() -> bool:
	if trail.tickets <= 0 or _site == null or _site.kind not in [&"camp", &"relay"]:
		return false
	if not _in_reach or _at_cache or _at_lab:
		return false
	if assignment.job == SurveyAssignment.Job.ARM:
		return country.leads.size() == 1 and not country.on_goal_sheet()
	return _next_station() != country.cell


func _next_station() -> Vector2i:
	# After recovery the mail line can take you back to any surveyed district.
	if assignment.job != SurveyAssignment.Job.ARM:
		if country.pin != null:
			return country.pin if country.visited.has(country.pin) else country.cell
		return country.job_cell if country.job_cell != country.cell else Vector2i.ZERO
	var delta := country.goal_cell - country.cell
	var legs := maxi(absi(delta.x), absi(delta.y))
	var fraction := minf(1.0, 10.0 / legs)
	return country.cell + Vector2i((Vector2(delta) * fraction).round())


func _take_train() -> void:
	# Ride a section of the mail line. Departing and arriving sheets use
	# the same archive as walking, including loose items and local requests.
	trail.tickets -= 1
	country.pages[country.cell] = _capture_page(country.pages)
	country.cell = _next_station()
	country.visited[country.cell] = true
	country.pin = country.goal_cell if assignment.job == SurveyAssignment.Job.ARM and not country.on_goal_sheet() else null
	var data: Dictionary = country.pages.get(country.cell, {})
	country.pages.erase(country.cell)
	_record("Mail train · arrived in %s." % SurveyCountry.grid_name(country.cell))
	data.merge(_global_record(), true)
	data.pin = -1
	data.train_arrival = true
	_transfer(data)


func _searched_all_kilns() -> bool:
	for site: SurveySite in atlas.sites:
		if site.kind == &"ruin" and not assignment.searched.has(site.id):
			return false
	return true


func _space_changed() -> void:
	_site = null
	var outside := underground.floor_node == null
	wayside.visible = outside
	if not outside:
		_complete_request(underground.mouth, &"rope")
		if underground.floor_node.depth >= 2:
			_complete_request(underground.mouth, &"depth")
	trail.nearby = null
	for post: SurveyPost in posts.values():
		post.visible = outside
	_scout.visible = outside and assignment.carrying and assignment.job == SurveyAssignment.Job.RESCUE
	if _scout.visible:
		_scout.position = player.position
	_update_hud()


func _relic_recovered(depth: int) -> void:
	player.grant_xp(12)
	_record("%s · recovered the relic on floor %d." % [underground.mouth.title, depth])
	_earn_ticket()
	hud.notify("Specimen logged · earned a train ticket")
	_complete_request(underground.mouth, &"specimen")


func _cave_guard_fell(_kind: StringName, _at: Vector2, by_player: bool) -> void:
	if by_player:
		_kills += 1
		player.grant_xp(12, true)


func _read_clue(site: SurveySite) -> void:
	if assignment.job == SurveyAssignment.Job.ARM:
		_read_arm_report(site)
		return
	if not _on_job_sheet() and not assignment.carrying:
		_talk("Route book", "The assignment is on sheet %s. Mark it on the country map." % SurveyCountry.grid_name(country.job_cell))
		return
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


func _read_arm_report(site: SurveySite) -> void:
	var radio := site.kind == &"relay"
	country.listen(radio)
	var locations := PackedStringArray()
	for cell: Vector2i in country.leads:
		locations.append(SurveyCountry.grid_name(cell))
	var reading := "The last radio fix" if radio else "The freight party’s tracks"
	var note := "%s puts the lost winch in %s." % [reading, " or ".join(locations)]
	if country.leads.size() == 1:
		note = "The search points to %s." % locations[0]
	if country.possible_here():
		assignment.narrow(radio)
		var kilns := PackedStringArray()
		for id: int in assignment.candidates:
			rumors[id] = true
			kilns.append(atlas.sites[id].title)
		if not kilns.is_empty():
			note += " On this sheet, inspect %s." % " or ".join(kilns)
	else:
		assignment.candidates.clear()
	if not _clues.has(site.id):
		_clues[site.id] = true
		player.grant_xp(8)
	_record(note)
	if country.leads.size() == 1 and not country.on_goal_sheet():
		note += " Use R at camp or a relay to ride the mail train. Earn tickets from travelers and cave specimens."
	else:
		note += " Check a refuge next." if radio else " Check a relay next."
	_talk("Field receiver" if radio else "Ivo", note + " M opens the map. C opens the atlas.")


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
	if category < 0 or site.region == 0:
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


func _talk(speaker: String, words: String, traveler: int = -1) -> void:
	_screen(ExpeditionHUD.Screen.DIALOGUE)
	hud.talk(speaker, words, traveler)


func _guard_fell(_kind: StringName, at: Vector2, by_player: bool, cleared: bool) -> void:
	if by_player:
		_kills += 1
		player.grant_xp(12, true)
	if cleared:
		player.inventory.spawn_pickup(&"fresh_meat", at)
		player.inventory.spawn_pickup(&"honeycomb", at + Vector2(32, 12))
		hud.notify("The last guard fell. The camp has provisions.")
		for stop: TrailCompany.Stop in trail.stops:
			if stop.accepted and not stop.spent and stop.trigger() == &"watch" and groups.remaining_at(stop.target) == 0:
				_complete_request(atlas.sites[stop.target], &"watch")


func _shoot(origin: Vector2, direction: Vector2) -> void:
	combat.fire_player(origin, direction)
	sound.cue(&"shot")


func _pulse(center: Vector2) -> void:
	combat.clear_nearby_projectiles(center, 360.0)
	sound.cue(&"supply")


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
		_screen(ExpeditionHUD.Screen.UPGRADE)


func _pin_site(id: int) -> void:
	if id == -1 or (id >= 0 and id < atlas.sites.size() and (discovered.has(id) or rumors.has(id))):
		pin = id
		_update_hud()
		_save()


func _pin_country(cell: Vector2i) -> void:
	if cell == country.pin:
		country.pin = null
	elif country.can_pin(cell):
		country.pin = cell
		pin = -1
	_update_hud()
	_save()


func _toggle_map() -> void:
	_screen(ExpeditionHUD.Screen.PLAY if hud.screen == ExpeditionHUD.Screen.MAP else ExpeditionHUD.Screen.MAP)


func _toggle_journal() -> void:
	_screen(ExpeditionHUD.Screen.PLAY if hud.screen in [ExpeditionHUD.Screen.PAUSE, ExpeditionHUD.Screen.TRAIN] else ExpeditionHUD.Screen.PAUSE)


func _menu_action() -> void:
	if hud.screen == ExpeditionHUD.Screen.TRAIN:
		if _active and _can_ride():
			_take_train()
	elif hud.screen == ExpeditionHUD.Screen.TITLE:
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
	player.position = _rescue_pos
	player.region = world.generator.region_at(_rescue_pos)
	player.reset_physics_interpolation()
	$Player / Camera2D.reset_smoothing()
	player.hp = player.max_hp * 0.70
	player.stamina = player.stamina_max
	player.inventory.add_item(Item.supply(&"fresh_meat"))
	if assignment.carrying:
		assignment.carrying = false
		if _on_job_sheet():
			assignment.searched.erase(assignment.target.id)
			assignment.candidates = PackedInt32Array([assignment.target.id])
		elif country.pages.has(country.job_cell):
			var origin: Dictionary = country.pages[country.job_cell]
			# The lost cargo/scout returns to its original site ready for a new attempt.
			origin.erase("assignment")
			assignment.candidates.clear()
		_scout.hide()
	_initial.erase("fallen")
	_screen(ExpeditionHUD.Screen.PLAY)
	_record("The search party brought me back to my last safe footing. My supplies lie where I fell.")
	_save()


func _screen(which: ExpeditionHUD.Screen) -> void:
	get_tree().paused = which != ExpeditionHUD.Screen.PLAY
	hotbar.visible = which == ExpeditionHUD.Screen.PLAY
	sound.set_exploring(which == ExpeditionHUD.Screen.PLAY)
	if which == ExpeditionHUD.Screen.MAP:
		hud._chart.waypoints = trail.map_marks()
		hud._chart.errands = trail.requests()
	elif which == ExpeditionHUD.Screen.PAUSE:
		hud.travel_notes.clear()
		hud.travel_notes.append("Mail tickets   %d     ·     Sun amber   %d/3" % [trail.tickets, trail.amber])
		var requests := trail.requests()
		for id: int in requests:
			hud.travel_notes.append("%s   —   %s" % [requests[id], atlas.sites[id].title])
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


func _capture_page(archives: Dictionary) -> Dictionary:
	var below := underground.floor_node != null
	return {"mission_chapter": chapter, "assignment": assignment.snapshot(), "groups": groups.snapshot(),
		"discovered": discovered, "rumors": rumors, "stock": stock_used, "taken_stock": _taken_stock,
		"wayside": trail.snapshot(), "clues": _clues, "donations": _donations, "pin": pin, "rescue_pos": _rescue_pos, "reached_shelter": _reached_shelter,
		"chalk": underground.surface_chalk if below else player.chalk_mark, "floors": underground.snapshot(),
		"drops": country.file_surface_drops(underground.surface_drops if below else underground.collect_drops(), archives)}


func _global_record() -> Dictionary:
	return {"seed": CountryGeography.page_seed(_root_seed, country.cell), "root_seed": _root_seed,
		"country": country.snapshot(), "chapter": chapter, "job": int(assignment.job),
		"previous_job": _initial.get("previous_job", -1), "carrying": assignment.carrying,
		"player": player.snapshot_progression(), "catalogue": catalogue, "time": _time,
		"tickets": trail.tickets, "amber": trail.amber,
		"kills": _kills, "notes": hud.journal_notes, "regions": hud.visited_regions}


func _capture_record() -> Dictionary:
	var data := _global_record()
	# Live pickups may still roll or be reclaimed between saves. File them in the snapshot only.
	var archives := country.pages.duplicate()
	data.country.pages = archives
	data.merge(_capture_page(archives))
	return data


func _cross_page(step: Vector2i) -> void:
	var bank := CountryGeography.wrap_local(player.position, step)
	country.pages[country.cell] = _capture_page(country.pages)
	country.cell += step
	country.visited[country.cell] = true
	if country.pin == country.cell:
		country.pin = null
	var data: Dictionary = country.pages.get(country.cell, {})
	country.pages.erase(country.cell)
	data.merge(_global_record(), true)
	data.position = bank
	data.entry_dir = Vector2i(-step.x, 0) if step.x != 0 else Vector2i(0, -step.y)
	_transfer(data)


func _continue_chart() -> void:
	if hud.screen != ExpeditionHUD.Screen.VICTORY:
		return
	var next_player := player.snapshot_progression()
	next_player.hp = player.max_hp if catalogue.size() >= 12 else minf(player.max_hp, player.hp + 35.0)
	next_player.stamina = ExpeditionPlayer.stamina_capacity(next_player.hp)
	next_player.exhausted = false
	next_player.recovery = 0.0
	country.job_cell = country.cell
	country.pin = null
	var data := _capture_record()
	data.erase("job")
	data.merge({"chapter": chapter + 1, "previous_job": int(assignment.job), "carrying": false,
		"player": next_player, "position": player.position, "pin": -1}, true)
	_transfer(data)


func _fresh_chart() -> void:
	var seed_value := WorldSeed.random().master_seed
	_transfer({"seed": seed_value, "root_seed": seed_value, "chapter": 1})


func _transfer(data: Dictionary) -> void:
	_active = false
	get_tree().root.set_meta(TRANSFER, data)
	get_tree().paused = true
	get_tree().call_deferred("reload_current_scene")


func _save() -> void:
	if not _active or _ephemeral:
		return
	var data := _capture_record()
	data.position = player.position
	data.fallen = player.hp <= 0.0
	if underground.floor_node != null:
		data.delve_site = underground.mouth.id
		data.depth = underground.floor_node.depth
		data.mouth_entry = underground.entry_at
	if not FieldLog.write_slot(data):
		hud.notify("Field log could not be saved.")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_save()
