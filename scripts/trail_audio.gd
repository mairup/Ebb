class_name TrailAudio
extends Node

## Synthesized wind, water, ice, stone and embers crossfade at region borders.
## Opening the journal or talking to a survivor fades the landscape into silence.
const AMBIENCE: Array[AudioStreamWAV] = [
	preload("res://assets/audio/grasslands.wav"), preload("res://assets/audio/swamp.wav"),
	preload("res://assets/audio/ice.wav"), preload("res://assets/audio/rocky.wav"),
	preload("res://assets/audio/lava.wav")
]
const STEPS: Array[AudioStreamWAV] = [
	preload("res://assets/audio/step_grasslands.wav"), preload("res://assets/audio/step_swamp.wav"),
	preload("res://assets/audio/step_ice.wav"), preload("res://assets/audio/step_rocky.wav"),
	preload("res://assets/audio/step_lava.wav")
]
# Quiet foreground cues sit above the bed, which changes over about two seconds.
const BED_GAIN: float = 0.18
const STEP_PITCH := [0.94, 1.03, 0.98, 1.07]
var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _beds: Array[AudioStreamPlayer] = []
var _foot := AudioStreamPlayer.new()
var _warning := AudioStreamPlayer.new()
var _next_voice: int = 0
var _region: int = 0
var _step_index: int = 0
var _exploring: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sounds[&"shot"] = _tone(0.21, PackedFloat32Array([178.0, 39.0]), true)
	_sounds[&"hurt"] = _tone(0.27, PackedFloat32Array([123.0, 48.0]), true)
	_sounds[&"supply"] = _tone(0.19, PackedFloat32Array([221.0, 331.0]))
	_sounds[&"stone"] = _tone(1.15, PackedFloat32Array([196.0, 293.66, 349.23]))
	# The ferryman's two short bells and one long, with a low rail chime underneath.
	_sounds[&"arrival"] = _mail_bells()
	_sounds[&"challenge"] = _tone(0.88, PackedFloat32Array([130.81, 123.47, 73.42]))
	_sounds[&"win"] = _tone(1.55, PackedFloat32Array([196.0, 233.08, 293.66, 392.0]))
	_sounds[&"loss"] = _tone(1.15, PackedFloat32Array([196.0, 185.0, 110.0]))
	for i: int in 4:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for bed_stream: AudioStreamWAV in AMBIENCE:
		bed_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		bed_stream.loop_end = roundi(bed_stream.get_length() * bed_stream.mix_rate)
		var bed := AudioStreamPlayer.new()
		bed.stream = bed_stream
		bed.volume_linear = 0.0
		add_child(bed)
		_beds.append(bed)
	_foot.volume_db = -12.0
	add_child(_foot)
	# Two short reed notes above the footfalls leave time to react to the strike.
	_warning.stream = _tone(0.24, PackedFloat32Array([622.25, 880.0]))
	_warning.volume_db = -8.0
	_warning.max_polyphony = 2
	add_child(_warning)


func follow(player: ExpeditionPlayer) -> void:
	_change_region(player.region)
	player.region_changed.connect(_change_region)
	player.footstep.connect(_step)


func set_exploring(active: bool) -> void:
	_exploring = active
	if not active:
		_warning.stop()
		_foot.stop()


func _change_region(region: int) -> void:
	_region = clampi(region, 0, AMBIENCE.size() - 1)


func _process(delta: float) -> void:
	for index: int in _beds.size():
		var bed := _beds[index]
		var audible := _exploring and index == _region
		if not bed.playing:
			if not audible:
				continue
			bed.volume_linear = 0.0
			bed.play()
		var goal := BED_GAIN if audible else 0.0
		var gain := move_toward(bed.volume_linear, goal, BED_GAIN * delta / 1.8)
		bed.volume_linear = gain
		if not audible and is_zero_approx(gain):
			bed.stop()


func _step() -> void:
	if not _exploring:
		return
	_foot.stream = STEPS[_region]
	_foot.pitch_scale = STEP_PITCH[_step_index]
	_step_index = (_step_index + 1) % STEP_PITCH.size()
	_foot.play()


func cue(id: StringName) -> void:
	if id == &"hostile_windup":
		if _exploring:
			_warning.play()
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sounds[id]
	voice.volume_db = -11.0 if id == &"shot" else -9.0
	voice.play()


func _mail_bells() -> AudioStreamWAV:
	const RATE := 22050
	var samples := PackedByteArray()
	samples.resize(RATE * 4)
	for index: int in RATE * 2:
		var t := float(index) / RATE
		var onset := 0.66 if t >= 0.66 else (0.25 if t >= 0.25 else 0.0)
		var age := t - onset
		var phase := TAU * age * (392.0 if onset > 0.5 else 523.25)
		var envelope := minf(1.0, age * 160) * exp(-age * (4.4 if onset > 0.5 else 16.0))
		var bell := sin(phase) + 0.30 * sin(phase * 2.013) + 0.13 * sin(phase * 4.77)
		var rail := sin(TAU * t * 98.0) * sin(t * PI * 0.5) * 0.14
		samples.encode_s16(index * 2, roundi((bell * envelope + rail) * 15200))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	return wave


func _tone(seconds: float, notes: PackedFloat32Array, slide: bool = false) -> AudioStreamWAV:
	const RATE := 22050
	var count := roundi(seconds * RATE)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var angle := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	var grain := 0.0
	for i: int in count:
		var t := float(i) / count
		var step := minf(t * notes.size(), notes.size() - 0.001)
		var freq := lerpf(notes[0], notes[-1], t) if slide else notes[floori(step)]
		var beat := t if slide else fmod(step, 1.0)
		var envelope := minf(beat * 18.0, 1.0) * pow(1.0 - beat, 1.6)
		angle += TAU * freq / RATE
		grain = lerpf(grain, rng.randf_range(-1, 1), 0.23)
		var body := sin(angle) + 0.19 * sin(2.0 * angle) + 0.08 * sin(3.0 * angle)
		var sample_value := (body + (1.7 * grain * exp(-12.0 * beat) if slide else 0.0)) * envelope
		samples.encode_s16(i * 2, roundi(sample_value * 20000))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	return wave
