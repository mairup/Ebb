class_name TrailAtmosphere
extends Node2D

## Pools of lamplight sit in the world. The weather pass sits under the field HUD.
const WEATHER_SHADER := preload("res://assets/trail_weather.gdshader")
const AMBIENT := [Color("#c1c9c0"), Color("#9cb7a9"), Color("#b7c8d3"), Color("#b9b6b0"), Color("#c5afa6")]
const WEATHER := [Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.ZERO, Vector3.BACK]
var _ambient := CanvasModulate.new()
var _material := ShaderMaterial.new()
var _lamp_texture := GradientTexture2D.new()
var _weather: Vector3 = Vector3.ZERO
var _player: ExpeditionPlayer
var _camera: Camera2D
var _time: float = 0.0


func setup(player: ExpeditionPlayer, camera: Camera2D) -> void:
	_player = player
	_camera = camera
	_ambient.color = AMBIENT[0]
	add_child(_ambient)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.46, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(0.75, 0.75, 0.75), Color(0.26, 0.26, 0.26), Color.BLACK])
	_lamp_texture.gradient = gradient
	_lamp_texture.width = 192
	_lamp_texture.height = 192
	_lamp_texture.fill = GradientTexture2D.FILL_RADIAL
	_lamp_texture.fill_from = Vector2(0.5, 0.5)
	_lamp_texture.fill_to = Vector2(1.0, 0.5)
	add_lamp(player, Vector2(0, -38), 1.75, Color("#ead6a4"), 0.34)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var weather_rect := ColorRect.new()
	weather_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = WEATHER_SHADER
	weather_rect.material = _material
	layer.add_child(weather_rect)
	weather_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func add_lamp(holder: Node2D, offset: Vector2, radius_scale: float, color: Color, strength: float) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = _lamp_texture
	light.texture_scale = radius_scale
	light.color = color
	light.energy = strength
	light.position = offset
	holder.add_child(light)
	return light


func _process(delta: float) -> void:
	if _player == null:
		return
	var region := _player.region
	var ease := 1.0 - exp(-1.6 * delta)
	_ambient.color = _ambient.color.lerp(AMBIENT[region], ease)
	_weather = _weather.lerp(WEATHER[region], ease)
	_time = fmod(_time + delta, 3600.0)
	_material.set_shader_parameter("weather", _weather)
	_material.set_shader_parameter("travel_time", _time)
	_material.set_shader_parameter("camera_world", _camera.get_screen_center_position())
	_material.set_shader_parameter("view_extent", get_viewport_rect().size / _camera.zoom)
