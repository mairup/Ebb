extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --ephemeral --seed=2026
## Default: walk to the starting kilns, cross a watershed, return by a different ford.
## --longwalk physically walks to the arm with full knowledge of the destination.
## --ramble explores away from the destination for three active hours without completing it.
## --survey follows two independent reports. --campaign also plays the three subsequent commissions.
## --sheets=N continues through N commissions, including randomized jobs beyond the fourth.
## --bounds-only checks the movement bound and seeded bearings without opening a scene.
## --resume-test exercises the real save slot. It requires a fresh, isolated user-data directory
## whose name contains ebb-playtest- and must be run without --ephemeral.
var game: Node
var player: ExpeditionPlayer
var hud: ExpeditionHUD
var atlas: SurveyAtlas
var mission: SurveyAssignment
var groups: RefCounted
var at_site := 0
var failures := 0
var upgrades := 0
var meals := 0
var highest_active := 0
var longwalk := false
var fords := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_check_country_seeds()
	if args.has("--bounds-only"):
		quit(1 if failures else 0)
		return
	var sheets := 4 if args.has("--campaign") else 1
	for arg: String in args:
		if arg.begins_with("--sheets=") and arg.trim_prefix("--sheets=").is_valid_int():
			sheets = maxi(1, arg.trim_prefix("--sheets=").to_int())
	longwalk = args.has("--longwalk") or args.has("--ramble") or sheets > 1
	var resume_test := args.has("--resume-test")
	if resume_test:
		if args.has("--ephemeral") or "ebb-playtest-" not in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(FieldLog.SLOT):
			printerr("--resume-test needs a new, isolated ebb-playtest- user directory and a writable slot.")
			quit(2)
			return
	elif not args.has("--ephemeral"):
		printerr("Add --ephemeral to run this playtest without opening the player's field log.")
		quit(2)
		return
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	_bind()
	_check(paused and hud.screen == ExpeditionHUD.Screen.TITLE, "the opening dossier holds the simulation")
	_key(KEY_ENTER)
	await physics_frame
	_check(mission.job == SurveyAssignment.Job.ARM and game.country.cell == Vector2i.ZERO and not game.country.on_goal_sheet(), "the first commission starts outside its destination district")
	_check(game.discovered.size() == 1 and game.rumors.size() == 4, "camp opens with four reported routes")
	_key(KEY_F3)
	_check(not player.fly_mode, "an ordinary expedition cannot use debug flight")
	_key(KEY_M)
	var resting_hp := player.hp
	_key(KEY_TAB)
	_key(KEY_ENTER)
	var marked := int(game.pin)
	await physics_frame
	_check(hud.screen == ExpeditionHUD.Screen.MAP and paused and is_equal_approx(player.hp, resting_hp), "the field map pauses blood loss")
	_check(marked > 0 and game.rumors.has(marked) and not game.discovered.has(marked), "an unvisited reported site can be pinned from the keyboard")
	if marked < 1:
		quit(1)
		return
	_key(KEY_C)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_check(game.country.pin == Vector2i.RIGHT and game.country.next_pass(player.position).is_finite(), "the country atlas gives a bearing to an actual eastern ford")
	_key(KEY_ENTER)
	_key(KEY_C)
	_key(KEY_ENTER)
	_key(KEY_M)
	_key(KEY_J)
	_check(paused and hud.screen == ExpeditionHUD.Screen.PAUSE, "the journal opens independently of the map")
	_key(KEY_ESCAPE)
	if resume_test:
		if not await _test_resume(marked):
			quit(1)
			return
	var safe_stops: Array[SurveySite] = []
	for neighbor: int in atlas.sites[0].neighbors:
		var site := atlas.sites[neighbor]
		if site.kind in [&"refuge", &"relay"]:
			safe_stops.append(site)
	if args.has("--survey"):
		_check(safe_stops.size() == 2, "two different field sources can be reached directly")
		# Visit whichever keeper lies closest to the pin first; either order must work.
		safe_stops.sort_custom(func(a: SurveySite, b: SurveySite) -> bool:
			return a.position.distance_squared_to(atlas.sites[marked].position) < b.position.distance_squared_to(atlas.sites[marked].position))
		for i: int in safe_stops.size():
			var source := safe_stops[i]
			if not await _travel(source.id):
				quit(1)
				return
			_key(KEY_E)
			_check(hud.screen == ExpeditionHUD.Screen.DIALOGUE, "read the field report from %s" % source.title)
			_check(game.country.leads.has(game.country.goal_cell) and game.country.leads.size() == 2-i, "the witness and relay independently narrow the country bearings")
			if i == 0:
				_check(not hud.mission.contains(SurveyCountry.grid_name(game.country.goal_cell)), "one report keeps the true district uncertain")
			else:
				_check(hud.mission.contains(SurveyCountry.grid_name(game.country.goal_cell)), "the corroborated report puts the destination on the compass strap")
			_key(KEY_E)
			if not await _stock_up(source):
				quit(1)
				return
			if source.kind == &"refuge":
				if not await _test_blood_sample(source):
					quit(1)
					return
	if args.has("--ramble"):
		if not await _ramble():
			quit(1)
			return
	elif longwalk:
		if not await _walk_country():
			quit(1)
			return
		for sheet: int in range(2, sheets + 1):
			var expected_job: int = sheet-1 if sheet <= 4 else -1
			if not await _next_chart(expected_job) or not await _contract(mission.job):
				quit(1)
				return
	else:
		if not await _survey_and_return(resume_test):
			quit(1)
			return
	_check(upgrades > 0, "exploring without combat earns at least one upgrade")
	_check(highest_active <= groups.ACTIVE_LIMIT, "the number of guards stays bounded")
	if sheets >= 4:
		_check(highest_active > 0, "travel through guarded settlements wakes actual enemies")
	_check_guard_memory()
	print("Playtest ended with %d failure(s), %d upgrades chosen, %d meals, peak %d simultaneous guards." % [failures, upgrades, meals, highest_active])
	# The audio mixer runs on wall time even with --fixed-fps. Let it process the stopped loops.
	paused = false
	unload_current_scene()
	groups = null
	var silence_at := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < silence_at:
		OS.delay_msec(8)
		await process_frame
	quit(1 if failures else 0)


