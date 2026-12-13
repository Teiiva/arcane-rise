// Toile de fond peinte, dressée à l'arrière du plateau (comme un décor de diorama) :
// ciel bleu de fin d'après-midi, nuages en coups de pinceau, horizon doré.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform vec4 top : source_color = vec4(0.36, 0.55, 0.82, 1.0);
uniform vec4 horizon : source_color = vec4(1.0, 0.80, 0.55, 1.0);
uniform vec4 cloud : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.62, 0.58, 0.78, 1.0);

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 5; i++) { s += a * n2(p); p *= 2.05; a *= 0.5; } return s; }

void fragment() {
	vec2 uv = UV;
	float y = 1.0 - uv.y;
	vec3 col = mix(horizon.rgb, top.rgb, smoothstep(0.05, 0.75, y));
	vec2 p = vec2(uv.x * 5.0, y * 3.0);
	float c = fbm(p * vec2(1.0, 1.8) + vec2(TIME * 0.01, 0.0));
	float c2 = fbm(p * vec2(1.0, 1.8) + vec2(0.0, 0.18));
	float mask = smoothstep(0.5, 0.68, c) * smoothstep(0.15, 0.4, y);
	vec3 cc = mix(cloud_shade.rgb, cloud.rgb, smoothstep(0.45, 0.75, c2));
	col = mix(col, cc, mask);
	// Grain de toile
	col *= 0.96 + 0.08 * n2(uv * vec2(400.0, 300.0));
	ALBEDO = col;
}
