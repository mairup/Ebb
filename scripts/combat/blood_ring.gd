class_name BloodRing
extends RefCounted

## Ricochets and pierced targets share one round. The firing order determines the streak.
class Round extends RefCounted:
	var outcome := 0 # Pending, hit (1), miss (-1) or cancelled at a doorway (2).
	var multiplier := 0
	var damage: float
	var contacts: Array[WeakRef] = []

var streak := 0
var pending: Array[Round] = []


func fire(damage: float) -> Round:
	var round := Round.new()
	round.damage = damage
	pending.append(round)
	return round


func settle(apply_damage: Callable) -> void:
	while not pending.is_empty() and pending[0].outcome != 0:
		var round: Round = pending.pop_front()
		if round.outcome == 1:
			round.multiplier = 3 if streak == 2 else 1
			streak = (streak + 1) % 3
			if round.multiplier == 3:
				for contact: WeakRef in round.contacts:
					var enemy: Node = contact.get_ref()
					if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
						apply_damage.call(enemy, round.damage * 2.0, true)
			round.contacts.clear()
		elif round.outcome == -1:
			streak = 0


func checkpoint_streak() -> int:
	# Save files omit airborne projectiles. Contacts already made still count.
	var result := streak
	for round: Round in pending:
		if round.outcome == 1: result = (result + 1) % 3
		elif round.outcome == -1: result = 0
	return result
