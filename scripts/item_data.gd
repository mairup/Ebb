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
}

@export var item_ID: int
@export var item_name: String
@export var path_to_scene: String
@export var throwable: bool

var kind: StringName
var description: String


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
