shader_type canvas_item;
render_mode unshaded;

// Two-tone photographic print with a separate red exposure for the volcanic sky.
void fragment() {
	vec3 ink = texture(TEXTURE, UV).rgb;
	float value = dot(ink, vec3(0.23, 0.59, 0.18));
	vec3 exposure = mix(vec3(0.019, 0.030, 0.032), vec3(0.70, 0.74, 0.63), smoothstep(0.04, 0.90, value));
	float red = smoothstep(0.12, 0.44, ink.r - max(ink.g, ink.b));
	exposure = mix(exposure, vec3(0.48, 0.12, 0.09) + vec3(0.26, 0.08, 0.035) * value, red);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float edge = 1.0 - 0.24 * pow(length((UV - vec2(0.52, 0.47)) * vec2(1.05, 0.8)), 1.4);
	COLOR = vec4(exposure * edge + grain * 0.017, 1.0);
}
