class_name WorldSeed
extends RefCounted

## Master integer seed that derives deterministic per-channel and per-chunk seeds and RNGs.

var master_seed: int


func _init(p_seed: int = 0) -> void:
	master_seed = p_seed


## Creates a [WorldSeed] from a fresh OS-randomized 63-bit non-negative integer.
static func random() -> WorldSeed:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var high: int = rng.randi() & 0x7FFFFFFF
	var low: int = rng.randi()
	return WorldSeed.new((high << 32) | low)


## Derives a deterministic 64-bit signed integer seed for [param channel].
func derive_seed(channel: String) -> int:
	var digest: PackedByteArray = _digest(channel)
	return digest.decode_s64(0)


## Derives a deterministic 32-bit signed integer seed suitable for [member FastNoiseLite.seed].
func noise_seed(channel: String) -> int:
	var digest: PackedByteArray = _digest(channel)
	return digest.decode_s32(0)


## Creates a deterministically seeded [RandomNumberGenerator] for [param channel].
func make_rng(channel: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = derive_seed(channel)
	return rng


## Creates a deterministically seeded [RandomNumberGenerator] scoped to [param channel] and [param chunk_coord].
func make_chunk_rng(channel: String, chunk_coord: Vector2i) -> RandomNumberGenerator:
	return make_rng("%s:%d,%d" % [channel, chunk_coord.x, chunk_coord.y])


func _digest(channel: String) -> PackedByteArray:
	return ("%d:%s" % [master_seed, channel]).sha256_buffer()
