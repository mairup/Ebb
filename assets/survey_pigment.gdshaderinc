// Sample overlapping pieces of one painting. Each centre chooses its own crop
// and orientation, so a fossil or a branch never reflects into itself at a seam.
uniform sampler2D painted_ground : repeat_disable, filter_linear;

float pigment_value(vec3 pigment) {
	return dot(pigment, vec3(0.30, 0.58, 0.12));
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

float broken_shoulder(float distance_mask, float material_height, float field) {
	float lip = clamp((field - 0.5) * 0.34 + (material_height - 0.4) * 0.32, -0.22, 0.22);
	return smoothstep(0.24, 0.76, distance_mask + lip);
}

vec3 pigment_piece(vec2 cell, vec2 grid, vec2 delta, vec2 period) {
	vec2 wrapped = mod(grid, period);
	vec3 bits = fract(vec3(wrapped.xyx) * vec3(0.1031, 0.0973, 0.1099));
	bits += dot(bits, bits.yxz + 19.19);
	vec3 pick = fract((bits.xxy + bits.yzz) * bits.zyx);
	vec2 turn = pick.z < 0.25 ? delta : (pick.z < 0.5 ? vec2(-delta.y, delta.x) :
		(pick.z < 0.75 ? -delta : vec2(delta.y, -delta.x)));
	vec2 crop = vec2(0.5) + (pick.xy - 0.5) * 0.48 + turn * 0.43;
	return texture(painted_ground, (cell + clamp(crop, vec2(0.013), vec2(0.987))) * 0.25).rgb;
}

vec3 painted_wash(vec2 cell, vec2 position_in_patches, vec2 period) {
	vec2 grid = floor(position_in_patches);
	vec2 f = fract(position_in_patches);
	vec2 blend = smoothstep(vec2(0.23), vec2(0.77), f);
	vec2 x = vec2(1.0, 0.0);
	vec2 y = vec2(0.0, 1.0);
	vec3 a = pigment_piece(cell, grid, f, period);
	vec3 b = pigment_piece(cell, grid + x, f - x, period);
	vec3 c = pigment_piece(cell, grid + y, f - y, period);
	vec3 d = pigment_piece(cell, grid + x + y, f - x - y, period);
	// Let raised blades, stones and rims retain their shape when a crop ends.
	vec4 weight = vec4((1.0 - blend.x) * (1.0 - blend.y), blend.x * (1.0 - blend.y),
		(1.0 - blend.x) * blend.y, blend.x * blend.y);
	vec4 height = vec4(pigment_value(a), pigment_value(b), pigment_value(c), pigment_value(d));
	vec4 mass = weight * (0.74 + height);
	float peak = max(max(mass.x, mass.y), max(mass.z, mass.w));
	mass = max(mass - peak + 0.19, vec4(0.0)) * weight;
	return (a * mass.x + b * mass.y + c * mass.z + d * mass.w) / dot(mass, vec4(1.0));
}
