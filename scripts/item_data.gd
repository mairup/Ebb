class_name Item
extends Resource

# The four older pickup scenes already have numeric IDs. Expedition supplies start at 10.
const SUPPLIES := {
	&"fresh_meat": [10, "Fresh Meat", "Restores lost blood at once."],
	&"salted_jerky": [11, "Salted Jerky", "Stays the bleeding for a while."],
	&"wild_berries": [12, "Wild Berries", "Even odds of healing or losing blood."],
	&"soda_can": [13, "Soda Can", "Fire briefly without spending blood."],
	&"red_button": [14, "Red Button", "Clears incoming shots within reach."],
	&"frozen_berry": [15, "Frozen Berry", "Gives a sure-footed dodge on snow."],
	&"carrot": [16, "Carrot", "Lifts the marsh fog for a while."],
	&"dragon_fruit": [17, "Dragon Fruit", "Wards off the next falling rock."],
	&"honeycomb": [18, "Honeycomb", "Restores blood slowly. Walk while it works."],
	&"gold_star": [19, "Gold Star", "Learn more from every foe felled."],
	&"chalk": [20, "Chalk", "Marks your spot on ground and map."],
	&"vampire_teeth": [21, "Vampire Teeth", "Each shot draws blood back on its first hit."],
	&"sickle_cell": [22, "Sickle Cell", "Pierce two foes. Carrying it speeds bleeding."],
	&"garlic": [23, "Garlic", "Drives back foes that touch you."],
	&"ice_cube": [24, "Ice Cube", "Three hits on one foe freeze it briefly."],
	&"cracked_mirror": [25, "Cracked Mirror", "Shots skip once off a solid surface."],
	&"fridge_magnet": [26, "Fridge Magnet", "Draws dropped food from twice as far."],
	&"spare_battery": [27, "Spare Battery", "Keeps your last active effect going longer."],
	&"blood_ring": [28, "Blood Ring", "Third straight hit triples. Misses cost five blood."],
	&"hemophilia": [29, "Hemophilia", "Your blood trail wounds pursuers."],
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
