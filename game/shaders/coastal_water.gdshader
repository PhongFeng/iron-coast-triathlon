shader_type spatial;
render_mode unshaded;

uniform bool lagoon = false;
uniform vec3 turquoise : source_color = vec3(0.055, 0.72, 0.69);
uniform vec3 cerulean : source_color = vec3(0.025, 0.39, 0.69);
varying vec2 sea;

void vertex() {
	sea = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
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
	float near_detail = 1.0 - smoothstep(24.0, 85.0, length(VERTEX));
	float swell = sin(sea.x * 0.73 + sea.y * 1.6 + TIME * 1.3);
	float chop = sin(sea.x * 3.1 - sea.y * 2.4 - TIME * 1.9 + swell);
	float crest = sin(sea.y * 6.0 + sea.x * 0.85 + TIME * 2.1 + swell + chop * 0.46);
	vec3 n = normalize(vec3(0.13 * chop, 1.0, 0.18 * crest + 0.09 * swell) * vec3(near_detail, 1.0, near_detail));
	float fresnel = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 3.0);
	vec3 water = mix(turquoise, cerulean, (lagoon ? 0.14 : 0.42) + 0.58 * fresnel);
	vec3 half_dir = normalize(eye + normalize(vec3(-0.42, 0.55, -0.83)));
	float glitter = pow(max(dot(n, half_dir), 0.0), 180.0);
	float foam = smoothstep(0.93, 0.995, crest) * smoothstep(0.48, 0.97, chop * 0.6 + swell * 0.4);
	ALBEDO = mix(water, vec3(0.75, 1.0, 0.99), foam * 0.7 * near_detail)
	       + vec3(1.0, 0.94, 0.76) * glitter * 0.68 * near_detail;
}
