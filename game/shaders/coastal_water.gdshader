shader_type spatial;
render_mode unshaded;

uniform bool lagoon = false;
uniform vec3 turquoise : source_color = vec3(0.06, 0.74, 0.72);
uniform vec3 cerulean : source_color = vec3(0.02, 0.34, 0.66);
uniform vec3 deep_cobalt : source_color = vec3(0.015, 0.19, 0.45);
varying vec2 sea;
varying vec2 local_uv;

void vertex() {
	sea = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	local_uv = UV;
	// The swim surface starts 35 mm below datum. Even crests stay below the wake.
	if (lagoon) {
		VERTEX.y += 0.014 * sin(dot(sea, vec2(0.37, 0.65)) + TIME * 1.7)
		          + 0.009 * sin(dot(sea, vec2(-0.68, 0.32)) - TIME * 1.2);
	} else {
		VERTEX.y += 0.12 * sin(dot(sea, vec2(0.012, 0.016)) + TIME * 0.85);
	}
}

void fragment() {
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float near_detail = 1.0 - smoothstep(26.0, 96.0, length(VERTEX));
	float swell = sin(sea.x * 0.73 + sea.y * 1.6 + TIME * 1.3);
	float chop = sin(sea.x * 3.1 - sea.y * 2.4 - TIME * 1.9 + swell);
	float crest = sin(sea.y * 6.0 + sea.x * 0.85 + TIME * 2.1 + swell + chop * 0.46);
	vec3 n = normalize(vec3(0.14 * chop, 1.0, 0.19 * crest + 0.09 * swell) * vec3(near_detail, 1.0, near_detail));
	float fresnel = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 3.0);
	vec3 mid_water = mix(turquoise, cerulean, (lagoon ? 0.16 : 0.44) + 0.56 * fresnel);
	vec3 water = mix(mid_water, deep_cobalt, smoothstep(0.35, 0.95, fresnel) * (lagoon ? 0.25 : 0.55));
	vec3 half_dir = normalize(eye + normalize(vec3(-0.42, 0.56, -0.82)));
	float glitter = pow(max(dot(n, half_dir), 0.0), 160.0);
	float foam = smoothstep(0.92, 0.992, crest) * smoothstep(0.45, 0.96, chop * 0.6 + swell * 0.4);
	// Sunlit animated shoreline surf foam near the T1 beach transition edge (local_uv.y -> 0)
	float shore_band = lagoon ? (1.0 - smoothstep(0.0, 0.065, local_uv.y)) : 0.0;
	float surf_wave = 0.5 + 0.5 * sin(local_uv.y * 130.0 - TIME * 3.1 + sin(sea.x * 0.22) * 2.4);
	float shore_foam = shore_band * smoothstep(0.42, 0.88, surf_wave);
	vec3 foam_col = vec3(0.86, 0.98, 0.98);
	float total_foam = clamp(foam * 0.68 * near_detail + shore_foam * 0.82, 0.0, 0.92);
	ALBEDO = mix(water, foam_col, total_foam)
	       + vec3(1.0, 0.95, 0.78) * glitter * 0.75 * near_detail;
}
