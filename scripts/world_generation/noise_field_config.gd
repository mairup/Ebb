class_name NoiseFieldConfig
extends Resource

## Declarative configuration for a single procedural 2D noise field.
##
## Implements the Red Blob Games terrain-from-noise building blocks:
## wavelength scaling, independently seeded octaves with custom amplitudes,
## optional ridged weighting, optional base-dependent detail modulation,
## optional externally-driven detail octaves, optional radial wave envelope,
## power redistribution, and optional terracing.

## Unique channel name used both for lookup and to derive independent child seeds.
@export var channel: String = ""
## Base feature width in tiles (wavelength = 1 / frequency). Larger values create wider regions.
@export var wavelength_tiles: float = 64.0
## Base single-octave gradient noise family sampled by FastNoiseLite.
@export var noise_type: FastNoiseLite.NoiseType = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
## Relative amplitude of each octave. Length determines octave count (e.g. [1.0, 0.5, 0.25]).
@export var octave_amplitudes: PackedFloat32Array = PackedFloat32Array([1.0, 0.5, 0.25])
## Frequency multiplier applied to each successive octave (2.0 doubles detail per octave).
@export var lacunarity: float = 2.0
## Optional explicit frequency multiplier per octave (e.g. [1.0, 3.0, 20.0, 48.0, 96.0]).
## When empty, octave i uses lacunarity^i.
@export var octave_frequency_multipliers: PackedFloat32Array = PackedFloat32Array()
## When true, folds noise into sharp ridges and scales higher octaves by lower-octave height.
@export var ridged: bool = false
## When true (and internal octaves >= 2), detail octaves starting at [member detail_start_octave] depend on
## the lower base octaves: suppressed where base <= detail_base_range.x (smoother big basins) and active on higher ground.
@export var detail_depends_on_base: bool = false
## First internal octave index treated as base-dependent detail when [member detail_depends_on_base] is true.
## -1 uses only the final internal octave.
@export var detail_start_octave: int = -1
## Smoothstep [low, high] range on the base value controlling the detail octaves' weight.
@export var detail_base_range: Vector2 = Vector2(0.30, 0.48)
## Count of trailing octaves whose amplitude is controlled solely by an external caller weight
## passed to [method NoiseField.sample] (0 when disabled; omitted from internal amplitude sums).
@export_range(0, 4, 1) var external_detail_octaves: int = 0
## Optional radial circular wave phase length in tiles centered on [member radial_wave_origin].
## 0.0 disables the radial wave; > 0.0 modulates the field by (0.5 - 0.5 * cos(TAU * r / wavelength))^exponent,
## starting calm (0.0) at origin, peaking at wavelength / 2, and repeating infinitely.
@export var radial_wave_wavelength: float = 0.0
## Center tile coordinate for the radial wave envelope (defaults to world spawn origin (0, 0)).
@export var radial_wave_origin: Vector2 = Vector2.ZERO
## How strongly the Perlin noise varies the radial wave amplitude (0 = pure ring, 1 = full noise modulation).
@export_range(0.0, 1.0, 0.05) var radial_wave_noise_weight: float = 0.65
## Shaping exponent applied to the radial wave envelope (> 1.0 widens low calm troughs and steepens peaks).
@export_range(0.25, 8.0, 0.25) var radial_wave_exponent: float = 1.0
## Multiplier applied before exponent redistribution (Red Blob Games "fudge_factor", near 1.0).
@export var scale_factor: float = 1.0
## Power curve exponent: > 1.0 deepens valleys and narrows peaks; < 1.0 raises broad plateaus.
@export var exponent: float = 1.0
## Number of discrete terrace bands; 0 disables terracing.
@export var terrace_levels: int = 0
## Low-value (0.0) color used only by the F2 debug heatmap overlay.
@export var preview_low_color: Color = Color(0.1, 0.1, 0.12, 1.0)
## High-value (1.0) color used only by the F2 debug heatmap overlay.
@export var preview_high_color: Color = Color(0.95, 0.95, 0.95, 1.0)


## Builds a standard geometric amplitude array [1, gain, gain^2, ...] of length [param octaves].
static func geometric_amplitudes(octaves: int, gain: float = 0.5) -> PackedFloat32Array:
	if octaves <= 0:
		push_error("NoiseFieldConfig.geometric_amplitudes: octaves must be > 0 (got %d); clamping to 1." % octaves)
		octaves = 1
	if not is_finite(gain) or gain <= 0.0:
		push_error("NoiseFieldConfig.geometric_amplitudes: gain must be finite and > 0 (got %s); falling back to 0.5." % gain)
		gain = 0.5
	var amps := PackedFloat32Array()
	amps.resize(octaves)
	var amp: float = 1.0
	for i: int in octaves:
		amps[i] = amp
		amp *= gain
	return amps


## Convenience factory for code-first configuration.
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


