class_name BoardBuilder
extends RefCounted
## Construit le plateau 3D comme un diorama posé sur une table en bois :
## cadre noir et or, Piltover en terrasses de marbre à l'arrière (Conseil, Hexgate),
## Noxus et l'Académie en haut sur les côtés, la Rose Noire et les Barons au milieu,
## Zaun et la Contrebande en contrebas, une place centrale pour le Conflit,
## un gouffre lumineux enjambé par un pont doré, la rangée du Marché à l'avant.
##
## Tout est généré ici, sans modèle externe : chaque forme et chaque couleur se règle
## dans ce fichier. Pour remplacer une forme par un modèle plus tard, ajouter le modèle
## sous le nœud correspondant (Board/Spaces/<id>, Board/Decor...).

const TABLE_Y := -1.0
const PLAZA_Y := 1.4
const CARD_SIZE := Vector2(1.9, 2.6)

## Bloc de chaque zone : centre (hauteur = dessus de la terrasse), colonnes, écart entre coupelles.
const ZONES := {
	"council": {"center": Vector3(0.0, 2.7, -8.0), "cols": 5, "gap": 2.0, "city": "piltover"},
	"noxus": {"center": Vector3(-10.5, 2.0, -7.6), "cols": 2, "gap": 2.2, "city": "noxus"},
	"academy": {"center": Vector3(10.5, 2.0, -7.6), "cols": 2, "gap": 2.2, "city": "piltover"},
	"black_rose": {"center": Vector3(-11.0, 1.1, -2.4), "cols": 2, "gap": 2.2, "city": "rose"},
	"chem_barons": {"center": Vector3(11.0, 1.1, -2.4), "cols": 2, "gap": 2.2, "city": "zaun"},
	"zaun": {"center": Vector3(-9.4, 0.35, 3.6), "cols": 4, "gap": 1.85, "city": "zaun"},
	"smuggling": {"center": Vector3(9.6, 0.35, 3.6), "cols": 5, "gap": 1.75, "city": "zaun"},
}
## Pistes d'Influence : bannières verticales sur les côtés du cadre.
const TRACKS := {
	"noxus": {"start": Vector3(-17.35, 0.32, -10.4), "dir": Vector3(0, 0, 0.78)},
	"black_rose": {"start": Vector3(-17.35, 0.32, -2.8), "dir": Vector3(0, 0, 0.78)},
	"academy": {"start": Vector3(17.35, 0.32, -10.4), "dir": Vector3(0, 0, 0.78)},
	"chem_barons": {"start": Vector3(17.35, 0.32, -2.8), "dir": Vector3(0, 0, 0.78)},
}
const SEATS := [Vector3(-5.2, PLAZA_Y, -4.1), Vector3(5.2, PLAZA_Y, -4.1), Vector3(-5.2, PLAZA_Y, 0.4), Vector3(5.2, PLAZA_Y, 0.4)]
const VP_START := Vector3(-12.0, 0.32, 13.1)
const VP_STEP := Vector3(2.0, 0, 0)
const ROW_Z := 10.85
const MARKET_X := [-10.6, -8.2, -5.8, -3.4, -1.0]
const ATOUT_DECK_X := -13.6
const CONFLICT_X := 3.2
const CONFLICT_DECK_X := 5.8
const RUNE_DECK_X := 8.4
const RESERVE_X := [11.0, 13.2, 15.4]

var db: CardDB
var root: Node3D
var spaces: Dictionary = {}        # id -> SpaceTile
var seats: Array[Node3D] = []
var arena: Node3D
var conflict_label: Label3D
var post_material: ShaderMaterial
var environment: Environment
var market_holder: Node3D
var conflict_holder: Node3D
var _rng := RandomNumberGenerator.new()
var _gold: ShaderMaterial
var _marble: ShaderMaterial
var _stone: ShaderMaterial


func _init(card_db: CardDB) -> void:
	db = card_db
	_rng.seed = 7


func build(parent: Node3D, describe: Callable) -> void:
	root = Node3D.new()
	root.name = "Board"
	parent.add_child(root)
	_gold = ArcaneStyle.gold_metal()
	_marble = ArcaneStyle.toon(ArcaneStyle.MARBLE, {"dark": ArcaneStyle.IVORY_DARK, "shade": ArcaneStyle.SHADE_WARM,
		"brush": 0.14, "brush_scale": 0.8})
	_stone = ArcaneStyle.toon(ArcaneStyle.STONE, {"dark": Color("#8a7c70"), "shade": ArcaneStyle.SHADE_WARM, "brush": 0.35})
	_build_environment()
	_build_lights()
	_build_room()
	_build_frame()
	_build_base()
	_build_terraces()
	_build_piltover()
	_build_noxus_academy()
	_build_rose()
	_build_zaun()
	_build_plaza()
	_build_bridge()
	_build_spaces(describe)
	_build_tracks()
	_build_vp_track()
	_build_card_row()


# =================================================================== ambiance

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#20150f")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8a86b8")
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.98
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_strength = 1.1
	environment.glow_bloom = 0.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_hdr_threshold = 1.05
	environment.set_glow_level(0, 0.0)
	environment.set_glow_level(2, 1.0)
	environment.set_glow_level(3, 0.8)
	environment.set_glow_level(4, 0.7)
	environment.set_glow_level(5, 0.5)
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 0.9
	environment.ssao_detail = 0.2
	# Perspective atmosphérique : le fond s'éclaircit dans une brume dorée (légèreté).
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color("#f2d6b0")
	environment.fog_light_energy = 0.9
	environment.fog_depth_begin = 42.0
	environment.fog_depth_end = 120.0
	environment.fog_density = 0.35
	environment.fog_sun_scatter = 0.25
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_albedo = Color("#ffd9b0")
	environment.volumetric_fog_length = 80.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.94
	environment.adjustment_contrast = 1.1
	we.environment = environment
	root.add_child(we)
	# Brume verte et violette qui monte du gouffre.
	var fog := FogVolume.new()
	fog.size = Vector3(8, 2.4, 7.4)
	fog.position = Vector3(0, -0.2, 5.2)
	var fm := FogMaterial.new()
	fm.density = 0.25
	fm.albedo = Color("#a07dff")
	fm.emission = Color("#1c4a2a")
	fm.edge_fade = 0.7
	fog.material = fm
	root.add_child(fog)


