extends SceneTree

## Uses actual input events on the generated field sheet. Unknown sites cannot be pinned.
var failures: int = 0
var pin := -1
var picks := PackedInt32Array()
var fresh := 0
var continued := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hud := ExpeditionHUD.new()
	root.add_child(hud)
	var generator := ChunkGenerator.new(WorldSeed.new(2026))
	var atlas := generator.atlas
	var visits := {0: true}
	var reports := {}
	var possible := PackedInt32Array()
	for id: int in atlas.sites[0].neighbors:
		reports[id] = true
	for site: SurveySite in atlas.sites:
		if site.kind == &"ruin":
			possible.append(site.id)
	hud.bind_chart_ground(generator)
	hud.set_chart(atlas, visits, reports, possible, -1, atlas.camp)
	hud.site_pinned.connect(func(id: int) -> void:
		pin = id
		hud.set_chart(atlas, visits, reports, possible, pin, atlas.camp))
	hud.upgrade_chosen.connect(func(i: int) -> void:
		picks.append(i)
		hud._ranks[i] += 1)
	hud.continue_requested.connect(func() -> void: continued += 1)
	hud.fresh_requested.connect(func() -> void: fresh += 1)
	hud.map_requested.connect(func() -> void:
		hud.show_screen(ExpeditionHUD.Screen.PLAY if hud.screen == ExpeditionHUD.Screen.MAP else ExpeditionHUD.Screen.MAP))
	hud.show_screen(ExpeditionHUD.Screen.PLAY)
	_key(KEY_M)
	await process_frame
	_check(hud.screen == ExpeditionHUD.Screen.MAP, "M opens the field map")
	_check(hud._chart._hit(hud._chart.project_to_map(atlas.target.position)) == -1, "an undiscovered ruin is absent from the chart even when it is a candidate")
	var neighbor := atlas.sites[0].neighbors[0]
	_click(hud._chart.get_global_transform_with_canvas() * hud._chart.project_to_map(atlas.sites[neighbor].position))
	_check(pin == neighbor, "mouse pins a visible report at its marker")
	_check(hud._chart._marked_id == neighbor and hud._chart._pin_age == 0.0, "placing a real pin starts its landing and ink animation")
	hud._chart._process(0.28)
	_check(hud._chart._pin_age >= 0.28, "the map animation runs while play is paused")
	_key(KEY_ENTER)
	_check(pin == -1, "Enter removes the same pin")
	_key(KEY_TAB)
	_key(KEY_ENTER)
	_check(pin >= 0 and pin != neighbor, "keyboard can select and pin another reported bearing")
	_key(KEY_ESCAPE)
	_check(hud.screen == ExpeditionHUD.Screen.PLAY, "Escape returns to the field")
	hud.show_screen(ExpeditionHUD.Screen.UPGRADE)
	var first_position := hud._card_rect(0).position.y
	_key(KEY_2)
	_check(hud._stamp_pick == 1 and hud._stamp_rank == 1 and hud._stamp_age == 0.0, "an immediate training choice records the confirmed stat and rank for its stamp")
	hud._process(0.5)
	_check(hud._card_rect(0).position.y < first_position and hud._stamp_age == 0.5, "training slips settle and the confirmation remains visible")
	_click(hud._chart.get_global_transform_with_canvas() * hud._card_rect(3).get_center())
	_check(picks == PackedInt32Array([1, 3]), "both shortcut and mouse choice return the team stat index")
	hud.has_resume = true
	hud.show_screen(ExpeditionHUD.Screen.TITLE)
	_key(KEY_R)
	hud.show_screen(ExpeditionHUD.Screen.VICTORY)
	_key(KEY_ENTER)
	_check(fresh == 1 and continued == 1, "a saved campaign and the next commission have distinct actions")
	print("Field interface checks: %d failures" % failures)
	quit(1 if failures else 0)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _check(condition: bool, words: String) -> void:
	if not condition:
		failures += 1
		push_error(words)
