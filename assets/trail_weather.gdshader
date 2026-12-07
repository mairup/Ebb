shader_type canvas_item;
render_mode unshaded;

uniform vec2 camera_world;
uniform vec2 player_world;
uniform vec2 view_extent;
uniform vec3 weather; // marsh mist, snow, ash
uniform float travel_time;
uniform float fog_density;
uniform float rain;

float grain(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(i), grain(i + vec2(1, 0)), f.x),
		mix(grain(i + vec2(0, 1)), grain(i + vec2(1, 1)), f.x), f.y);
}

float mote(vec2 world, vec2 drift) {
	vec2 p = (world + travel_time * drift) / 82.0;
	vec2 cell = floor(p);
	vec2 point = vec2(grain(cell), grain(cell + 17.0)) * 0.76 + 0.12;
	return (1.0 - smoothstep(0.011, 0.032, length(fract(p) - point))) * grain(cell + 2.0);
}

float drizzle(vec2 world) {
	vec2 falling = vec2(world.x + 0.19 * world.y, world.y - travel_time * 350.0);
	vec2 p = falling / vec2(37.0, 84.0);
	vec2 cell = floor(p);
	vec2 center = vec2(grain(cell), grain(cell + 17.0)) * 0.70 + 0.15;
	vec2 d = abs(fract(p) - center);
	float streak = (1.0 - smoothstep(0.007, 0.037, d.x)) * (1.0 - smoothstep(0.014, 0.102, d.y));
	return streak * smoothstep(0.30, 0.87, grain(cell + 4.0));
}

void fragment() {
	vec2 world = camera_world + (UV - 0.5) * view_extent;
	float edge = smoothstep(0.27, 0.74, length((UV - 0.5) * vec2(0.93, 1.07)));
	float shade = 0.045 + 0.25 * edge;
	float mist = smoothstep(0.36, 0.82, noise_at(world / vec2(370.0, 102.0) + vec2(-travel_time * 0.05, 0.0)));
	float distance_haze = smoothstep(105.0, 595.0, distance(world, player_world));
	float fog = weather.x * fog_density * distance_haze * mix(0.69, 0.98, mist) * (1.0 - shade);
	float drops = drizzle(world) * rain * 0.27;
	float snow = mote(world, vec2(-12.0, -26.0)) * weather.y * 0.67;
	float ember = mote(world, vec2(5.0, 28.0)) * weather.z * 0.83;
	float alpha = clamp(shade + fog + drops + snow + ember, 0.0, 1.0);
	vec3 ink = vec3(0.027, 0.043, 0.059) * shade + vec3(0.55, 0.65, 0.60) * fog;
	ink += vec3(0.82, 0.88, 0.84) * snow + vec3(1.0, 0.52, 0.23) * ember;
	ink += vec3(0.70, 0.78, 0.78) * drops;
	COLOR = vec4(ink / max(alpha, 0.001), alpha);
}