func _check_country_seeds() -> void:
	var headings := {}
	var nearest := INF
	for seed_value: int in range(512):
		var country := SurveyCountry.new()
		country.setup(seed_value, {})
		var goal := country.goal_cell
		var nearest_edge := (Vector2(goal) * CountryGeography.SIDE).abs() - Vector2.ONE * CountryGeography.HALF
		var minutes := nearest_edge.max(Vector2.ZERO).length() / ExpeditionPlayer.DODGE_SPEED / 60.0
		nearest = minf(nearest, minutes)
		headings[country.broad_bearing()] = true
		_check(minutes >= 30.0 and country.leads.is_empty(), "a fresh country keeps the sleeve distant and unmarked for seed %d" % seed_value)
		country.listen(seed_value % 2 == 0)
		_check(country.leads.size() == 2 and country.leads.has(goal), "one field report gives two plausible districts")
		var reread := SurveyCountry.new()
		reread.setup(seed_value, country.snapshot())
		reread.listen(seed_value % 2 != 0)
		_check(reread.goal_cell == goal and reread.leads == [goal], "either report order and a restart lead to the same district")
	_check(headings.size() == 8, "destinations occur in every compass octant")
	print("512 seeded countries | %d bearings | nearest possible destination edge at maximum ground speed: %.2f minutes." % [headings.size(), nearest])


func _bind() -> void:
	game = current_scene
	player = game.get_node("Player")
	hud = game.hud
	atlas = game.atlas
	mission = game.assignment
	groups = game.groups
	for site: SurveySite in atlas.sites:
		var guards: int = groups.remaining_at(site.id)
		_check(guards in [2, 3] if site.kind in [&"den", &"village"] else guards == 0, "local roster at " + site.title)


