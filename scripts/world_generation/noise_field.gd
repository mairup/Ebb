class_name NoiseField
extends RefCounted

## Pure, deterministic 2D noise-field evaluator normalized to `[code]0.0..1.0[/code]`.
##
## Owns one single-octave [FastNoiseLite] instance per configured octave, each seeded
## and offset independently from [WorldSeed] so octaves never correlate near `(0, 0)`
## and tile `(0, 0)` is never pinned to a gradient-noise lattice zero.

## Minimum coordinate offset span in tiles applied per octave to break origin lattice pinning.
const MIN_OCTAVE_OFFSET_SPAN := 4096.0
## Empirical Perlin contrast window remapped into [0, 1] when modulating a radial wave envelope.
const RADIAL_WAVE_NOISE_MIN := 0.25
const RADIAL_WAVE_NOISE_SPAN := 0.50

var config: NoiseFieldConfig

var _octaves: Array[FastNoiseLite] = []
var _amplitudes: PackedFloat32Array = PackedFloat32Array()
var _internal_octave_count: int = 0
var _amplitude_sum: float = 1.0
var _base_amplitude_sum: float = 1.0
var _ridged: bool = false
var _detail_depends_on_base: bool = false
var _detail_start_octave: int = 1
var _detail_base_range: Vector2 = Vector2(0.30, 0.48)
var _radial_wave_wavelength: float = 0.0
var _radial_wave_origin: Vector2 = Vector2.ZERO
var _radial_wave_noise_weight: float = 0.65
var _radial_wave_exponent: float = 1.0
var _scale_factor: float = 1.0
var _exponent: float = 1.0
var _terrace_levels: int = 0
var _valid: bool = false


func _init(p_config: NoiseFieldConfig, world_seed: WorldSeed) -> void:
	config = p_config if p_config != null else NoiseFieldConfig.create("__fallback__")
	if p_config == null:
		push_error("NoiseField requires a NoiseFieldConfig; sampling will return 0.0.")
		return
	var errors: Array[String] = p_config.validate()
	if not errors.is_empty():
		push_error("Invalid NoiseFieldConfig: %s; sampling will return 0.0." % "; ".join(errors))
		return
	if world_seed == null:
		push_error("NoiseField requires a WorldSeed; using fallback seed 0.")
		world_seed = WorldSeed.new(0)
	_amplitudes = p_config.octave_amplitudes.duplicate()
	_internal_octave_count = _amplitudes.size() - p_config.external_detail_octaves
	_ridged = p_config.ridged
	_detail_depends_on_base = p_config.detail_depends_on_base
	_detail_start_octave = _internal_octave_count - 1 if p_config.detail_start_octave == -1 else p_config.detail_start_octave
	_detail_base_range = p_config.detail_base_range
	_radial_wave_wavelength = p_config.radial_wave_wavelength
	_radial_wave_origin = p_config.radial_wave_origin
	_radial_wave_noise_weight = p_config.radial_wave_noise_weight
	_radial_wave_exponent = p_config.radial_wave_exponent
	_scale_factor = p_config.scale_factor
	_exponent = p_config.exponent
	_terrace_levels = p_config.terrace_levels

	_amplitude_sum = 0.0
	_base_amplitude_sum = 0.0
	var freq_mult: float = 1.0
	var use_custom_mults: bool = not p_config.octave_frequency_multipliers.is_empty()
	var offset_span: float = maxf(MIN_OCTAVE_OFFSET_SPAN, p_config.wavelength_tiles * 8.0)
	for i: int in _amplitudes.size():
		var mult: float = p_config.octave_frequency_multipliers[i] if use_custom_mults else freq_mult
		var noise := FastNoiseLite.new()
		noise.noise_type = p_config.noise_type
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = mult / p_config.wavelength_tiles
		noise.seed = world_seed.noise_seed("%s:octave:%d" % [p_config.channel, i])
		var offset_rng: RandomNumberGenerator = world_seed.make_rng("%s:octave:%d:offset" % [p_config.channel, i])
		noise.offset = Vector3(
			offset_rng.randf_range(-offset_span, offset_span),
			offset_rng.randf_range(-offset_span, offset_span),
			0.0
		)
		_octaves.append(noise)
		if i < _internal_octave_count:
			_amplitude_sum += _amplitudes[i]
			if i < _detail_start_octave:
				_base_amplitude_sum += _amplitudes[i]
		freq_mult *= p_config.lacunarity
	_valid = true


