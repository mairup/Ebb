class_name WorldGenConfig
extends Resource

## Code-first world generation configuration registry consumed by [ChunkGenerator].

## Channel name for the Perlin elevation field that separates lakes from land.
const ELEVATION_CHANNEL := "elevation"
## Channel name for the smooth humidity climate field.
const HUMIDITY_CHANNEL := "humidity"
## Channel name for the independent smooth temperature climate field (biome groundwork).
const TEMPERATURE_CHANNEL := "temperature"
## Channel name for the radial-wave + Perlin evil/weirdness field centered around spawn (0, 0).
const EVIL_CHANNEL := "evil"
## Shared climate wavelength in tiles for humidity and temperature.
const CLIMATE_WAVELENGTH: float = 128.0
## Phase length in tiles for the concentric circular evil wave expanding infinitely from (0, 0) (peaks at r=256, 768, ...).
const DEFAULT_EVIL_WAVE_WAVELENGTH: float = 512.0
## Shaping exponent for the evil radial wave (1.75 -> broader evil rings while still spending extra time calm near troughs).
const DEFAULT_EVIL_WAVE_EXPONENT: float = 1.75
## Elevation cutoff below which tiles become water (kept under elevation, separate from humidity).
## Measured on Godot 4.7.2 with elevation wl=128 [1.0, 0.45, 0.28 | 0.52 | ext 0.24] + 128t climate
## + 512t evil ring (exp=1.75) + 160t lush center:
## lush spawn (~21-22% water, mild temps, high humidity), humid calm (~25% water, many distinct lakes/ponds),
## neutral calm (~5.5% water), dry/peak evil (~0.3-1.7% water, arid, extreme temps, subtle eerie micro-detail).
const DEFAULT_ELEVATION_THRESHOLD: float = 0.51
## Calibrated [dry, humid] humidity range matching ~p05..p92 of 2-octave [1.0, 0.25] Perlin noise.
const DEFAULT_HUMIDITY_RANGE := Vector2(0.30, 0.70)
## Maximum big-scale elevation base lift in the driest regions (dries/shrinks big basins while keeping small puddles weird).
const DEFAULT_HUMIDITY_DRY_BASE_LIFT: float = 0.13
## Modest big-scale elevation base drop in humid regions so mega-basins don't flood into giant seas.
const DEFAULT_HUMIDITY_WET_BASE_DROP: float = 0.05
## Strong multiplier on elevation's smaller detail octaves in humid regions (creates many lakes rather than one giant lake).
const DEFAULT_HUMIDITY_WET_DETAIL_SCALE: float = 4.4
## Radius in tiles around [member spawn_origin] where center-of-map lushness and mild climate smoothly fade out
## (fades cleanly to 0 before the first evil ring peaks at r=256).
const DEFAULT_SPAWN_LUSH_RADIUS: float = 160.0
## Center-of-map humidity boost factor in [0, 1] (scales dryness down multiplicatively toward 1.0 without clipping).
const DEFAULT_SPAWN_HUMIDITY_BOOST: float = 0.45
## Center-of-map temperature moderation factor in [0, 1] (pulls spawn temperatures gently toward temperate 0.5).
const DEFAULT_SPAWN_TEMPERATURE_MODERATION: float = 0.65
## [calm, peak_evil] multiplier range applied to elevation's detail octaves by the evil field.
## Kept modest so evil adds eerie shoreline irregularity without manufacturing extra lakes.
const DEFAULT_EVIL_DETAIL_RANGE := Vector2(0.95, 1.35)
## How much peak evil (1.0) relaxes big-lake smoothness so lakes in evil zones twist more eerily.
const DEFAULT_EVIL_SHORE_WEIRDNESS: float = 0.25
## Smooth hyperbolic-tangent contrast strength pushing temperature toward freezing (0.0) or scorching (1.0)
## at peak evil (1.0) without creating harsh step cliffs across 0.5.
const DEFAULT_EVIL_TEMPERATURE_CONTRAST: float = 3.5
## Scalar humidity multiplier reached at peak evil (1.0), leaving high-evil regions arid with less life.
const DEFAULT_EVIL_HUMIDITY_SCALE: float = 0.35
## Multiplier on elevation's evil-only fine micro-octave (~4.9t) at peak evil (1.0); near zero at low evil.
const DEFAULT_EVIL_MICRO_DETAIL_SCALE: float = 1.0

