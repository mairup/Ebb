class_name SurveyGroups
extends RefCounted

## Each guarded site has a finite roster. Leaving puts the same individuals to sleep.
signal guard_fell(kind: StringName, at: Vector2, player_kill: bool, cleared: bool)
const ACTIVE_LIMIT := 6
const WAKE := 1120.0
const SLEEP := 1420.0
const POSTS := [Vector2(-127, -44), Vector2(59, -156), Vector2(-157, 114)]
## Each entry is one coherent pack. The third role only appears in guarded territory.
const DEN_PACKS := {
	0: [[&"wolf", &"spider", &"wolf"], [&"spider", &"wolf", &"spider"]],
	1: [[&"reed_heron", &"marsh_flower", &"wolf"], [&"reed_heron", &"spider", &"marsh_flower"]],
	2: [[&"arctic_wolf", &"arctic_wolf", &"ice_spirit"], [&"ice_spirit", &"arctic_spider", &"arctic_wolf"], [&"arctic_spider", &"ice_spirit", &"arctic_spider"]],
	3: [[&"shale_moth", &"rock_beetle", &"rocky_wolf"], [&"rocky_spider", &"shale_moth", &"rock_beetle"]],
	4: [[&"lava_spirit", &"rock_beetle", &"lava_spirit"], [&"rock_beetle", &"lava_spirit", &"rock_beetle"]]
}
const VILLAGE_HOUNDS := [&"wolf", &"wolf", &"arctic_wolf", &"rocky_wolf", &"rock_beetle"]
## Optional NPC positions in sheet-local pixels. Set before [method setup].
var safe_camps: PackedVector2Array = PackedVector2Array()
var _grounds: Dictionary[int, RoamingGround] = {}
var living: Dictionary = {}
var defeated: Dictionary = {}
var threats: Dictionary = {}
var sleepers: Dictionary = {}
var _rosters: Dictionary = {}
var _combat: ExpeditionCombat
var _atlas: SurveyAtlas
var _chapter: int
var _world: WorldSeed


func setup(atlas: SurveyAtlas, seed_data: WorldSeed, encounter_combat: ExpeditionCombat, chapter: int) -> void:
	_atlas = atlas
	_combat = encounter_combat
	_chapter = chapter
	_world = seed_data
	_combat.enemy_removed.connect(_on_removed)
	_grounds = RoamingGround.generate(atlas, seed_data, encounter_combat.surface_at, safe_camps)
	for site: SurveySite in atlas.sites:
		if site.kind not in [&"village", &"den"]:
			continue
		var rng := seed_data.make_rng("watch_%d" % site.id)
		var count := 2 if site.risk < 2 else 3
		if site.kind == &"village":
			var third: StringName = VILLAGE_HOUNDS[site.region] if rng.randf() < 0.6 else &"dwarf_pikeman"
			_rosters[site.id] = [&"dwarf_thief", &"dwarf_pikeman", third].slice(0, count)
		elif site.region == 4 and (site.risk == 3 or (site.risk == 2 and chapter > 1)):
			# One slow sentinel and its ember wisp leave a gap in the approach to the vent.
			_rosters[site.id] = [&"lava_golem", &"lava_spirit"]
		elif site.risk >= 2 and site.region == 1:
			_rosters[site.id] = [&"fen_matriarch", &"reed_heron"]
		elif site.risk >= 2 and site.region == 3:
			_rosters[site.id] = [&"fault_bellkeeper", &"shale_moth"]
		else:
			var local: Array = DEN_PACKS[site.region]
			var pack: Array = local[rng.randi_range(0, local.size() - 1)]
			_rosters[site.id] = pack.slice(0, count)


func update(at: Vector2, level: int) -> void:
	for key: Vector2i in living.keys():
		var origin := _grounds[key.x].feet if key.x < 0 else _atlas.sites[key.x].position
		if origin.distance_squared_to(at) > SLEEP * SLEEP:
			_sleep(key)
	for id: int in _rosters:
		var site := _atlas.sites[id]
		if site.position.distance_squared_to(at) > WAKE * WAKE:
			continue
		if not threats.has(id):
			threats[id] = clampi(site.risk - 1 + _chapter - 1 + floori((level - 1) / 2.0), 0, 5)
		var pack: Array = _rosters[id]
		for index: int in pack.size():
			var key := Vector2i(id, index)
			if defeated.has(key) or living.has(key):
				continue
			if living.size() >= ACTIVE_LIMIT and not _yield_wild_slot(at):
				continue
			var home := site.position + Vector2(POSTS[index]) - ExpeditionCombat.Enemy.FOOT_OFFSET
			# The escort holds its post until the player steps past the boss's outer perimeter.
			var radius := 200.0 if index > 0 and ExpeditionCombat.Enemy.BOSS_NAMES.has(pack[0]) else 320.0
			_wake(key, pack[index], home, radius, threats[id])
	# Wake before an animal can walk into the edge of the camera between updates.
	for id: int in _grounds:
		if living.size() >= ACTIVE_LIMIT:
			break
		var ground := _grounds[id]
		var key := Vector2i(id, 0)
		if living.has(key) or defeated.has(key) or ground.feet.distance_squared_to(at) > (WAKE + 200.0) ** 2:
			continue
		var saved: Dictionary = sleepers.get(key, {})
		var pressure := clampi(_chapter - 1 + floori((level - 1) / 2.0), 0, 5)
		_wake(key, saved.get("kind", ground.kind), ground.feet - ExpeditionCombat.Enemy.FOOT_OFFSET,
			RoamingGround.RANGE, saved.get("threat", pressure), ground)


