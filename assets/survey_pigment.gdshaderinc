// Sample overlapping pieces of one painting. Each centre chooses its own crop
// and orientation, so a fossil or a branch never reflects into itself at a seam.
uniform sampler2D painted_ground : repeat_disable, filter_linear;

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
	vec2 blend = smoothstep(vec2(0.12), vec2(0.88), f);
	vec2 x = vec2(1.0, 0.0);
	vec2 y = vec2(0.0, 1.0);
	vec3 north = mix(pigment_piece(cell, grid, f, period), pigment_piece(cell, grid + x, f - x, period), blend.x);
	vec3 south = mix(pigment_piece(cell, grid + y, f - y, period), pigment_piece(cell, grid + x + y, f - x - y, period), blend.x);
	return mix(north, south, blend.y);
}