func _build_lights() -> void:
	# Soleil de fin de journée, qui entre par les fenêtres à l'arrière gauche.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffe2b8")
	sun.light_energy = 1.7
	sun.rotation_degrees = Vector3(-28, -150, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.light_volumetric_fog_energy = 0.6
	root.add_child(sun)
	# Lumière froide de la pièce, depuis l'avant droit (adoucit les ombres, dessine les liserés).
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("#8fb0e8")
	fill.light_energy = 0.4
	fill.rotation_degrees = Vector3(-45, 30, 0)
	fill.light_volumetric_fog_energy = 0.0
	root.add_child(fill)
	_omni(Vector3(0, 5.6, -10.6), ArcaneStyle.HEX_BLUE, 3.0, 9.0)       # Hexgate
	_omni(Vector3(0, -0.4, 4.8), ArcaneStyle.CHEM_GREEN, 3.0, 7.0)      # gouffre
	_omni(Vector3(2.0, -0.4, 7.0), ArcaneStyle.SHIMMER, 2.5, 6.0)
	_omni(Vector3(-9.5, 1.6, 6.8), ArcaneStyle.CHEM_GREEN, 1.6, 6.0)    # Zaun
	_omni(Vector3(10.0, 1.6, 7.0), Color("#ffb060"), 1.6, 6.0)          # marché de la Contrebande
	_omni(Vector3(12.8, 2.4, -1.0), ArcaneStyle.TOXIC, 1.6, 5.0)        # cuves des Barons
	_omni(Vector3(-12.8, 2.6, -1.4), ArcaneStyle.ROSE_PURPLE, 1.8, 5.0) # Rose Noire
	_omni(Vector3(-10.5, 3.8, -9.6), Color("#ff7a3a"), 1.6, 5.0)        # braseros de Noxus


func _omni(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_color = color
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = 1.5
	o.light_volumetric_fog_energy = 0.0
	root.add_child(o)
	return o


# =================================================================== table et cadre

func _build_room() -> void:
	var room := Node3D.new()
	room.name = "Piece"
	root.add_child(room)
	var wood := ArcaneStyle.toon(ArcaneStyle.WOOD, {"dark": ArcaneStyle.WOOD_DARK, "brush": 0.55, "brush_scale": 1.2,
		"shade": Color("#3a2030"), "spec": 0.0})
	wood.set_shader_parameter("brush_stretch", 14.0)
	_box(room, Vector3(80, 1.2, 56), Vector3(0, TABLE_Y - 0.6, 2), wood)
	# Mur du fond et ses grandes fenêtres éclairées par le couchant.
	var wall := ArcaneStyle.toon(Color("#3a2a24"), {"dark": Color("#1a120e"), "brush": 0.5})
	var back_wall := _box(room, Vector3(90, 30, 1), Vector3(0, 12, -34), wall)
	back_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pane := ArcaneStyle.glow(Color("#e8a868"), 0.9)
	var mull := ArcaneStyle.toon(Color("#20160f"))
	for wx in [-24.0, -8.0, 8.0, 24.0]:
		_box(room, Vector3(11, 16, 0.2), Vector3(wx, 10, -33.4), pane)
		for k in 3:
			_box(room, Vector3(0.35, 16, 0.3), Vector3(wx - 3.6 + k * 3.6, 10, -33.2), mull)
		for k in 3:
			_box(room, Vector3(11, 0.35, 0.3), Vector3(wx, 4.5 + k * 5.0, -33.2), mull)
	# Une sphère armillaire en laiton et une chope, posées sur la table.
	var brass := ArcaneStyle.bronze(Color("#c99a4a"))
	var arm := Node3D.new()
	arm.position = Vector3(23, TABLE_Y, -12)
	room.add_child(arm)
	_cyl(arm, 0.8, 1.1, 0.4, Vector3(0, 0.2, 0), brass, 16)
	_cyl(arm, 0.12, 0.12, 2.2, Vector3(0, 1.4, 0), brass, 8)
	for i in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.5
		tm.outer_radius = 1.62
		tm.rings = 40
		tm.ring_segments = 6
		ring.mesh = tm
		ring.position.y = 3.2
		ring.rotation = Vector3(PI / 2.0 + i * 0.5, i * 1.1, 0.3 * i)
		ring.material_override = brass
		arm.add_child(ring)
	_sphere(arm, 0.6, Vector3(0, 3.2, 0), ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 2.5))
	var mug := Node3D.new()
	mug.position = Vector3(24, TABLE_Y, 4)
	room.add_child(mug)
	_cyl(mug, 0.9, 0.9, 2.0, Vector3(0, 1.0, 0), ArcaneStyle.bronze(Color("#8a6a4a")), 16)


func _build_frame() -> void:
	var f := Node3D.new()
	f.name = "Cadre"
	root.add_child(f)
	var black := ArcaneStyle.toon(ArcaneStyle.FRAME_BLACK, {"dark": Color("#0c0b0e"), "brush": 0.3, "spec": 0.0,
		"rim": Color("#ffd9a0"), "rim_strength": 1.0})
	var h := 1.3
	var y := TABLE_Y + h * 0.5
	_box(f, Vector3(36.4, h, 1.5), Vector3(0, y, -12.25), black)       # arrière
	_box(f, Vector3(36.4, h, 5.0), Vector3(0, y, 11.5), black)         # avant (rangée du Marché)
	_box(f, Vector3(1.7, h, 22.5), Vector3(-17.35, y, -0.25), black)   # gauche
	_box(f, Vector3(1.7, h, 22.5), Vector3(17.35, y, -0.25), black)    # droite
	# Filets dorés.
	var top := TABLE_Y + h
	for z in [-13.0, -11.5, 14.0, 9.0]:
		_box(f, Vector3(36.4, 0.06, 0.1), Vector3(0, top + 0.03, z), _gold)
	for x in [-18.2, -16.5, 16.5, 18.2]:
		_box(f, Vector3(0.1, 0.06, 27.0), Vector3(x, top + 0.03, 0.5), _gold)
	_box(f, Vector3(33.0, 0.06, 0.08), Vector3(0, top + 0.03, 12.25), _gold)
	# Médaillons d'angle.
	for c in [Vector3(-17.35, top, -12.25), Vector3(17.35, top, -12.25), Vector3(-17.35, top, 13.2), Vector3(17.35, top, 13.2)]:
		_cyl(f, 0.6, 0.6, 0.1, c + Vector3(0, 0.05, 0), _gold, 20)
		_cyl(f, 0.4, 0.4, 0.12, c + Vector3(0, 0.06, 0), black, 20)
	# Alvéoles décoratives le long de l'arrière.
	for i in 30:
		var x := -15.4 + i * 1.06
		_ring(f, Vector3(x, top + 0.02, -12.25), 0.28, 0.33)
	# Bord avant du cadre, côté joueur (épaisseur visible).
	_box(f, Vector3(36.6, 0.12, 0.12), Vector3(0, TABLE_Y + 0.1, 14.05), _gold)


func _ring(parent: Node3D, pos: Vector3, r_in: float, r_out: float) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 20
	tm.ring_segments = 4
	ring.mesh = tm
	ring.position = pos
	ring.material_override = _gold
	parent.add_child(ring)
	_cyl(parent, r_in, r_in, 0.02, pos - Vector3(0, 0.01, 0), ArcaneStyle.toon(Color("#2a2630")), 16)


# =================================================================== sol, terrasses, gouffre

func _build_base() -> void:
	var b := Node3D.new()
	b.name = "Socle"
	root.add_child(b)
	var ground := ArcaneStyle.toon(Color("#8d7f74"), {"dark": Color("#4d4038"), "brush": 0.5, "shade": ArcaneStyle.SHADE_COOL})
	var t := TABLE_Y
	var hgt := 0.0 - t
	# Le sol bas, percé par le gouffre (x -4..4, z 1.6..8.8).
	_box(b, Vector3(12.5, hgt, 20.5), Vector3(-10.25, t + hgt * 0.5, -1.25), ground)
	_box(b, Vector3(12.5, hgt, 20.5), Vector3(10.25, t + hgt * 0.5, -1.25), ground)
	_box(b, Vector3(8.0, hgt, 13.1), Vector3(0, t + hgt * 0.5, -4.95), ground)
	_box(b, Vector3(8.0, hgt, 0.2), Vector3(0, t + hgt * 0.5, 8.9), ground)
	# Fond du gouffre : roche sombre, flaques de chimie et de Shimmer.
	_box(b, Vector3(8.0, 0.1, 7.2), Vector3(0, t + 0.08, 5.2), ArcaneStyle.toon(Color("#1f2a2a"), {"dark": Color("#0b1012")}))
	for i in 5:
		var p := Vector3(_rng.randf_range(-3.4, 3.4), t + 0.14, _rng.randf_range(2.0, 8.4))
		var col := ArcaneStyle.CHEM_GREEN if i % 2 == 0 else ArcaneStyle.SHIMMER
		var puddle := _cyl(b, _rng.randf_range(0.3, 0.7), _rng.randf_range(0.3, 0.7), 0.03, p, ArcaneStyle.glow(col.darkened(0.4), 1.0), 12)
		puddle.scale = Vector3(1, 1, _rng.randf_range(0.6, 1.3))
	# Passerelles de bois dans le gouffre.
	var plank := ArcaneStyle.toon(Color("#5a3a26"), {"dark": Color("#24150c"), "brush": 0.6})
	for z in [3.0, 6.8]:
		_box(b, Vector3(8.0, 0.08, 0.6), Vector3(0, t + 0.5, z), plank)


func _terrace(z_name: String, top_y: float, rect: Rect2, city: String) -> void:
	var mat: Material
	match city:
		"piltover":
			mat = _marble
		"noxus":
			mat = ArcaneStyle.toon(Color("#8a3a34"), {"dark": Color("#3a1414"), "brush": 0.45, "shade": ArcaneStyle.SHADE_WARM})
		"rose":
			mat = ArcaneStyle.toon(Color("#5a4560"), {"dark": Color("#24182a"), "brush": 0.45, "rim": ArcaneStyle.ROSE_PURPLE})
		_:
			mat = ArcaneStyle.toon(Color("#5f5248"), {"dark": Color("#2a221c"), "brush": 0.55, "rim": Color("#9cffc8")})
	var size := Vector3(rect.size.x, top_y, rect.size.y)
	var t := _box(root, size, Vector3(rect.position.x + rect.size.x * 0.5, top_y * 0.5, rect.position.y + rect.size.y * 0.5), mat)
	t.name = "Terrasse_" + z_name
	# Corniche dorée (Piltover) ou cuivrée (Zaun) sur le bord avant.
	var trim := _gold if city == "piltover" else ArcaneStyle.bronze(ArcaneStyle.COPPER)
	_box(root, Vector3(rect.size.x + 0.1, 0.1, 0.14), Vector3(rect.position.x + rect.size.x * 0.5, top_y + 0.03, rect.end.y), trim)


func _build_terraces() -> void:
	for z in ZONES:
		var info: Dictionary = ZONES[z]
		var c: Vector3 = info.center
		var cols: int = info.cols
		var w: float = (cols - 1) * float(info.gap) + 2.8
		_terrace(z, c.y, Rect2(c.x - w * 0.5, c.z - 1.6, w, 3.6), str(info.city))
		# Grand écusson de zone dressé derrière les coupelles, avec son emblème et son nom.
		_zone_banner(z, c + Vector3(0, 0, -1.35), w)


func _zone_banner(zone: String, base: Vector3, width: float) -> void:
	var col := ArcaneStyle.zone_color(zone)
	var bw := minf(width - 0.6, 3.2)
	var holder := Node3D.new()
	holder.position = base
	root.add_child(holder)
	var panel := _box(holder, Vector3(bw, 1.6, 0.18), Vector3(0, 0.8, 0),
		ArcaneStyle.toon(col.darkened(0.3), {"dark": col.darkened(0.65), "brush": 0.4, "rim_strength": 1.2}))
	panel.name = "Ecusson"
	var arch := _cyl(holder, bw * 0.5, bw * 0.5, 0.18, Vector3(0, 1.6, 0), panel.material_override, 24)
	arch.rotation.x = PI / 2.0
	arch.scale = Vector3(1, 1, 0.45)
	_box(holder, Vector3(bw + 0.12, 0.1, 0.24), Vector3(0, 0.05, 0), _gold)
	var trim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = bw * 0.5 - 0.06
	tm.outer_radius = bw * 0.5 + 0.02
	tm.rings = 32
	tm.ring_segments = 4
	trim.mesh = tm
	trim.rotation.x = PI / 2.0
	trim.scale = Vector3(1, 1, 0.45)
	trim.position = Vector3(0, 1.6, 0.05)
	trim.material_override = _gold
	holder.add_child(trim)
	var emb := Emblems.build(zone, _gold)
	emb.position = Vector3(0, 1.65, 0.12)
	emb.scale = Vector3.ONE * 0.7
	holder.add_child(emb)
	var label := Label3D.new()
	label.text = db.zone_name(zone).to_upper()
	label.font_size = 56
	label.pixel_size = 0.0075
	label.outline_size = 14
	label.outline_modulate = Color(0.05, 0.03, 0.04)
	label.modulate = Color("#ffe2a8")
	label.position = Vector3(0, 1.05, 0.12)
	label.width = bw / 0.0075
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder.add_child(label)


# =================================================================== décors

func _build_piltover() -> void:
	var d := Node3D.new()
	d.name = "Piltover"
	root.add_child(d)
	# Toile de fond peinte (ciel), dressée au fond du plateau.
	var sky := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(32.6, 9.0)
	sky.mesh = qm
	sky.position = Vector3(0, 4.5, -11.45)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://src/view3d/shaders/painted_backdrop.gdshader")
	sky.material_override = sm
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.add_child(sky)
	# Socle du palais du Conseil et escalier vers la place.
	_box(d, Vector3(10.4, 2.7, 1.8), Vector3(0, 1.35, -10.5), _marble)
	for i in 5:
		_box(d, Vector3(3.2, 0.26, 0.16), Vector3(0, PLAZA_Y + 0.13 + i * 0.26, -5.6 - i * 0.16), _marble)
	# Palais et Hexgate.
	var blue := ArcaneStyle.toon(ArcaneStyle.PILT_BLUE, {"dark": ArcaneStyle.PILT_BLUE.darkened(0.5), "spec": 0.7})
	_box(d, Vector3(7.0, 2.6, 1.4), Vector3(0, 2.7 + 1.3, -10.6), _marble)
	for x in [-3.0, 3.0]:
		_spire(d, Vector3(x, 2.7, -10.6), 0.55, 5.2, blue)
	for x in [-1.6, 1.6]:
		_spire(d, Vector3(x, 2.7, -10.9), 0.4, 6.0, _marble)
	if ModelLibrary.has("hexgate"):
		var hg := ModelLibrary.instance("hexgate")
		hg.position = Vector3(0, 5.5, -10.0)
		hg.scale = Vector3.ONE * 0.95
		d.add_child(hg)
	else:
		var gate := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.75
		tm.outer_radius = 2.15
		tm.rings = 48
		tm.ring_segments = 10
		gate.mesh = tm
		gate.rotation.x = PI / 2.0
		gate.position = Vector3(0, 5.5, -10.0)
		gate.material_override = _gold
		d.add_child(gate)
		var core := _cyl(d, 1.75, 1.75, 0.08, gate.position, ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 2.2), 40)
		core.rotation.x = PI / 2.0
		for i in 8:
			var spoke := _box(d, Vector3(0.08, 3.4, 0.1), gate.position + Vector3(0, 0, 0.06), _gold)
			spoke.rotation.z = PI * i / 8.0
		_cyl(d, 0.32, 0.32, 0.12, gate.position + Vector3(0, 0, 0.08), _gold, 16).rotation.x = PI / 2.0
	# Bannières bleues du Conseil.
	for x in [-4.6, -3.8, 3.8, 4.6]:
		_box(d, Vector3(0.5, 1.4, 0.04), Vector3(x, 4.4, -9.85), blue)
		_box(d, Vector3(0.56, 0.06, 0.08), Vector3(x, 5.12, -9.85), _gold)
	# Ville haute derrière : tours de marbre à toits bleus et dômes dorés.
	for i in 14:
		var x := -15.0 + i * 2.3 + _rng.randf_range(-0.4, 0.4)
		if absf(x) < 5.6:
			continue
		_spire(d, Vector3(x, 2.0, _rng.randf_range(-11.2, -10.2)), _rng.randf_range(0.4, 0.7), _rng.randf_range(2.5, 5.0),
			blue if i % 2 == 0 else _gold)


