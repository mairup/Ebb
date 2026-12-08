class_name Item
extends Resource

# The four older pickup scenes already have numeric IDs. Expedition supplies start at 10.
const SUPPLIES := {
	&"fresh_meat": [10, "Fresh Meat", "Heal 25 HP"],
	&"salted_jerky": [11, "Salted Jerky", "Pause health drain for 12s"],
	&"wild_berries": [12, "Wild Berries", "Coin flip: gain 50 or lose 10 HP"],
	&"soda_can": [13, "Soda Can", "Free blood shots for 6s"],
	&"red_button": [14, "Red Button", "Clear nearby enemy shots"],
	&"frozen_berry": [15, "Frozen Berry", "Full dodge speed on snow for 12s"],
	&"carrot": [16, "Carrot", "Clear swamp fog for 12s"],
	&"dragon_fruit": [17, "Dragon Fruit", "Block one falling rock"],
	&"honeycomb": [18, "Honeycomb", "Heal 40 HP over 6s with slow footing"],
	&"gold_star": [19, "Gold Star", "+20% enemy XP while carried"],
	&"chalk": [20, "Chalk", "Move your reusable ground and map mark"],
	&"vampire_teeth": [21, "Vampire Teeth", "6s of shots that heal 2 HP on first hit"],
	&"sickle_cell": [22, "Sickle Cell", "Hit up to two enemies per shot. Bleed 20% faster while carried"],
	&"garlic": [23, "Garlic", "Repel touching enemies for 4s"],
	&"ice_cube": [24, "Ice Cube", "For 12s, three hits freeze a foe for 2s"],
	&"cracked_mirror": [25, "Cracked Mirror", "Shots ricochet once for 8s"],
	&"fridge_magnet": [26, "Fridge Magnet", "Carried · Double food pickup reach"],
	&"spare_battery": [27, "Spare Battery", "Extend the latest combat effect by 3s"],
	&"blood_ring": [28, "Blood Ring", "Carried · Third hit triples. Misses cost 5 HP"],
	&"hemophilia": [29, "Hemophilia", "Carried · Blood tracks hurt pursuers"],
}
const FOODS := [&"fresh_meat", &"salted_jerky", &"honeycomb", &"wild_berries"]
const LEGACY_PICKUPS := ["res://scenes/Apple.tscn", "res://scenes/bannana.tscn", "res://scenes/bottle.tscn", "res://scenes/can.tscn"]

@export var item_ID: int
@export var item_name: String
@export var path_to_scene: String
@export var throwable: bool

var kind: StringName
var description: String


func record_key() -> String:
	return String(kind) if kind != &"" else path_to_scene


## Early pickup scenes store their item as a subresource. Checkpoints accept only known items.
static func from_key(key: String) -> Item:
	if SUPPLIES.has(StringName(key)):
		return supply(StringName(key))
	if key in LEGACY_PICKUPS:
		var scene := load(key) as PackedScene
		var pickup := scene.instantiate()
		var original: Item = pickup.get("item")
		pickup.free()
		return original
	return null


## Returns an expedition supply resource shared by pickup and inventory presentation.
static func supply(supply_kind: StringName) -> Item:
	if not SUPPLIES.has(supply_kind):
		push_error("Unknown expedition supply '%s'." % supply_kind)
		return null
	var definition: Array = SUPPLIES[supply_kind]
	var result := Item.new()
	result.kind = supply_kind
	result.item_ID = definition[0]
	result.item_name = definition[1]
	result.description = definition[2]
	result.throwable = true
	result.path_to_scene = "res://scenes/supply_pickup.tscn"
	return result
