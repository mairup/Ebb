extends SceneTree

## godot --headless --path . --script res://tests/roaming_grounds.gd -- --ephemeral
const RUNS := 200
var failures := 0
var species: Dictionary[StringName, int] = {}
var shy := 0
var visible := 0
var total := 0
var peak := 0
var terrain: ChunkGenerator


func _initialize() -> void:
	var counts: Array[int] = []
	var layouts := PackedStringArray()
	var start := Time.get_ticks_msec()
	for run: int in RUNS:
		var master := 2026 + run * 7769
		var cell := Vector2i.ZERO if run % 2 == 0 else Vector2i(23 - run, run % 31 - 17)
		var world := WorldSeed.new(CountryGeography.page_seed(master, cell))
		terrain = ChunkGenerator.country_survey(world, master, cell)
		var atlas := terrain.atlas
		var homes := RoamingGround.generate(atlas, world, _surface, PackedVector2Array())
		var layout := _layout(homes)
		_check(layout == _layout(RoamingGround.generate(atlas, world, _surface, PackedVector2Array())), "repeat", master)
		layouts.append(layout)
		counts.append(homes.size())
		_check(homes.size() >= 10, "sparse sheet", master)
		total += homes.size()
		var trails := atlas.links + atlas.port_paths
		for id: int in homes:
			var spot := homes[id]
			var region := atlas.region_at(spot.feet)
			species[spot.kind] = species.get(spot.kind, 0) + 1
			shy += int(spot.shy)
			_check(spot.kind in RoamingGround.SPECIES[region] and spot.supply in RoamingGround.SUPPLIES[region], "region", master)
			_check(Item.SUPPLIES.has(spot.supply) and id < 0, "valid supply and slot", master)
			_check(spot.feet.distance_to(atlas.camp) >= 1280, "camp", master)
			_check(atlas.bounds.grow(-CountryGeography.BANK_RANGE).has_point(spot.feet), "arrival", master)
			for site: SurveySite in atlas.sites:
				_check(spot.feet.distance_to(site.position) >= 800, "site", master)
			for other: int in homes:
				if other < id:
					_check(spot.feet.distance_to(homes[other].feet) >= RoamingGround.SPACING, "overlap", master)
			for step: int in range(-2, 3):
				var surface := _surface(spot.feet + spot.patrol * step * 0.5)
				_check(surface not in BiomeData.WET and surface != BiomeData.Biome.MOLTEN, "wet patrol", master)
			var nearest := INF
			for path: PackedVector2Array in trails:
				for i: int in range(1, path.size()):
					var foot := Geometry2D.get_closest_point_to_segment(spot.feet, path[i - 1], path[i])
					nearest = minf(nearest, foot.distance_to(spot.feet))
			_check(nearest >= RoamingGround.TRAIL_CLEARANCE, "marked lane", master)
			visible += int(nearest < 540)
		if run == 0:
			print("Seed 2026: %d clearings, %d within half a viewport of a trail, digest %s" % [total, visible, layout])
			_check_reservations(homes, atlas, world)
			_check_streaming(atlas, world)
	var distinct := {}
	for layout: String in layouts:
		distinct[layout] = true
	_check(distinct.size() == RUNS and species.size() >= 10, "distribution", 2026)
	counts.sort()
	print("%d seeds, %d distinct, %d clearings (min/median/max %d/%d/%d), %d foragers, %d near trails, %d species. Peak %d active." % [
		RUNS, distinct.size(), total, counts[0], counts[RUNS / 2], counts[-1], shy, visible, species.size(), peak])
	print("Layout digest %s, %d ms, %d failures." % ["".join(layouts).sha256_text(), Time.get_ticks_msec() - start, failures])
	quit(1 if failures else 0)


func _surface(at: Vector2) -> BiomeData.Biome:
	return terrain.sample_biome(Vector2i((at / SurveyAtlas.TILE).floor()))


func _layout(homes: Dictionary[int, RoamingGround]) -> String:
	var data := PackedStringArray()
	for id: int in homes:
		var g := homes[id]
		data.append(str([id, g.feet, g.patrol, g.kind, g.supply, g.shy]))
	return "|".join(data).sha256_text()


func _check_reservations(homes: Dictionary[int, RoamingGround], atlas: SurveyAtlas, world: WorldSeed) -> void:
	var combat := ExpeditionCombat.new()
	combat.setup(null, _surface)
	var groups := SurveyGroups.new()
	for i: int in mini(4, homes.size()):
		groups.safe_camps.append(homes[homes.keys()[i]].feet + Vector2(640, 0))
	groups.setup(atlas, world, combat, 1)
	for id: int in homes.keys():
		for camp: Vector2 in groups.safe_camps:
			if homes[id].feet.distance_to(camp) < RoamingGround.CAMP_CLEARANCE:
				homes.erase(id)
				break
	_check(_layout(groups._grounds) == _layout(homes), "reserved slots leave neighbours intact", 2026)
	combat.free()


func _check_streaming(atlas: SurveyAtlas, world: WorldSeed) -> void:
	var combat := ExpeditionCombat.new()
	root.add_child(combat)
	combat.setup(null, _surface)
	var groups := SurveyGroups.new()
	groups.setup(atlas, world, combat, 1)
	for path: PackedVector2Array in atlas.links + atlas.port_paths:
		for point: Vector2 in path:
			groups.update(point, 1)
			peak = maxi(peak, combat.enemies.size())
			_check(combat.enemies.size() == groups.living.size() and peak <= SurveyGroups.ACTIVE_LIMIT, "active cap", 2026)
			for mob: ExpeditionCombat.Enemy in combat.enemies:
				if mob is ExpeditionCombat.Roamer:
					mob.roam(0.1, point, point + ExpeditionCombat.PLAYER_CENTER)
					_check(not mob.engaged and not mob.rewarded, "peaceful trail", 2026)
	groups.suspend()
	_check(combat.enemies.is_empty() and groups.living.is_empty(), "suspend", 2026)
	combat.free()


func _check(ok: bool, label: String, master: int) -> void:
	if not ok:
		failures += 1
		if failures <= 8:
			push_error("%s, seed %d" % [label, master])