func _wake(key: Vector2i, kind: StringName, home: Vector2, radius: float, threat: int, ground: RoamingGround = null) -> void:
	var mob := _combat.spawn_enemy(kind, home, radius, threat, ground) as ExpeditionCombat.Enemy
	mob.set_meta("watch_slot", key)
	if sleepers.has(key):
		var data: Dictionary = sleepers[key]
		mob.global_position = data.get("position", home)
		mob.restore_state(data)
		sleepers.erase(key)
	living[key] = mob


## A named post always gets the same budget as it did before the wilderness was populated.
func _yield_wild_slot(at: Vector2) -> bool:
	var farthest := Vector2i.ZERO
	var distance := -1.0
	for key: Vector2i in living:
		if key.x < 0:
			var away := _grounds[key.x].feet.distance_squared_to(at)
			if away > distance:
				distance = away
				farthest = key
	if farthest.x >= 0:
		return false
	_sleep(farthest)
	return true


## Pocket interiors own a separate encounter population. Surface guards return to the
## same positions and strength when the orchestrator resumes calling update() outside.
func suspend() -> void:
	for key: Vector2i in living.keys():
		_sleep(key)


func _sleep(key: Vector2i) -> void:
	var guard: ExpeditionCombat.Enemy = living[key]
	sleepers[key] = _state_of(guard)
	_combat.despawn_enemy(guard)
	living.erase(key)


func _on_removed(mob: Node2D, by_player: bool) -> void:
	if not mob.has_meta("watch_slot"):
		return
	var key: Vector2i = mob.get_meta("watch_slot")
	living.erase(key)
	sleepers.erase(key)
	defeated[key] = true
	# Wildlife earns normal enemy XP without clearing a settlement or generating camp provisions.
	var cleared := key.x >= 0 and remaining_at(key.x) == 0
	var enemy := mob as ExpeditionCombat.Enemy
	guard_fell.emit(enemy.kind, enemy.global_position + ExpeditionCombat.Enemy.FOOT_OFFSET, by_player, cleared)


func remaining_at(site_id: int) -> int:
	var count := 0
	var pack: Array = _rosters.get(site_id, [])
	for i: int in pack.size():
		if not defeated.has(Vector2i(site_id, i)):
			count += 1
	return count


func _state_of(mob: ExpeditionCombat.Enemy) -> Dictionary:
	var data := mob.snapshot_state()
	data["position"] = mob.global_position
	return data


func snapshot() -> Dictionary:
	var states := sleepers.duplicate(true)
	var seen_packs := {}
	for id: int in threats:
		seen_packs[id] = _rosters[id].duplicate()
	for key: Vector2i in living:
		states[key] = _state_of(living[key])
	return {"sleepers": states, "defeated": defeated.duplicate(), "threats": threats.duplicate(), "rosters": seen_packs}


func restore(state: Dictionary) -> void:
	sleepers = state.get("sleepers", {}).duplicate(true)
	defeated = state.get("defeated", {}).duplicate()
	threats = state.get("threats", {}).duplicate()
	var recorded: Dictionary = state.get("rosters", {})
	for id: int in threats:
		if recorded.has(id):
			_rosters[id] = recorded[id].duplicate()
		elif not state.has("rosters"):
			# Earlier field logs stored wounds and kills by slot, without recording the species.
			_rosters[id] = _original_pack(_atlas.sites[id])


func _original_pack(site: SurveySite) -> Array:
	var residents := [[&"wolf", &"spider"], [&"marsh_flower", &"spider"], [&"arctic_wolf", &"ice_spirit"], [&"rock_beetle", &"rocky_spider"], [&"lava_spirit", &"rock_beetle"]]
	var rng := _world.make_rng("watch_%d" % site.id)
	var count := 3 if site.risk >= 2 else 2
	var residents_here := []
	for i: int in count:
		if site.kind == &"village":
			residents_here.append(&"dwarf_thief" if i == 0 else &"dwarf_pikeman")
		else:
			residents_here.append(residents[site.region][(i + rng.randi_range(0, 1)) % 2])
	return residents_here
