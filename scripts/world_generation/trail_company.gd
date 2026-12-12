class_name TrailCompany
extends RefCounted

## Each district has a crew, a handful of road stops and finds out in the scrub.
## Keep this stream separate from the atlas so old field logs retain their sites.
enum Kind { SURVEYOR, FERRYMAN, HERBALIST, POSTMAN, KEEPER, FITTER, CLIMBER, TRACKER,
	HIVE, FLOWERS, MAIL, SCOPE, TENT, SIGN, AMBER, FIRE }
const CREW := ["Nell", "Oskar", "Anja", "Sol", "Bram", "Kit", "Toma", "Vera"]
# Frontier crews draw a local name and a job from a separate seed. Job changes
# cannot move the stops or affect the identities stored in an older field log.
const LOCALS := [
	["Ruth", "Ines", "Ada", "Greta"], ["Pavel", "Jules", "Eli", "Matija"],
	["Zora", "Iris", "Lena", "Rosa"], ["Max", "Val", "Lev", "Amos"],
	["Anton", "Emil", "Gus", "Hans"], ["Dot", "Liv", "Dara", "Tess"],
	["Karel", "Ivan", "Samir", "Franz"], ["Petra", "Alma", "Lea", "June"]
]
const TRADES := ["Surveyor", "Ferryman", "Herbalist", "Postman", "Beekeeper", "Fitter", "Climber", "Tracker"]
const TARGETS := [&"ruin", &"relay", &"refuge", &"village", &"refuge", &"ruin", &"den", &"den"]
const TASKS := ["Inspect the winch", "Read the signal", "Visit Ivo", "Check the table",
	"Visit Ivo", "Inspect the winch", "Recover a specimen", "Survey the mouth"]
const STORIES := [
	"The foreman scraped every number off the loading book. A winch keeps its own count. Read the one at %s for me.",
	"Three nights ago I heard my ferry bell on the wire. The boat sank in April. Listen at %s.",
	"Ivo needs these fever leaves before the frost. I’ve tucked them inside your bandage. Find him at %s.",
	"They’ve been using the freight table as a dead drop. Look under the ledgers at %s. My sister draws a bird beside her name.",
	"I sent my last jars up to %s. The runners came home with empty sleds and no word from the ward. Ask Ivo how they are.",
	"Someone took a tooth out of the hoist. I need its size to cast another. Check the winch at %s.",
	"My climbing partner left his field glass down in %s. Take the west rope and recover a specimen from any floor. His mark is on every case.",
	"The animals have gone quiet. Look for their tracks at the mouth of %s. Stay above ground if you like."
]
const ANSWERS := [
	"The counter reads seven loads. Nell had only six on paper.",
	"Two short rings, one long. Oskar’s bell is calling the crossings again.",
	"Ivo has the leaves steeping by the time you leave.",
	"A swallow in the margin. Sol’s sister made it through.",
	"Ivo kept the last jar. The ward is empty and everyone went home.",
	"The tooth fits the old narrow gauge. Kit can cast a replacement.",
	"Toma’s partner etched a little cairn into the case clasp.",
	"The prints turn uphill. Vera was right about the flood."
]
const FRONTIER_JOBS := [
	"Imperial brass under the ration tins. Check the locker at %s. Even a bare shelf tells me which crew came through.",
	"Listen for the river gauge at %s. If the water drops another hand, I’ll have to haul my boat out.",
	"Check the medical locker at %s. Look for fever leaves wrapped in blue paper. My father always folds one corner back.",
	"A watch has cut off the mail route. Clear the guards at %s so our runners can get through.",
	"The hives went cold last night. Ask the medic at %s whether the orchard survived.",
	"I can mend a broken axle, if the old yard still has one. Check the supply locker at %s.",
	"I lost my best hook below the first landing. Reach the second gallery at %s and look for the bend in the rail.",
	"There’s a new litter under %s. Take the rope down. Tell me if you hear them when your boots hit stone."
]
const FRONTIER_ENDINGS := [
	"The store stamp gives away a crew from the coast.",
	"The gauge sings low. The ferryman starts pulling in the lines.",
	"A folded corner under the latch. A little blue paper was all she needed.",
	"The first bag through carries six letters and a wedding dress.",
	"The trees lost their outer flowers. The fruit at the heart will set.",
	"An axle lies under the shelf, still slick with grease.",
	"The hook hung from the rail by a single length of twine.",
	"Three small voices answer your boots. The litter is safe."
]
const FRONTIER_ACTIONS := ["Check the locker", "Read the signal", "Check the locker", "Clear the watch",
	"Ask the medic", "Check the locker", "Reach floor two", "Take the rope"]
