class_name TrailAudio
extends Node

## Short synthesized cues keep combat and landmark feedback audible without external assets.
var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0


func _ready() -> void:
	_sounds[&"shot"] = _tone(0.13, PackedFloat32Array([225.0, 57.0]), true)
	_sounds[&"hurt"] = _tone(0.19, PackedFloat32Array([120.0, 66.0]), true)
	_sounds[&"supply"] = _tone(0.22, PackedFloat32Array([440.0, 660.0]))
	_sounds[&"stone"] = _tone(0.73, PackedFloat32Array([392.0, 493.88, 587.33, 783.99]))
	_sounds[&"challenge"] = _tone(0.68, PackedFloat32Array([146.83, 130.81, 98.0]))
	_sounds[&"win"] = _tone(1.05, PackedFloat32Array([392.0, 493.88, 587.33, 783.99, 987.77]))
	_sounds[&"loss"] = _tone(0.85, PackedFloat32Array([261.63, 220.0, 164.81, 130.81]))
	for i: int in 4:
		var voice := AudioStreamPlayer.new()
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
		_voices.append(voice)


func cue(id: StringName) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sounds[id]
	voice.volume_db = -12.0 if id == &"shot" else -7.0
	voice.play()


func _tone(seconds: float, notes: PackedFloat32Array, slide: bool = false) -> AudioStreamWAV:
	const RATE := 22050
	var count := roundi(seconds * RATE)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var angle := 0.0
	for i: int in count:
		var t := float(i) / count
		var step := minf(t * notes.size(), notes.size() - 0.001)
		var freq := lerpf(notes[0], notes[-1], t) if slide else notes[floori(step)]
		var beat := t if slide else fmod(step, 1.0)
		var envelope := minf(beat * 18.0, 1.0) * pow(1.0 - beat, 1.6)
		angle += TAU * freq / RATE
		var sample_value := (sin(angle) + 0.19 * sin(2.0 * angle) + 0.08 * sin(3.0 * angle)) * envelope
		samples.encode_s16(i * 2, roundi(sample_value * 20000))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	return wave