## Tour de Piltover. Modèle sculpté (Blender) si présent : dôme doré à côtes ou flèche
## bleue selon le toit demandé, mis à l'échelle de la silhouette voulue (rayon r, fût h).
## Sinon : fût de marbre, corniche dorée, toit conique ou dôme.
func _spire(parent: Node3D, base: Vector3, r: float, h: float, roof: Material) -> void:
	if ModelLibrary.has("piltover_tower_dome"):
		var model := "piltover_tower_spire" if roof != _gold and roof != _marble else "piltover_tower_dome"
		var t := ModelLibrary.instance(model)
		t.scale = Vector3.ONE * ((h + r * 2.2) / 7.6)
		t.rotation.y = PI / 4.0 * float(_rng.randi_range(0, 1))
		t.position = base
		parent.add_child(t)
		return
	_cyl(parent, r * 0.85, r, h, base + Vector3(0, h * 0.5, 0), _marble, 10)
	_cyl(parent, r * 1.08, r * 1.08, 0.12, base + Vector3(0, h, 0), _gold, 10)
	var win := ArcaneStyle.glow(Color("#ffd58a"), 1.4)
	for k in int(h / 1.2):
		_box(parent, Vector3(0.12, 0.34, 0.04), base + Vector3(0, 0.7 + k * 1.2, r * 0.92), win)
	if _rng.randf() < 0.5:
		_cyl(parent, 0.0, r * 1.1, r * 2.6, base + Vector3(0, h + r * 1.3, 0), roof, 10)
	else:
		var dome := _sphere(parent, r * 0.95, base + Vector3(0, h + 0.05, 0), roof)
		dome.scale = Vector3(1, 1.25, 1)
		_cyl(parent, 0.0, 0.05, 0.8, base + Vector3(0, h + r * 1.2 + 0.4, 0), _gold, 6)


