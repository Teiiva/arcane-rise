class_name ArcaneStyle
extends RefCounted
## Palette et fabrique de matériaux du plateau 3D.
## Tout le style visuel passe par ici : changer une couleur ou un réglage de
## pinceau ici change tout le plateau.

const TOON := preload("res://src/view3d/shaders/arcane_toon.gdshader")

# --- Piltover : or, ivoire, bleu hextech ---
const GOLD := Color("#d9a441")
const GOLD_DARK := Color("#8a5a22")
const IVORY := Color("#e6dccb")
const IVORY_DARK := Color("#9c8f86")
const PILT_BLUE := Color("#2f6fb3")
const HEX_BLUE := Color("#45d6ff")
# --- Zaun : rouille, vert chimique, violet Shimmer, rose néon ---
const RUST := Color("#4a3a33")
const RUST_DARK := Color("#2a1c1a")
const IRON := Color("#3a4542")
const CHEM_GREEN := Color("#4dff9a")
const TOXIC := Color("#9cff3d")
const SHIMMER := Color("#b44dff")
const NEON_PINK := Color("#ff4fb8")
# --- Noxus, Rose Noire ---
const NOX_RED := Color("#a3262a")
const NOX_STEEL := Color("#2b2b31")
const ROSE_BLACK := Color("#1c1222")
const ROSE_PURPLE := Color("#7b3fa8")
# --- Matières du diorama ---
const STONE := Color("#cfc3b0")       # pierre claire des terrasses
const MARBLE := Color("#e2d8c8")      # marbre blanc de Piltover
const BRONZE := Color("#b07a3e")
const BRONZE_DARK := Color("#4a2c16")
const COPPER := Color("#a8582e")
const WOOD := Color("#5c3a26")
const WOOD_DARK := Color("#2e170c")
const FRAME_BLACK := Color("#1c1a1f")
# --- Encre et ombres ---
const SHADE_COOL := Color("#3a2a5c")
const SHADE_WARM := Color("#5b3446")

## Couleur de chaque zone (bordures, lumières, textes).
const ZONE_COLORS := {
	"council": GOLD,
	"academy": HEX_BLUE,
	"noxus": NOX_RED,
	"black_rose": ROSE_PURPLE,
	"chem_barons": TOXIC,
	"zaun": CHEM_GREEN,
	"smuggling": SHIMMER,
}

const PLAYER_COLORS := [Color("#e8b33e"), Color("#3fa7ff"), Color("#ff4fb8"), Color("#5be37d")]


## Matériau peint. opts : dark, shade, shade_amount, bands, brush, brush_scale, rim, rim_strength,
## spec, emission, emission_energy.
static func toon(color: Color, opts: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", color)
	var dark: Color = opts.get("dark", color.darkened(0.35).lerp(SHADE_COOL, 0.15))
	m.set_shader_parameter("albedo_dark", dark)
	m.set_shader_parameter("shade_color", opts.get("shade", SHADE_COOL))
	m.set_shader_parameter("shade_amount", float(opts.get("shade_amount", 0.45)))
	m.set_shader_parameter("bands", float(opts.get("bands", 3.0)))
	m.set_shader_parameter("brush_strength", float(opts.get("brush", 0.35)))
	m.set_shader_parameter("brush_scale", float(opts.get("brush_scale", 2.2)))
	m.set_shader_parameter("rim_color", opts.get("rim", Color(1.0, 0.82, 0.55)))
	m.set_shader_parameter("rim_strength", float(opts.get("rim_strength", 0.8)))
	m.set_shader_parameter("spec_strength", float(opts.get("spec", 0.12)))
	var em: Color = opts.get("emission", Color.BLACK)
	m.set_shader_parameter("emission_color", em)
	m.set_shader_parameter("emission_energy", float(opts.get("emission_energy", 0.0)))
	return m


## Or poli : bords des coupelles, cadre, emblèmes.
static func gold_metal() -> ShaderMaterial:
	return toon(GOLD, {"dark": GOLD_DARK, "spec": 1.2, "rim": Color(1.0, 0.92, 0.7), "rim_strength": 1.6,
		"brush": 0.25, "shade": SHADE_WARM, "bands": 3.0})


## Bronze patiné : figurines et pièces métalliques.
static func bronze(tint_color: Color = BRONZE) -> ShaderMaterial:
	return toon(tint_color, {"dark": BRONZE_DARK, "spec": 1.0, "rim": Color(1.0, 0.85, 0.6), "rim_strength": 1.5,
		"brush": 0.4, "shade": SHADE_WARM, "bands": 3.0})


## Matériau lumineux (néons, cristaux, Shimmer) : non éclairé, fait briller le bloom.
static func glow(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Matériau d'un pion de joueur : la couleur du joueur, avec un liseré doré.
static func pawn(color: Color) -> ShaderMaterial:
	return toon(color, {"dark": color.darkened(0.45), "rim": Color(1.0, 0.9, 0.7), "rim_strength": 1.4,
		"spec": 0.6, "brush": 0.2, "bands": 2.0, "emission": color, "emission_energy": 0.12})


static func zone_color(zone: String) -> Color:
	return ZONE_COLORS.get(zone, IVORY)