## Samples the normalized field value in `[code]0.0..1.0[/code]` at [param tile_coord].
## Optional [param base_offset] shifts the pre-redistribution base value; [param detail_scale] scales
## base-dependent detail octaves; [param detail_floor] blends base-dependency toward 1.0;
## [param external_detail_scale] scales trailing [member NoiseFieldConfig.external_detail_octaves].
func sample(
	tile_coord: Vector2i,
	base_offset: float = 0.0,
	detail_scale: float = 1.0,
	detail_floor: float = 0.0,
	external_detail_scale: float = 0.0
) -> float:
	return sample_xy(tile_coord.x, tile_coord.y, base_offset, detail_scale, detail_floor, external_detail_scale)


## Samples the normalized field value in `[code]0.0..1.0[/code]` at integer tile coordinates ([param x], [param y]).
func sample_xy(
	x: int,
	y: int,
	base_offset: float = 0.0,
	detail_scale: float = 1.0,
	detail_floor: float = 0.0,
	external_detail_scale: float = 0.0
) -> float:
	if not _valid:
		return 0.0
	var fx: float = float(x)
	var fy: float = float(y)
	var value: float = 0.0
	if _ridged:
		value = clampf(_sample_ridged(fx, fy) + base_offset, 0.0, 1.0)
	elif _detail_depends_on_base:
		value = _sample_dependent_detail(fx, fy, base_offset, maxf(detail_scale, 0.0), clampf(detail_floor, 0.0, 1.0))
	else:
		value = clampf(_sample_fbm(fx, fy) + base_offset, 0.0, 1.0)

	if _internal_octave_count < _octaves.size() and not is_zero_approx(external_detail_scale):
		value = clampf(value + _sample_external_detail(fx, fy, maxf(external_detail_scale, 0.0)), 0.0, 1.0)

	if not is_equal_approx(_scale_factor, 1.0) or not is_equal_approx(_exponent, 1.0):
		value = pow(maxf(0.0, value * _scale_factor), _exponent)

	value = clampf(value, 0.0, 1.0)

	if _radial_wave_wavelength > 0.0:
		value = _apply_radial_wave(fx, fy, value)

	if _terrace_levels >= 2:
		var steps: float = float(_terrace_levels - 1)
		value = roundf(value * steps) / steps

	return value


## Samples an entire [param chunk_size] x [param chunk_size] chunk into a flat row-major array
## (`index = dy * chunk_size + dx`).
func sample_chunk(chunk_coord: Vector2i, chunk_size: int) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	if chunk_size <= 0:
		push_error("NoiseField.sample_chunk: chunk_size must be > 0 (got %d); returning empty array." % chunk_size)
		return values
	if not _valid:
		values.resize(chunk_size * chunk_size)
		values.fill(0.0)
		return values
	var origin: Vector2i = ChunkGenerator.chunk_origin_tile(chunk_coord, chunk_size)
	values.resize(chunk_size * chunk_size)
	var index: int = 0
	for dy: int in chunk_size:
		var tile_y: int = origin.y + dy
		for dx: int in chunk_size:
			values[index] = sample_xy(origin.x + dx, tile_y)
			index += 1
	return values


func _sample_fbm(fx: float, fy: float) -> float:
	if _amplitude_sum <= 0.0:
		return 0.0
	var total: float = 0.0
	for i: int in _internal_octave_count:
		# FastNoiseLite returns roughly [-1, 1]; shift to [0, 1] before weighting.
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var normalized: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		total += _amplitudes[i] * normalized
	return total / _amplitude_sum