## Exercise both alternate crossings and the page's actual saved state in a short run.
func _survey_and_return(resume_test: bool) -> bool:
	for site: SurveySite in atlas.sites:
		if site.kind != &"ruin":
			continue
		if not await _travel(site.id):
			return false
		_key(KEY_E)
		_check(not mission.finished and hud.screen != ExpeditionHUD.Screen.VICTORY, "the starting %s holds a field sketch" % site.title)
		if not await _provision(site):
			return false
	var original_seed := int(game.world.seed_value)
	var shelves: Dictionary = game._taken_stock.duplicate(true)
	var known: Dictionary = game.discovered.duplicate(true)
	var pin := int(game.pin)
	var direction := Vector2i.RIGHT
	if not await _cross(direction, 0):
		return false
	_check(int(game.world.seed_value) != original_seed, "the next district uses a different seed")
	if resume_test:
		if not await _test_resume(at_site):
			return false
		_check(game.country.cell == direction, "resuming in a different district keeps its address")
	if not await _cross(-direction, 1):
		return false
	_check(game.country.cell == Vector2i.ZERO and int(game.world.seed_value) == original_seed, "the second ford comes back to the original district")
	for id: int in shelves:
		for slot: int in shelves[id]:
			_check(game._taken_at(atlas.sites[id]).has(slot), "a looted shelf stays empty after crossing or resuming")
	for id: int in known:
		_check(game.discovered.has(id), "visits are remembered on another sheet")
	_check(game.pin == pin and game.country.visited.size() >= 2, "both chart entries and the original local pin survive re-entry")
	return true


## This walker has advance knowledge of the exact destination. It still has to get
## food, negotiate actual river crossings and operate the case on foot.
func _walk_country() -> bool:
	var start_address: Vector2i = game.country.cell
	var goal: Vector2i = game.country.goal_cell
	var distance := (Vector2(goal - start_address) * CountryGeography.SIDE).length() - sqrt(2.0) * CountryGeography.HALF
	_check(distance / ExpeditionPlayer.DODGE_SPEED >= 1800.0, "even an ideal line to the near corner needs thirty minutes at maximum ground speed")
	if not await _provision(atlas.sites[at_site]):
		return false
	while not game.country.on_goal_sheet():
		var remaining: Vector2i = goal - game.country.cell
		var best_cost := INF
		var direction := Vector2i.ZERO
		var alternate := 0
		for option: Vector2i in CountryGeography.DIRECTIONS:
			if option.x * remaining.x + option.y * remaining.y <= 0:
				continue
			for i: int in 2:
				var origin := int(atlas.port_origin(option, i))
				var line: PackedVector2Array = atlas.port_route(option, i)
				var cost := _trail_distance(_itinerary(origin))
				for j: int in range(1, line.size()):
					cost += line[j-1].distance_to(line[j])
				if cost < best_cost:
					best_cost = cost
					direction = option
					alternate = i
		if direction == Vector2i.ZERO or not await _cross(direction, alternate):
			return false
		if fords % 5 == 0:
			print("Crossed %d watersheds, at %s of %s, %.1f active minutes, %.1f blood, %d meals." % [fords, game.country.cell, goal, hud.elapsed / 60.0, player.hp, meals])
	if not await _travel(mission.target.id):
		return false
	if game.country.leads.size() == 1:
		_check(hud.mission == "Search the local kilns", "arriving at the identified district gives a local search objective")
	_key(KEY_E)
	_check(hud.elapsed >= 1800.0, "first recovery takes at least thirty minutes of active, unpaused play")
	return _won()


func _ramble() -> bool:
	var start := hud.elapsed
	var goal: Vector2i = game.country.goal_cell
	var rng: RandomNumberGenerator = game.world.world_seed.make_rng("three_hour_ramble")
	var west_or_east := Vector2i.LEFT if goal.x >= 0 else Vector2i.RIGHT
	var north_or_south := Vector2i.UP if goal.y >= 0 else Vector2i.DOWN
	var inspected := 0
	if not await _provision(atlas.sites[at_site]):
		return false
	while hud.elapsed - start < 3.0 * 3600.0:
		# Follow either of two bearings that lead away from the job. At intervals
		# leave the crossing trail to inspect a settlement, burrow or ruined furnace.
		if fords % 4 == 0:
			var landmarks: Array[SurveySite] = []
			for site: SurveySite in atlas.sites:
				if site.kind in [&"village", &"den", &"ruin"]:
					landmarks.append(site)
			var stop := landmarks[rng.randi_range(0, landmarks.size()-1)]
			if not await _travel(stop.id):
				return false
			_key(KEY_E)
			inspected += 1
		var direction := west_or_east if rng.randi_range(0, 1) == 1 else north_or_south
		if not await _cross(direction, rng.randi_range(0, 1)):
			return false
		if mission.finished or game.country.on_goal_sheet():
			_check(false, "independent rambling must leave the arm commission open")
			return false
		if fords % 40 == 0:
			print("Ramble: %d districts crossed, %.1f active minutes, %d meals." % [fords, (hud.elapsed-start)/60.0, meals])
	var surveyed := int(game.discovered.size())
	for page: Dictionary in game.country.pages.values():
		surveyed += page.get("discovered", {}).size()
	_check(meals > 0 and inspected > 0 and game.catalogue.size() > 0 and hud.kills == 0 and player.hp > 0.0, "the rambler can live from field supplies and chart fresh sites without fighting")
	print("Open commission after %.2f active hours | %d districts visited | %d sites surveyed | %d landmarks inspected | %d meals | %.1f blood | %d kills" % [(hud.elapsed-start)/3600.0, game.country.visited.size(), surveyed, inspected, meals, player.hp, hud.kills])
	return true