## Validates configuration values and returns human-readable error strings (empty when valid).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if channel.strip_edges().is_empty():
		errors.append("NoiseFieldConfig.channel must not be empty.")
	if not is_finite(wavelength_tiles) or wavelength_tiles <= 0.0:
		errors.append("NoiseFieldConfig '%s': wavelength_tiles must be finite and > 0 (got %s)." % [channel, wavelength_tiles])
	var amps_valid: bool = not octave_amplitudes.is_empty()
	if octave_amplitudes.is_empty():
		errors.append("NoiseFieldConfig '%s': octave_amplitudes must not be empty." % channel)
	else:
		var amp_sum: float = 0.0
		for i: int in octave_amplitudes.size():
			var amp: float = octave_amplitudes[i]
			if not is_finite(amp) or amp < 0.0:
				errors.append("NoiseFieldConfig '%s': octave_amplitudes[%d] must be finite and >= 0 (got %s)." % [channel, i, amp])
				amps_valid = false
			else:
				amp_sum += amp
		if amps_valid and (not is_finite(amp_sum) or amp_sum <= 0.0):
			errors.append("NoiseFieldConfig '%s': sum of octave_amplitudes must be > 0." % channel)
	if not is_finite(lacunarity) or lacunarity <= 0.0:
		errors.append("NoiseFieldConfig '%s': lacunarity must be finite and > 0 (got %s)." % [channel, lacunarity])
	if not octave_frequency_multipliers.is_empty():
		if octave_frequency_multipliers.size() != octave_amplitudes.size():
			errors.append("NoiseFieldConfig '%s': octave_frequency_multipliers size (%d) must match octave_amplitudes size (%d)." % [
				channel, octave_frequency_multipliers.size(), octave_amplitudes.size()
			])
		for i: int in octave_frequency_multipliers.size():
			var mult: float = octave_frequency_multipliers[i]
			if not is_finite(mult) or mult <= 0.0:
				errors.append("NoiseFieldConfig '%s': octave_frequency_multipliers[%d] must be finite and > 0 (got %s)." % [
					channel, i, mult
				])
	if external_detail_octaves < 0 or (not octave_amplitudes.is_empty() and external_detail_octaves >= octave_amplitudes.size()):
		errors.append("NoiseFieldConfig '%s': external_detail_octaves must be in [0, %d] (got %d)." % [
			channel, maxi(0, octave_amplitudes.size() - 1), external_detail_octaves
		])
	var internal_count: int = maxi(0, octave_amplitudes.size() - maxi(0, external_detail_octaves))
	if amps_valid and internal_count > 0:
		var internal_sum: float = 0.0
		for i: int in internal_count:
			internal_sum += octave_amplitudes[i]
		if internal_sum <= 0.0:
			errors.append("NoiseFieldConfig '%s': sum of internal octave_amplitudes must be > 0." % channel)
	if detail_depends_on_base:
		if internal_count < 2:
			errors.append("NoiseFieldConfig '%s': detail_depends_on_base requires at least 2 internal octaves." % channel)
		elif ridged:
			errors.append("NoiseFieldConfig '%s': detail_depends_on_base cannot be combined with ridged." % channel)
		if detail_start_octave != -1 and (detail_start_octave < 1 or detail_start_octave >= internal_count):
			errors.append("NoiseFieldConfig '%s': detail_start_octave must be -1 or in [1, %d] (got %d)." % [
				channel, maxi(1, internal_count - 1), detail_start_octave
			])
		elif amps_valid and internal_count >= 2:
			var base_end: int = internal_count - 1 if detail_start_octave == -1 else detail_start_octave
			var base_sum: float = 0.0
			for i: int in base_end:
				base_sum += octave_amplitudes[i]
			if base_sum <= 0.0:
				errors.append("NoiseFieldConfig '%s': sum of base octave_amplitudes must be > 0." % channel)
		if not is_finite(detail_base_range.x) or not is_finite(detail_base_range.y) or detail_base_range.x >= detail_base_range.y:
			errors.append("NoiseFieldConfig '%s': detail_base_range must satisfy finite x < y (got %s)." % [channel, detail_base_range])
	if not is_finite(radial_wave_wavelength) or radial_wave_wavelength < 0.0:
		errors.append("NoiseFieldConfig '%s': radial_wave_wavelength must be finite and >= 0 (got %s)." % [channel, radial_wave_wavelength])
	if not is_finite(radial_wave_noise_weight) or radial_wave_noise_weight < 0.0 or radial_wave_noise_weight > 1.0:
		errors.append("NoiseFieldConfig '%s': radial_wave_noise_weight must be in [0.0, 1.0] (got %s)." % [channel, radial_wave_noise_weight])
	if not is_finite(radial_wave_exponent) or radial_wave_exponent <= 0.0:
		errors.append("NoiseFieldConfig '%s': radial_wave_exponent must be finite and > 0 (got %s)." % [channel, radial_wave_exponent])
	if not is_finite(scale_factor) or scale_factor <= 0.0:
		errors.append("NoiseFieldConfig '%s': scale_factor must be finite and > 0 (got %s)." % [channel, scale_factor])
	if not is_finite(exponent) or exponent <= 0.0:
		errors.append("NoiseFieldConfig '%s': exponent must be finite and > 0 (got %s)." % [channel, exponent])
	if terrace_levels < 0 or terrace_levels == 1:
		errors.append("NoiseFieldConfig '%s': terrace_levels must be 0 (off) or >= 2 (got %d)." % [channel, terrace_levels])
	return errors


## Formats a concise summary string for debug displays and logs.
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
	if detail_depends_on_base:
		parts.append("dep-detail")
	if external_detail_octaves > 0:
		parts.append("ext-oct=%d" % external_detail_octaves)
	if radial_wave_wavelength > 0.0:
		parts.append("wave=%.0f^%.1f" % [radial_wave_wavelength, radial_wave_exponent])
	if terrace_levels >= 2:
		parts.append("terraces=%d" % terrace_levels)
	return ", ".join(parts)