@export var fields: Array[NoiseFieldConfig] = []
@export_range(0.0, 1.0, 0.01) var elevation_threshold: float = DEFAULT_ELEVATION_THRESHOLD
## [dry, humid] humidity span mapped to dryness/wetness around its midpoint.
@export var humidity_range: Vector2 = DEFAULT_HUMIDITY_RANGE
## Big-scale base elevation lift applied in dry regions (below the midpoint of [member humidity_range]).
@export_range(0.0, 1.0, 0.01) var humidity_dry_base_lift: float = DEFAULT_HUMIDITY_DRY_BASE_LIFT
## Big-scale base elevation drop applied in humid regions (above the midpoint of [member humidity_range]).
@export_range(0.0, 1.0, 0.01) var humidity_wet_base_drop: float = DEFAULT_HUMIDITY_WET_BASE_DROP
## Detail-octave multiplier reached at the humid end of [member humidity_range] (neutral/dry stay at 1.0).
@export_range(0.0, 6.0, 0.05) var humidity_wet_detail_scale: float = DEFAULT_HUMIDITY_WET_DETAIL_SCALE
## World tile coordinate treated as the lush map center (defaults to spawn origin (0, 0)).
@export var spawn_origin: Vector2 = Vector2.ZERO
## Smooth falloff radius in tiles for center-of-map lushness and temperate moderation (0 disables center bias).
@export_range(0.0, 4096.0, 16.0) var spawn_lush_radius: float = DEFAULT_SPAWN_LUSH_RADIUS
## How strongly map center lifts humidity toward lushness (0 = unchanged, 1 = fully saturated at origin).
@export_range(0.0, 1.0, 0.05) var spawn_humidity_boost: float = DEFAULT_SPAWN_HUMIDITY_BOOST
## How strongly map center moderates temperature toward mild 0.5 (0 = unchanged, 1 = exact 0.5 at origin).
@export_range(0.0, 1.0, 0.05) var spawn_temperature_moderation: float = DEFAULT_SPAWN_TEMPERATURE_MODERATION
## [evil=0, evil=1] detail-octave multiplier range controlling subtle eerie shoreline weirdness.
@export var evil_detail_range: Vector2 = DEFAULT_EVIL_DETAIL_RANGE
## Peak evil override on big-lake base-dependency smoothing (0 = big lakes always smooth, 1 = full weirdness).
@export_range(0.0, 1.0, 0.05) var evil_shore_weirdness: float = DEFAULT_EVIL_SHORE_WEIRDNESS
## Temperature extremity contrast at peak evil (0.0 = unchanged; higher values push temps smoothly toward 0/1 extremes).
@export_range(0.0, 8.0, 0.1) var evil_temperature_contrast: float = DEFAULT_EVIL_TEMPERATURE_CONTRAST
## Scalar humidity multiplier at peak evil (1.0 = unchanged, 0.35 = 65% drier in peak-evil zones).
@export_range(0.0, 1.0, 0.01) var evil_humidity_scale: float = DEFAULT_EVIL_HUMIDITY_SCALE
## Weight multiplier applied to elevation's trailing evil-driven micro-detail octaves at peak evil.
@export_range(0.0, 4.0, 0.05) var evil_micro_detail_scale: float = DEFAULT_EVIL_MICRO_DETAIL_SCALE


