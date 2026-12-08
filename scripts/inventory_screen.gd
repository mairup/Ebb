extends Control

## The painted roll provides the lining, hardware and five pocket fronts.
## Each front bends from its bottom seam so its item can settle behind the lip.
const ROLL: Texture2D = preload("res://assets/surgeons_supply_roll.png")
const FRONTS: Array[Rect2] = [
	Rect2(298, 72, 79, 61), Rect2(385, 72, 79, 61), Rect2(473, 72, 79, 61),
	Rect2(560, 72, 79, 61), Rect2(648, 72, 79, 61)]
const PASSIVES := [&"gold_star", &"sickle_cell", &"fridge_magnet", &"blood_ring", &"hemophilia"]
const INK := Color("#352a1e")
const STAMP := Color("#593421")
const THREAD := Color("#efe1b4")
const IDENTIFIER_WIDTH := 239
var _inventory: PlayerInventory
var _title := SystemFont.new()
var _body := SystemFont.new()
var _stamp := SystemFont.new()
var _previous: Array[Item] = []
var _selected := -1
var _lifts := PackedFloat32Array([0,0,0,0,0])
var _tucks := PackedFloat32Array([0,0,0,0,0])
var _lift_motion: Array[Tween] = [null,null,null,null,null]
var _tuck_motion: Array[Tween] = [null,null,null,null,null]


func _ready() -> void:
	_title.font_names = PackedStringArray(["Georgia", "Noto Serif", "DejaVu Serif"])
	_title.font_weight = 700
	_body.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	_body.font_weight = 600
	_stamp.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	_stamp.font_weight = 700
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		_inventory = player.get_node("Inventory") as PlayerInventory
		_previous.assign(_inventory.inventory_array)
		_selected = _inventory.selected_slot
		_lifts[_selected] = 1.0
		_inventory.changed.connect(_pack_changed)


func _pack_changed() -> void:
	for slot: int in PlayerInventory.MAX_SLOTS:
		var item := _inventory.inventory_array[slot]
		if _previous[slot] != item:
			_previous[slot] = item
			if _tuck_motion[slot] != null:
				_tuck_motion[slot].kill()
			_tucks[slot] = 1.0 if item != null else -0.62
			var movement := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			movement.tween_method(_tuck.bind(slot), _tucks[slot], 0.0, 0.38)
			_tuck_motion[slot] = movement
	if _selected != _inventory.selected_slot:
		var previous := _selected
		_selected = _inventory.selected_slot
		_move_front(previous, 0.0)
		_move_front(_selected, 1.0)
	queue_redraw()


func _move_front(slot: int, target: float) -> void:
	if _lift_motion[slot] != null:
		_lift_motion[slot].kill()
	var movement := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	movement.tween_method(_lift.bind(slot), _lifts[slot], target, 0.27)
	_lift_motion[slot] = movement


func _lift(value: float, slot: int) -> void:
	_lifts[slot] = value
	queue_redraw()


func _tuck(value: float, slot: int) -> void:
	_tucks[slot] = value
	queue_redraw()


func _draw() -> void:
	if _inventory == null:
		return
	draw_texture(ROLL, Vector2.ZERO)
	_identifier(_inventory.inventory_array[_selected])
	for slot: int in PlayerInventory.MAX_SLOTS:
		_pocket(slot)


func _identifier(item: Item) -> void:
	var mode := "F USE"
	var name_text := "Empty pocket"
	var details := "Walk over a supply to pack it."
	if item == null:
		mode = "1–5 PICK"
	else:
		name_text = item.item_name
		details = item.description.trim_prefix("Carried · ")
		if item.kind in PASSIVES:
			mode = "CARRIED"
		match item.kind:
			&"sickle_cell": details = "Hit two foes per shot. +20% blood drain."
			&"blood_ring": details = "Third hit triples damage. Misses cost 5 HP."
			&"gold_star": details = "+20% XP from enemies."
			&"chalk":
				mode = "F MARK"
				details = "Move the ground and map mark here."
			&"":
				mode = "G DROP"
				details = "Press Q to throw this item."
	var packed := PlayerInventory.MAX_SLOTS - _inventory.inventory_array.count(null)
	draw_string(_stamp, Vector2(36,39), "%d/5 PACKED  ·  %s" % [packed,mode], HORIZONTAL_ALIGNMENT_LEFT, IDENTIFIER_WIDTH, 18, STAMP)
	var heading_font := 27
	while heading_font > 21 and _title.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT,-1,heading_font).x > IDENTIFIER_WIDTH:
		heading_font -= 1
	draw_string(_title, Vector2(35,68), name_text, HORIZONTAL_ALIGNMENT_LEFT, IDENTIFIER_WIDTH, heading_font, INK)
	var body_font := 21
	while body_font > 17 and _body.get_multiline_string_size(details,HORIZONTAL_ALIGNMENT_LEFT,IDENTIFIER_WIDTH,body_font).y > 56:
		body_font -= 1
	draw_multiline_string(_body, Vector2(36,94), details, HORIZONTAL_ALIGNMENT_LEFT, IDENTIFIER_WIDTH, body_font, 2, INK)


func _pocket(slot: int) -> void:
	var source := FRONTS[slot]
	var center_x := source.get_center().x
	var lift := _lifts[slot]
	var tuck := _tucks[slot]
	var lip_shift := roundf(-8.0*lift - 6.0*tuck)
	var front := Rect2(source.position + Vector2(0,lip_shift), source.size - Vector2(0,lip_shift))
	# Hide the resting flap under an extension of its actual dark back lining.
	draw_texture_rect_region(ROLL, source, Rect2(source.position - Vector2(0,8),Vector2(source.size.x,5)))
	var item := _inventory.inventory_array[slot]
	if item != null:
		var icon := ItemIcons.get_icon(item.item_ID)
		if icon != null:
			var width := 53.0 + lift*4.0
			var fitted := icon.get_size() * width / maxf(icon.get_width(),icon.get_height())
			var at := Vector2(center_x, 49.0 - lift*8.0 - tuck*24.0).round()
			draw_set_transform(at, -0.065*tuck)
			draw_texture_rect(icon,Rect2((-fitted*0.5).round(),fitted),false)
			draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(ROLL, front, source)
	var label_y := roundf(126.0-lift*2.0)
	var digit := str(slot+1)
	var left := center_x-13.0
	if lift > 0.02:
		# A folded linen tail lifts beneath the selected brass snap.
		var tail := PackedVector2Array([Vector2(left,104),Vector2(left+26,104),
			Vector2(left+26,label_y+7),Vector2(left+13,label_y+3),Vector2(left,label_y+7)])
		draw_colored_polygon(tail, Color(THREAD,clampf(lift,0.0,1.0)))
		draw_dashed_line(Vector2(left+3,105),Vector2(left+23,105),Color(STAMP,clampf(lift,0.0,1.0)),1.0,3.0)
	var digit_color := THREAD.lerp(INK,clampf(lift,0.0,1.0))
	draw_string(_stamp, Vector2(left,label_y), digit, HORIZONTAL_ALIGNMENT_CENTER, 26, 21, digit_color)