func _build_noxus_academy() -> void:
	var d := Node3D.new()
	d.name = "NoxusAcademie"
	root.add_child(d)
	# Noxus : forteresse de pierre rouge, bannières, braseros.
	var red := ArcaneStyle.toon(Color("#9a3a32"), {"dark": Color("#3a1210"), "brush": 0.5, "shade": ArcaneStyle.SHADE_WARM})
	var dark := ArcaneStyle.toon(ArcaneStyle.NOX_STEEL, {"dark": Color("#0e0e12"), "brush": 0.4})
	for p in [Vector3(-14.2, 2.0, -10.2), Vector3(-12.0, 2.0, -10.6), Vector3(-7.6, 2.0, -10.2)]:
		var hh := _rng.randf_range(1.8, 3.2)
		_box(d, Vector3(1.4, hh, 1.2), p + Vector3(0, hh * 0.5, 0), red)
		for k in 3:
			_box(d, Vector3(0.3, 0.3, 1.2), p + Vector3(-0.45 + k * 0.45, hh + 0.15, 0), red)
		_box(d, Vector3(0.6, 1.2, 0.05), p + Vector3(0, hh - 0.7, 0.63), ArcaneStyle.toon(ArcaneStyle.NOX_RED, {"brush": 0.4}))
	for x in [-13.2, -7.8]:
		_cyl(d, 0.2, 0.14, 0.5, Vector3(x, 2.25, -6.6), dark, 8)
		_sphere(d, 0.16, Vector3(x, 2.6, -6.6), ArcaneStyle.glow(Color("#ff8a3a"), 3.5))
	# Académie : coupoles bleues vitrées et grand engrenage doré.
	var glass := ArcaneStyle.toon(Color("#5aa0e0"), {"dark": Color("#1e3f70"), "spec": 1.2, "emission": ArcaneStyle.HEX_BLUE,
		"emission_energy": 0.25})
	for p in [Vector3(7.6, 2.0, -10.3), Vector3(12.6, 2.0, -10.4)]:
		_box(d, Vector3(1.8, 1.6, 1.4), p + Vector3(0, 0.8, 0), _marble)
		_sphere(d, 0.8, p + Vector3(0, 1.6, 0), glass)
		_cyl(d, 0.85, 0.85, 0.1, p + Vector3(0, 1.62, 0), _gold, 16)
	var gear := Emblems.build("academy", _gold)
	gear.scale = Vector3.ONE * 2.2
	gear.position = Vector3(10.1, 4.0, -10.6)
	d.add_child(gear)


