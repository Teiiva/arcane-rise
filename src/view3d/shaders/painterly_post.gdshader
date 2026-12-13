// Passe finale plein écran : transforme le rendu 3D en image peinte.
// 1. Filtre de Kuwahara lissé (aplats de peinture, bords nets), dont l'échantillonnage
//    est légèrement tordu par un bruit pour imiter la direction des coups de pinceau.
// 2. Traits d'encre calculés sur la profondeur et les normales, d'épaisseur irrégulière.
// 3. Étalonnage : ombres violettes, hautes lumières chaudes, saturation, grain de toile, vignette.
// Posée sur un QuadMesh 2x2 devant la caméra (voir PainterlyPost dans board_builder.gd).
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D nr_tex : hint_normal_roughness_texture, repeat_disable, filter_nearest;

uniform bool enabled = true;
uniform int radius : hint_range(1, 6) = 3;
uniform float paint_mix : hint_range(0.0, 1.0) = 0.0;   // Kuwahara : 0 = désactivé (crée des pâtés pixelisés)
uniform float sharpness = 8.0;
uniform float stroke_warp : hint_range(0.0, 4.0) = 0.0;   // en pixels
uniform float edge_strength : hint_range(0.0, 1.0) = 0.8;
uniform float edge_width : hint_range(0.5, 3.0) = 1.0;
uniform float depth_sensitivity = 18.0;
uniform float normal_sensitivity = 1.4;
uniform vec4 ink_color : source_color = vec4(0.07, 0.035, 0.08, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.20, 0.12, 0.32, 1.0);
uniform vec4 light_tint : source_color = vec4(1.0, 0.93, 0.80, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.35;
uniform float saturation = 1.18;
uniform float contrast = 1.06;
uniform float grain : hint_range(0.0, 0.3) = 0.012;
uniform float vignette : hint_range(0.0, 1.5) = 0.55;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 normal_at(vec2 uv) {
	return texture(nr_tex, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = texture(screen_tex, uv).rgb;
	if (!enabled) {
		ALBEDO = src;
	} else {
		vec2 px = 1.0 / VIEWPORT_SIZE;

		// --- 1. Kuwahara lissé (4 quadrants pondérés par leur variance) ---
		vec2 flow = vec2(vnoise2(uv * vec2(90.0, 50.0)), vnoise2(uv * vec2(50.0, 90.0) + 7.0)) - 0.5;
		vec2 base_uv = uv + flow * px * stroke_warp * 2.0;
		vec3 m[4];
		vec3 s[4];
		for (int k = 0; k < 4; k++) {
			m[k] = vec3(0.0);
			s[k] = vec3(0.0);
		}
		float cnt = float((radius + 1) * (radius + 1));
		for (int j = 0; j <= 6; j++) {
			if (j > radius || paint_mix <= 0.0) { break; }
			for (int i = 0; i <= 6; i++) {
				if (i > radius) { break; }
				vec3 c0 = texture(screen_tex, base_uv + vec2(-float(i), -float(j)) * px).rgb;
				vec3 c1 = texture(screen_tex, base_uv + vec2(float(i), -float(j)) * px).rgb;
				vec3 c2 = texture(screen_tex, base_uv + vec2(-float(i), float(j)) * px).rgb;
				vec3 c3 = texture(screen_tex, base_uv + vec2(float(i), float(j)) * px).rgb;
				m[0] += c0; s[0] += c0 * c0;
				m[1] += c1; s[1] += c1 * c1;
				m[2] += c2; s[2] += c2 * c2;
				m[3] += c3; s[3] += c3 * c3;
			}
		}
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int k = 0; k < 4; k++) {
			vec3 mean = m[k] / cnt;
			vec3 var = abs(s[k] / cnt - mean * mean);
			float sig = (var.r + var.g + var.b) * 40.0;
			float w = 1.0 / (1.0 + pow(sig, sharpness * 0.5));
			acc += mean * w;
			wsum += w;
		}
		vec3 col = mix(src, acc / max(wsum, 1e-4), paint_mix);
		if (paint_mix <= 0.0) { col = src; }

		// --- 2. Traits d'encre (profondeur + normales), épaisseur irrégulière ---
		float wob = 1.0;
		vec2 o = px * edge_width * wob;
		float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
		float d1 = lin_depth(uv + vec2(o.x, 0.0), INV_PROJECTION_MATRIX);
		float d2 = lin_depth(uv - vec2(o.x, 0.0), INV_PROJECTION_MATRIX);
		float d3 = lin_depth(uv + vec2(0.0, o.y), INV_PROJECTION_MATRIX);
		float d4 = lin_depth(uv - vec2(0.0, o.y), INV_PROJECTION_MATRIX);
		float dd = (abs(d1 - dc) + abs(d2 - dc) + abs(d3 - dc) + abs(d4 - dc)) / max(dc, 0.001);
		vec3 nc = normal_at(uv);
		float nd = distance(nc, normal_at(uv + vec2(o.x, 0.0))) + distance(nc, normal_at(uv + vec2(0.0, o.y)));
		float far_fade = 1.0 - smoothstep(60.0, 140.0, dc);
		float edge = clamp(max(smoothstep(0.2, 0.8, dd * depth_sensitivity * 0.05),
			0.5 * smoothstep(0.6, 1.2, nd * normal_sensitivity * 0.5)), 0.0, 1.0) * far_fade;
		// Trait coloré (version assombrie et saturée de la couleur locale), pas un noir uniforme.
		vec3 ink = mix(ink_color.rgb, col * col * 0.55, 0.6);
		col = mix(col, ink, edge * edge_strength);

		// --- 3. Étalonnage ---
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, col * shadow_tint.rgb * 2.2, (1.0 - smoothstep(0.0, 0.45, lum)) * tint_strength);
		col = mix(col, col * light_tint.rgb * 1.08, smoothstep(0.55, 1.0, lum) * tint_strength);
		col = mix(vec3(lum), col, saturation);
		col = (col - 0.5) * contrast + 0.5;
		float g = vnoise2(uv * vec2(6.0, 4.0)) * 0.7 + vnoise2(uv * vec2(30.0, 400.0)) * 0.3;
		col *= 1.0 + (g - 0.5) * grain * 2.0;
		vec2 vc = uv - 0.5;
		col *= 1.0 - vignette * smoothstep(0.25, 0.85, length(vc * vec2(1.0, 0.8)));
		ALBEDO = clamp(col, 0.0, 1.0);
	}
}
