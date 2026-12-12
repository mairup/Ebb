extends SceneTree

## Exercise mail, detours and shared save data through the actual input handlers.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	for down: bool in [true, false]:
		event.pressed = down
		root.push_input(event, true)


func _transfer(previous: Node) -> Node:
	for tick: int in 20:
		await process_frame
		if current_scene != null and current_scene != previous:
			return current_scene
	_check(false, "expected to arrive on a new sheet")
	return null


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--ephemeral"):
		quit(2)
		return
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene
	_key(KEY_ENTER)
	await physics_frame
	var atlas: SurveyAtlas = game.atlas
	var company: TrailCompany = game.trail
	var player: ExpeditionPlayer = game.player
	var home := atlas.camp
	var previous_pin := Vector2i.RIGHT
	game._pin_country(previous_pin)
	var ticket_count := 0
	for person: TrailCompany.Stop in company.stops:
		if person.kind not in [TrailCompany.Kind.FERRYMAN, TrailCompany.Kind.HERBALIST]:
			continue
		player.position = person.position
		_key(KEY_E)
		_check(game.hud.screen == ExpeditionHUD.Screen.DIALOGUE and person.accepted, "a traveler gives a local request")
		_key(KEY_E)
		_key(KEY_M)
		_check(game.hud._chart.errands.has(person.target), "the request is on the map")
		_check(not game.hud._chart.waypoints.is_empty(), "the map remembers the traveler")
		game._pin_site(person.target)
		_check(game.country.pin == previous_pin, "a local detour retains the long journey")
		_key(KEY_M)
		_key(KEY_M)
		_check(game.hud._chart.selected == person.target, "map opens on the active local pin")
		_key(KEY_ENTER)
		_check(game.pin < 0 and game.country.pin == previous_pin, "Enter removes the local pin first")
		game._pin_site(person.target)
		_key(KEY_M)
		player.position = atlas.sites[person.target].position
		game._physics_process(0.0)
		_check(game.pin < 0 and game.country.pin == previous_pin, "the ford bearing resumes on local arrival")
		_key(KEY_E)
		ticket_count += 1
		_check(person.spent and company.tickets == ticket_count, "report earns a mail ticket")
		_key(KEY_E)
		_key(KEY_E)
		_key(KEY_E)
		_check(company.tickets == ticket_count, "rereading a report earns no extra ticket")
	_check(ticket_count == 2 and game.country.leads.size() == 1, "both reports reveal the destination")
	_check(player.upgrade_points > 0 and game.hud.screen == ExpeditionHUD.Screen.PLAY, "training waits until requested")
	_key(KEY_U)
	_key(KEY_1)
	_check(player.upgrade_ranks[0] == 1, "training hotkey works after a request")
	if game.hud.screen == ExpeditionHUD.Screen.UPGRADE:
		_key(KEY_ESCAPE)
	for stop: TrailCompany.Stop in company.stops:
		if stop.kind == TrailCompany.Kind.AMBER:
			player.position = stop.position
			_key(KEY_E)
			_key(KEY_E)
			if company.tickets == 3:
				break
	_check(company.tickets == 3 and company.amber == 0, "three unique finds exchange for a ticket")
	var tested_tent := false
	for stop: TrailCompany.Stop in company.stops:
		if stop.kind == TrailCompany.Kind.TENT:
			player.position = stop.position
			_key(KEY_E)
			_check(stop.spent and game.atmosphere.under_roof and game.hud.prompt.is_empty(), "a spent tent still shelters the player")
			_key(KEY_E)
			_check(game._rescue_pos == stop.position and game.atmosphere.under_roof, "resting sets a sheltered rescue point")
			tested_tent = true
			break
	_check(tested_tent, "test route contains a tent")
	var record: Dictionary = game._capture_record()
	var restored := TrailCompany.new()
	restored.setup(game.world.generator, record)
	_check(restored.snapshot() == company.snapshot() and restored.tickets == 3, "stop state and tickets survive restoration")
	var den: SurveySite
	for site: SurveySite in atlas.sites:
		if site.kind == &"den":
			den = site
			break
	player.position = den.position + SurveyPost.ROPE
	_key(KEY_E)
	var chart: GalleryChart = game.hud.gallery
	_check(chart.mine != null and chart.bearing().is_empty(), "a surface pin stays off the mine survey")
	_key(KEY_M)
	_key(KEY_ENTER)
	_key(KEY_M)
	_check(chart.pinned == &"relic" and chart.guidance().length() > 0, "gallery map can trace a route to the case")
	var path := chart._line.duplicate()
	for cell: Vector2i in path:
		_check(chart.mine.floor_cells.has(cell), "guidance follows excavated cells")
	_key(KEY_E)
	_check(chart.mine == null, "exiting the mine restores surface navigation")
	var before := Vector2(game.country.goal_cell).length()
	player.position = home
	game._physics_process(0.0)
	_check(game.hud.secondary_prompt.contains("Mail train"), "camp offers a separate mail service")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var field: FieldReadout = game.hud._field
		_check(field.secondary_rect.has_area() and not field.secondary_rect.intersects(field.prompt_rect), "separate train button")
		_click(game.hud._chart.get_global_transform_with_canvas() * field.secondary_rect.get_center())
		_check(game.hud.screen == ExpeditionHUD.Screen.TRAIN, "clicking the train opens the timetable")
		_key(KEY_ESCAPE)
	_key(KEY_R)
	_check(game.hud.screen == ExpeditionHUD.Screen.TRAIN, "R shows the mail timetable")
	_key(KEY_ESCAPE)
	_check(game.hud.screen == ExpeditionHUD.Screen.PLAY and company.tickets == 3, "cancel keeps the fare")
	_key(KEY_R)
	_key(KEY_ENTER)
	game = await _transfer(game)
	if game != null:
		_check(game.trail.tickets == 2 and game.country.pages.has(Vector2i.ZERO), "an archived sheet and one spent fare")
		_check(Vector2(game.country.goal_cell - game.country.cell).length() < before, "train travels toward the clue")
		_check(game.player.position.distance_to(game.atlas.camp) < 10, "train lands safely at a camp")
		_check(game.country.pages[Vector2i.ZERO].wayside == record.wayside, "train preserves the departing stops")
		await _return_trip(game, record.wayside)
	print("Wayside journey · ", failures, " failures")
	paused = false
	unload_current_scene()
	# Give the wall-clock mixer a chance to release cues even with --fixed-fps.
	var settled := Time.get_ticks_msec() + 260
	while Time.get_ticks_msec() < settled:
		await process_frame
	quit(1 if failures else 0)