func _build_rose() -> void:
	var d := Node3D.new()
	d.name = "RoseNoire"
	root.add_child(d)
	var stone := ArcaneStyle.toon(Color("#3e3046"), {"dark": Color("#16101a"), "rim": ArcaneStyle.ROSE_PURPLE, "rim_strength": 1.5})
	# Arche gothique et vitrail violet.
	_box(d, Vector3(2.2, 2.4, 0.6), Vector3(-14.6, 1.1 + 1.2, -4.0), stone)
	_box(d, Vector3(0.9, 1.4, 0.1), Vector3(-14.6, 2.4, -3.66), ArcaneStyle.glow(ArcaneStyle.ROSE_PURPLE, 2.0))
	# Massifs de roses (magenta) sur les bords de la terrasse.
	var petal := ArcaneStyle.toon(Color("#c03a9a"), {"dark": Color("#4a0c3a"), "brush": 0.3, "emission": Color("#c03a9a"),
		"emission_energy": 0.2})
	var leaf := ArcaneStyle.toon(Color("#2d5a3a"), {"dark": Color("#10241a")})
	for i in 22:
		var p := Vector3(_rng.randf_range(-14.6, -7.6), 1.1, -0.85 + _rng.randf_range(-0.1, 0.15))
		if i % 2 == 1:
			p = Vector3(-14.55 if i % 4 == 1 else -7.45, 1.1, _rng.randf_range(-3.8, -0.8))
		_sphere(d, 0.16, p + Vector3(0, 0.12, 0), leaf)
		_sphere(d, 0.1, p + Vector3(0.05, 0.26, 0.03), petal)


func _build_zaun() -> void:
	var d := Node3D.new()
	d.name = "Zaun"
	root.add_child(d)
	var copper := ArcaneStyle.bronze(ArcaneStyle.COPPER)
	var shack := ArcaneStyle.toon(Color("#6a5a4c"), {"dark": Color("#2a2018"), "brush": 0.6})
	var teal := ArcaneStyle.toon(Color("#3c8a80"), {"dark": Color("#163a36"), "brush": 0.5})
	var win := ArcaneStyle.glow(ArcaneStyle.CHEM_GREEN.darkened(0.1), 1.8)
	var awning := [ArcaneStyle.toon(Color("#c2582e"), {"brush": 0.5}), ArcaneStyle.toon(Color("#d08a3a"), {"brush": 0.5}),
		ArcaneStyle.toon(Color("#9a3a3a"), {"brush": 0.5})]
	# Bas-quartiers devant Zaun et la Contrebande : cabanes, toits de tôle, fenêtres vertes.
	for i in 16:
		var left := i < 8
		var x := (-14.8 + (i % 8) * 1.4) if left else (5.0 + (i % 8) * 1.4)
		var z := _rng.randf_range(6.8, 8.4)
		var hh := _rng.randf_range(0.5, 1.0)
		z = _rng.randf_range(7.4, 8.4)
		if ModelLibrary.has("zaun_shack"):
			var roof_mat: ShaderMaterial = (teal if left else awning[i % 3]).duplicate()
			var sh := ModelLibrary.instance("zaun_shack", {"roof_tin": roof_mat})
			sh.position = Vector3(x, 0, z)
			sh.scale = Vector3(1.0, hh / 0.9 + 0.2, 1.0)
			sh.rotation.y = _rng.randf_range(-0.15, 0.15)
			d.add_child(sh)
			continue
		_box(d, Vector3(0.9, hh, 0.7), Vector3(x, hh * 0.5, z), shack)
		var roof := _cyl(d, 0.0, 0.62, 0.45, Vector3(x, hh + 0.22, z), teal if left else awning[i % 3], 4)
		roof.rotation.y = PI / 4.0
		_box(d, Vector3(0.2, 0.24, 0.04), Vector3(x - 0.18, hh * 0.55, z + 0.36), win)
	# Étals du marché (auvents) sur la terrasse de la Contrebande.
	for k in 3:
		var x := 6.5 + k * 3.0
		for s in [-0.55, 0.55]:
			_cyl(d, 0.04, 0.04, 1.2, Vector3(x + s, 0.35 + 0.6, 5.9), copper, 6)
		var a := _box(d, Vector3(1.5, 0.06, 0.8), Vector3(x, 1.55, 5.75), awning[k])
		a.rotation.x = -0.35
		for c in 2:
			_box(d, Vector3(0.36, 0.36, 0.36), Vector3(x - 0.3 + c * 0.6, 0.53, 6.2), ArcaneStyle.toon(Color("#8a5a30"), {"brush": 0.7}))
	# Gros tuyaux de cuivre et leurs coudes.
	for p in [Vector3(-15.6, 0.5, 4.5), Vector3(-15.6, 0.9, 5.2)]:
		var pipe := _cyl(d, 0.28, 0.28, 6.0, p, copper, 12)
		pipe.rotation.x = PI / 2.0
	var long_pipe := _cyl(d, 0.22, 0.22, 9.0, Vector3(-9.5, 0.3, 8.75), copper, 12)
	long_pipe.rotation.z = PI / 2.0
	var long_pipe2 := _cyl(d, 0.22, 0.22, 9.0, Vector3(9.5, 0.3, 8.75), copper, 12)
	long_pipe2.rotation.z = PI / 2.0
	# Cuves de chimie vertes (Barons) et violettes (Shimmer).
	var vats := [[Vector3(14.2, 1.1, -3.9), ArcaneStyle.TOXIC], [Vector3(14.6, 1.1, -1.6), ArcaneStyle.CHEM_GREEN],
		[Vector3(7.6, 1.1, -4.0), ArcaneStyle.TOXIC], [Vector3(-3.3, 0.0, 2.6), ArcaneStyle.SHIMMER],
		[Vector3(3.3, 0.0, 7.6), ArcaneStyle.CHEM_GREEN], [Vector3(-15.0, 0.0, 6.6), ArcaneStyle.CHEM_GREEN]]
	for v in vats:
		_vat(d, v[0], v[1])


func _vat(parent: Node3D, base: Vector3, col: Color) -> void:
	if ModelLibrary.has("chem_vat"):
		var v := ModelLibrary.instance("chem_vat", {"chem_glass": ArcaneStyle.glow(col.darkened(0.2), 1.4)})
		v.position = base
		v.rotation.y = _rng.randf_range(-PI, PI)
		parent.add_child(v)
		return
	var copper := ArcaneStyle.bronze(ArcaneStyle.COPPER)
	_cyl(parent, 0.55, 0.6, 0.2, base + Vector3(0, 0.1, 0), copper, 14)
	_cyl(parent, 0.45, 0.45, 1.3, base + Vector3(0, 0.85, 0), ArcaneStyle.glow(col.darkened(0.2), 1.4), 14)
	for y in [0.4, 1.3]:
		_cyl(parent, 0.5, 0.5, 0.08, base + Vector3(0, y, 0), copper, 14)
	var dome := _sphere(parent, 0.5, base + Vector3(0, 1.55, 0), copper)
	dome.scale = Vector3(1, 0.6, 1)


# =================================================================== place du Conflit et pont

