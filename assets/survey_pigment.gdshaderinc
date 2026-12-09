// Sample overlapping pieces of one painting. Each centre chooses its own crop
// and orientation, so a fossil or a branch never reflects into itself at a seam.
uniform sampler2D painted_ground : repeat_disable, filter_linear;

float pigment_value(vec3 pigment) {
	return dot(pigment, vec3(0.30, 0.58, 0.12));
}

// Follow the same bend from either side of a 64-pixel display tile. Each
// axis stays pinned at its endpoints, so adjacent tiles share an edge and
// the surface at a sampled terrain-cell center always retains its meaning.
vec2 contour_uv(vec2 local01, vec2 world_px) {
	vec2 phase = world_px * (TAU / 1024.0);
	vec2 bend = vec2(
		0.14 * sin(3.0 * phase.y + sin(phase.x + phase.y)) + 0.065 * sin(8.0 * phase.y + 2.0 * phase.x),
		0.14 * sin(3.0 * phase.x - sin(phase.y)) + 0.065 * sin(8.0 * phase.x + 2.0 * phase.y + 2.7));
	vec2 envelope = 4.0 * local01 * (1.0 - local01);
	return local01 + bend * envelope * envelope;
}

vec4 terrain_weights(vec2 world_px) {
	vec2 uv = contour_uv(fract(world_px / 64.0 + 0.5), world_px);
	return vec4((1.0 - uv.x) * (1.0 - uv.y), uv.x * (1.0 - uv.y),
		(1.0 - uv.x) * uv.y, uv.x * uv.y);
}

float terrain_coverage(float mask, vec4 weights) {
	vec4 occupied = mod(floor(mask / vec4(1, 2, 4, 8)), 2.0);
	return dot(occupied, weights);
}

// Both nibbles come from the same streamed corners. Blend dry paints across
// the dry part only, so a change of underpainting cannot leave a seam at water.
float coat_coverage(float coat_code, vec4 weights) {
	if (coat_code == 255.0) {
		return 1.0;
	}
	float available = terrain_coverage(floor(coat_code / 16.0), weights);
	return terrain_coverage(mod(coat_code, 16.0), weights) / max(available, 0.00001);
}

// Wrap the lattice on the same 16384-pixel page as the terrain. The shoulder
// of a track and its deposits then meet themselves across the world seam.
float ground_hash(vec2 grid) {
	vec3 bits = fract(vec3(grid.xyx) * vec3(0.1031, 0.0973, 0.1099));
	bits += dot(bits, bits.yxz + 19.19);
	return fract((bits.x + bits.y) * bits.z);
}

float deposit_field(vec2 p, float spacing) {
	vec2 grid = floor(p / spacing);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p / spacing));
	float span = 16384.0 / spacing;
	return mix(mix(ground_hash(mod(grid, span)), ground_hash(mod(grid + vec2(1.0, 0.0), span)), f.x),
		mix(ground_hash(mod(grid + vec2(0.0, 1.0), span)), ground_hash(mod(grid + 1.0, span)), f.x), f.y);
}

vec3 pigment_piece(vec2 cell, vec2 grid, vec2 delta, vec2 period) {
	// Each row is offset by half a patch. Convert to row coordinates before
	// wrapping so a district edge picks the same paint on both sides.
	vec2 wrapped = mod(vec2(grid.x + floor(grid.y * 0.5), grid.y), period);
	vec3 bits = fract(vec3(wrapped.xyx) * vec3(0.1031, 0.0973, 0.1099));
	bits += dot(bits, bits.yxz + 19.19);
	vec3 pick = fract((bits.xxy + bits.yzz) * bits.zyx);
	vec2 axis = vec2(cos(pick.z * TAU), sin(pick.z * TAU));
	vec2 offset = vec2(delta.x + 0.5 * delta.y, delta.y);
	vec2 turn = vec2(dot(offset, axis), dot(offset, vec2(-axis.y, axis.x)));
	vec2 crop = vec2(0.5) + (pick.xy - 0.5) * 0.36 + turn * 0.41;
	return texture(painted_ground, (cell + clamp(crop, vec2(0.013), vec2(0.987))) * 0.25).rgb;
}

vec3 painted_wash(vec2 cell, vec2 position_in_patches, vec2 period) {
	// Three overlapping crops on staggered rows remove the four-way seams
	// which used to cut through grass and shale in straight lines.
	vec2 skew = vec2(position_in_patches.x - 0.5 * position_in_patches.y, position_in_patches.y);
	vec2 grid = floor(skew);
	vec2 f = fract(skew);
	float upper = step(1.0, f.x + f.y);
	vec2 tip = vec2(upper);
	vec3 a = pigment_piece(cell, grid + tip, f - tip, period);
	vec3 b = pigment_piece(cell, grid + vec2(1, 0), f - vec2(1, 0), period);
	vec3 c = pigment_piece(cell, grid + vec2(0, 1), f - vec2(0, 1), period);
	vec3 weights = vec3(abs(1.0 - f.x - f.y), mix(f.x, 1.0 - f.y, upper), mix(f.y, 1.0 - f.x, upper));
	// Strong brush marks survive the overlap, while the losing crop fades
	// out smoothly at the edge shared with the next triangle.
	weights *= weights * (vec3(0.62) + vec3(pigment_value(a), pigment_value(b), pigment_value(c)));
	return (a * weights.x + b * weights.y + c * weights.z) / dot(weights, vec3(1.0));
}
