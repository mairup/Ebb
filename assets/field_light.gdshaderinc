// The cloud field, the oblique breaks in it and the fine leaf shadows
// all repeat across a 16,384 px district. Roots and soil share the same sun.
uniform sampler2D field_brush : repeat_enable, filter_linear;

float daylight(vec2 p) {
	vec2 sky = p - vec2(15.0, 6.0) * TIME;
	float cloud = texture(field_brush, sky / 2048.0).r;
	float streak = texture(field_brush, vec2(sky.x - 0.5 * sky.y, sky.y) / vec2(512.0, 2048.0)).r;
	float leaves = texture(field_brush, (p + 3.0 * sin(TIME * 1.8 + p.yx * (TAU / 256.0))) / 256.0).r;
	return smoothstep(0.33, 0.67, cloud * 0.56 + streak * 0.28 + leaves * 0.16);
}

vec3 sun_color(float sun) {
	return mix(vec3(0.76, 0.89, 1.04), vec3(1.33, 1.21, 0.97), sun);
}