func _trail_distance(path: PackedInt32Array) -> float:
	var prev := at_site
	var distance := 0.0
	for next: int in path:
		var line := atlas.route_between(prev, next)
		for i: int in range(1, line.size()):
			distance += line[i-1].distance_to(line[i])
		prev = next
	return distance


func _cross(direction: Vector2i, alternate: int) -> bool:
	var address: Vector2i = game.country.cell
	var origin := int(atlas.port_origin(direction, alternate))
	if not await _travel(origin) or not await _provision(atlas.sites[origin]):
		return false
	var line: PackedVector2Array = atlas.port_route(direction, alternate)
	for i: int in range(1, line.size() - 1):
		if not await _walk_to(line[i]):
			return false
	var seam: Vector2 = line[-1]
	if not await _walk_to(seam - Vector2(direction) * 70.0):
		return false
	var old_scene := game.get_instance_id()
	var elapsed := hud.elapsed
	_walk(Vector2(direction), true)
	for i: int in 360:
		await physics_frame
		if current_scene != null and current_scene.get_instance_id() != old_scene:
			break
	_walk(Vector2.ZERO)
	if current_scene == null or current_scene.get_instance_id() == old_scene:
		_check(false, "walking past the ford must open the adjoining district at %s from %s" % [seam, address])
		return false
	_bind()
	var landing := seam - Vector2(direction) * CountryGeography.SIDE
	_check(game.country.cell == address + direction and player.position.distance_to(landing) < 70.0, "walking crosses a shared border at the same physical position")
	_check(hud.elapsed >= elapsed - 0.1 and hud.screen == ExpeditionHUD.Screen.PLAY, "active expedition time survives the ford")
	fords += 1
	line = atlas.port_route(-direction, alternate)
	_check(line[-1].distance_to(landing) < 1.0, "both districts lead to the same ford")
	for i: int in range(line.size()-2, -1, -1):
		if not await _walk_to(line[i]):
			return false
	at_site = int(atlas.port_origin(-direction, alternate))
	return await _provision(atlas.sites[at_site])


## At a locker, use the same shelf browser and input that the player gets. Leave
## tools on their shelves when heading out on a long route without combat.
func _provision(site: SurveySite) -> bool:
	var reserves := player.hp
	for item: Item in player.inventory.inventory_array:
		if item != null:
			if item.kind == &"fresh_meat":
				reserves += 25.0
			elif item.kind == &"honeycomb":
				reserves += 40.0
	if reserves >= 165.0 or not game.posts[site.id].stocked:
		return true
	var items: Array = game._stock(site)
	var taken: PackedInt32Array = game._taken_at(site)
	var edible := false
	for i: int in items.size():
		if not taken.has(i) and items[i] in [&"fresh_meat", &"honeycomb", &"salted_jerky"]:
			edible = true
	if not edible:
		return true
	if not await _walk_to(site.position + SurveyPost.CACHE):
		return false
	for i: int in items.size():
		_key(KEY_R)
		var shelf := int(game._shelf)
		if shelf < 0:
			break
		if not items[shelf] in [&"fresh_meat", &"honeycomb", &"salted_jerky"]:
			continue
		if player.inventory.inventory_array.find(null) < 0:
			for j: int in player.inventory.inventory_array.size():
				var held := player.inventory.inventory_array[j]
				if held != null and not held.kind in [&"fresh_meat", &"honeycomb", &"salted_jerky"]:
					_key(KEY_1 + j as Key)
					_key(KEY_G)
					break
		if player.inventory.inventory_array.find(null) < 0:
			break
		_key(KEY_E)
	return await _walk_to(site.position)


