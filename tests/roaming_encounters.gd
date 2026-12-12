extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://tests/roaming_encounters.gd -- --seed=2026 --ephemeral
## With a renderer, add --capture after -- to save matched field views under .godot/.
const Enemy := ExpeditionCombat.Enemy
const Roamer := ExpeditionCombat.Roamer
const STEP := 1.0 / 60.0
var failures := 0
var warnings := 0
var game: Node
var player: ExpeditionPlayer
var combat: ExpeditionCombat
var groups: SurveyGroups


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--ephemeral"):
		printerr("Use --ephemeral to keep the player's field log closed.")
		quit(2)
		return
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	current_scene._menu_action()
	_bind()
	var shy := _nearest(true)
	var bold := _nearest(false)
	if shy == 0 or bold == 0:
		_check(false, "expected both behaviours")
		quit(1)
		return
	print("Live sheet: %d clearings. Forager %s at %s. Defender %s at %s." % [groups._grounds.size(),
		groups._grounds[shy].kind, groups._grounds[shy].feet, groups._grounds[bold].kind, groups._grounds[bold].feet])
	var forager := _approach(shy)
	var before := forager.global_position
	_tick(48)
	_check(forager.global_position.distance_to(before) > 20 and forager.art.moving and not forager.engaged, "visible patrol")
	await _capture("forager")
	var find := forager.global_position + Enemy.FOOT_OFFSET
	player.position = find - forager.ground.patrol * 0.6
	_tick(18)
	var drops: Array = game.underground.collect_drops()
	_check(forager.rewarded and (forager.global_position + Enemy.FOOT_OFFSET).distance_to(find) > 20
		and not forager.engaged and warnings == 0, "flight without a warning")
	_check(drops.size() == 1 and drops[0].kind == forager.ground.supply and drops[0].position == find, "one local supply")
	_check(game._kills == 0 and player.xp == 0, "peaceful reward grants no kill")
	await _capture("startled")
	var defender := _approach(bold)
	player.position = defender.global_position - ExpeditionCombat.PLAYER_CENTER + Vector2(70, 0)
	_tick(1)
	_check(defender.state == Enemy.State.WINDUP and defender.art.tensing and warnings == 1, "committed tell")
	_tick(15)
	await _capture("defender")
	player.position = defender.ground.feet + Vector2(315, 0)
	_tick(75)
	_check(not defender.engaged and not defender.art.tensing and combat.projectiles.is_empty(), "retreat cancels tell")
	player.position = defender.global_position - ExpeditionCombat.PLAYER_CENTER + Vector2(65, 0)
	var hp := defender.health
	player._fire(defender.global_position)
	_tick(5)
	_check(defender.health == hp - ExpeditionCombat.SHOT_DAMAGE and warnings == 2, "player shot wounds the defender")
	var state := groups.snapshot()
	var saved_position := defender.global_position
	var saved_health := defender.health
	var saved_threat := defender.threat
	groups.suspend()
	_check(groups.snapshot() == state and combat.enemies.is_empty(), "surface suspension preserves roaming state")
	await _restart()
	_check(groups.snapshot() == state, "serialized state survives scene replacement")
	groups.update(player.position, 22)
	var key := Vector2i(bold, 0)
	defender = groups.living[key]
	_check(defender.global_position == saved_position and defender.health == saved_health and defender.threat == saved_threat, "position, wound and original strength")
	_tick(30)
	_check(not defender.engaged and warnings == 2, "no attack on close resume")
	var starting_xp := player.xp
	for shot: int in 6:
		player.position = defender.global_position - ExpeditionCombat.PLAYER_CENTER + Vector2(65, 0)
		player._fire(defender.global_position)
		_tick(6)
		if groups.defeated.has(key):
			break
	_check(groups.defeated.has(key) and player.xp == starting_xp + 12 and game._kills == 1, "one normal enemy award")
	_check(game.underground.collect_drops().size() == 2, "single kill drop without camp provisions")
	await _restart()
	groups.update(player.position, 1)
	_check(groups.defeated.has(key) and not groups.living.has(key), "fallen roamer stays gone")
	forager = _approach(shy)
	player.position = forager.global_position + Enemy.FOOT_OFFSET
	_tick(8)
	_check(forager.rewarded and game.underground.collect_drops().size() == 2, "repeated approaches cannot farm supplies")
	combat._damage_enemy(forager, forager.health, true)
	_check(game.underground.collect_drops().size() == 2, "a startled animal cannot drop a second supply")
	groups.suspend()
	combat.clear_projectiles()
	_check_range()
	_check_legacy()
	print("Roaming encounters: %d failures." % failures)
	paused = false
	unload_current_scene()
	await process_frame
	quit(1 if failures else 0)


func _bind() -> void:
	game = current_scene
	player = game.player
	combat = game.combat
	groups = game.groups
	combat.hostile_windup.connect(func() -> void: warnings += 1)
	paused = true # Advance the actual combat clock explicitly for repeatable timing.


func _restart() -> void:
	var record: Dictionary = game._capture_record()
	record.position = player.position
	game._transfer(bytes_to_var(var_to_bytes(record)))
	await scene_changed
	_bind()


func _nearest(shy: bool) -> int:
	var selected := 0
	var distance := INF
	for id: int in groups._grounds:
		var g := groups._grounds[id]
		var away := g.feet.distance_to(game.atlas.camp)
		if g.shy == shy and away < distance:
			distance = away
			selected = id
	return selected


func _approach(id: int) -> Roamer:
	var g := groups._grounds[id]
	player.position = g.feet - g.patrol * 2.5
	groups.update(player.position, player.level)
	_tick(1)
	return groups.living[Vector2i(id, 0)]


func _tick(frames: int) -> void:
	for frame: int in frames:
		combat._physics_process(STEP)


func _check_range() -> void:
	# A final burst remains leashed after its source has left the tree.
	var ground := RoamingGround.new()
	ground.kind = &"lava_spirit"
	ground.feet = game.atlas.camp
	player.position = ground.feet + Vector2(420, 23)
	var hp := player.hp
	var spirit := combat.spawn_enemy(ground.kind, ground.feet - Enemy.FOOT_OFFSET, RoamingGround.RANGE, 0, ground) as Roamer
	combat.rock_landed(ground.feet, Vector2(60, 60), 100)
	_check(combat.projectiles.size() == 6 and not spirit.rewarded, "environmental death gives no loot")
	_tick(155)
	_check(combat.projectiles.is_empty() and player.hp == hp, "even an orphaned burst cannot reach a trail")


func _check_legacy() -> void:
	var director := SurveyGroups.new()
	director.setup(game.atlas, game.world.world_seed, combat, 1)
	for site: SurveySite in game.atlas.sites:
		if site.kind == &"village":
			var key := Vector2i(site.id, 0)
			director.restore({"sleepers": {key: {"hp": 11.0}}, "threats": {site.id: 1}})
			director.update(site.position, 1)
			_check(director.living[key].kind == &"dwarf_thief" and director.living[key].health == 11, "pre-roster guard save")
			director.suspend()
			break


func _capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	player.region = game.atlas.region_at(player.position)
	game._find_site()
	game._update_hud()
	game.world._process(0.0)
	player.reset_physics_interpolation()
	var camera := player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()
	camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame.save_png("res://.godot/roaming-%s.png" % label) == OK, "field capture")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