## Returns the code-first default configuration with elevation, humidity, temperature, and evil fields.
static func create_default() -> WorldGenConfig:
	var cfg := WorldGenConfig.new()
	cfg.elevation_threshold = DEFAULT_ELEVATION_THRESHOLD
	cfg.humidity_range = DEFAULT_HUMIDITY_RANGE
	cfg.humidity_dry_base_lift = DEFAULT_HUMIDITY_DRY_BASE_LIFT
	cfg.humidity_wet_base_drop = DEFAULT_HUMIDITY_WET_BASE_DROP
	cfg.humidity_wet_detail_scale = DEFAULT_HUMIDITY_WET_DETAIL_SCALE
	cfg.spawn_origin = Vector2.ZERO
	cfg.spawn_lush_radius = DEFAULT_SPAWN_LUSH_RADIUS
	cfg.spawn_humidity_boost = DEFAULT_SPAWN_HUMIDITY_BOOST
	cfg.spawn_temperature_moderation = DEFAULT_SPAWN_TEMPERATURE_MODERATION
	cfg.evil_detail_range = DEFAULT_EVIL_DETAIL_RANGE
	cfg.evil_shore_weirdness = DEFAULT_EVIL_SHORE_WEIRDNESS
	cfg.evil_temperature_contrast = DEFAULT_EVIL_TEMPERATURE_CONTRAST
	cfg.evil_humidity_scale = DEFAULT_EVIL_HUMIDITY_SCALE
	cfg.evil_micro_detail_scale = DEFAULT_EVIL_MICRO_DETAIL_SCALE

	var elevation := NoiseFieldConfig.create(
		ELEVATION_CHANNEL,
		128.0,
		PackedFloat32Array([1.0, 0.45, 0.28, 0.56, 0.24]),
		2.0,
		false,
		1.0,
		0.6,
		0,
		FastNoiseLite.TYPE_PERLIN,
		Color(0.10, 0.36, 0.72),
		Color(0.38, 0.74, 0.32)
	)
	# Octaves 0..2 (128t, ~43t, 16t): large basins, medium lakes, and broad 16t bays;
	# Octave 3 (~9.1t): base-dependent small-puddle and shoreline detail;
	# Octave 4 (~4.9t): externally driven by evil (kept above tile Nyquist so crinkles stay coherent).
	elevation.octave_frequency_multipliers = PackedFloat32Array([1.0, 3.0, 8.0, 14.0, 26.0])
	elevation.detail_depends_on_base = true
	elevation.detail_start_octave = 3
	elevation.detail_base_range = Vector2(0.36, 0.54)
	elevation.external_detail_octaves = 1

	# Smooth 2-octave climate fields at 128-tile wavelength; independently seeded via channel name.
	var humidity := NoiseFieldConfig.create(
		HUMIDITY_CHANNEL,
		CLIMATE_WAVELENGTH,
		PackedFloat32Array([1.0, 0.25]),
		2.0,
		false,
		1.0,
		1.0,
		0,
		FastNoiseLite.TYPE_PERLIN,
		Color(0.76, 0.62, 0.36),
		Color(0.08, 0.56, 0.68)
	)

	# Temperature uses a single smooth octave slightly broader than humidity so thermal zones transition gently.
	var temperature := NoiseFieldConfig.create(
		TEMPERATURE_CHANNEL,
		CLIMATE_WAVELENGTH * 1.25,
		PackedFloat32Array([1.0]),
		2.0,
		false,
		1.0,
		1.0,
		0,
		FastNoiseLite.TYPE_PERLIN,
		Color(0.18, 0.44, 0.86),
		Color(0.88, 0.28, 0.16)
	)

	# Evil combines a concentric 512t circular wave from (0, 0) (peaking at r=256, 768, ... with exp=1.75)
	# with 3-octave Perlin noise (64t @ 0.5, 32t @ 1.0, 16t @ 0.15) so spawn starts calm, rings are fuller, and regions vary internally.
	var evil := NoiseFieldConfig.create(
		EVIL_CHANNEL,
		CLIMATE_WAVELENGTH * 0.5,
		PackedFloat32Array([0.5, 1.0, 0.15]),
		2.0,
		false,
		1.0,
		1.0,
		0,
		FastNoiseLite.TYPE_PERLIN,
		Color(0.14, 0.14, 0.18),
		Color(0.78, 0.12, 0.86)
	)
	evil.radial_wave_wavelength = DEFAULT_EVIL_WAVE_WAVELENGTH
	evil.radial_wave_origin = Vector2.ZERO
	evil.radial_wave_noise_weight = 0.65
	evil.radial_wave_exponent = DEFAULT_EVIL_WAVE_EXPONENT

	cfg.fields = [elevation, humidity, temperature, evil]
	return cfg


