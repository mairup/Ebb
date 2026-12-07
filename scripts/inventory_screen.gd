extends Control

## Five quick-access pockets in the lower-right supply case.
const FRAME := Vector2(70, 77)
const STEP := 75.0
const PAPER := Color("#e8e4cf")
const GREEN := Color("#a9cf91")
const RIM := Color("#647165")
const MUTE := Color("#b7c1af")
const INK := Color("#171e1d")
var _inventory: PlayerInventory
var _mono := SystemFont.new()
var _body := SystemFont.new()


func _ready() -> void:
	_mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	_body.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	var player: Node = get_tree().get_first_node_in_group("player")
	if player != null:
		_inventory = player.get_node("Inventory") as PlayerInventory
		_inventory.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if _inventory == null:
		return
	var case_rect := Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(Vector2(3, 4), size), Color(0, 0, 0, 0.3))
	draw_rect(case_rect, Color(0.055, 0.079, 0.077, 0.96))
	draw_rect(case_rect, RIM, false, 1.4)
	var used := PlayerInventory.MAX_SLOTS - _inventory.inventory_array.count(null)
	draw_string(_mono, Vector2(19, 28), "SUPPLY CASE   %d/5" % used, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GREEN)
	var selected := _inventory.inventory_array[_inventory.selected_slot]
	var caption := "Empty pocket" if selected == null else selected.item_name
	draw_string(_body, Vector2(18, 61), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, PAPER)
	if selected != null:
		var hint := "F  " + selected.description if not selected.description.is_empty() else "G  Drop item"
		draw_multiline_string(_body, Vector2(19, 86), hint, HORIZONTAL_ALIGNMENT_LEFT, 251, 20, 2, MUTE)
	for slot: int in PlayerInventory.MAX_SLOTS:
		var at := Vector2(283 + slot * STEP, 20)
		var rect := Rect2(at, FRAME)
		var active := slot == _inventory.selected_slot
		draw_rect(rect, Color("#29362d") if active else Color("#171e1c"))
		draw_rect(rect, GREEN if active else Color("#4b584e"), false, 2.5 if active else 1.0)
		if active:
			draw_rect(Rect2(at + Vector2(1, FRAME.y - 5), Vector2(FRAME.x - 2, 4)), GREEN)
		var item := _inventory.inventory_array[slot]
		if item != null:
			var texture: Texture2D = ItemIcons.get_icon(item.item_ID)
			if texture != null:
				var fitted := texture.get_size() * (44.0 / maxf(texture.get_width(), texture.get_height()))
				draw_texture_rect(texture, Rect2((rect.get_center() + Vector2(3, 3) - fitted / 2.0).round(), fitted), false)
		draw_string(_mono, at + Vector2(6, 18), str(slot + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GREEN if active else MUTE)