## A separate encounter director lets us inspect wounds and kills after the pacifist run.
func _check_guard_memory() -> void:
	var combat: Node2D = game.combat.get_script().new()
	var director: RefCounted = groups.get_script().new()
	game.add_child(combat)
	combat.setup(player, game.world.sample_surface)
	director.setup(atlas, game.world.world_seed, combat, 1)
	var village: SurveySite
	var den: SurveySite
	for site: SurveySite in atlas.sites:
		if site.kind == &"village" and village == null:
			village = site
		elif site.kind == &"den" and den == null:
			den = site
	director.update(village.position, 1)
	var key := Vector2i(village.id, 0)
	if not director.living.has(key):
		_check(false, "approaching a village wakes its guard")
		combat.free()
		return
	var thief: Node2D = director.living[key]
	var original_hp := float(thief.health)
	var threat := int(director.threats[village.id])
	var roster_size := int(director.remaining_at(village.id))
	var cleared: Array[StringName] = []
	director.guard_fell.connect(func(kind: StringName, _where: Vector2, _player_kill: bool, last: bool) -> void:
		if last:
			cleared.append(kind))
	_check(thief.kind == &"dwarf_thief", "the occupied village has a thief")
	thief.take_damage(5.0)
	var stolen := Item.supply(&"honeycomb")
	thief.flee_with(stolen, village.position)
	var saved: Dictionary = director.snapshot()
	director.suspend()
	_check(director.sleepers.has(key) and director.living.is_empty() and combat.enemies.is_empty(), "entering a cave suspends every surface guard")
	_check(director.snapshot() == saved, "suspending the surface preserves the exact wounded pack")
	director.update(village.position, 20)
	var returning: Node2D = director.living[key]
	_check(is_equal_approx(returning.health, original_hp-5.0) and returning.stolen_item != null and returning.stolen_item.kind == stolen.kind, "a returning thief keeps the wound and stolen food")
	_check(int(director.threats[village.id]) == threat, "a visited group keeps its original strength as the player levels")
	combat._damage_enemy(returning, original_hp*4.0)
	director.update(atlas.camp, 20)
	director.update(village.position, 20)
	_check(not director.living.has(key) and int(director.remaining_at(village.id)) == roster_size-1, "a defeated guard stays gone on re-entry")
	for slot: Vector2i in director.living.keys():
		if slot.x == village.id:
			var survivor: Node2D = director.living[slot]
			combat._damage_enemy(survivor, survivor.health)
	director.suspend()
	director.update(village.position, 20)
	_check(cleared.size() == 1 and int(director.remaining_at(village.id)) == 0, "a cleared camp gives one clear event and stays quiet")
	director.update(den.position, 20)
	var key_at_den := Vector2i(den.id, 0)
	_check(director.living.has(key_at_den) and director.threats[den.id] > threat, "new territory at a higher level has a stronger pack")
	if director.living.has(key_at_den):
		var wild: Node2D = director.living[key_at_den]
		_check(wild.kind not in [&"dwarf_thief", &"dwarf_pikeman"], "the den holds local creatures")
	combat.free()


func _test_resume(marked: int) -> bool:
	var site := atlas.sites[marked]
	if not await _travel(marked) or not await _stock_up(site):
		return false
	_key(KEY_M)
	_key(KEY_TAB)
	_key(KEY_ENTER)
	_key(KEY_M)
	var saved := FieldLog.read_slot()
	_check(not saved.is_empty() and saved.get("stock", {}).has(marked), "stock changes reach the real field log")
	if saved.is_empty():
		return false
	var old_chart := atlas
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	_bind()
	_check(old_chart != atlas and hud.has_resume and hud.screen == ExpeditionHUD.Screen.TITLE, "a fresh boot offers resume")
	_check(player.position.is_equal_approx(saved.position) and player.inventory.snapshot() == saved.player.inventory, "resume restores the recorded location and pack")
	_check(game.discovered == saved.discovered and game.pin == saved.pin and game.stock_used == saved.stock, "map discoveries, pin and opened lockers survive restart")
	_check(mission.snapshot() == saved.assignment and groups.snapshot() == saved.groups, "search and finite guard state survive restart")
	_key(KEY_ENTER)
	return hud.screen == ExpeditionHUD.Screen.PLAY