## Appends [param field_config] to [member fields] and returns [code]self[/code] for chaining.
func add_field(field_config: NoiseFieldConfig) -> WorldGenConfig:
	fields.append(field_config)
	return self


## Looks up a [NoiseFieldConfig] by [param channel], or returns [code]null[/code] if absent.
func get_field_config(channel: String) -> NoiseFieldConfig:
	for field_cfg: NoiseFieldConfig in fields:
		if field_cfg != null and field_cfg.channel == channel:
			return field_cfg
	return null


## Returns all configured channel names in declaration order.
func get_channel_names() -> Array[String]:
	var names: Array[String] = []
	for field_cfg: NoiseFieldConfig in fields:
		if field_cfg != null:
			names.append(field_cfg.channel)
	return names


## Validates all configured fields and thresholds; returns error messages (empty when valid).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if elevation_threshold < 0.0 or elevation_threshold > 1.0:
		errors.append("WorldGenConfig.elevation_threshold must be in [0.0, 1.0] (got %s)." % elevation_threshold)
	if humidity_range.x < 0.0 or humidity_range.y > 1.0 or humidity_range.x >= humidity_range.y:
		errors.append("WorldGenConfig.humidity_range must satisfy 0.0 <= x < y <= 1.0 (got %s)." % humidity_range)
	if humidity_dry_base_lift < 0.0 or humidity_dry_base_lift > 1.0:
		errors.append("WorldGenConfig.humidity_dry_base_lift must be in [0.0, 1.0] (got %s)." % humidity_dry_base_lift)
	if humidity_wet_base_drop < 0.0 or humidity_wet_base_drop > 1.0:
		errors.append("WorldGenConfig.humidity_wet_base_drop must be in [0.0, 1.0] (got %s)." % humidity_wet_base_drop)
	if humidity_wet_detail_scale < 0.0:
		errors.append("WorldGenConfig.humidity_wet_detail_scale must be >= 0.0 (got %s)." % humidity_wet_detail_scale)
	if spawn_lush_radius < 0.0:
		errors.append("WorldGenConfig.spawn_lush_radius must be >= 0.0 (got %s)." % spawn_lush_radius)
	if spawn_humidity_boost < 0.0 or spawn_humidity_boost > 1.0:
		errors.append("WorldGenConfig.spawn_humidity_boost must be in [0.0, 1.0] (got %s)." % spawn_humidity_boost)
	if spawn_temperature_moderation < 0.0 or spawn_temperature_moderation > 1.0:
		errors.append("WorldGenConfig.spawn_temperature_moderation must be in [0.0, 1.0] (got %s)." % spawn_temperature_moderation)
	if evil_detail_range.x < 0.0 or evil_detail_range.y < 0.0:
		errors.append("WorldGenConfig.evil_detail_range components must be >= 0.0 (got %s)." % evil_detail_range)
	if evil_shore_weirdness < 0.0 or evil_shore_weirdness > 1.0:
		errors.append("WorldGenConfig.evil_shore_weirdness must be in [0.0, 1.0] (got %s)." % evil_shore_weirdness)
	if evil_temperature_contrast < 0.0:
		errors.append("WorldGenConfig.evil_temperature_contrast must be >= 0.0 (got %s)." % evil_temperature_contrast)
	if evil_humidity_scale < 0.0 or evil_humidity_scale > 1.0:
		errors.append("WorldGenConfig.evil_humidity_scale must be in [0.0, 1.0] (got %s)." % evil_humidity_scale)
	if evil_micro_detail_scale < 0.0:
		errors.append("WorldGenConfig.evil_micro_detail_scale must be >= 0.0 (got %s)." % evil_micro_detail_scale)
	var seen: Dictionary[String, bool] = {}
	for i: int in fields.size():
		var field_cfg: NoiseFieldConfig = fields[i]
		if field_cfg == null:
			errors.append("WorldGenConfig.fields[%d] is null." % i)
			continue
		errors.append_array(field_cfg.validate())
		if seen.has(field_cfg.channel):
			errors.append("WorldGenConfig has duplicate channel '%s'." % field_cfg.channel)
		else:
			seen[field_cfg.channel] = true
	return errors