func _return_trip(game: Node, initial_stops: Dictionary) -> void:
	var legs := 1
	for step: int in 8:
		if game.country.on_goal_sheet():
			break
		# Visit a traveler after the locker has already been emptied.
		if step == 0:
			for worker: TrailCompany.Stop in game.trail.stops:
				if worker.kind != TrailCompany.Kind.FITTER:
					continue
				var yard: SurveySite = game.atlas.sites[worker.target]
				var shelf: Array = game._stock(yard)
				game._taken_stock[yard.id] = PackedInt32Array(range(shelf.size()))
				game.stock_used[yard.id] = shelf.size()
				game._refresh_post(yard)
				game.player.position = worker.position
				_key(KEY_E)
				_key(KEY_E)
				game.player.position = yard.position + SurveyPost.CACHE
				game._physics_process(0.0)
				_check(game.hud.prompt.contains("empty locker"), "empty locker shows its request action")
				_key(KEY_E)
				_check(worker.spent, "an empty locker can still resolve the request")
				break
		for stop: TrailCompany.Stop in game.trail.stops:
			if game.trail.tickets >= 2:
				break
			if stop.kind == TrailCompany.Kind.AMBER and not stop.spent:
				game.player.position = stop.position
				_key(KEY_E)
		var station: Vector2i = game._next_station()
		game.player.position = game.atlas.camp
		_key(KEY_R)
		_key(KEY_ENTER)
		game = await _transfer(game)
		if game == null:
			return
		legs += 1
		_check(game.country.cell == station, "timetable matches the destination")
	_check(game.country.on_goal_sheet() and game.country.pin == null, "last leg ends on the right sheet")
	game.player.position = game.assignment.target.position
	_key(KEY_E)
	_check(game.hud.screen == ExpeditionHUD.Screen.VICTORY, "reach the arm from a train arrival")
	_key(KEY_ENTER)
	game = await _transfer(game)
	if game == null:
		return
	_check(game.chapter == 2, "accept the medicine job")
	var fares: int = game.trail.tickets
	game.player.position = game.atlas.camp
	game._pin_country(Vector2i.ZERO)
	_key(KEY_R)
	_check(game.hud.screen == ExpeditionHUD.Screen.TRAIN and game._next_station() == Vector2i.ZERO, "return route to a known district")
	_key(KEY_ENTER)
	game = await _transfer(game)
	if game == null:
		return
	_check(game.country.cell == Vector2i.ZERO and game.trail.tickets == fares - 1, "return fare after recovery")
	_check(game.trail.snapshot() == initial_stops, "return preserves home encounters")
	print("Mail line · ", legs, " outward legs, next commission, home again")