func _next_chart(expected_job: int) -> bool:
	var pack := player.inventory.snapshot()
	var catalogue: Dictionary = game.catalogue.duplicate()
	var ranks := player.upgrade_ranks.duplicate()
	var level := player.level
	var sheet := int(game.chapter)
	var seed_value := int(game.world.seed_value)
	var address: Vector2i = game.country.cell
	var stock: Dictionary = game.stock_used.duplicate(true)
	var discoveries: Dictionary = game.discovered.duplicate(true)
	var reached := at_site
	var previous_job := mission.job
	_key(KEY_ENTER)
	await scene_changed
	_bind()
	at_site = reached
	for site: SurveySite in atlas.sites:
		if player.position.distance_squared_to(site.position) < player.position.distance_squared_to(atlas.sites[at_site].position):
			at_site = site.id
	_check(game.chapter == sheet+1 and game.world.seed_value == seed_value and game.country.cell == address, "the next commission stays in this country and district")
	_check(mission.job != previous_job and (expected_job < 0 or mission.job == expected_job), "the following commission changes the previous assignment")
	_check(game.discovered == discoveries and game.stock_used == stock, "known sites and looted lockers persist across commissions")
	_check(player.inventory.snapshot() == pack and player.upgrade_ranks == ranks and player.level == level, "supplies, training and level survive transfer")
	_check(not catalogue.is_empty() and game.catalogue == catalogue, "the naturalist's entries are preserved on every new chart")
	_choose_training()
	return hud.screen == ExpeditionHUD.Screen.PLAY


func _contract(job: SurveyAssignment.Job) -> bool:
	# All follow-up jobs are completed through the same interactions as the first survey.
	if not await _provision(atlas.sites[at_site]):
		return false
	if job == SurveyAssignment.Job.RADIO:
		var masts := mission.candidates.duplicate()
		masts.reverse()
		for id: int in masts:
			if not await _travel(id):
				return false
			_key(KEY_E)
			_check(mission.searched.has(id) and not mission.candidates.has(id), "a serviced mast stays online")
	else:
		if not await _travel(mission.target.id):
			return false
		if job == SurveyAssignment.Job.RESCUE and not await _test_cave_return(mission.target):
			return false
		_key(KEY_E)
		_check(mission.carrying and mission.candidates.size() == 2, "retrieving the objective offers two return shelters")
		if mission.candidates.is_empty():
			return false
		if job == SurveyAssignment.Job.MEDICINE:
			var office: Vector2i = game.country.cell
			if not await _cross(Vector2i.DOWN, 0):
				return false
			_check(mission.carrying and game.country.job_cell == office and mission.candidates.size() == 2, "the medicine travels with its courier and both new refuges accept it")
		var refuge := atlas.sites[mission.candidates[0]]
		for id: int in mission.candidates:
			if atlas.sites[id].position.distance_squared_to(player.position) < refuge.position.distance_squared_to(player.position):
				refuge = atlas.sites[id]
		if not await _travel(refuge.id):
			return false
		_key(KEY_E)
	return _won()


func _test_cave_return(den: SurveySite) -> bool:
	if not await _walk_to(den.position + SurveyPost.ROPE):
		return false
	var residents := int(groups.remaining_at(den.id))
	_key(KEY_E)
	var mine: Node2D = game.underground.floor_node
	if mine == null:
		_check(false, "the rope leads to a seeded cave floor")
		return false
	_check(not game.world.visible and groups.living.is_empty(), "the active cave is separate from the surface population")
	_check(player.position.is_equal_approx(mine.entry_position()) and mine.depth == 1, "the return rope is within reach on arrival")
	_key(KEY_E)
	_check(game.underground.floor_node == null and game.world.visible and player.position.distance_to(den.position) < 240.0, "climbing the rope returns to the same den")
	_check(int(groups.remaining_at(den.id)) == residents, "surface guards survive the underground trip")
	return await _walk_to(den.position)


func _won() -> bool:
	var won := mission.finished and hud.screen == ExpeditionHUD.Screen.VICTORY and paused
	_check(won and hud.kills == 0, "the commission can be finished on foot with zero kills")
	print("Sheet %d | seed %d | %s | %s | %d sites surveyed | %.0f active seconds | %.1f HP | %d kills" % [game.chapter, game.world.seed_value, SurveyAssignment.Job.keys()[mission.job], mission.target.title, game.discovered.size(), hud.elapsed, player.hp, hud.kills])
	return won


