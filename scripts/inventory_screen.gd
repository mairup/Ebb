extends Control

# Five 66px slots stay centred at the bottom of the project's reference viewport.
const SLOT_SIZE: int = 66
const GAP: int = 7
const BAR_WIDTH: int = PlayerInventory.MAX_SLOTS * SLOT_SIZE + (PlayerInventory.MAX_SLOTS - 1) * GAP
const INK := Color("#172327")
const RIM := Color("#66716a")
const PAPER := Color("#f6efd9")
const AMBER := Color("#f5cb79")
var _inventory: PlayerInventory


func _ready() -> void:
	var player: Node = get_tree().get_first_node_in_group("player")
	if player != null:
		_inventory = player.get_node("Inventory") as PlayerInventory
		_inventory.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if _inventory == null:
		return
	var font: Font = ThemeDB.fallback_font
	var selected: Item = _inventory.inventory_array[_inventory.selected_slot]
	var caption: String = "Slot %d is empty" % (_inventory.selected_slot + 1)
	if selected != null:
		var hint: String = "F  " + selected.description if not selected.description.is_empty() else "G  Drop"
		caption = "%s   ·   %s" % [selected.item_name, hint]
	var caption_width: float = ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 21).x) + 32.0
	draw_rect(Rect2((size.x - caption_width) / 2.0, 0, caption_width, 32), Color("#192328ee"))
	draw_string(font, Vector2(0, 23), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 21, PAPER)
	var left: float = (size.x - BAR_WIDTH) * 0.5
	for index: int in PlayerInventory.MAX_SLOTS:
		var frame := Rect2(left + index * (SLOT_SIZE + GAP), 40.0, SLOT_SIZE, SLOT_SIZE)
		draw_rect(frame.grow(2.0), Color("#192328b8"))
		draw_rect(frame, INK)
		var is_selected: bool = index == _inventory.selected_slot
		draw_rect(frame, AMBER if is_selected else RIM, false, 3.0 if is_selected else 1.0)
		var item: Item = _inventory.inventory_array[index]
		if item != null:
			var texture: Texture2D = ItemIcons.get_icon(item.item_ID)
			if texture != null:
				var fitted: Vector2 = texture.get_size() * (46.0 / maxf(texture.get_width(), texture.get_height()))
				var position_in_slot: Vector2 = (frame.get_center() + Vector2(2, 1) - fitted / 2.0).round()
				draw_texture_rect(texture, Rect2(position_in_slot, fitted), false)
		draw_string(font, frame.position + Vector2(6, 19), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if is_selected else PAPER)
