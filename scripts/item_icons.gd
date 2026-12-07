extends Node

const TEAM_SHEET: Texture2D = preload("res://assets/items_sprite.png")
const SUPPLY_SHEET: Texture2D = preload("res://assets/expedition_supplies.png")
const BIOME_FOODS: Texture2D = preload("res://assets/biome_foods.svg")

var _icons: Dictionary[int, Texture2D] = {}


func _ready() -> void:
	# The soda reuses the team's illustrated can. The other supplies share 20px icons.
	var ordered_kinds: Array[StringName] = [&"fresh_meat", &"salted_jerky", &"wild_berries", &"red_button", &"frozen_berry"]
	for index: int in ordered_kinds.size():
		var id: int = Item.SUPPLIES[ordered_kinds[index]][0]
		register(id, SUPPLY_SHEET, Rect2(index * 20, 0, 20, 20))
	register(Item.SUPPLIES[&"soda_can"][0], TEAM_SHEET, Rect2(16, 69, 32, 55))
	register(Item.SUPPLIES[&"carrot"][0], BIOME_FOODS, Rect2(0, 0, 20, 20))
	register(Item.SUPPLIES[&"dragon_fruit"][0], BIOME_FOODS, Rect2(20, 0, 20, 20))


func register(item_ID: int, texture: Texture2D, region: Rect2) -> void:
	var icon := AtlasTexture.new()
	icon.atlas = texture
	icon.region = region
	icon.filter_clip = true
	_icons[item_ID] = icon


func register_from_sprite(item_ID: int, sprite: Sprite2D) -> void:
	register(item_ID, sprite.texture, sprite.region_rect)


func get_icon(item_ID: int) -> Texture2D:
	return _icons.get(item_ID)
