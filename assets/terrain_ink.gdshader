shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
#include "res://assets/survey_pigment.gdshaderinc"
uniform vec2 atlas_cell;
uniform vec3 mean_ink;
uniform vec2 deposit_cell;
uniform vec3 deposit_ink;
uniform float deposit_exposure = 1.0;
uniform float paint_strength = 0.8;
uniform bool outdoor_ground = false;
uniform bool worn_earth = false;
uniform bool walked_path = false;
varying vec2 ground_position;
varying flat float ground_coat;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	ground_coat = floor(COLOR.a * 255.0 + 0.5);
}

vec3 lit_pigment(vec3 paint, vec3 reference, vec3 tint) {
	float exposure = clamp(pigment_value(tint) / max(pigment_value(reference), 0.08), 0.58, 1.68);
	vec3 midtone = mix(tint, reference * exposure, 0.52);
	return midtone + (paint - reference) * exposure * paint_strength;
}

void fragment() {
	vec2 p = ground_position;
	vec2 warp = sin(p.yx * 0.006135923 + 0.7 * sin(p * 0.003067962));
	vec2 uv = p / 128.0 + warp * 0.23;
	vec3 pigment = painted_wash(atlas_cell, uv, vec2(128.0));
	vec3 ink = lit_pigment(pigment, mean_ink, COLOR.rgb);
	if (outdoor_ground) {
		float coarse = deposit_field(p + warp * 80.0 + vec2(117.0, 19.0), 256.0);
		float brush = deposit_field(vec2(p.x + p.y, p.y) + warp.yx * 28.0 + vec2(17.0, -89.0), 64.0);
		float field = coarse * 0.58 + brush * 0.42;
		// Soil breaks through the sward, powder caps the ice and scree
		// gathers between shelves. Individual stones survive the transition.
		float span = worn_earth ? 64.0 : 128.0;
		vec3 bed = painted_wash(deposit_cell, p / span + warp * 0.18 + vec2(3.2, 1.6), vec2(16384.0 / span));
		float threshold = worn_earth ? 0.59 : 0.52;
		float deposit = smoothstep(threshold, threshold + 0.17, field + (pigment_value(bed) - pigment_value(deposit_ink)) * 0.36);
		vec3 bed_tint = COLOR.rgb * deposit_exposure;
		ink = mix(ink, lit_pigment(bed, deposit_ink, bed_tint), deposit);
		ink *= 0.94 + 0.12 * brush;
		float relief = pigment_value(mix(pigment, bed, deposit));
		float lip = clamp(-dFdx(relief) * 0.34 - dFdy(relief) * 0.48, -0.055, 0.065);
		ink += lip * vec3(1.0, 0.92, 0.77) * paint_strength;
		if (walked_path) {
			// Foot traffic leaves quieter stretches between the scattered stones.
			vec3 worn_surface = COLOR.rgb * (worn_earth ? vec3(1.11, 0.98, 0.80) : vec3(1.04, 1.01, 0.97));
			ink = mix(ink, worn_surface, 0.37 * (1.0 - deposit));
		}
		float coverage = coat_coverage(ground_coat, terrain_weights(p));
		float fray = (brush - 0.5) * 0.12 + (relief - 0.4) * 0.10;
		COLOR.a = smoothstep(0.30, 0.70, coverage + fray);
	} else {
		vec3 detail = (pigment - mean_ink) / max(mean_ink, vec3(0.14));
		vec3 relief = clamp(mix(vec3(pigment_value(detail)), detail, 0.65), vec3(-0.80), vec3(1.15));
		float tooth = texture(grain, p / 128.0).r - texture(grain, (p - vec2(2.0, 3.0)) / 128.0).r;
		vec3 light = vec3(0.974 + 0.046 * texture(grain, p / 1024.0).r) + relief * paint_strength * 0.83;
		ink = COLOR.rgb * (light + clamp(tooth * 0.65, -0.13, 0.13) * paint_strength * vec3(1.0, 0.91, 0.72));
	}
	COLOR.rgb = clamp(ink, vec3(0.0), vec3(1.0));
}
