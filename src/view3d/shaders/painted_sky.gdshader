// Ciel peint : haut froid (bleu canard), horizon doré du côté de Piltover,
// brume verte toxique vers le bas (Zaun), nuages en coups de pinceau.
shader_type sky;

uniform vec4 zenith : source_color = vec4(0.10, 0.16, 0.26, 1.0);
uniform vec4 horizon_gold : source_color = vec4(0.95, 0.68, 0.38, 1.0);
uniform vec4 horizon_cool : source_color = vec4(0.36, 0.42, 0.55, 1.0);
uniform vec4 under : source_color = vec4(0.06, 0.16, 0.12, 1.0);
uniform vec4 cloud_color : source_color = vec4(0.98, 0.85, 0.68, 1.0);
uniform vec3 gold_dir = vec3(0.0, 0.15, -1.0);   // Piltover est derrière le plateau

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm2(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 5; i++) { s += a * n2(p); p *= 2.07; a *= 0.5; } return s; }

void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	float gold = pow(clamp(dot(normalize(d * vec3(1.0, 0.0, 1.0) + vec3(0.0, 0.0001, 0.0)), normalize(gold_dir * vec3(1, 0, 1))) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	vec3 hz = mix(horizon_cool.rgb, horizon_gold.rgb, gold);
	vec3 col = mix(hz, zenith.rgb, smoothstep(0.0, 0.55, up));
	col = mix(col, under.rgb, smoothstep(0.0, -0.25, up));
	// Nuages : bandes horizontales étirées, comme peintes au large pinceau.
	vec2 p = d.xz / max(up + 0.25, 0.05);
	float c = fbm2(p * vec2(0.6, 2.4) + vec2(TIME * 0.004, 0.0));
	float mask = smoothstep(0.52, 0.75, c) * smoothstep(-0.02, 0.18, up) * (1.0 - smoothstep(0.45, 0.8, up));
	col = mix(col, cloud_color.rgb * mix(0.7, 1.15, gold), mask * 0.55);
	COLOR = col;
}
