shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
#include "res://assets/survey_pigment.gdshaderinc"
// Water packs corner masks for all wet ground, deep channel, and ford in RGB.
// Lava keeps its painted tint and packs its coat into the alpha byte.
uniform int surface_kind = 0;
varying vec2 world_pos;
varying flat vec4 corner_masks;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	corner_masks = floor(COLOR * vec4(15, 15, 15, 255) + 0.5);
}

// Wind catches the faces of the same low waves over both shoals and channels.
// Interference breaks each crest into short, bright strokes at the 720p play scale.
vec2 wind_ripples(vec2 p, float time) {
	vec2 breeze = p + vec2(5.0, -3.0) * time;
	float fetch = texture(grain, breeze / vec2(256.0, 128.0)).r;
	float bend = sin(TAU * (p.x / 256.0 + p.y / 512.0) + time * 0.39);
	float sweep = TAU * (p.x / 512.0 + p.y / 64.0) + 1.45 * bend + 1.4 * fetch + time * 0.92;
	float cross_wave = sin(TAU * (p.x / 128.0 - p.y / 256.0) + 1.8 * fetch - time * 0.55);
	float face = sin(sweep + 0.55 * cross_wave);
	float crest = smoothstep(0.96, 0.998, face) * smoothstep(0.18, 0.80, cross_wave + fetch - 0.36);
	return vec2(face, crest);
}

void fragment() {
	vec2 p = world_pos;
	vec2 warp = sin(p.yx * 0.006135923 + 0.5 * sin(p * 0.003067962)) * 0.48;
	float t = TIME;
	vec4 weights = terrain_weights(p);
	float field = deposit_field(p + vec2(17.0, -89.0), 64.0);
	if (surface_kind == 3) {
		vec2 magma_uv = p / 128.0 + warp * 0.12;
		vec3 magma = painted_wash(vec2(3.0, 2.0), magma_uv + vec2(0.01 * sin(t * 0.25 + warp.x), 0.012 * sin(t * 0.19 + warp.y)), vec2(128.0));
		float hot = smoothstep(0.10, 0.63, magma.r - magma.b);
		float pulse = texture(grain, p / 128.0 - vec2(t * 0.019, t * 0.027)).r;
		// Confine the moving ember light to the painted hot seams.
		float seam = hot * hot * smoothstep(0.28, 0.72, pulse);
		COLOR.rgb = mix(COLOR.rgb * vec3(0.58, 0.57, 0.64), magma, 0.80) + seam * vec3(0.23, 0.095, 0.022);
		float edge = coat_coverage(corner_masks.a, weights);
		COLOR.a = smoothstep(0.38, 0.62, edge + (field - 0.5) * 0.11);
	} else {
		float wet = terrain_coverage(corner_masks.r, weights);
		float deep = smoothstep(0.15, 0.87, terrain_coverage(corner_masks.g, weights) / max(wet, 0.001));
		float ford = smoothstep(0.15, 0.87, terrain_coverage(corner_masks.b, weights) / max(wet, 0.001));
		vec2 waves = wind_ripples(p, t);
		// Subtle sky reflections join over the different beds. The central channel
		// loses the image of the riverbed as it deepens.
		vec3 painted_river = painted_wash(vec2(3.0, 3.0), p / vec2(256.0, 128.0) + warp * 0.12,
			vec2(64.0, 128.0));
		float reflection = clamp(pigment_value(painted_river) * 2.4 + 0.12 * waves.x, 0.0, 1.0);
		vec3 water = mix(vec3(0.065, 0.18, 0.255), vec3(0.16, 0.34, 0.43), reflection);
		if (deep < 1.0) {
			vec2 refraction = vec2(waves.x, reflection) * 0.009;
			vec3 cobbles = painted_wash(vec2(2.0, 3.0), p / 256.0 + warp * 0.13 + refraction, vec2(64.0));
			vec3 mineral = cobbles;
			if (ford > 0.0) {
				vec3 gravel = painted_wash(vec2(1.0, 3.0), p / 128.0 + warp * 0.13 + refraction, vec2(128.0));
				float bar = smoothstep(0.22, 0.70, field + (pigment_value(gravel) - 0.33) * 0.57);
				mineral = mix(cobbles, gravel, bar * ford * 0.72);
			}
			// Blue-green light still covers the pale shelf. Only the marked ford
			// shows enough of the gravel colour to trace a crossing at a glance.
			float relief = pigment_value(mineral) - 0.32;
			vec3 submerged = vec3(0.17, 0.395, 0.43) + relief * vec3(0.33, 0.42, 0.42);
			vec3 shelf = vec3(0.26, 0.465, 0.46) + relief * vec3(0.76, 0.73, 0.65)
				+ (mineral - pigment_value(mineral)) * 0.34;
			submerged = mix(submerged, shelf, ford) + (reflection - 0.52) * vec3(0.09, 0.11, 0.12);
			water = mix(submerged, water, deep);
		}
		float face_light = max(0.0, waves.x - 0.48);
		water += face_light * vec3(0.036, 0.052, 0.057) + waves.y * vec3(0.22, 0.26, 0.25);

		// Distance to the wet/dry contour in world pixels. A short dark wet lip
		// frames the water. Small runs of froth catch the bank a few pixels in.
		// Differentiate world position only. The wet mask changes per primitive;
		// derivatives of its wrapped weights would put a hairline across tile joins.
		float from_bank = (wet - 0.5) * 64.0;
		float contact = 1.0 - smoothstep(0.0, 5.0, from_bank);
		float strand = 1.0 - smoothstep(0.7, 2.8, abs(from_bank - 4.5 - waves.x * 1.5));
		float broken_froth = smoothstep(0.31, 0.67, field + waves.x * 0.16);
		COLOR.rgb = mix(water, vec3(0.085, 0.20, 0.205), contact * 0.50);
		COLOR.rgb = mix(COLOR.rgb, vec3(0.67, 0.77, 0.69), strand * broken_froth * 0.74);
		float pixel_size = max(length(dFdx(p)), length(dFdy(p)));
		COLOR.a = smoothstep(-pixel_size, pixel_size, from_bank);
	}
}