func _sample_dependent_detail(
	fx: float,
	fy: float,
	base_offset: float,
	detail_scale: float,
	detail_floor: float
) -> float:
	if _base_amplitude_sum <= 0.0:
		return clampf(base_offset, 0.0, 1.0)
	var base_total: float = 0.0
	for i: int in _detail_start_octave:
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var normalized: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		base_total += _amplitudes[i] * normalized
	var base: float = clampf(base_total / _base_amplitude_sum + base_offset, 0.0, 1.0)

	var detail_total: float = 0.0
	for i: int in range(_detail_start_octave, _internal_octave_count):
		var detail_raw: float = _octaves[i].get_noise_2d(fx, fy)
		var detail_norm: float = clampf(detail_raw * 0.5 + 0.5, 0.0, 1.0)
		detail_total += _amplitudes[i] * (detail_norm - 0.5)

	# Suppress detail inside low base basins (big lakes stay rounder), ramp up on higher ground
	# so smaller puddles appear with more variance; detail_floor lifts that suppression in weird/evil zones.
	var base_dep: float = smoothstep(_detail_base_range.x, _detail_base_range.y, base)
	var dependency: float = lerpf(base_dep, 1.0, detail_floor)
	return clampf(base + detail_total * detail_scale * dependency, 0.0, 1.0)


func _sample_external_detail(fx: float, fy: float, external_scale: float) -> float:
	var total: float = 0.0
	for i: int in range(_internal_octave_count, _octaves.size()):
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var norm: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		total += _amplitudes[i] * external_scale * (norm - 0.5)
	return total


func _apply_radial_wave(fx: float, fy: float, noise_value: float) -> float:
	var dx: float = fx - _radial_wave_origin.x
	var dy: float = fy - _radial_wave_origin.y
	var dist: float = sqrt(dx * dx + dy * dy)
	# Raised cosine (= sin^2(pi * r / L)): 0.0 at origin, 1.0 at L / 2, 0.0 at L, repeating infinitely.
	# Exponent > 1.0 widens low calm troughs and sharpens the peak around each odd half-wavelength ring.
	var wave: float = 0.5 - 0.5 * cos(TAU * dist / _radial_wave_wavelength)
	if not is_equal_approx(_radial_wave_exponent, 1.0):
		wave = pow(clampf(wave, 0.0, 1.0), _radial_wave_exponent)
	var noise_contrast: float = clampf((noise_value - RADIAL_WAVE_NOISE_MIN) / RADIAL_WAVE_NOISE_SPAN, 0.0, 1.0)
	return clampf(wave * lerpf(1.0 - _radial_wave_noise_weight, 1.0, noise_contrast), 0.0, 1.0)


func _sample_ridged(fx: float, fy: float) -> float:
	if _amplitude_sum <= 0.0:
		return 0.0
	var total: float = 0.0
	var running_amp: float = 0.0
	for i: int in _internal_octave_count:
		var raw: float = _octaves[i].get_noise_2d(fx, fy)
		var normalized: float = clampf(raw * 0.5 + 0.5, 0.0, 1.0)
		# Red Blob Games ridged fold: 2 * (0.5 - abs(0.5 - n)) peaks sharply at 0.5 -> 1.0.
		var ridge: float = 1.0 - absf(2.0 * normalized - 1.0)
		var amp: float = _amplitudes[i]
		# Scale higher octaves by the normalized lower-octave average so peaks stay detailed
		# while valleys stay smooth and total stays bounded in [0, 1] for any octave count.
		var weight: float = 1.0 if (i == 0 or is_zero_approx(running_amp)) else clampf(total / running_amp, 0.0, 1.0)
		total += amp * ridge * weight
		running_amp += amp
	return total / _amplitude_sum