func _build_plaza() -> void:
	_terrace("place", PLAZA_Y, Rect2(-6.6, -5.6, 13.2, 7.2), "piltover")
	arena = Node3D.new()
	arena.name = "Conflit"
	arena.position = Vector3(0, PLAZA_Y, -1.8)
	root.add_child(arena)
	# Rosace incrustée : cercle doré et étoile rouge.
	_cyl(arena, 3.0, 3.0, 0.04, Vector3(0, 0.02, 0), ArcaneStyle.toon(Color("#d8cbb4"), {"brush": 0.3}), 48)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.9
	tm.outer_radius = 3.05
	tm.rings = 64
	tm.ring_segments = 4
	ring.mesh = tm
	ring.position.y = 0.04
	ring.material_override = _gold
	arena.add_child(ring)
	var red := ArcaneStyle.toon(Color("#b8443a"), {"dark": Color("#5a1a16"), "brush": 0.3})
	for i in 4:
		var ray := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.7, 2.4, 0.04)
		ray.mesh = pm
		ray.rotation = Vector3(-PI / 2.0, 0, 0)
		ray.rotate_y(PI * 0.5 * i)
		ray.position = Vector3(sin(PI * 0.5 * i) * 1.2, 0.05, cos(PI * 0.5 * i) * 1.2)
		ray.material_override = red
		arena.add_child(ray)
	# Étendards sur la place.
	for p in [Vector3(-2.8, 0, -3.0), Vector3(2.8, 0, -3.0)]:
		_cyl(arena, 0.05, 0.06, 3.2, p + Vector3(0, 1.6, 0), _gold, 6)
		_box(arena, Vector3(0.6, 1.2, 0.04), p + Vector3(0.32, 2.5, 0), ArcaneStyle.toon(Color("#8a2a2a"), {"brush": 0.4}))
	conflict_label = Label3D.new()
	conflict_label.text = ""
	conflict_label.font_size = 64
	conflict_label.pixel_size = 0.0055
	conflict_label.outline_size = 18
	conflict_label.outline_modulate = Color(0.06, 0.02, 0.04)
	conflict_label.modulate = Color("#ffd9a0")
	conflict_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	conflict_label.position = Vector3(0, 2.2, 0.6)
	conflict_label.width = 900
	conflict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arena.add_child(conflict_label)


func _build_bridge() -> void:
	var br := Node3D.new()
	br.name = "Pont"
	br.position = Vector3(0, 0.0, 4.6)
	root.add_child(br)
	var stone := _stone
	# Tablier légèrement bombé, en 7 segments.
	var n := 7
	for i in n:
		var t := (i + 0.5) / n
		var x := lerpf(-4.6, 4.6, t)
		var y := 0.55 + sin(t * PI) * 0.7
		var seg := _box(br, Vector3(9.2 / n + 0.05, 0.22, 1.4), Vector3(x, y, 0), stone)
		seg.rotation.z = cos(t * PI) * 0.24
		for s in [-0.68, 0.68]:
			var rail := _box(br, Vector3(9.2 / n + 0.05, 0.3, 0.08), Vector3(x, y + 0.25, s), _gold)
			rail.rotation.z = seg.rotation.z
	# Deux arches dorées sous le tablier, et les piles.
	for s in [-0.6, 0.6]:
		var arch := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 4.1
		tm.outer_radius = 4.35
		tm.rings = 48
		tm.ring_segments = 6
		arch.mesh = tm
		arch.rotation.x = PI / 2.0
		arch.position = Vector3(0, -2.9, s)
		arch.material_override = _gold
		br.add_child(arch)
	for x in [-2.2, 2.2]:
		_box(br, Vector3(0.5, 1.6, 1.2), Vector3(x, -0.2, 0), stone)
	# Cache du bas des arches (sous le plateau, dans le gouffre).
	_box(br, Vector3(8.6, 0.4, 1.6), Vector3(0, -0.95, 0), ArcaneStyle.toon(Color("#1f2a2a")))


# =================================================================== emplacements

func _build_spaces(describe: Callable) -> void:
	var holder := Node3D.new()
	holder.name = "Spaces"
	root.add_child(holder)
	var by_zone := {}
	for sid in db.space_order:
		var z: String = db.spaces[sid].zone
		if not by_zone.has(z):
			by_zone[z] = []
		by_zone[z].append(sid)
	for z in by_zone:
		var info: Dictionary = ZONES.get(z, {"center": Vector3.ZERO, "cols": 2, "gap": 2.0})
		var ids: Array = by_zone[z]
		var cols: int = info.cols
		var gap: float = info.gap
		for i in ids.size():
			var sid: String = ids[i]
			var col := i % cols
			var row := floori(i / float(cols))
			var in_row := mini(cols, ids.size() - row * cols)
			var tile := SpaceTile.new()
			holder.add_child(tile)
			var s: Dictionary = db.spaces[sid]
			tile.setup(sid, s, describe.call(s.get("cost", [])))
			tile.position = info.center + Vector3((col - (in_row - 1) * 0.5) * gap, 0.0, row * 2.0)
			spaces[sid] = tile


# =================================================================== pistes

func _build_tracks() -> void:
	for f in TRACKS:
		var t: Dictionary = TRACKS[f]
		var col := ArcaneStyle.zone_color(f)
		var start: Vector3 = t.start
		var dir: Vector3 = t.dir
		var mid := start + dir * 3.6
		# Bannière de la Faction, bordée d'or.
		_box(root, Vector3(1.24, 0.04, dir.length() * 8.6 + 0.4), mid + Vector3(0, -0.02, 0), _gold)
		_box(root, Vector3(1.1, 0.06, dir.length() * 8.6 + 0.26), mid, ArcaneStyle.toon(col.darkened(0.35),
			{"dark": col.darkened(0.65), "brush": 0.4}))
		var emb := Emblems.build(f, _gold)
		emb.rotation.x = -PI / 2.0
		emb.scale = Vector3.ONE * 0.6
		emb.position = start - dir * 1.1 + Vector3(0, 0.06, 0)
		root.add_child(emb)
		for step in 7:
			var p := influence_pos(f, step, -1)
			var big := step == 2 or step == 4
			_ring_slot(p, 0.3 if big else 0.24, big)
			var n := Label3D.new()
			n.text = str(step)
			n.font_size = 34
			n.pixel_size = 0.005
			n.outline_size = 8
			n.outline_modulate = Color(0, 0, 0)
			n.modulate = Color("#ffe2a8")
			n.rotation.x = -PI / 2.0
			n.position = p + Vector3(0.42 if start.x < 0 else -0.42, 0.04, 0)
			root.add_child(n)
		_cyl(root, 0.42, 0.42, 0.06, alliance_home(f) - Vector3(0, 0.03, 0), _gold, 6)


func _ring_slot(p: Vector3, r: float, highlight: bool) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r
	tm.outer_radius = r + 0.06
	tm.rings = 20
	tm.ring_segments = 4
	ring.mesh = tm
	ring.position = p
	ring.material_override = _gold
	root.add_child(ring)
	_cyl(root, r, r, 0.02, p - Vector3(0, 0.02, 0), ArcaneStyle.toon(Color("#3a2a1e") if not highlight else Color("#6a4a20")), 18)


## Position d'un disque d'Influence. player = -1 : centre de la case.
func influence_pos(f: String, step: int, player: int) -> Vector3:
	var t: Dictionary = TRACKS.get(f, {"start": Vector3.ZERO, "dir": Vector3.FORWARD})
	var p: Vector3 = t.start + t.dir * step + Vector3(0, 0.04, 0)
	if player >= 0:
		p += Vector3((player % 2) * 0.24 - 0.12, 0.02 + floorf(player / 2.0) * 0.09, (floorf(player / 2.0) * 0.16 - 0.08))
	return p


