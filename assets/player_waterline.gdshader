shader_type canvas_item;

// Work in the actor's local pixels so the waterline stays put across atlas frames.
uniform float immersion : hint_range(0.0, 1.0) = 0.0;
varying vec2 actor_pixel;

void vertex() {
	actor_pixel = VERTEX;
}

void fragment() {
	if (immersion > 0.01) {
		float swell = 1.6 * sin(actor_pixel.x * 0.07 + TIME * 3.0);
		float depth = actor_pixel.y - (128.0 - 128.0 * immersion + swell);
		COLOR.a *= 1.0 - smoothstep(-1.0, 1.0, depth);
		COLOR.rgb = mix(COLOR.rgb, vec3(0.49, 0.75, 0.76), 0.65 * smoothstep(-6.0, -2.0, depth));
	}
}
