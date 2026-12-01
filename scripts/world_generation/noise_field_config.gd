class_name NoiseFieldConfig
extends Resource

## Configuration resource for a single 2D [NoiseField] channel.

## Unique channel name used for lookup in [ChunkGenerator] and child seed derivation.
@export var channel: String = ""
## Base feature width in tiles ([code]1.0 / frequency[/code]).
@export_range(0.1, 1024.0, 0.5, "or_greater") var wavelength_tiles: float = 64.0
## Base single-octave gradient noise type passed to [FastNoiseLite].
@export var noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
## Relative amplitude of each octave; array length sets the octave count.
@export var octave_amplitudes: PackedFloat32Array = PackedFloat32Array([1.0, 0.5, 0.25])
## Frequency multiplier applied to each successive octave.
@export_range(0.01, 8.0, 0.05, "or_greater") var lacunarity: float = 2.0
## Enables ridged-multifractal folding across octaves when [code]true[/code].
@export var ridged: bool = false
## Multiplier applied to the normalized sample before [member exponent].
@export_range(0.01, 4.0, 0.05, "or_greater") var scale_factor: float = 1.0
## Power-curve exponent applied to redistribute normalized output ([code]> 1.0[/code] lowers midtones, [code]< 1.0[/code] raises them).
@export_range(0.01, 8.0, 0.05, "or_greater") var exponent: float = 1.0
## Number of discrete quantized output bands ([code]0[/code] disables terracing; otherwise [code]>= 2[/code]).
@export_range(0, 32, 1, "or_greater") var terrace_levels: int = 0
## Color mapped to [code]0.0[/code] in [NoisePreviewOverlay].
@export var preview_low_color: Color = Color(0.1, 0.1, 0.12, 1.0)
## Color mapped to [code]1.0[/code] in [NoisePreviewOverlay].
@export var preview_high_color: Color = Color(0.95, 0.95, 0.95, 1.0)


## Builds a geometric amplitude array ([code]1, gain, gain^2, ...[/code]) of length [param octaves].
static func geometric_amplitudes(octaves: int, gain: float = 0.5) -> PackedFloat32Array:
	var safe_octaves: int = octaves
	if safe_octaves <= 0:
		push_error("NoiseFieldConfig.geometric_amplitudes: octaves must be > 0 (got %d); clamping to 1." % octaves)
		safe_octaves = 1
	var safe_gain: float = gain
	if not is_finite(safe_gain) or safe_gain <= 0.0:
		push_error("NoiseFieldConfig.geometric_amplitudes: gain must be > 0 (got %s); falling back to 0.5." % gain)
		safe_gain = 0.5
	var amps := PackedFloat32Array()
	amps.resize(safe_octaves)
	var amp: float = 1.0
	for i: int in safe_octaves:
		amps[i] = amp
		amp *= safe_gain
	return amps


## Creates and returns a configured [NoiseFieldConfig] instance.
static func create(
	p_channel: String,
	p_wavelength_tiles: float = 64.0,
	p_octave_amplitudes: PackedFloat32Array = PackedFloat32Array([1.0, 0.5, 0.25]),
	p_lacunarity: float = 2.0,
	p_ridged: bool = false,
	p_scale_factor: float = 1.0,
	p_exponent: float = 1.0,
	p_terrace_levels: int = 0,
	p_noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH,
	p_preview_low_color: Color = Color(0.1, 0.1, 0.12, 1.0),
	p_preview_high_color: Color = Color(0.95, 0.95, 0.95, 1.0)
) -> NoiseFieldConfig:
	var cfg := NoiseFieldConfig.new()
	cfg.channel = p_channel
	cfg.wavelength_tiles = p_wavelength_tiles
	cfg.octave_amplitudes = p_octave_amplitudes
	cfg.lacunarity = p_lacunarity
	cfg.ridged = p_ridged
	cfg.scale_factor = p_scale_factor
	cfg.exponent = p_exponent
	cfg.terrace_levels = p_terrace_levels
	cfg.noise_type = p_noise_type
	cfg.preview_low_color = p_preview_low_color
	cfg.preview_high_color = p_preview_high_color
	return cfg


## Validates configuration fields and returns error messages (empty when valid).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if channel.strip_edges().is_empty():
		errors.append("NoiseFieldConfig.channel must not be empty.")
	if not is_finite(wavelength_tiles) or wavelength_tiles <= 0.0:
		errors.append("NoiseFieldConfig '%s': wavelength_tiles must be > 0 (got %s)." % [channel, wavelength_tiles])
	if octave_amplitudes.is_empty():
		errors.append("NoiseFieldConfig '%s': octave_amplitudes must not be empty." % channel)
	else:
		var amp_sum: float = 0.0
		for i: int in octave_amplitudes.size():
			var amp: float = octave_amplitudes[i]
			if not is_finite(amp) or amp < 0.0:
				errors.append("NoiseFieldConfig '%s': octave_amplitudes[%d] must be finite and >= 0 (got %s)." % [channel, i, amp])
			else:
				amp_sum += amp
		if not is_finite(amp_sum) or amp_sum <= 0.0:
			errors.append("NoiseFieldConfig '%s': sum of octave_amplitudes must be > 0." % channel)
	if not is_finite(lacunarity) or lacunarity <= 0.0:
		errors.append("NoiseFieldConfig '%s': lacunarity must be > 0 (got %s)." % [channel, lacunarity])
	if not is_finite(scale_factor) or scale_factor <= 0.0:
		errors.append("NoiseFieldConfig '%s': scale_factor must be > 0 (got %s)." % [channel, scale_factor])
	if not is_finite(exponent) or exponent <= 0.0:
		errors.append("NoiseFieldConfig '%s': exponent must be > 0 (got %s)." % [channel, exponent])
	if terrace_levels < 0 or terrace_levels == 1:
		errors.append("NoiseFieldConfig '%s': terrace_levels must be 0 (off) or >= 2 (got %d)." % [channel, terrace_levels])
	return errors


## Formats a single-line parameter summary for debug displays and logs.
func summary() -> String:
	var parts: Array[String] = [
		"wavelength=%.0f" % wavelength_tiles,
		"octaves=%d" % octave_amplitudes.size(),
		"exp=%.2f" % exponent,
	]
	if not is_equal_approx(scale_factor, 1.0):
		parts.append("scale=%.2f" % scale_factor)
	if ridged:
		parts.append("ridged")
	if terrace_levels >= 2:
		parts.append("terraces=%d" % terrace_levels)
	return ", ".join(parts)
