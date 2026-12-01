class_name WorldGenConfig
extends Resource

## Registry of [NoiseFieldConfig] channels consumed by [ChunkGenerator].

@export var fields: Array[NoiseFieldConfig] = []


## Returns an empty [WorldGenConfig] ready to be populated with [method add_field].
static func create_default() -> WorldGenConfig:
	var cfg := WorldGenConfig.new()
	cfg.fields = []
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


## Validates all configured fields and returns error messages (empty when valid).
func validate() -> Array[String]:
	var errors: Array[String] = []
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