func alliance_home(f: String) -> Vector3:
	var t: Dictionary = TRACKS.get(f, {"start": Vector3.ZERO, "dir": Vector3.FORWARD})
	return t.start + t.dir * 7.6 + Vector3(0, 0.04, 0)


func _build_vp_track() -> void:
	for n in 13:
		var p := vp_pos(n, -1)
		_ring_slot(p, 0.42, n == 10)
		var l := Label3D.new()
		l.text = str(n)
		l.font_size = 40
		l.pixel_size = 0.006
		l.outline_size = 10
		l.outline_modulate = Color(0, 0, 0)
		l.modulate = Color("#ffe2a8") if n != 10 else Color("#ffb347")
		l.rotation.x = -PI / 2.0
		l.position = p + Vector3(0, 0.03, 0.62)
		root.add_child(l)
	var title := Label3D.new()
	title.text = "POINTS DE VICTOIRE"
	title.font_size = 40
	title.pixel_size = 0.006
	title.outline_size = 10
	title.outline_modulate = Color(0, 0, 0)
	title.modulate = ArcaneStyle.GOLD.lightened(0.3)
	title.rotation.x = -PI / 2.0
	title.position = Vector3(-14.6, 0.34, 13.1)
	root.add_child(title)


func vp_pos(n: int, player: int) -> Vector3:
	var p := VP_START + VP_STEP * clampi(n, 0, 12) + Vector3(0, 0.02, 0)
	if player >= 0:
		p += Vector3((player % 2) * 0.3 - 0.15, 0.0, floorf(player / 2.0) * 0.3 - 0.15)
	return p


# =================================================================== rangée des cartes

func _build_card_row() -> void:
	var row := Node3D.new()
	row.name = "RangeeCartes"
	root.add_child(row)
	# Encadrement de la rangée.
	_box(row, Vector3(31.6, 0.03, 3.2), Vector3(0.6, 0.31, ROW_Z), ArcaneStyle.toon(Color("#121014")))
	for x in MARKET_X:
		_card_slot(row, Vector3(x, 0.32, ROW_Z))
	_card_slot(row, Vector3(CONFLICT_X, 0.32, ROW_Z))
	_deck(row, Vector3(ATOUT_DECK_X, 0.32, ROW_Z), ArcaneStyle.PILT_BLUE.darkened(0.45), "council", 14, "ATOUT")
	_deck(row, Vector3(CONFLICT_DECK_X, 0.32, ROW_Z), Color("#6a1c1c"), "noxus", 10, "CONFLITS")
	_deck(row, Vector3(RUNE_DECK_X, 0.32, ROW_Z), Color("#3a2246"), "black_rose", 14, "RUNES")
	var reserve: Array = db.reserve_piles().keys()
	for i in RESERVE_X.size():
		var cid: String = reserve[i] if i < reserve.size() else ""
		var c := db.card(cid) if db.cards.has(cid) else {}
		var pile := _deck(row, Vector3(RESERVE_X[i], 0.32, ROW_Z), Color("#4a3a2a"), "smuggling", 6, "")
		if not c.is_empty():
			_card_face(pile, c, Vector3(0, 0.36, 0))
	market_holder = Node3D.new()
	market_holder.name = "Marche"
	row.add_child(market_holder)
	conflict_holder = Node3D.new()
	conflict_holder.name = "ConflitRevele"
	row.add_child(conflict_holder)


func _card_slot(parent: Node3D, p: Vector3) -> void:
	_box(parent, Vector3(CARD_SIZE.x + 0.2, 0.02, CARD_SIZE.y + 0.2), p, _gold)
	_box(parent, Vector3(CARD_SIZE.x + 0.08, 0.03, CARD_SIZE.y + 0.08), p, ArcaneStyle.toon(Color("#1a1618")))


func _deck(parent: Node3D, p: Vector3, back: Color, zone: String, n: int, label: String) -> Node3D:
	var d := Node3D.new()
	d.position = p
	parent.add_child(d)
	var h := n * 0.025
	_box(d, Vector3(CARD_SIZE.x, h, CARD_SIZE.y), Vector3(0, h * 0.5, 0), ArcaneStyle.toon(Color("#e8dcc4"), {"brush": 0.2}))
	_box(d, Vector3(CARD_SIZE.x, 0.02, CARD_SIZE.y), Vector3(0, h + 0.01, 0), _gold)
	_box(d, Vector3(CARD_SIZE.x - 0.14, 0.03, CARD_SIZE.y - 0.14), Vector3(0, h + 0.015, 0),
		ArcaneStyle.toon(back, {"dark": back.darkened(0.5), "brush": 0.4}))
	var emb := Emblems.build(zone, _gold)
	emb.rotation.x = -PI / 2.0
	emb.scale = Vector3.ONE * 0.9
	emb.position = Vector3(0, h + 0.04, -0.15)
	d.add_child(emb)
	if label != "":
		var l := Label3D.new()
		l.text = label
		l.font_size = 32
		l.pixel_size = 0.005
		l.outline_size = 8
		l.outline_modulate = Color(0, 0, 0)
		l.modulate = Color("#ffe2a8")
		l.rotation.x = -PI / 2.0
		l.position = Vector3(0, h + 0.05, 0.85)
		d.add_child(l)
	return d


## Une carte face visible : cadre doré, bandeau de couleur, nom, coût, texte.
func _card_face(parent: Node3D, c: Dictionary, p: Vector3) -> Node3D:
	var card := Node3D.new()
	card.position = p
	parent.add_child(card)
	var col := _card_color(c)
	_box(card, Vector3(CARD_SIZE.x, 0.02, CARD_SIZE.y), Vector3(0, 0.01, 0), _gold)
	_box(card, Vector3(CARD_SIZE.x - 0.12, 0.03, CARD_SIZE.y - 0.12), Vector3(0, 0.015, 0),
		ArcaneStyle.toon(Color("#efe4cc"), {"brush": 0.2, "dark": Color("#c8b898")}))
	# « Illustration » : un panneau peint aux couleurs de la carte, avec son emblème.
	_box(card, Vector3(CARD_SIZE.x - 0.3, 0.035, 1.1), Vector3(0, 0.02, -0.45),
		ArcaneStyle.toon(col, {"dark": col.darkened(0.55), "brush": 0.8, "brush_scale": 4.0}))
	var zone := _card_zone(c)
	var emb := Emblems.build(zone, _gold)
	emb.rotation.x = -PI / 2.0
	emb.scale = Vector3.ONE * 0.75
	emb.position = Vector3(0, 0.06, -0.45)
	card.add_child(emb)
	var name_l := Label3D.new()
	name_l.text = str(c.get("name", ""))
	name_l.font_size = 30
	name_l.pixel_size = 0.0042
	name_l.modulate = Color("#2a1a10")
	name_l.outline_size = 0
	name_l.width = (CARD_SIZE.x - 0.3) / 0.0042
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.rotation.x = -PI / 2.0
	name_l.position = Vector3(0, 0.04, 0.35)
	card.add_child(name_l)
	if c.get("cost") != null:
		var cost := Label3D.new()
		cost.text = str(c.cost)
		cost.font_size = 40
		cost.pixel_size = 0.005
		cost.outline_size = 8
		cost.outline_modulate = Color("#2a1a10")
		cost.modulate = Color("#ffd27a")
		cost.rotation.x = -PI / 2.0
		cost.position = Vector3(CARD_SIZE.x * 0.5 - 0.28, 0.06, -CARD_SIZE.y * 0.5 + 0.28)
		card.add_child(cost)
	return card


