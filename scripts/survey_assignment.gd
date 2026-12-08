class_name SurveyAssignment
extends RefCounted

enum Job { ARM, MEDICINE, RADIO, RESCUE }
var job: Job
var target: SurveySite
var candidates := PackedInt32Array()
var searched: Dictionary = {}
var carrying := false
var finished := false
var _source_order := PackedInt32Array()


func setup(atlas: SurveyAtlas, world: WorldSeed, chapter: int, previous_job: int = -1, forced_job: int = -1) -> void:
	job = Job.ARM if chapter == 1 else [Job.MEDICINE, Job.RADIO, Job.RESCUE][(chapter - 2) % 3]
	var rng := world.make_rng("commission_%d" % chapter)
	if chapter > 4:
		var offers: Array[Job] = [Job.MEDICINE, Job.RADIO, Job.RESCUE]
		offers.erase(previous_job)
		job = offers[rng.randi_range(0, offers.size() - 1)]
	if forced_job >= Job.ARM and forced_job <= Job.RESCUE:
		job = forced_job as Job
	var types: Array[StringName] = [&"ruin", &"village", &"relay", &"den"]
	for site: SurveySite in atlas.sites:
		if site.kind == types[job]:
			candidates.append(site.id)
	target = atlas.target if job == Job.ARM else atlas.sites[candidates[rng.randi_range(0, candidates.size() - 1)]]
	for id: int in candidates:
		if id != target.id:
			_source_order.append(id)
	for i: int in range(_source_order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := _source_order[i]
		_source_order[i] = _source_order[j]
		_source_order[j] = temp


func purpose() -> String:
	match job:
		Job.ARM: return "Recover your missing arm"
		Job.MEDICINE: return "Deliver the medicine to a refuge" if carrying else "Find the missing medicine case"
		Job.RADIO: return "Restore the field relays · %d/2" % (2 - candidates.size())
		_: return "Lead the scout to a refuge" if carrying else "Find the missing survey scout"


## Independent witness and radio readings each narrow four possible places to two.
func narrow(from_radio: bool) -> void:
	if job == Job.RADIO or carrying or _source_order.is_empty():
		return
	var decoy := _source_order[0 if from_radio else 1]
	var remaining := PackedInt32Array()
	for id: int in candidates:
		if id == target.id or id == decoy:
			remaining.append(id)
	candidates = remaining


func snapshot() -> Dictionary:
	return {"candidates": candidates, "searched": searched.duplicate(), "carrying": carrying, "finished": finished}


func restore(state: Dictionary) -> void:
	if state.is_empty():
		return
	candidates = state.get("candidates", candidates)
	searched = state.get("searched", {})
	carrying = state.get("carrying", false)
	finished = state.get("finished", false)
