// Matériau « peint à la main » façon Arcane.
// - Dégradés doux peints : la couleur monte du ton sombre (bas de l'objet) au ton clair (haut),
//   comme les textures peintes de la série, plutôt que des aplats durs.
// - Frontière ombre/lumière douce, légèrement cassée par de grands coups de pinceau.
// - Ombres teintées (froides, violettes) au lieu de noircir la couleur.
// - Coups de pinceau larges et lisses (pas de bruit fin, qui fait « sale » et pixelisé).
// - Liseré de lumière (rim) et reflet doux.
// Aucune texture externe : tout est calculé, chaque paramètre est réglable par matériau.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo : source_color = vec4(0.8, 0.7, 0.5, 1.0);
uniform vec4 albedo_dark : source_color = vec4(0.55, 0.42, 0.30, 1.0); // couleur des « creux » de la peinture
uniform vec4 shade_color : source_color = vec4(0.30, 0.22, 0.45, 1.0);  // teinte des ombres
uniform float shade_amount : hint_range(0.0, 1.0) = 0.45;
uniform float bands : hint_range(1.0, 6.0) = 3.0;
uniform float band_softness : hint_range(0.0, 0.5) = 0.06;  // héritage : bandes dures si soft_light = 0
uniform float soft_light : hint_range(0.0, 1.0) = 1.0;      // 1 = dégradé doux, 0 = aplats
uniform float gradient_height = 1.6;                        // hauteur du dégradé peint (monde)
uniform float gradient_strength : hint_range(0.0, 1.0) = 0.45;
uniform float brush_scale = 2.2;           // taille des coups de pinceau (monde)
uniform float brush_strength : hint_range(0.0, 1.0) = 0.35;
uniform float brush_stretch = 4.0;         // allongement des coups
uniform float wash_scale = 0.25;           // grandes variations de lavis
uniform vec4 rim_color : source_color = vec4(1.0, 0.82, 0.55, 1.0);
uniform float rim_strength : hint_range(0.0, 4.0) = 0.8;
uniform float spec_strength : hint_range(0.0, 2.0) = 0.25;
uniform float spec_size : hint_range(0.0, 1.0) = 0.12;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float highlight : hint_range(0.0, 1.0) = 0.0;   // surbrillance (emplacement jouable, survol)
uniform vec4 highlight_color : source_color = vec4(0.35, 0.95, 1.0, 1.0);
uniform float tint_mix : hint_range(0.0, 1.0) = 0.0;     // teinte de joueur (pions)
uniform vec4 tint : source_color = vec4(1.0);
// Carte de peinture cuite dans Blender (modèles de assets/models) :
// R = coups de pinceau, G = creux (occlusion), B = arêtes vives. Valeurs brutes, pas une couleur.
uniform sampler2D paint_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float paint_map_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cavity_strength : hint_range(0.0, 1.0) = 0.75;
uniform float edge_light : hint_range(0.0, 1.0) = 0.5;

varying vec3 w_pos;
varying vec3 w_nrm;
varying float v_brush;
varying float v_height;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
	               mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
	               mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 2; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.75;
}

// Coups de pinceau sur un plan : bruit étiré, légèrement tordu.
float strokes(vec2 uv, float seed) {
	float warp = fbm(vec3(uv * 0.7, seed)) * 1.6;
	vec2 q = vec2(uv.x + warp, uv.y * brush_stretch + warp * 0.5);
	return fbm(vec3(q * brush_scale, seed * 3.0));
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_height = w_pos.y - MODEL_MATRIX[3].y;
}

void fragment() {
	vec3 n = abs(normalize(w_nrm));
	vec3 w = pow(n, vec3(4.0));
	w /= (w.x + w.y + w.z);
	float b = strokes(w_pos.zy, 1.0) * w.x + strokes(w_pos.xz, 2.0) * w.y + strokes(w_pos.xy, 3.0) * w.z;
	vec3 pm = texture(paint_map, UV).rgb;
	b = mix(b, pm.r, paint_map_amount);
	float wash = fbm(w_pos * wash_scale);
	v_brush = b;
	vec3 base = mix(albedo.rgb, tint.rgb, tint_mix);
	vec3 dark = mix(albedo_dark.rgb, tint.rgb * 0.6, tint_mix);
	float k = clamp((b - 0.5) * 2.0 * brush_strength + 0.5 + (wash - 0.5) * 0.5, 0.0, 1.0);
	vec3 painted = mix(dark, base, smoothstep(0.1, 0.9, k));
	// Dégradé peint du bas (sombre, saturé) vers le haut (clair).
	float g = smoothstep(0.0, gradient_height, v_height + (b - 0.5) * 0.3);
	vec3 low = mix(dark, base, 0.35);
	vec3 high = base * 1.06 + vec3(0.02);
	vec3 col = mix(painted, mix(low, high, g), gradient_strength);
	// Creux teintés (violet froid plutôt que noir) et arêtes qui accrochent la lumière.
	float cav = mix(1.0, pm.g, paint_map_amount * cavity_strength);
	col = mix(col * mix(shade_color.rgb * 1.6, vec3(1.0), 0.35), col, cav);
	col = mix(col, col * 1.3 + vec3(0.05, 0.04, 0.02), pm.b * paint_map_amount * edge_light);
	ALBEDO = col;
	ROUGHNESS = 0.85;
	SPECULAR = 0.0;
	float pulse = 0.6 + 0.4 * sin(TIME * 4.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION = emission_color.rgb * emission_energy * (0.8 + 0.4 * b)
		+ highlight * highlight_color.rgb * (0.35 + 1.6 * fres) * pulse;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// La frontière ombre/lumière suit les coups de pinceau.
	float x = clamp(ndl * 0.5 + 0.5 + (v_brush - 0.5) * 0.2, 0.0, 1.0);
	x *= mix(1.0, ATTENUATION, 0.85);
	float steps = max(bands, 1.0);
	float stepped = 0.0;
	for (float i = 1.0; i <= 6.0; i += 1.0) {
		if (i > steps) {
			break;
		}
		float t = i / (steps + 1.0) + 0.12;
		stepped += smoothstep(t - band_softness, t + band_softness, x);
	}
	stepped /= steps;
	// Version douce : un terminateur large puis un léger modelé dans la lumière.
	float soft = smoothstep(0.32, 0.72, x) * (0.82 + 0.18 * smoothstep(0.55, 1.0, x));
	stepped = mix(stepped, soft, soft_light);
	float reach = clamp(ATTENUATION * 3.0, 0.0, 1.0) * clamp(ndl + 0.8, 0.0, 1.0);
	vec3 shade = shade_color.rgb * shade_amount * reach;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(1.0), stepped);

	// Reflet net (touche de gouache).
	vec3 h = normalize(VIEW + LIGHT);
	float s = smoothstep(1.0 - spec_size * 0.3, 1.0 - spec_size * 0.05, dot(NORMAL, h));
	SPECULAR_LIGHT += s * spec_strength * LIGHT_COLOR * ATTENUATION / PI;

	// Liseré : la lumière qui arrive de derrière l'objet dessine son contour.
	float rim = smoothstep(0.5, 0.85, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	float back = clamp(dot(LIGHT, -VIEW) * 0.7 + 0.45, 0.0, 1.0);
	SPECULAR_LIGHT += rim * back * rim_strength * rim_color.rgb * LIGHT_COLOR * ATTENUATION / PI;
}
