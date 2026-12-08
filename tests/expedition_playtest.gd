extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/expedition_playtest.gd -- --ephemeral --seed=2026
## --survey follows two bearings. --campaign also plays the three subsequent commissions.
## --sheets=N continues through N commissions, including randomized jobs beyond the fourth.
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


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var sheets := 4 if args.has("--campaign") else 1
	for arg: String in args:
		if arg.begins_with("--sheets=") and arg.trim_prefix("--sheets=").is_valid_int():
			sheets = maxi(1, arg.trim_prefix("--sheets=").to_int())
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
	_check(mission.job == SurveyAssignment.Job.ARM and mission.candidates.size() == 4, "four kilns can hold the missing arm")
	_check(game.discovered.size() == 1 and game.rumors.size() == 4, "camp opens with four reported routes")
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
			_check(mission.candidates.has(mission.target.id) and mission.candidates.size() == 2-i, "independent witness/radio information narrows the search")
			_key(KEY_E)
			if not await _stock_up(source):
				quit(1)
				return
			if source.kind == &"refuge":
				if not await _test_blood_sample(source):
					quit(1)
					return
	if not await _travel(mission.target.id):
		quit(1)
		return
	if not args.has("--survey"):
		_check(hud.journal_notes.is_empty(), "the arm can be found with zero witness reports")
	_key(KEY_E)
	if not _won():
		quit(1)
		return
	if sheets > 1:
		for sheet: int in range(2, sheets+1):
			var expected_job: int = sheet-1 if sheet <= 4 else -1
			if not await _next_chart(expected_job) or not await _contract(mission.job):
				quit(1)
				return
	else:
		await _next_chart(SurveyAssignment.Job.MEDICINE)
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
	var previous_job := mission.job
	_key(KEY_ENTER)
	await scene_changed
	_bind()
	at_site = 0
	_check(game.chapter == sheet+1 and game.world.seed_value != seed_value, "the following commission opens on a different seed")
	_check(mission.job != previous_job and (expected_job < 0 or mission.job == expected_job), "the following commission changes the previous assignment")
	_check(player.position.is_equal_approx(atlas.camp) and game.discovered.size() == 1 and game.stock_used.is_empty(), "the next chart begins at a fresh camp")
	_check(player.inventory.snapshot() == pack and player.upgrade_ranks == ranks and player.level == level, "supplies, training and level survive transfer")
	_check(not catalogue.is_empty() and game.catalogue == catalogue, "the naturalist's entries are preserved on every new chart")
	_choose_training()
	return hud.screen == ExpeditionHUD.Screen.PLAY


func _contract(job: SurveyAssignment.Job) -> bool:
	# All follow-up jobs are completed through the same interactions as the first survey.
	if not await _stock_up(atlas.sites[0]):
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
	return await _walk_to(atlas.sites[destination].position)


func _walk_to(destination: Vector2) -> bool:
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
				break
			last = player.position
	_walk(Vector2.ZERO)
	_choose_training()
	var reached := player.hp > 0 and player.position.distance_to(destination) <= 22.0
	_check(reached, "walk to %s stopped at %s with %.1f HP on %s after %d ticks, screen %s, %d upgrade points" % [destination, player.position, player.hp, player._terrain.surface, ticks, ExpeditionHUD.Screen.keys()[hud.screen], player.upgrade_points])
	return reached


func _choose_training() -> void:
	while hud.screen == ExpeditionHUD.Screen.UPGRADE and player.upgrade_points > 0:
		var card := upgrades % 4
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
		useful = useful or (item.kind == &"honeycomb" and player.hp < 60.0 and player.honey_left <= 0.0)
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