const FRONTIER_TRIGGERS := [&"locker", &"inspect", &"locker", &"watch", &"inspect", &"locker", &"depth", &"rope"]
const FINDS := ["Wild hive", "Blue flax", "Lost post", "Survey scope", "Canvas shelter", "Trail fork", "Sun amber", "Cook fire"]
const ACTIONS := ["Take honeycomb", "Dress wounds", "Read the mail", "Scout a cave", "Rest under canvas", "Read the sign", "Collect amber", "Eat hot stew"]
const HAZARDS := [BiomeData.Biome.MOLTEN, BiomeData.Biome.CREVASSE, BiomeData.Biome.SCREE]
# Around three seconds to a first encounter at a walk. Keep the hub itself clear.
const FIRST_STOP := 535.0
const SPACING := 555.0
const REACH := 105.0

class Stop extends RefCounted:
	var position: Vector2
	var kind: int
	var target := -1
	var person := ""
	var frontier := false

	func objective() -> String:
		return FRONTIER_ACTIONS[kind] if frontier else TASKS[kind]

	func request(destination: String) -> String:
		var words: String = FRONTIER_JOBS[kind] if frontier else STORIES[kind]
		return words % destination

	func resolution() -> String:
		return FRONTIER_ENDINGS[kind] if frontier else ANSWERS[kind]

	func trigger() -> StringName:
		if frontier:
			return FRONTIER_TRIGGERS[kind]
		return &"specimen" if kind == Kind.CLIMBER else &"inspect"

	var seen := false
	var spent := false
	var accepted := false

	func title() -> String:
		if kind < Kind.HIVE:
			return "%s · %s" % [person, TRADES[kind]]
		return FINDS[kind - Kind.HIVE]

	func action() -> String:
		if kind < Kind.HIVE:
			return "Talk to " + person
		return ACTIONS[kind - Kind.HIVE] if not spent else ""

var stops: Array[Stop] = []
var nearby: Stop
var sheltered := false
var camps := PackedVector2Array()
var tickets := 0
var amber := 0
var _atlas: SurveyAtlas
var _generator: ChunkGenerator
var _rng: RandomNumberGenerator


func setup(generator: ChunkGenerator, record: Dictionary) -> void:
	_generator = generator
	_atlas = generator.atlas
	_rng = generator.world_seed.make_rng("wayside")
	tickets = record.get("tickets", 0)
	amber = record.get("amber", 0)
	# Put useful requests on the four starting spokes first. At a frontier
	# station the number of trails varies, so fill unused roles on other links.
	var roster: Array[int] = [Kind.SURVEYOR, Kind.FERRYMAN, Kind.HERBALIST, Kind.POSTMAN,
		Kind.TRACKER, Kind.CLIMBER, Kind.FITTER, Kind.KEEPER]
	for id: int in _atlas.sites[0].neighbors:
		if roster.is_empty():
			break
		var path := _atlas.route_between(0, id)
		var spot := _road_position(path, FIRST_STOP)
		if spot.is_finite():
			var choice := TARGETS.find(_atlas.sites[id].kind)
			if _atlas.sites[id].kind == &"den":
				choice = Kind.TRACKER
			var role: int = roster.pop_at(roster.find(choice) if choice in roster else 0)
			_place(spot, role)
	var roads: Array[PackedVector2Array] = _atlas.links.duplicate()
	roads.append_array(_atlas.port_paths)
	for path: PackedVector2Array in roads:
		var length := _length(path)
		# A stop on short links, several on a long approach to a river.
		var count := maxi(1, floori(length / 1450.0))
		for i: int in count:
			var spot := _road_position(path, length * (i + 1) / (count + 1))
			if not spot.is_finite():
				continue
			var kind: int = roster.pop_front() if not roster.is_empty() else _rng.randi_range(Kind.HIVE, Kind.FIRE)
			_place(spot, kind)
	# Jittered wilderness finds keep a detour rewarding away from roads.
	# Avoid the outer river band and use tile centres for stable footing.
	for y: int in range(-7, 7):
		for x: int in range(-7, 7):
			var at := ExpeditionRoute.SPAWN + Vector2(x, y) * 1000.0
			for attempt: int in 3:
				var point := at + Vector2(_rng.randf_range(120, 880), _rng.randf_range(120, 880))
				var tile := Vector2i((point / SurveyAtlas.TILE).floor())
				point = (Vector2(tile) + Vector2.ONE * 0.5) * SurveyAtlas.TILE
				if _clear(point) and _dry(tile) and not _atlas.has_trail(tile):
					var pool := [Kind.HIVE, Kind.FLOWERS, Kind.MAIL, Kind.SCOPE, Kind.AMBER, Kind.FIRE]
					_place(point, pool[_rng.randi_range(0, pool.size() - 1)])
					break
	var history: Dictionary = record.get("wayside", {})
	for stop: Stop in stops:
		var state: int = history.get(stop.position, 0)
		stop.seen = state > 0
		stop.accepted = state >= 2 and stop.kind < Kind.HIVE
		stop.spent = state == 3


