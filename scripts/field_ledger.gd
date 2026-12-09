class_name FieldLedger
extends RefCounted

## Physical pages, mountings and pencilled rules shared by the survey book and fold-out map.
const BOOK := preload("res://assets/field_ledger.png")
const PLATES := preload("res://assets/training_plates.png")
const HEADING := preload("res://assets/fonts/Radley-Regular.ttf")
const HAND := preload("res://assets/fonts/Radley-Italic.ttf")
const BODY := preload("res://assets/fonts/Spectral-Medium.ttf")
const BOOK_RECT := Rect2(55, 33, 1810, 1018)
const INK := Color("#392f22")
const PENCIL := Color("#554735")
const OXBLOOD := Color("#832e27")
const EDGE := Color("#98764b")
const GOLD := Color("#b38345")
const CREAM := Color("#ecdcbb")
const MOSS := Color("#424e39")


static func book(canvas: CanvasItem) -> void:
	canvas.draw_rect(Rect2(-80,-80,2080,1240), Color("#272b20"))
	for i: int in range(-1, 21):
		var y := 55.0 * i
		canvas.draw_line(Vector2(0,y), Vector2(1920,y - 14), Color("#7372521f"), 1.5)
	canvas.draw_rect(Rect2(67, 45, BOOK_RECT.size.x, BOOK_RECT.size.y), Color("#171a14bb"))
	canvas.draw_texture_rect(BOOK, BOOK_RECT, false)


static func slip(canvas: CanvasItem, area: Rect2, tone: Color = Color("#eedfc2")) -> void:
	canvas.draw_rect(Rect2(area.position + Vector2(5, 7), area.size), Color("#33291d75"))
	canvas.draw_rect(area, tone)
	var sheet := BOOK.get_size()
	var sample := Rect2(sheet * Vector2(0.10, 0.11), sheet * Vector2(0.29, 0.52))
	canvas.draw_texture_rect_region(BOOK, area, sample, Color(1.0, 0.98, 0.94, 0.52))
	canvas.draw_rect(area, Color("#87674999"), false, 1.5)


static func tack(canvas: CanvasItem, center: Vector2, radius: float = 6.0) -> void:
	canvas.draw_circle(center + Vector2(1.5, 2.0), radius + 1.0, Color("#5d42245f"), true,-1,true)
	canvas.draw_circle(center, radius, Color("#765433"), true,-1,true)
	canvas.draw_circle(center - Vector2(0.6, 0.8), radius * 0.76, Color("#be955c"), true,-1,true)
	canvas.draw_circle(center - Vector2(radius*0.26, radius*0.32), radius * 0.28, Color("#ecce8a"), true,-1,true)


static func rule(canvas: CanvasItem, from: Vector2, to: Vector2, tint: Color = Color("#8a6743")) -> void:
	canvas.draw_polyline(PackedVector2Array([from, from.lerp(to,0.27)+Vector2(0,0.5), from.lerp(to,0.73)-Vector2(0,0.7),to]),tint,1.8,true)


static func turn_page(canvas: CanvasItem, age: float) -> void:
	if age >= 0.34:
		return
	var rest := pow(maxf(0.0, 1.0 - age / 0.34), 1.7)
	var height := 408.0 * rest
	# Once the fold is shorter than one design pixel its vertices converge.
	if height < 1.0:
		return
	var corner := BOOK_RECT.position + Vector2(BOOK_RECT.size.x - 26, 29)
	var along := corner - Vector2(745.0 * rest, 0)
	var down := corner + Vector2(0, height)
	var fold := corner + Vector2(-270.0, 146.0) * rest
	canvas.draw_colored_polygon(PackedVector2Array([along + Vector2(4,4) * rest, corner, down + Vector2(0,9) * rest, fold + Vector2(0,13) * rest]), Color("#30261d5b"))
	canvas.draw_colored_polygon(PackedVector2Array([along,corner,down,fold]), Color("#d6bd91"))
	canvas.draw_colored_polygon(PackedVector2Array([along,fold,down]), Color("#ecd9b2"))
	canvas.draw_line(along, fold, EDGE, 1, true)