func _stock_up(site: SurveySite) -> bool:
	if not await _walk_to(site.position + SurveyPost.CACHE):
		return false
	var free_slot := player.inventory.inventory_array.find(null) >= 0
	var used := int(game.stock_used.get(site.id, 0))
	var was_stocked := bool(game.posts[site.id].stocked)
	_key(KEY_E)
	if free_slot and was_stocked:
		_check(int(game.stock_used.get(site.id, 0)) > used, "supplies in the locker at %s can be packed" % site.title)
	return await _walk_to(site.position)


func _test_blood_sample(site: SurveySite) -> bool:
	if not await _walk_to(site.position + SurveyPost.LAB):
		return false
	var blood := player.hp
	var xp_before := player.xp
	var level_before := player.level
	_key(KEY_E)
	_check(is_equal_approx(player.hp, blood-8.0) and (player.xp > xp_before or player.level > level_before), "the field lab exchanges eight blood for training")
	_key(KEY_E)
	_check(is_equal_approx(player.hp, blood-8.0), "the same field lab only takes one sample")
	return await _walk_to(site.position)


## Estimate travel time and encounter exposure, then follow each bend of the chosen trail.
func _itinerary(destination: int) -> PackedInt32Array:
	var open := PackedInt32Array([at_site])
	var previous := {at_site: -1}
	var cost := {at_site: 0.0}
	while not open.is_empty():
		var best := open[0]
		for id: int in open:
			if cost[id] < cost[best]:
				best = id
		open.erase(best)
		if best == destination:
			break
		var site := atlas.sites[best]
		for id: int in site.neighbors:
			var to := atlas.sites[id]
			var step := site.position.distance_to(to.position)
			if to.kind in [&"village", &"den"] and id != destination:
				step += 1200.0 * to.risk
			var total := float(cost[best]) + step
			if total < float(cost.get(id, INF)):
				previous[id] = best
				cost[id] = total
				if not open.has(id):
					open.append(id)
	var path := PackedInt32Array()
	var cursor := destination
	while previous.has(cursor) and cursor != at_site:
		path.append(cursor)
		cursor = previous[cursor]
	path.reverse()
	return path


func _travel(destination: int) -> bool:
	var path := _itinerary(destination)
	if path.is_empty() and destination != at_site:
		_check(false, "no route to %s" % atlas.sites[destination].title)
		return false
	for next: int in path:
		var line := atlas.route_between(at_site, next)
		for i: int in range(1, line.size()):
			if not await _walk_to(line[i]):
				return false
		at_site = next
		var here := atlas.sites[next]
		if longwalk and game.catalogue.is_empty() and not game.country.on_goal_sheet() and here.region > 0 and here.kind in [&"ruin", &"den", &"village"]:
			_key(KEY_E)
		if longwalk and not await _provision(atlas.sites[next]):
			return false
	return await _walk_to(atlas.sites[destination].position)


func _walk_to(destination: Vector2, allow_detour: bool = true) -> bool:
	var ticks := 0
	var last := player.position
	while player.hp > 0 and player.position.distance_to(destination) > 22.0:
		_choose_training()
		if hud.screen != ExpeditionHUD.Screen.PLAY:
			break
		var heading := player.position.direction_to(destination)
		var speed := player.velocity.length()
		if speed > 145.0 and player.velocity.normalized().dot(heading) < 0.7:
			_walk(Vector2.ZERO)
		else:
			var stopping_distance := speed*speed / (2.0*ExpeditionPlayer.WALK_BRAKING)
			_walk(heading, player.position.distance_to(destination) > stopping_distance + 85.0)
		if ticks % 30 == 0:
			_eat()
			highest_active = maxi(highest_active, groups.living.size())
		await physics_frame
		ticks += 1
		if ticks % 360 == 0:
			if last.distance_to(player.position) < 10 or ticks > 9000:
				_walk(Vector2.ZERO)
				if allow_detour and game.underground.floor_node == null:
					return await _regain_trail(destination)
				break
			last = player.position
	_walk(Vector2.ZERO)
	_choose_training()
	var reached := player.hp > 0 and player.position.distance_to(destination) <= 22.0
	_check(reached, "walk to %s stopped at %s with %.1f HP on %s after %d ticks, screen %s, %d upgrade points" % [destination, player.position, player.hp, player._terrain.surface, ticks, ExpeditionHUD.Screen.keys()[hud.screen], player.upgrade_points])
	return reached


