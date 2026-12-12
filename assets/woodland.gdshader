shader_type canvas_item;

#include "res://assets/field_light.gdshaderinc"
varying vec2 world;
varying float height;

void vertex() {
	// Rectangles have their local origin at the foot. Alpha supplies flexibility
	// only, so rigid stones and windblown crowns can share a draw pass.
	vec2 root = MODEL_MATRIX[3].xy;
	float phase = dot(root, vec2(1.0, 0.5)) * (TAU / 512.0);
	float gust = sin(1.65 * TIME - phase) + 0.42 * sin(3.1 * TIME - phase * 2.0);
	height = max(-VERTEX.y, 0.0);
	VERTEX.x += height * COLOR.a * (0.036 + 0.052 * gust) * sign(MODEL_MATRIX[0].x);
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	COLOR.a = 1.0;
}

void fragment() {
	// Keep the low growth cool, catching the sun on the topmost branches.
	float high = smoothstep(0.0, 78.0, height);
	// A blade can be thinner than one display pixel. Average across that pixel
	// when minifying, keeping clear of the adjacent atlas frames.
	vec2 radius = min(fwidth(UV) * 0.28, TEXTURE_PIXEL_SIZE * 1.8);
	if (radius.x > TEXTURE_PIXEL_SIZE.x * 0.44) {
		vec2 other = vec2(radius.x, -radius.y);
		COLOR = (texture(TEXTURE, UV + radius) + texture(TEXTURE, UV - radius)
			+ texture(TEXTURE, UV + other) + texture(TEXTURE, UV - other)) * 0.25;
	}
	float sun = daylight(world);
	vec3 light = mix(vec3(0.89, 0.93, 0.98), vec3(1.17, 1.13, 1.04), high);
	COLOR.rgb *= light * sun_color(sun);
	COLOR.rgb += high * sun * vec3(0.082, 0.055, 0.018);
}
