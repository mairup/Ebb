shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
#include "res://assets/survey_pigment.gdshaderinc"
// Deep river, shallow water, ford and lava use the same terrain silhouettes as movement.
uniform int surface_kind = 0;
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = world_pos;
	vec2 warp = sin(p.yx * 0.006135923 + 0.5 * sin(p * 0.003067962)) * 0.48;
	float t = TIME;
	float field = deposit_field(p + vec2(17.0, -89.0), 64.0);
	if (surface_kind == 3) {
		vec2 magma_uv = p / 128.0 + warp * 0.12;
		vec3 magma = painted_wash(vec2(3.0, 2.0), magma_uv + vec2(0.01 * sin(t * 0.25 + warp.x), 0.012 * sin(t * 0.19 + warp.y)), vec2(128.0));
		float hot = smoothstep(0.10, 0.63, magma.r - magma.b);
		float pulse = texture(grain, p / 128.0 - vec2(t * 0.019, t * 0.027)).r;
		// Confine the moving ember light to the painted hot seams.
		float seam = hot * hot * smoothstep(0.28, 0.72, pulse);
		COLOR.rgb = mix(COLOR.rgb * vec3(0.58, 0.57, 0.64), magma, 0.80) + seam * vec3(0.23, 0.095, 0.022);
	} else {
		float bend = sin(p.y * (TAU / 4096.0)) * 0.22;
		vec2 drift = p - vec2(bend, 1.0) * t * 16.0;
		float eddy = 0.5 + 0.32 * sin(drift.x * 0.012272 + 1.4 * sin(drift.y * 0.006136)) + 0.16 * sin(drift.y * 0.024544 + warp.x);
		vec3 undertow = painted_wash(vec2(3.0, 3.0), drift / vec2(256.0, 128.0) + warp * 0.12, vec2(64.0, 128.0));
		float ripple = sin(drift.y * 0.098175 + drift.x * 0.024544 + eddy * 6.0);
		float crest = smoothstep(0.90, 1.0, ripple) * smoothstep(0.47, 0.78, eddy);
		// Break long crests into short glints on the moving current.
		float glint = smoothstep(0.33, 0.67, texture(grain, drift / vec2(128.0, 64.0)).r);
		crest *= 0.35 + glint;
		if (surface_kind == 0) {
			COLOR.rgb = COLOR.rgb * 0.51 + undertow * 0.46 + crest * vec3(0.09, 0.13, 0.13);
		} else {
			// Rounded submerged boulders give way to a finer gravel bar
			// crossing the current. The bed stays fixed beneath the ripples.
			vec2 refraction = vec2(ripple, eddy) * 0.005;
			vec3 cobbles = painted_wash(vec2(2.0, 3.0), p / 256.0 + warp * 0.13 + refraction, vec2(64.0));
			float depth = 0.65;
			vec3 bed = cobbles * vec3(0.66, 0.86, 0.85) + COLOR.rgb * 0.18;
			if (surface_kind == 2) {
				vec3 gravel = painted_wash(vec2(1.0, 3.0), p / 128.0 + warp * 0.13 + refraction, vec2(128.0));
				float bar = smoothstep(0.22, 0.69, field + (pigment_value(gravel) - 0.33) * 0.57);
				bed = mix(cobbles * vec3(1.11, 1.10, 0.96), gravel * vec3(1.20, 1.13, 0.93), bar);
				float ledge = -dFdx(pigment_value(bed)) * 0.36 - dFdy(pigment_value(bed)) * 0.52;
				bed += clamp(ledge, -0.065, 0.085);
				depth = 0.20;
			}
			float caustic = smoothstep(0.78, 0.98, ripple) * (1.0 - depth) * glint;
			bed += caustic * vec3(0.09, 0.098, 0.071);
			COLOR.rgb = mix(bed, COLOR.rgb * 0.61 + undertow * 0.50, depth) + crest * vec3(0.07, 0.10, 0.095);
		}
	}
	COLOR.a = broken_shoulder(COLOR.a, pigment_value(COLOR.rgb), field);
}