func _card_zone(c: Dictionary) -> String:
	var fac: Array = c.get("factions", [])
	if not fac.is_empty():
		return str(fac[0])
	var icons: Array = c.get("agent_icons", [])
	if not icons.is_empty():
		return str(icons[0])
	return "council"


func _card_color(c: Dictionary) -> Color:
	return ArcaneStyle.zone_color(_card_zone(c)).darkened(0.1)


## Remplace les 5 cartes du Marché du Pont.
func set_market(ids: Array) -> void:
	for ch in market_holder.get_children():
		ch.queue_free()
	for i in mini(ids.size(), MARKET_X.size()):
		var c := db.card(str(ids[i]))
		if not c.is_empty():
			var card := _card_face(market_holder, c, Vector3(MARKET_X[i], 0.34, ROW_Z))
			card.name = "Carte_%d" % i


## Pose la carte Conflit de la manche, face visible.
func set_conflict(cid: String) -> void:
	for ch in conflict_holder.get_children():
		ch.queue_free()
	if cid == "" or not db.conflicts.has(cid):
		return
	var cf: Dictionary = db.conflicts[cid]
	var card := Node3D.new()
	card.position = Vector3(CONFLICT_X, 0.34, ROW_Z)
	conflict_holder.add_child(card)
	_box(card, Vector3(CARD_SIZE.x, 0.02, CARD_SIZE.y), Vector3(0, 0.01, 0), _gold)
	_box(card, Vector3(CARD_SIZE.x - 0.12, 0.03, CARD_SIZE.y - 0.12), Vector3(0, 0.015, 0),
		ArcaneStyle.toon(Color("#5a1c1c"), {"dark": Color("#2a0a0a"), "brush": 0.6}))
	var l := Label3D.new()
	var lines: Array[String] = [str(cf.name), "Niveau %d" % int(cf.level)]
	var tx: Array = cf.get("text_fr", [])
	for k in tx.size():
		lines.append("%d. %s" % [k + 1, tx[k]])
	l.text = "\n".join(lines)
	l.font_size = 26
	l.pixel_size = 0.004
	l.modulate = Color("#ffe2c0")
	l.outline_size = 6
	l.outline_modulate = Color("#1a0606")
	l.width = (CARD_SIZE.x - 0.25) / 0.004
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.rotation.x = -PI / 2.0
	l.position = Vector3(0, 0.05, 0)
	card.add_child(l)


# =================================================================== postes de garde

## Un poste de garde par joueur, aux quatre coins de la place du Conflit.
func build_seats(players: Array[PlayerState]) -> void:
	for s in seats:
		s.queue_free()
	seats.clear()
	for p in players:
		var seat := Node3D.new()
		seat.name = "Poste_%d" % p.index
		seat.position = SEATS[p.index]
		root.add_child(seat)
		_cyl(seat, 1.05, 1.05, 0.08, Vector3(0, 0.04, 0), _stone, 24)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.0
		tm.outer_radius = 1.1
		tm.rings = 32
		tm.ring_segments = 4
		ring.mesh = tm
		ring.position.y = 0.08
		ring.material_override = ArcaneStyle.glow(p.color, 1.6)
		seat.add_child(ring)
		var l := Label3D.new()
		l.text = "%s · %s" % [p.display_name, p.troop_name()]
		l.font_size = 40
		l.pixel_size = 0.0055
		l.outline_size = 12
		l.outline_modulate = Color(0.04, 0.02, 0.05)
		l.modulate = p.color.lightened(0.35)
		l.rotation.x = -PI / 2.0 + 0.3
		l.position = Vector3(0, 0.1, 1.3)
		seat.add_child(l)
		seats.append(seat)


func seat_troop_pos(player: int, k: int) -> Vector3:
	return seats[player].global_position + Vector3((k % 4 - 1.5) * 0.26, 0.18, floorf(k / 4.0) * 0.26 + 0.05)


func seat_agent_pos(player: int, k: int) -> Vector3:
	return seats[player].global_position + Vector3((k - 1) * 0.42, 0.08, -0.6)


func seat_token_pos(player: int, k: int) -> Vector3:
	var side := -1.0 if SEATS[player].x < 0 else 1.0
	return seats[player].global_position + Vector3(side * 1.55, 0.02, -0.6 + k * 0.5)


## Position d'une troupe d'un joueur dans le Conflit (chaque joueur a son quart de rosace).
func arena_troop_pos(player: int, k: int) -> Vector3:
	var quad := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]
	var q: Vector3 = quad[player % 4]
	var col := k % 4
	var row := floorf(k / 4.0)
	return arena.global_position + Vector3(q.x * (0.7 + col * 0.27), 0.14, q.z * (0.7 + row * 0.27))


## Position de la Montre d'Ekko (devant le poste du premier joueur).
func watch_pos(player: int) -> Vector3:
	var side := -1.0 if SEATS[player].x < 0 else 1.0
	return seats[player].global_position + Vector3(side * 1.6, 0.02, 0.9)


# =================================================================== passe peinture

func attach_post(camera: Camera3D) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	quad.name = "PassePeinture"
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post_material = ShaderMaterial.new()
	post_material.shader = preload("res://src/view3d/shaders/painterly_post.gdshader")
	# Priorité minimale : la passe peinture est dessinée avant les objets transparents,
	# donc les textes (Label3D) restent nets par-dessus la peinture.
	post_material.render_priority = Material.RENDER_PRIORITY_MIN
	# Réglages « diorama peint » : encre légère, étalonnage chaud.
	post_material.set_shader_parameter("edge_strength", 0.3)
	post_material.set_shader_parameter("shadow_tint", Color(0.24, 0.16, 0.34))
	post_material.set_shader_parameter("light_tint", Color(1.0, 0.96, 0.9))
	post_material.set_shader_parameter("saturation", 0.95)
	post_material.set_shader_parameter("tint_strength", 0.4)
	post_material.set_shader_parameter("vignette", 0.6)
	quad.material_override = post_material
	camera.add_child(quad)
	return quad


# =================================================================== formes

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.position = pos
	m.material_override = mat
	parent.add_child(m)
	return m


func _cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3, mat: Material, segs: int = 16) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	m.mesh = cm
	m.position = pos
	m.material_override = mat
	parent.add_child(m)
	return m


func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	m.mesh = sm
	m.position = pos
	m.material_override = mat
	parent.add_child(m)
	return m
