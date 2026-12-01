class_name NoiseField
extends RefCounted

## Evaluates a [NoiseFieldConfig] seeded by a [WorldSeed] into normalized [code]0.0..1.0[/code] samples.

const MIN_OCTAVE_OFFSET_SPAN := 4096.0
const FALLBACK_WAVELENGTH_TILES := 64.0
const FALLBACK_LACUNARITY := 2.0

var config: NoiseFieldConfig

var _octaves: Array[FastNoiseLite] = []
var _amplitudes: PackedFloat32Array = PackedFloat32Array()
var _amplitude_sum: float = 1.0
var _ridged: bool = false
var _scale_factor: float = 1.0
var _exponent: float = 1.0
var _terrace_levels: int = 0


func _init(p_config: NoiseFieldConfig, world_seed: WorldSeed) -> void:
	var resolved_config: NoiseFieldConfig = p_config
	if resolved_config == null:
		push_error("NoiseField requires a NoiseFieldConfig; using fallback config.")
		resolved_config = NoiseFieldConfig.create("__fallback__")

	var resolved_seed: WorldSeed = world_seed
	if resolved_seed == null:
		push_error("NoiseField requires a WorldSeed; using fallback seed 0.")
		resolved_seed = WorldSeed.new(0)

	var errors: Array[String] = resolved_config.validate()
	if not errors.is_empty():
		push_error("Invalid NoiseFieldConfig: %s" % "; ".join(errors))

	config = resolved_config
	var safe_channel: String = resolved_config.channel if not resolved_config.channel.strip_edges().is_empty() else "__fallback__"
	var safe_wavelength: float = resolved_config.wavelength_tiles if (is_finite(resolved_config.wavelength_tiles) and resolved_config.wavelength_tiles > 0.0) else FALLBACK_WAVELENGTH_TILES
	var safe_lacunarity: float = resolved_config.lacunarity if (is_finite(resolved_config.lacunarity) and resolved_config.lacunarity > 0.0) else FALLBACK_LACUNARITY

	_ridged = resolved_config.ridged
	_scale_factor = resolved_config.scale_factor if (is_finite(resolved_config.scale_factor) and resolved_config.scale_factor > 0.0) else 1.0
	_exponent = resolved_config.exponent if (is_finite(resolved_config.exponent) and resolved_config.exponent > 0.0) else 1.0
	_terrace_levels = 0 if (resolved_config.terrace_levels < 0 or resolved_config.terrace_levels == 1) else resolved_config.terrace_levels

	_amplitudes = PackedFloat32Array()
	_amplitude_sum = 0.0
	for raw_amp: float in resolved_config.octave_amplitudes:
		var clamped_amp: float = raw_amp if (is_finite(raw_amp) and raw_amp >= 0.0) else 0.0
		_amplitudes.append(clamped_amp)
		_amplitude_sum += clamped_amp

	if _amplitudes.is_empty() or _amplitude_sum <= 0.0 or is_zero_approx(_amplitude_sum):
		_amplitudes = PackedFloat32Array([1.0])
		_amplitude_sum = 1.0

	var freq_mult: float = 1.0
	var offset_span: float = maxf(MIN_OCTAVE_OFFSET_SPAN, safe_wavelength * 8.0)
	for i: int in _amplitudes.size():
		var noise := FastNoiseLite.new()
		noise.noise_type = resolved_config.noise_type
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = freq_mult / safe_wavelength
		noise.seed = resolved_seed.noise_seed("%s:octave:%d" % [safe_channel, i])
		var offset_rng: RandomNumberGenerator = resolved_seed.make_rng("%s:octave:%d:offset" % [safe_channel, i])
		noise.offset = Vector3(
			offset_rng.randf_range(-offset_span, offset_span),
			offset_rng.randf_range(-offset_span, offset_span),
			0.0
		)
		_octaves.append(noise)
		freq_mult *= safe_lacunarity


## Samples the normalized field value in [code]0.0..1.0[/code] at [param tile_coord].
func sample(tile_coord: Vector2i) -> float:
	return sample_xy(tile_coord.x, tile_coord.y)


## Samples the normalized field value in [code]0.0..1.0[/code] at integer tile coordinates ([param x], [param y]).
func sample_xy(x: int, y: int) -> float:
	var fx: float = float(x)
	var fy: float = float(y)
	var value: float = _sample_ridged(fx, fy) if _ridged else _sample_fbm(fx, fy)

	if not is_equal_approx(_scale_factor, 1.0) or not is_equal_approx(_exponent, 1.0):
		value = pow(maxf(0.0, value * _scale_factor), _exponent)

	value = clampf(value, 0.0, 1.0)

	if _terrace_levels >= 2:
		var steps: float = float(_terrace_levels - 1)
		value = roundf(value * steps) / steps

	return value


## Samples a [param chunk_size] x [param chunk_size] chunk into a row-major array ([code]dy * chunk_size + dx[/code]).
func sample_chunk(chunk_coord: Vector2i, chunk_size: int) -> PackedFloat32Array:
	if chunk_size <= 0:
		push_error("NoiseField.sample_chunk: chunk_size must be > 0 (got %d); returning empty array." % chunk_size)
		return PackedFloat32Array()
	var origin: Vector2i = ChunkGenerator.chunk_origin_tile(chunk_coord, chunk_size)
	var values := PackedFloat32Array()
	values.resize(chunk_size * chunk_size)
	var index: int = 0
	for dy: int in chunk_size:
		var tile_y: int = origin.y + dy
		for dx: int in chunk_size:
			values[index] = sample_xy(origin.x + dx, tile_y)
			index += 1
	return values


func _sample_fbm(fx: float, fy: float) -> float:
	if _octaves.is_empty() or _amplitude_sum <= 0.0:
		return 0.0
	var total: float = 0.0
	for i: int in _octaves.size():
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var normalized: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		total += _amplitudes[i] * normalized
	return total / _amplitude_sum


func _sample_ridged(fx: float, fy: float) -> float:
	if _octaves.is_empty() or _amplitude_sum <= 0.0:
		return 0.0
	var total: float = 0.0
	var running_amp: float = 0.0
	for i: int in _octaves.size():
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var normalized: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		var ridge: float = 1.0 - absf(2.0 * normalized - 1.0)
		var amp: float = _amplitudes[i]
		var weight: float = 1.0 if (i == 0 or is_zero_approx(running_amp)) else clampf(total / running_amp, 0.0, 1.0)
		total += amp * ridge * weight
		running_amp += amp
	return total / _amplitude_sum
