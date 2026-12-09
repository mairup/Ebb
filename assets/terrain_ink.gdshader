shader_type canvas_item;

uniform sampler2D grain : repeat_enable, filter_linear;
#include "res://assets/survey_pigment.gdshaderinc"
uniform vec2 atlas_cell;
uniform vec3 mean_ink;
uniform float paint_strength = 0.8;
uniform float scale_px = 256.0;
varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = ground_position;
	vec3 grain_wash = texture(grain, p / 1024.0).rgb;
	vec2 waves = sin(p.yx * 0.006135923 + 0.7 * sin(p * 0.003067962));
	vec2 uv = p / (scale_px * 0.5) + waves * 0.082;
	vec3 pigment = painted_wash(atlas_cell, uv, vec2(32768.0 / scale_px));
	vec3 detail = (pigment - mean_ink) / max(mean_ink, vec3(0.14));
	float tone = dot(detail, vec3(0.30, 0.58, 0.12));
	vec3 relief = clamp(mix(vec3(tone), detail, 0.65), vec3(-0.80), vec3(1.15));
	// A grazing light catches the north-west lip of the paper grain.
	vec2 tooth_uv = p / 128.0;
	float tooth = texture(grain, tooth_uv).r;
	float neighbour = texture(grain, tooth_uv - vec2(2.0, 3.0) / 128.0).r;
	float bevel = clamp((tooth - neighbour) * 0.65, -0.13, 0.13);
	vec3 light = vec3(0.974 + 0.046 * grain_wash.r) + relief * paint_strength * 0.83;
	light += bevel * paint_strength * vec3(1.0, 0.91, 0.72);
	COLOR.rgb = clamp(COLOR.rgb * light, 0.0, 1.0);
}
