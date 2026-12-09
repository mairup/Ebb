extends SceneTree

## godot --headless --path . --script res://tests/watch_encounters.gd
const Enemy := ExpeditionCombat.Enemy
var failures: int = 0
var warnings: int = 0
var strikes: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var player: ExpeditionPlayer = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	var combat := ExpeditionCombat.new()
	root.add_child(combat)
	combat.setup(player)
	combat.set_physics_process(false)
	combat.hostile_windup.connect(func() -> void: warnings += 1)

	var sheet := WorldSeed.new(CountryGeography.page_seed(2026, Vector2i.ZERO))
	var atlas := SurveyAtlas.new(sheet, CountryGeography.new(2026, Vector2i.ZERO))
	var groups := SurveyGroups.new()
	groups.setup(atlas, sheet, combat, 1)
	var marsh: SurveySite
	var quarry: SurveySite
	for site: SurveySite in atlas.sites:
		if site.title == "Reed Burrows":
			marsh = site
		elif site.title == "Fault Hollow":
			quarry = site
	groups.update(marsh.position, 1)
	var matriarch: Enemy = groups.living[Vector2i(marsh.id, 0)]
	var heron: Enemy = groups.living[Vector2i(marsh.id, 1)]
	_check(matriarch.kind == &"fen_matriarch" and heron.kind == &"reed_heron", "marsh boss and escort stream into their posts")
	_check(heron.guard_radius < matriarch.guard_radius, "escort lets the boss engage first on its approach")
	var aim := matriarch.global_position + Vector2.RIGHT * 180.0
	matriarch.advance(0.01, aim)
	matriarch.advance(0.30, aim + Vector2.DOWN * 60.0)
	_check(warnings == 1 and matriarch.art.spreading and matriarch.aimed_at == aim, "one warning starts a locked, wings-open volley")
	matriarch.disengage(0.01)
	_check(not matriarch.art.tensing and not matriarch.art.spreading and combat.projectiles.is_empty(), "retreat cancels the projectile and pose")
	matriarch.advance(0.01, aim)
	_check(warnings == 2 and matriarch.attack == Enemy.Attack.PIKE, "re-entering range announces the next bill thrust")
	matriarch.strike.connect(_record_strike)
	matriarch.advance(matriarch.windup, aim + Vector2.DOWN * 70)
	_check(strikes == 0, "a sidestep clears the locked bill")
	matriarch.advance(matriarch.recovery, aim)
	matriarch.advance(0.01, aim)
	matriarch.repel(matriarch.global_position - Vector2.RIGHT * 2, 4)
	_check(warnings == 3 and not matriarch.art.tensing and not matriarch.art.spreading, "repel immediately drops the fork pose")
	groups.suspend()

	groups.update(quarry.position, 1)
	var bell: Enemy = groups.living[Vector2i(quarry.id, 0)]
	var moth: Enemy = groups.living[Vector2i(quarry.id, 1)]
	_check(bell.kind == &"fault_bellkeeper" and moth.kind == &"shale_moth", "quarry watch includes both stone species")
	var target := bell.global_position + Vector2.RIGHT * 155.0
	bell.strike.connect(_record_strike)
	bell.advance(0.01, target)
	bell.advance(bell.windup, bell.global_position)
	_check(strikes == 0 and bell.impact_shown, "the middle of the completed bell strike is safe")
	bell.advance(bell.recovery, target)
	bell.advance(0.01, target)
	_check(bell.attack == Enemy.Attack.ERUPTION, "the next strike marks a single spot")
	bell.advance(bell.windup, target + Vector2.DOWN * 110.0)
	_check(strikes == 0, "leaving the marked ground avoids the eruption")
	bell.advance(bell.recovery, target)
	bell.advance(0.01, target)
	bell.advance(bell.windup, target)
	_check(strikes == 1, "standing within the marked ring receives one hit")
	moth.advance(0.01, moth.global_position + Vector2.RIGHT * 300)
	moth.advance(moth.windup, moth.aimed_at)
	_check(combat.projectiles.size() == 2, "one moth wind-up releases two shards")
	if combat.projectiles.size() == 2:
		var first := combat.projectiles[0].motion
		var second := combat.projectiles[1].motion
		_check(first.x > 0 and is_equal_approx(first.x, second.x) and is_equal_approx(first.y, -second.y), "the two shards bracket the locked direction")
	_check(warnings == 7, "each surface attack warned exactly once")
	print("Seed 2026 marsh and quarry encounter checks: %d failures." % failures)
	quit(1 if failures else 0)


func _record_strike(_damage: float, _knockback: Vector2, _slow: float) -> void:
	strikes += 1


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
