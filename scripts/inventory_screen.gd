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
# Splice the left buckle directly to the pockets. The linen label is now
# a separate pull-out at the same scale as the journal lettering.
const LABEL_CUT := 276
const BUCKLE := 17
const ROLL_SCALE := 0.76
const LABEL_WIDTH := 424
const TEXT_WIDTH := LABEL_WIDTH - 54
var _label_alpha: float = 0.0
var _label_motion: Tween
var _inventory: PlayerInventory
var _previous: Array[Item] = []
var _selected := -1
var _lifts := PackedFloat32Array([0,0,0,0,0])
var _tucks := PackedFloat32Array([0,0,0,0,0])
var _lift_motion: Array[Tween] = [null,null,null,null,null]
var _tuck_motion: Array[Tween] = [null,null,null,null,null]


func _ready() -> void:
	offset_left = offset_right - (ROLL.get_width() - LABEL_CUT)
	offset_top = offset_bottom - ROLL.get_height()
	pivot_offset = size
	scale = Vector2.ONE * ROLL_SCALE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_reveal_label)
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		_inventory = player.get_node("Inventory") as PlayerInventory
		_previous.assign(_inventory.inventory_array)
		_selected = _inventory.selected_slot
		_lifts[_selected] = 1.0
		_inventory.changed.connect(_pack_changed)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _inventory != null:
		var step := FRONTS[1].position.x - FRONTS[0].position.x
		var slot := floori((click.position.x - BUCKLE) / step)
		slot = clampi(slot, 0, PlayerInventory.MAX_SLOTS - 1)
		if _selected == slot:
			_reveal_label()
		else:
			_inventory.select_item(slot)


func _unhandled_key_input(event: InputEvent) -> void:
	# PlayerInventory emits no change when the same pocket is selected again.
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and is_visible_in_tree():
		var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
		if code == KEY_1 + _selected:
			_reveal_label()


func _reveal_label() -> void:
	if _label_motion != null:
		_label_motion.kill()
	_label_motion = create_tween()
	_label_motion.tween_method(_fade_label, _label_alpha, 1.0, 0.14)
	_label_motion.tween_interval(3.6)
	_label_motion.tween_method(_fade_label, 1.0, 0.0, 0.32)


func _fade_label(value: float) -> void:
	_label_alpha = value
	queue_redraw()


func _pack_changed() -> void:
	var selected_item := _inventory.inventory_array[_inventory.selected_slot]
	if _selected != _inventory.selected_slot or (_previous[_selected] != selected_item and selected_item != null):
		_reveal_label()
	elif selected_item == null and _previous[_selected] != null:
		# Let the use/drop notice stand on its own.
		if _label_motion != null:
			_label_motion.kill()
		_label_alpha = 0.0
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
	var buckle := Rect2(0, 0, BUCKLE, size.y)
	var pockets := Rect2(BUCKLE, 0, size.x - BUCKLE, size.y)
	draw_texture_rect_region(ROLL, buckle, buckle)
	draw_texture_rect_region(ROLL, pockets, Rect2(pockets.position + Vector2(LABEL_CUT, 0), pockets.size))
	if _label_alpha > 0.0:
		_identifier(_inventory.inventory_array[_selected])
	for slot: int in PlayerInventory.MAX_SLOTS:
		_pocket(slot)


func _identifier(item: Item) -> void:
	var action := "1–5   Select"
	var name_text := "Empty pocket"
	var details := "Walk over supplies to pack them."
	if item != null:
		name_text = item.item_name
		details = item.description
		action = "F   Use"
		if item.kind in Item.FOODS or item.kind in [&"carrot", &"frozen_berry", &"dragon_fruit", &"garlic"]:
			action = "F   Eat"
		if item.kind in PASSIVES:
			action = "Passive"
		match item.kind:
			&"soda_can": action = "F   Drink"
			&"chalk": action = "F   Mark"
			&"":
				action = "G   Drop"
				details = "Press Q to throw it." if item.throwable else ""
	var height := 94.0
	if FieldLedger.BODY.get_string_size(details, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x > TEXT_WIDTH:
		height += FieldLedger.BODY.get_height(22)
	var origin := Vector2(size.x - LABEL_WIDTH / ROLL_SCALE, -(height + 5.0) / ROLL_SCALE + 7.0 * (1.0 - _label_alpha))
	draw_set_transform(origin, 0.0, Vector2.ONE / ROLL_SCALE)
	var label := Rect2(0, 0, LABEL_WIDTH, height)
	draw_texture_rect_region(ROLL, label, Rect2(16, 8, 277, 130), Color(Color.WHITE, _label_alpha))
	var ink := Color(INK, _label_alpha)
	draw_string(FieldLedger.HEADING, Vector2(26, 42), name_text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH, 28, ink)
	draw_string(FieldLedger.HAND, Vector2(26, 41), action, HORIZONTAL_ALIGNMENT_RIGHT, TEXT_WIDTH, 23, Color(STAMP, _label_alpha))
	draw_multiline_string(FieldLedger.BODY, Vector2(27, 74), details, HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH, 22, 2, ink)
	draw_set_transform(Vector2.ZERO)


func _pocket(slot: int) -> void:
	var source := FRONTS[slot]
	var pocket := Rect2(source.position - Vector2(LABEL_CUT, 0), source.size)
	var center_x := pocket.get_center().x
	var lift := _lifts[slot]
	var tuck := _tucks[slot]
	var lip_shift := roundf(-8.0*lift - 6.0*tuck)
	var front := Rect2(pocket.position + Vector2(0,lip_shift), source.size - Vector2(0,lip_shift))
	# Hide the resting flap under an extension of its actual dark back lining.
	draw_texture_rect_region(ROLL, pocket, Rect2(source.position - Vector2(0,8),Vector2(source.size.x,5)))
	var item := _inventory.inventory_array[slot]
	if item != null:
		var icon := ItemIcons.get_icon(item.item_ID)
		if icon != null:
			var width := 58.0 + lift*4.0
			var fitted := icon.get_size() * width / maxf(icon.get_width(),icon.get_height())
			var at := Vector2(center_x, 45.0 - lift*8.0 - tuck*24.0).round()
			draw_set_transform(at, -0.065*tuck)
			draw_texture_rect(icon,Rect2((-fitted*0.5).round(),fitted),false)
			draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(ROLL, front, source)
	var label_y := roundf(126.0-lift*2.0)
	var digit := str(slot+1)
	var left := center_x - 15.0
	if lift > 0.02:
		# A folded linen tail lifts beneath the selected brass snap.
		var tail := PackedVector2Array([Vector2(left,104),Vector2(left+30,104),
			Vector2(left+30,label_y+7),Vector2(left+15,label_y+3),Vector2(left,label_y+7)])
		draw_colored_polygon(tail, Color(THREAD,clampf(lift,0.0,1.0)))
		draw_dashed_line(Vector2(left+3,105),Vector2(left+27,105),Color(STAMP,clampf(lift,0.0,1.0)),1.0,3.0)
	var digit_color := THREAD.lerp(INK,clampf(lift,0.0,1.0))
	draw_string(FieldLedger.BODY, Vector2(left, label_y + 1), digit, HORIZONTAL_ALIGNMENT_CENTER, 30, 29, digit_color)
