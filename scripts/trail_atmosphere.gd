class_name TrailAtmosphere
extends Node2D

signal rock_landed(at: Vector2, footprint: Vector2, damage: float)

## Pools of lamplight sit in the world. The weather pass sits under the field HUD.
const WEATHER_SHADER := preload("res://assets/trail_weather.gdshader")
const AMBIENT := [Color("#cbd3ca"), Color("#a9c8b9"), Color("#b8cbdc"), Color("#c8c0b7"), Color("#c5afa6")]
# Grasslands carry loose leaves and seed fluff. In the fen, fireflies take over.
# The last channel fades out all outdoor light shafts below ground.
const AIR := [Vector3(1, 0, 1), Vector3(0, 1, 0.55), Vector3(0, 0, 0.7), Vector3(0.22, 0, 0.85), Vector3.ZERO]
const WEATHER := [Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.ZERO, Vector3.BACK]
const FOG_PERIOD: float = 23.0 # Long enough for a clear crossing between dense banks.
const KILN_PREVIEW_MARGIN := 256.0 # About one second at a run before entering the room.
var _underground := false
var under_roof: bool = false:
	set(value):
		under_roof = value
		if _rocks != null:
			_rocks.under_roof = value
		if kiln_fall != null:
			kiln_fall.under_roof = value
var _ambient := CanvasModulate.new()
var _rocks: LavaRockfall
var kiln_fall: LavaRockfall
var _kiln: EncounterRoom
var _material := ShaderMaterial.new()
var _lamp_texture := GradientTexture2D.new()
var _weather: Vector3 = Vector3.ZERO
var _air := Vector3.ZERO
var _player: ExpeditionPlayer
var _camera: Camera2D
var _time: float = 0.0
var _swamp_time: float = 0.0
var _rain: float = 0.0


func setup(player: ExpeditionPlayer, camera: Camera2D, world_seed: WorldSeed) -> void:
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
	_rocks = LavaRockfall.new()
	_rocks.under_roof = under_roof
	_rocks.rock_landed.connect(rock_landed.emit)
	add_child(_rocks)
	_rocks.setup(player, world_seed.make_rng("falling_rocks"))
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var weather_rect := ColorRect.new()
	weather_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = WEATHER_SHADER
	weather_rect.material = _material
	layer.add_child(weather_rect)
	weather_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## The roof sheds stones onto one crossing. Players can observe a complete cycle from shelter.
func set_kiln(room: EncounterRoom) -> void:
	_kiln = room
	_rocks.kiln_area = room.bounds.grow(KILN_PREVIEW_MARGIN)
	kiln_fall = LavaRockfall.new()
	kiln_fall.kiln_area = _rocks.kiln_area
	kiln_fall.fixed_site = room.hazard
	kiln_fall.under_roof = under_roof
	kiln_fall.scale = Vector2(1.7, 1.55)
	kiln_fall.rock_landed.connect(rock_landed.emit)
	add_child(kiln_fall)
	kiln_fall.setup(_player, null)


func add_lamp(holder: Node2D, offset: Vector2, radius_scale: float, color: Color, strength: float) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = _lamp_texture
	light.texture_scale = radius_scale
	light.color = color
	light.energy = strength
	light.position = offset
	holder.add_child(light)
	return light


func set_underground(value: bool) -> void:
	_underground = value
	under_roof = value
	_camera.offset = Vector2.ZERO
	if value:
		_weather = Vector3.ZERO
		_air = Vector3.ZERO
		_rain = 0.0


func _process(delta: float) -> void:
	if _player == null:
		return
	var region := _player.region
	var ease := 1.0 - exp(-1.6 * delta)
	# The siding is beyond half a screen vertically. Ease the view toward the crossing.
	var look := Vector2.ZERO
	if under_roof and _kiln != null and _kiln.bounds.has_point(_player.global_position):
		look = (_kiln.hazard - _camera.global_position) * 0.5
	if not _camera.offset.is_equal_approx(look):
		_camera.offset = _camera.offset.lerp(look, 1.0 - exp(-4.0 * delta))
	_ambient.color = _ambient.color.lerp(Color("#b5b7a9") if _underground else AMBIENT[region], ease)
	var weather_target: Vector3 = Vector3.ZERO if _underground else WEATHER[region]
	if under_roof:
		weather_target *= Vector3(1.0, 0.18, 0.18)
	_weather = _weather.lerp(weather_target, ease)
	_time = fmod(_time + delta, 3600.0)
	var rain_phase := fmod(_time, 34.0)
	var rain_band := smoothstep(3.0, 7.0, rain_phase) * (1.0 - smoothstep(14.0, 18.0, rain_phase))
	var rain_target := rain_band if not _underground and region in [0, 1] else 0.0
	_rain = lerpf(_rain, rain_target * (0.14 if under_roof else 1.0), ease)
	if region == 1:
		_swamp_time = fmod(_swamp_time + delta, FOG_PERIOD)
	var air_target: Vector3 = Vector3.ZERO if under_roof or _underground else AIR[region]
	_air = _air.lerp(air_target, ease)
	_material.set_shader_parameter("air", _air * (1.0 - 0.85 * _rain))
	_material.set_shader_parameter("weather", _weather)
	_material.set_shader_parameter("fog_density", fog_density())
	_material.set_shader_parameter("rain", _rain)
	_material.set_shader_parameter("player_world", _player.global_position)
	_material.set_shader_parameter("travel_time", _time)
	_material.set_shader_parameter("camera_world", _camera.get_screen_center_position())
	_material.set_shader_parameter("view_extent", get_viewport_rect().size / _camera.zoom)


## Dense banks cross the swamp slowly, leaving a clear interval between them.
func fog_density() -> float:
	if _underground or _player.region != 1 or _player.clear_sight_left > 0.0:
		return 0.0
	return smoothstep(1.0, 4.5, _swamp_time) * (1.0 - smoothstep(11.0, 15.0, _swamp_time))