func _length(path: PackedVector2Array) -> float:
	var length := 0.0
	for index: int in range(1, path.size()):
		length += path[index - 1].distance_to(path[index])
	return length


func _along(path: PackedVector2Array, remaining: float) -> Vector2:
	for i: int in range(1, path.size()):
		var span := path[i - 1].distance_to(path[i])
		if remaining <= span:
			return path[i - 1].move_toward(path[i], remaining)
		remaining -= span
	return path[-1]


func _road_position(path: PackedVector2Array, distance: float) -> Vector2:
	for adjustment: float in [0.0, 135.0, -110.0, 265.0, 400.0, 535.0]:
		var point := _along(path, distance + adjustment).round()
		if _clear(point) and _dry(Vector2i((point / SurveyAtlas.TILE).floor())):
			return point
	return Vector2.INF


func _dry(tile: Vector2i) -> bool:
	var terrain := _generator.sample_biome(tile)
	return terrain not in BiomeData.WET and terrain not in HAZARDS


func _clear(point: Vector2) -> bool:
	var offset := (point - ExpeditionRoute.SPAWN).abs()
	if maxf(offset.x, offset.y) > CountryGeography.HALF - CountryGeography.BANK_RANGE:
		return false
	for site: SurveySite in _atlas.sites:
		if site.position.distance_squared_to(point) < 510.0 * 510.0:
			return false
	for stop: Stop in stops:
		if stop.position.distance_squared_to(point) < SPACING * SPACING:
			return false
	return true


func _place(point: Vector2, kind: int) -> void:
	var stop := Stop.new()
	stop.position = point
	stop.kind = kind
	if kind < Kind.HIVE:
		camps.append(point)
		stop.frontier = _atlas.country != null and _atlas.country.cell != Vector2i.ZERO
		stop.person = CREW[kind]
		if stop.frontier:
			var names: Array = LOCALS[kind]
			var names_rng := _generator.world_seed.make_rng("crew_%d" % kind)
			stop.person = names[names_rng.randi_range(0, names.size() - 1)]
		var distance := INF
		for site: SurveySite in _atlas.sites:
			if site.kind != TARGETS[kind] or at_site(site.id) != null:
				continue
			var cost := point.distance_squared_to(site.position)
			if cost < distance:
				distance = cost
				stop.target = site.id
	stops.append(stop)


func at_site(id: int) -> Stop:
	for stop: Stop in stops:
		if stop.target == id:
			return stop
	return null


func observe(at: Vector2) -> void:
	nearby = null
	sheltered = false
	for stop: Stop in stops:
		var distance := at.distance_squared_to(stop.position)
		if distance <= 320.0 * 320.0:
			stop.seen = true
			if distance <= REACH * REACH:
				sheltered = stop.kind == Kind.TENT
				if not stop.action().is_empty():
					nearby = stop


func snapshot() -> Dictionary:
	var history := {}
	for stop: Stop in stops:
		if stop.seen:
			history[stop.position] = 3 if stop.spent else (2 if stop.accepted else 1)
	return history


func map_marks() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	for stop: Stop in stops:
		if stop.seen:
			marks.append({"position": stop.position, "title": stop.title(), "spent": stop.spent})
	return marks


func requests() -> Dictionary:
	var tasks := {}
	for stop: Stop in stops:
		if stop.accepted and not stop.spent:
			tasks[stop.target] = "%s · %s" % [stop.person, stop.objective()]
	return tasks
