shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
uniform sampler2D painted_ground : repeat_disable, filter_linear;
uniform vec2 atlas_cell;
uniform vec3 mean_ink;
uniform float paint_strength = 0.0;
varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	// All masks share world coordinates, so a wash continues across tile and chunk edges.
	vec2 p = floor(ground_position / 3.0) * 3.0;
	float broad = texture(grain, p / 1460.0).r;
	vec3 fibers = texture(grain, p / vec2(288.0, 185.0)).rgb;
	float value = 0.78 + 0.32 * broad + 0.13 * fibers.r;
	float grit = step(0.78, fibers.g) * 0.035 - step(fibers.g, 0.16) * 0.045;
	vec3 light = vec3(value + grit);
	if (paint_strength > 0.0) {
		vec2 repeat_uv = p / vec2(415.0, 380.0) + vec2(broad, fibers.r) * 0.09;
		vec2 mirror_uv = 1.0 - abs(mod(repeat_uv, 2.0) - 1.0);
		vec2 atlas_uv = (atlas_cell + clamp(mirror_uv, vec2(0.003), vec2(0.997))) / vec2(3.0, 2.0);
		vec3 relative = (texture(painted_ground, atlas_uv).rgb - mean_ink) / max(mean_ink, vec3(0.16));
		float tone = dot(relative, vec3(0.299, 0.587, 0.114));
		light += clamp(mix(vec3(tone), relative, 0.28), vec3(-0.74), vec3(0.82)) * paint_strength;
	}
	COLOR.rgb = clamp(COLOR.rgb * light, 0.0, 1.0);
}
