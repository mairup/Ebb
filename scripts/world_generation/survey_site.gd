class_name SurveySite
extends RefCounted

## One place on a survey sheet. Its id also indexes the atlas's sites array.
var id: int
var kind: StringName
var title: String
var position: Vector2
var region: int
var risk: int
var neighbors := PackedInt32Array()
