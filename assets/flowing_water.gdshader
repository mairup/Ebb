shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
// Deep, shallow, stony ford, molten flow.
uniform int surface_kind = 0;
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = floor(world_pos * 0.5) * 2.0;
	float t = TIME;
	if (surface_kind == 3) {
		vec2 drift = p - vec2(3.0, 6.0) * t;
		float roll = texture(grain, drift / 167.0).r;
		float crust = smoothstep(0.42, 0.71, texture(grain, drift / vec2(180.0, 130.0) + roll * 0.19).b);
		vec3 rock = COLOR.rgb * vec3(0.41, 0.39, 0.48);
		vec3 melt = COLOR.rgb * (1.05 + roll * 0.25) + vec3(0.05, 0.012, 0.0);
		COLOR.rgb = mix(melt, rock, crust * 0.77);
	} else {
		float bend = sin(p.y / 310.0) * 0.29 + sin(p.y / 512.0) * 0.20;
		vec2 drift = p - vec2(bend, 1.0) * t * 31.0;
		float eddy = texture(grain, drift / vec2(177.0, 242.0)).r;
		float chop = texture(grain, (p - vec2(-5.0, 17.0) * t) / vec2(89.0, 55.0)).b;
		float crest = sin(drift.y * 0.117 + drift.x * 0.022 + eddy * 9.0 + chop * 1.8);
		float foam = smoothstep(0.82, 0.995, crest) * smoothstep(0.47, 0.69, eddy + chop * 0.13);
		vec3 water = COLOR.rgb * (0.79 + 0.29 * eddy + 0.11 * chop);
		if (surface_kind == 0) {
			// A cold, quieter channel makes the moving, gravel-lit shallows legible from upstream.
			water *= vec3(0.72, 0.83, 0.94);
			foam *= 0.55;
		}
		if (surface_kind != 0) {
			// Mineral shapes under the surface stay still as reflections travel over them.
			float gravel = texture(grain, p / vec2(102.0, 86.0)).b;
			water += vec3(0.12, 0.13, 0.09) * smoothstep(0.47, 0.73, gravel);
		}
		COLOR.rgb = water + vec3(0.36, 0.46, 0.43) * foam * (0.56 + float(surface_kind) * 0.11);
	}
}