## A shove or a fast turn can leave the walker on the wrong side of an inlet.
## Follow tile centres around the obstacle using legal movement and the visible ford.
func _regain_trail(destination: Vector2) -> bool:
	var tile := ExpeditionRoute.TILE_SIZE
	var start := Vector2i((player.position / tile).floor())
	var end := Vector2i((destination / tile).floor())
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(start.min(end), (end-start).abs() + Vector2i.ONE).grow(10)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for x: int in range(grid.region.position.x, grid.region.end.x):
		for y: int in range(grid.region.position.y, grid.region.end.y):
			var id := Vector2i(x, y)
			var ground: int = game.world.generator.sample_biome(id)
			if ground in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN, BiomeData.Biome.CAVE_WALL]:
				grid.set_point_solid(id)
			elif not atlas.has_trail(id):
				grid.set_point_weight_scale(id, 2.0)
	# A curved bank can cross the start tile while its centre is deep water.
	# Pick a reachable centre, then walk to it using normal player controls.
	if grid.is_point_solid(start):
		var nearest := INF
		var footing := start
		for neighbor: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var cell := start + neighbor
			if grid.is_point_solid(cell):
				continue
			var center := (Vector2(cell) + Vector2.ONE * 0.5) * tile
			var distance := player.position.distance_to(center)
			if distance >= nearest:
				continue
			var clear := true
			for i: int in range(1, 17):
				var at := player.position.lerp(center, i / 16.0)
				if game.world.sample_surface(at) in [BiomeData.Biome.WATER, BiomeData.Biome.MOLTEN, BiomeData.Biome.CAVE_WALL]:
					clear = false
					break
			if clear:
				nearest = distance
				footing = cell
		start = footing
	var path := grid.get_id_path(start, end)
	if path.is_empty():
		_check(false, "no walkable detour from %s to %s on sheet %s" % [start, end, game.country.cell])
		return false
	print("Regaining the trail from %s across %d tiles at sheet %s." % [player.position, path.size(), game.country.cell])
	for id: Vector2i in path:
		if not await _walk_to((Vector2(id) + Vector2.ONE * 0.5) * tile, false):
			return false
	return await _walk_to(destination, false)


func _choose_training() -> void:
	if hud.screen == ExpeditionHUD.Screen.PLAY and player.upgrade_points > 0:
		_key(KEY_U)
	while hud.screen == ExpeditionHUD.Screen.UPGRADE and player.upgrade_points > 0:
		var card := 3 if longwalk else upgrades % 4
		var before := player.upgrade_ranks[card]
		var blood := player.hp
		var points := player.upgrade_points
		_key(KEY_1 + card as Key)
		_check(player.upgrade_ranks[card] == before+1 and is_equal_approx(player.hp, blood), "the selected card raises its stat while preserving current blood")
		if player.upgrade_points >= points:
			return
		upgrades += 1


func _eat() -> void:
	for index: int in player.inventory.inventory_array.size():
		var item := player.inventory.inventory_array[index]
		if item == null:
			continue
		var useful := item.kind == &"fresh_meat" and player.hp <= player.max_hp-25.0
		useful = useful or (item.kind == &"salted_jerky" and player.jerky_left <= 0.0)
		useful = useful or (item.kind == &"honeycomb" and player.hp <= player.max_hp-40.0 and player.honey_left <= 0.0)
		if useful:
			_key(KEY_1 + index as Key)
			_key(KEY_F)
			meals += 1
			return


func _walk(direction: Vector2, sprint: bool = false) -> void:
	for action: StringName in [&"up", &"down", &"left", &"right"]:
		Input.action_release(action)
	if direction.is_zero_approx():
		Input.action_release("run")
		return
	if sprint:
		Input.action_press("run")
	else:
		Input.action_release("run")
	if absf(direction.y) > 0.04:
		Input.action_press(&"up" if direction.y < 0 else &"down", absf(direction.y))
	if absf(direction.x) > 0.04:
		Input.action_press(&"left" if direction.x < 0 else &"right", absf(direction.x))


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
