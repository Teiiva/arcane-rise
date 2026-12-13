class_name BoardBuilder
extends RefCounted
## Construit le plateau 3D : les deux villes, le gouffre, l'arène du Conflit,
## les 22 emplacements rangés par zone, les pistes d'Influence et de PV,
## la lumière, le ciel et la passe « peinture ».
##
## Tout est généré ici, sans modèle externe : chaque forme et chaque couleur se règle
## dans ce fichier. Pour remplacer une forme par un vrai modèle plus tard, il suffit
## d'ajouter le modèle sous le nœud correspondant (Board/Spaces/<id>, Board/Decor...)
## ou de le référencer dans le champ `view` de l'emplacement dans le JSON.

const PILT_Y := 1.2      # hauteur du plateau de Piltover (la ville haute)
const ZAUN_Y := -0.8     # hauteur de Zaun (la ville basse)
const MID_Y := 0.2       # arène du Conflit et postes de garde
const SPACING := 2.75

## Bloc de chaque zone : centre, colonnes, et piste d'Influence (début, direction).
const ZONES := {
	"academy": {"center": Vector3(-9.6, PILT_Y, -6.6), "cols": 2},
	"council": {"center": Vector3(0.0, PILT_Y, -6.6), "cols": 3},
	"noxus": {"center": Vector3(9.6, PILT_Y, -6.6), "cols": 2},
	"chem_barons": {"center": Vector3(-9.6, ZAUN_Y, 6.4), "cols": 2},
	"zaun": {"center": Vector3(0.0, ZAUN_Y, 6.4), "cols": 2},
	"smuggling": {"center": Vector3(9.6, ZAUN_Y, 6.4), "cols": 3},
	"black_rose": {"center": Vector3(-18.6, MID_Y, 0.0), "cols": 1},
}
const TRACKS := {
	"academy": {"start": Vector3(-12.6, PILT_Y, -3.3), "dir": Vector3(0.95, 0, 0)},
	"noxus": {"start": Vector3(6.6, PILT_Y, -3.3), "dir": Vector3(0.95, 0, 0)},
	"chem_barons": {"start": Vector3(-12.6, ZAUN_Y, 3.1), "dir": Vector3(0.95, 0, 0)},
	"black_rose": {"start": Vector3(-20.9, MID_Y, -3.0), "dir": Vector3(0, 0, 0.95)},
}
const SEAT_X := [-7.3, -4.4, 4.4, 7.3]
const VP_START := Vector3(18.0, MID_Y, -4.8)
const VP_STEP := Vector3(0, 0, 0.8)

var db: CardDB
var root: Node3D
var spaces: Dictionary = {}        # id -> SpaceTile
var seats: Array[Node3D] = []
var arena: Node3D
var conflict_label: Label3D
var post_material: ShaderMaterial
var environment: Environment
var _rng := RandomNumberGenerator.new()


func _init(card_db: CardDB) -> void:
	db = card_db
	_rng.seed = 7


func build(parent: Node3D, describe: Callable) -> void:
	root = Node3D.new()
	root.name = "Board"
	parent.add_child(root)
	_build_environment()
	_build_lights()
	_build_terrain()
	_build_piltover_decor()
	_build_zaun_decor()
	_build_arena()
	_build_spaces(describe)
	_build_tracks()
	_build_vp_track()


# =================================================================== ambiance

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	environment = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://src/view3d/shaders/painted_sky.gdshader")
	sky.sky_material = sm
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#3b3a5c")
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_strength = 1.05
	environment.glow_bloom = 0.06
	environment.glow_hdr_threshold = 1.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.set_glow_level(0, 0.0)
	environment.set_glow_level(2, 1.0)
	environment.set_glow_level(3, 0.8)
	environment.set_glow_level(4, 0.6)
	environment.ssao_enabled = true
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 1.6
	environment.fog_enabled = true
	environment.fog_light_color = Color("#2c3d44")
	environment.fog_density = 0.012
	environment.fog_sky_affect = 0.2
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.004
	environment.volumetric_fog_albedo = Color("#c8b8e8")
	environment.volumetric_fog_emission = Color("#0d1a14")
	environment.volumetric_fog_length = 70.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.08
	environment.adjustment_contrast = 1.04
	we.environment = environment
	root.add_child(we)

	# Brume toxique verte qui monte du gouffre et baigne Zaun.
	var fog := FogVolume.new()
	fog.size = Vector3(40, 6, 12)
	fog.position = Vector3(0, -3.0, 2.5)
	var fm := FogMaterial.new()
	fm.density = 0.08
	fm.albedo = Color("#7dffb0")
	fm.emission = Color("#0a3a1c")
	fm.edge_fade = 0.6
	fog.material = fm
	root.add_child(fog)


func _build_lights() -> void:
	# Soleil couchant doré sur Piltover (lumière principale, ombres).
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffdcae")
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.light_volumetric_fog_energy = 1.4
	root.add_child(sun)
	# Contre-jour froid venant de Zaun (dessine les liserés).
	var back := DirectionalLight3D.new()
	back.light_color = Color("#58b6d8")
	back.light_energy = 0.55
	back.rotation_degrees = Vector3(-20, 150, 0)
	back.light_volumetric_fog_energy = 0.3
	root.add_child(back)
	# Néons de Zaun.
	var zaun_lights := [
		[Vector3(-4.5, ZAUN_Y + 2.2, 4.2), ArcaneStyle.CHEM_GREEN, 1.8],
		[Vector3(4.0, ZAUN_Y + 2.4, 8.8), ArcaneStyle.SHIMMER, 2.2],
		[Vector3(-11.5, ZAUN_Y + 2.2, 9.0), ArcaneStyle.TOXIC, 1.6],
		[Vector3(12.0, ZAUN_Y + 2.3, 4.0), ArcaneStyle.NEON_PINK, 1.8],
		[Vector3(0.0, ZAUN_Y - 1.5, 1.5), ArcaneStyle.CHEM_GREEN, 4.0],
		[Vector3(-18.6, MID_Y + 2.0, 0.0), ArcaneStyle.ROSE_PURPLE, 3.0],
	]
	for l in zaun_lights:
		_omni(l[0], l[1], l[2], 7.5)
	# Hextech bleu dans l'Académie, lanternes dorées au Conseil.
	_omni(Vector3(-9.6, PILT_Y + 2.5, -10.5), ArcaneStyle.HEX_BLUE, 3.0, 9.0)
	_omni(Vector3(0.0, PILT_Y + 2.2, -4.0), Color("#ffc86b"), 1.6, 8.0)
	_omni(Vector3(9.6, PILT_Y + 2.0, -9.5), Color("#ff5a3c"), 2.0, 7.0)


func _omni(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_color = color
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = 1.4
	o.light_volumetric_fog_energy = 0.0
	root.add_child(o)
	return o


# =================================================================== terrain

func _build_terrain() -> void:
	var t := Node3D.new()
	t.name = "Terrain"
	root.add_child(t)
	# Piltover : dalle de marbre ivoire, bordure dorée.
	var marble := ArcaneStyle.toon(ArcaneStyle.IVORY, {"dark": ArcaneStyle.IVORY_DARK, "brush": 0.22,
		"shade": ArcaneStyle.SHADE_WARM, "brush_scale": 0.7})
	_box(t, Vector3(29.5, 3.0, 8.6), Vector3(0, PILT_Y - 1.5, -6.6), marble)
	var gold := ArcaneStyle.toon(ArcaneStyle.GOLD, {"dark": ArcaneStyle.GOLD_DARK, "spec": 0.9, "rim_strength": 1.4})
	_box(t, Vector3(29.7, 0.22, 0.3), Vector3(0, PILT_Y + 0.02, -2.3), gold)
	_box(t, Vector3(29.7, 0.16, 0.2), Vector3(0, PILT_Y - 0.9, -2.25), gold)
	# Tapis bleu de Piltover sous les blocs de zone.
	var blue := ArcaneStyle.toon(ArcaneStyle.PILT_BLUE, {"brush": 0.5, "dark": ArcaneStyle.PILT_BLUE.darkened(0.45)})
	for z in ["academy", "council", "noxus"]:
		var c: Vector3 = ZONES[z].center
		var cols: int = ZONES[z].cols
		var mat := blue if z != "noxus" else ArcaneStyle.toon(ArcaneStyle.NOX_STEEL, {"brush": 0.5})
		_box(t, Vector3(cols * SPACING + 0.7, 0.06, 2 * SPACING + 0.6), c + Vector3(0, 0.03, 0), mat)

	# Zaun : plaques de métal rouillé, rivets, flaques de chimie.
	var rust := ArcaneStyle.toon(ArcaneStyle.RUST, {"dark": ArcaneStyle.RUST_DARK, "brush": 0.6,
		"shade": Color("#1f3a35"), "rim": Color("#7dffc0"), "brush_scale": 0.8})
	_box(t, Vector3(29.5, 3.0, 8.6), Vector3(0, ZAUN_Y - 1.5, 6.6), rust)
	var iron := ArcaneStyle.toon(ArcaneStyle.IRON, {"dark": Color("#1b2221"), "brush": 0.5, "rim": Color("#7dffc0")})
	_box(t, Vector3(29.7, 0.25, 0.35), Vector3(0, ZAUN_Y + 0.02, 2.3), iron)
	for z in ["chem_barons", "zaun", "smuggling"]:
		var c: Vector3 = ZONES[z].center
		var cols: int = ZONES[z].cols
		_box(t, Vector3(cols * SPACING + 0.7, 0.06, 2 * SPACING + 0.6), c + Vector3(0, 0.03, 0),
			ArcaneStyle.toon(Color("#2c2a2e"), {"brush": 0.6, "dark": Color("#141317"), "rim": Color("#7dffc0")}))
	# Façade de Zaun (côté joueurs) : tuyaux, fenêtres éclairées, enseignes.
	var copper := ArcaneStyle.toon(Color("#9a5a32"), {"dark": Color("#3d2216"), "spec": 0.7, "rim": Color("#7dffc0")})
	for i in 2:
		var pipe := _cyl(t, 0.16, 0.16, 29.6, Vector3(0, ZAUN_Y - 0.55 - i * 0.9, 11.0), copper, 10)
		pipe.rotation.z = PI / 2.0
	for i in 26:
		var wx := -13.6 + i * 1.09 + _rng.randf_range(-0.2, 0.2)
		var wy := ZAUN_Y - _rng.randf_range(1.1, 2.6)
		var wc: Color = [Color("#ffb347"), ArcaneStyle.CHEM_GREEN, ArcaneStyle.SHIMMER, Color("#ffb347")][i % 4]
		_box(t, Vector3(0.32, 0.42, 0.04), Vector3(wx, wy, 10.92), ArcaneStyle.glow(wc.darkened(0.15), 1.6))
	# Le gouffre : très loin en dessous, le sol des bas-fonds et ses lumières éparses.
	var floor_mat := ArcaneStyle.toon(Color("#2b4a44"), {"dark": Color("#07090b"), "brush": 0.5, "brush_scale": 0.4,
		"shade": Color("#0b1414")})
	_box(t, Vector3(220, 0.2, 220), Vector3(0, -12.0, 0), floor_mat)
	var river := _box(t, Vector3(31, 0.1, 2.4), Vector3(0, -7.5, 0.3), ArcaneStyle.glow(Color("#2a8a55"), 1.4))
	river.name = "Riviere"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var dot := SphereMesh.new()
	dot.radius = 0.12
	dot.height = 0.24
	dot.radial_segments = 6
	dot.rings = 3
	mm.mesh = dot
	mm.instance_count = 260
	var palette := [ArcaneStyle.CHEM_GREEN, ArcaneStyle.SHIMMER, Color("#ffb347"), ArcaneStyle.NEON_PINK, ArcaneStyle.TOXIC]
	for i in mm.instance_count:
		var a := _rng.randf() * TAU
		var r := 8.0 + pow(_rng.randf(), 1.4) * 45.0
		var pos := Vector3(cos(a) * r * 1.3, -11.8 + _rng.randf() * 0.4, sin(a) * r)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * _rng.randf_range(0.6, 2.0)), pos))
		mm.set_instance_color(i, palette[_rng.randi() % palette.size()])
	var lights := MultiMeshInstance3D.new()
	lights.multimesh = mm
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.emission_enabled = true
	lm.emission_energy_multiplier = 2.5
	lights.material_override = lm
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(lights)
	# Ponts de part et d'autre (le Pont du Progrès et sa jumelle).
	for x in [-14.0, 14.0]:
		var bridge := Node3D.new()
		bridge.position = Vector3(x, (PILT_Y + ZAUN_Y) * 0.5, 0)
		t.add_child(bridge)
		var deck := _box(bridge, Vector3(1.6, 0.25, 5.2), Vector3.ZERO, marble)
		deck.rotation.x = atan2(PILT_Y - ZAUN_Y, 4.6)
		_box(bridge, Vector3(0.12, 0.5, 5.2), Vector3(-0.8, 0.3, 0), gold).rotation.x = deck.rotation.x
		_box(bridge, Vector3(0.12, 0.5, 5.2), Vector3(0.8, 0.3, 0), gold).rotation.x = deck.rotation.x
		var arch := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 2.2
		tm.outer_radius = 2.5
		arch.mesh = tm
		arch.rotation.z = PI / 2.0
		arch.scale = Vector3(1, 1, 1.0)
		arch.position = Vector3(0, -2.2, 0)
		arch.material_override = marble
		bridge.add_child(arch)


func _build_piltover_decor() -> void:
	var d := Node3D.new()
	d.name = "DecorPiltover"
	root.add_child(d)
	var ivory := ArcaneStyle.toon(ArcaneStyle.IVORY, {"dark": ArcaneStyle.IVORY_DARK, "shade": ArcaneStyle.SHADE_WARM,
		"brush_scale": 1.4})
	var gold := ArcaneStyle.toon(ArcaneStyle.GOLD, {"dark": ArcaneStyle.GOLD_DARK, "spec": 1.0, "rim_strength": 1.6})
	var window := ArcaneStyle.glow(Color("#ffcf7a"), 2.2)
	# Silhouette de Piltover : tours étagées (socle carré, fût, lanterne, dôme doré, flèche).
	var blue_roof := ArcaneStyle.toon(Color("#3f6f9e"), {"dark": Color("#1d3350"), "spec": 0.6, "rim_strength": 1.2})
	for i in 15:
		var x := -15.0 + i * 2.15 + _rng.randf_range(-0.5, 0.5)
		var z := _rng.randf_range(-16.5, -11.6)
		var h := _rng.randf_range(3.0, 8.0) * (1.35 if absf(x) < 5.0 else 1.0)
		var w := _rng.randf_range(1.1, 1.8)
		var tower := Node3D.new()
		tower.position = Vector3(x, PILT_Y - 1.0, z)
		d.add_child(tower)
		_box(tower, Vector3(w, h * 0.55, w), Vector3(0, h * 0.275, 0), ivory)
		_box(tower, Vector3(w + 0.12, 0.14, w + 0.12), Vector3(0, h * 0.55, 0), gold)
		for k in int(h * 0.55 / 1.1):
			for sx in [-0.25, 0.25]:
				_box(tower, Vector3(0.16, 0.42, 0.04), Vector3(sx * w, 0.8 + k * 1.1, w * 0.5 + 0.01), window)
		var r := w * 0.36
		_cyl(tower, r * 0.9, r, h * 0.45, Vector3(0, h * 0.55 + h * 0.225, 0), ivory, 12)
		_cyl(tower, r * 1.15, r * 1.15, 0.12, Vector3(0, h, 0), gold, 12)
		var kind := i % 3
		if kind == 0:
			var dome := _sphere(tower, r * 1.05, Vector3(0, h + 0.05, 0), gold)
			dome.scale = Vector3(1, 1.3, 1)
			_cyl(tower, 0.0, 0.06, 1.4, Vector3(0, h + 1.6, 0), gold, 6)
		elif kind == 1:
			_cyl(tower, 0.0, r * 1.2, r * 3.2, Vector3(0, h + r * 1.6, 0), blue_roof, 8)
		else:
			_cyl(tower, r * 0.6, r * 0.6, 0.9, Vector3(0, h + 0.45, 0), ArcaneStyle.glow(Color("#ffcf7a"), 2.0), 8)
			var dome2 := _sphere(tower, r * 0.8, Vector3(0, h + 0.95, 0), gold)
			dome2.scale = Vector3(1, 0.8, 1)
	# L'Hexgate : grand anneau hextech derrière l'Académie.
	var gate := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.6
	tm.outer_radius = 3.1
	tm.rings = 48
	gate.mesh = tm
	gate.rotation.x = PI / 2.0
	gate.position = Vector3(-9.6, PILT_Y + 3.2, -11.2)
	gate.material_override = gold
	d.add_child(gate)
	var core := MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 2.45
	tm2.outer_radius = 2.6
	tm2.rings = 48
	core.mesh = tm2
	core.rotation.x = PI / 2.0
	core.position = gate.position
	core.material_override = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 4.0)
	d.add_child(core)
	# Bannières de Noxus.
	for x in [7.2, 12.0]:
		_cyl(d, 0.06, 0.06, 4.0, Vector3(x, PILT_Y + 2.0, -10.4), gold, 6)
		_box(d, Vector3(1.1, 2.4, 0.05), Vector3(x, PILT_Y + 2.6, -10.35),
			ArcaneStyle.toon(ArcaneStyle.NOX_RED, {"brush": 0.6, "rim_strength": 1.2}))
	# Lampadaires dorés au bord de la ville haute.
	for i in 7:
		var x := -12.0 + i * 4.0
		_cyl(d, 0.05, 0.07, 1.6, Vector3(x, PILT_Y + 0.8, -2.6), gold, 6)
		_sphere(d, 0.16, Vector3(x, PILT_Y + 1.7, -2.6), ArcaneStyle.glow(Color("#ffd27a"), 4.0))


func _build_zaun_decor() -> void:
	var d := Node3D.new()
	d.name = "DecorZaun"
	root.add_child(d)
	var pipe_mat := ArcaneStyle.toon(Color("#4a5a50"), {"dark": Color("#1d2622"), "spec": 0.5, "rim": Color("#7dffc0"),
		"rim_strength": 1.2})
	var copper := ArcaneStyle.toon(Color("#9a5a32"), {"dark": Color("#3d2216"), "spec": 0.7, "rim": Color("#7dffc0")})
	# Cheminées sur les côtés, qui crachent une lueur verte.
	for x in [-16.2, -15.2, 15.4, 16.4]:
		var h := _rng.randf_range(4.0, 7.5)
		var z := _rng.randf_range(4.0, 9.0)
		_cyl(d, 0.45, 0.6, h, Vector3(x, ZAUN_Y - 1.0 + h * 0.5, z), copper, 10)
		_cyl(d, 0.5, 0.5, 0.2, Vector3(x, ZAUN_Y - 1.0 + h, z), ArcaneStyle.glow(ArcaneStyle.TOXIC, 3.0), 10)
	# Gros tuyaux le long du bord du gouffre.
	for i in 3:
		var p := _cyl(d, 0.22, 0.22, 30.0, Vector3(0, ZAUN_Y - 0.6 - i * 0.55, 2.05 + i * 0.1), pipe_mat, 10)
		p.rotation.z = PI / 2.0
	for i in 6:
		var x := -12.5 + i * 5.0
		var v := _cyl(d, 0.12, 0.12, 4.0, Vector3(x, ZAUN_Y - 3.0, 2.2), copper, 8)
		v.rotation.x = 0.0
	# Cuves de Shimmer (violet) et néons.
	for p in [Vector3(-14.0, ZAUN_Y, 9.8), Vector3(13.8, ZAUN_Y, 9.9), Vector3(-5.2, ZAUN_Y, 10.0)]:
		_cyl(d, 0.5, 0.5, 1.2, p + Vector3(0, 0.6, 0), ArcaneStyle.toon(Color("#33303a"), {"rim": ArcaneStyle.SHIMMER}), 12)
		_cyl(d, 0.42, 0.42, 1.0, p + Vector3(0, 0.75, 0), ArcaneStyle.glow(ArcaneStyle.SHIMMER.darkened(0.3), 1.1), 12)
	for p in [Vector3(-14.7, ZAUN_Y + 1.8, 3.0), Vector3(14.7, ZAUN_Y + 2.2, 3.4)]:
		_box(d, Vector3(0.08, 0.9, 1.6), p, ArcaneStyle.glow(ArcaneStyle.NEON_PINK if p.x > 0 else ArcaneStyle.CHEM_GREEN, 3.5))

	# L'île de la Rose Noire : rochers sombres et éclats violets.
	var isle := Node3D.new()
	isle.name = "IleRoseNoire"
	root.add_child(isle)
	var dark := ArcaneStyle.toon(ArcaneStyle.ROSE_BLACK, {"dark": Color("#0b0710"), "rim": ArcaneStyle.ROSE_PURPLE,
		"rim_strength": 1.8, "brush": 0.6})
	_cyl(isle, 3.6, 1.2, 4.0, Vector3(-18.6, MID_Y - 2.0, 0.0), dark, 9)
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var shard := _cyl(isle, 0.0, 0.25, _rng.randf_range(0.8, 1.6), Vector3(-18.6 + cos(a) * 3.0, MID_Y + 0.5, sin(a) * 3.0),
			ArcaneStyle.glow(ArcaneStyle.ROSE_PURPLE, 2.6), 5)
		shard.rotation = Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3))
	# L'île des Points de victoire, en miroir.
	var vp_isle := Node3D.new()
	vp_isle.name = "IlePV"
	root.add_child(vp_isle)
	var marble := ArcaneStyle.toon(ArcaneStyle.IVORY, {"dark": ArcaneStyle.IVORY_DARK, "shade": ArcaneStyle.SHADE_WARM})
	_cyl(vp_isle, 3.2, 1.0, 4.0, Vector3(18.6, MID_Y - 2.0, 0.0), marble, 9)


func _build_arena() -> void:
	arena = Node3D.new()
	arena.name = "Conflit"
	arena.position = Vector3(0, MID_Y, 0)
	root.add_child(arena)
	var stone := ArcaneStyle.toon(Color("#6d5a4f"), {"dark": Color("#2e2421"), "brush": 0.6, "rim_strength": 1.2})
	_cyl(arena, 2.7, 1.4, 3.0, Vector3(0, -1.5, 0), stone, 16)
	_cyl(arena, 2.4, 2.4, 0.08, Vector3(0, 0.04, 0), ArcaneStyle.toon(Color("#3a2a2a"), {"brush": 0.7}), 32)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.45
	tm.outer_radius = 2.6
	tm.rings = 48
	ring.mesh = tm
	ring.position.y = 0.06
	ring.material_override = ArcaneStyle.glow(Color("#ff5a3c"), 2.2)
	arena.add_child(ring)
	# Gants de Vi croisés au centre (deux blocs, pour l'instant).
	var glove := ArcaneStyle.toon(Color("#c23b5a"), {"dark": Color("#5a1426"), "spec": 0.8})
	var g1 := _box(arena, Vector3(0.35, 0.2, 0.9), Vector3(0, 0.18, 0), glove)
	g1.rotation.y = PI / 4.0
	var g2 := _box(arena, Vector3(0.35, 0.2, 0.9), Vector3(0, 0.22, 0), glove)
	g2.rotation.y = -PI / 4.0
	conflict_label = Label3D.new()
	conflict_label.text = ""
	conflict_label.font_size = 64
	conflict_label.pixel_size = 0.0055
	conflict_label.outline_size = 18
	conflict_label.outline_modulate = Color(0.06, 0.02, 0.04)
	conflict_label.modulate = Color("#ffcf9a")
	conflict_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	conflict_label.position = Vector3(0, 2.6, 0)
	conflict_label.width = 900
	conflict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arena.add_child(conflict_label)


## Position d'une troupe d'un joueur dans le Conflit (chaque joueur a son quart d'arène).
func arena_troop_pos(player: int, k: int) -> Vector3:
	var a := PI * 0.25 + player * PI * 0.5
	var ring := 0.95 + floorf(k / 6.0) * 0.4
	var spread := (k % 6 - 2.5) * 0.16
	return arena.global_position + Vector3(cos(a + spread) * ring, 0.2, sin(a + spread) * ring)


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
		var info: Dictionary = ZONES.get(z, {"center": Vector3.ZERO, "cols": 2})
		var ids: Array = by_zone[z]
		var cols: int = info.cols
		var rows := ceili(ids.size() / float(cols))
		for i in ids.size():
			var sid: String = ids[i]
			var col := i % cols
			var row := floori(i / float(cols))
			var in_row := mini(cols, ids.size() - row * cols)
			var x := (col - (in_row - 1) * 0.5) * SPACING
			var zz := (row - (rows - 1) * 0.5) * SPACING
			var tile := SpaceTile.new()
			holder.add_child(tile)
			var s: Dictionary = db.spaces[sid]
			tile.setup(sid, s, describe.call(s.get("cost", [])))
			tile.position = info.center + Vector3(x, 0.0, zz)
			spaces[sid] = tile
		# Nom de la zone, sur une plaque dressée derrière le bloc.
		var label := Label3D.new()
		label.text = db.zone_name(z).to_upper()
		label.font_size = 72
		label.pixel_size = 0.01
		label.outline_size = 20
		label.outline_modulate = Color(0.05, 0.03, 0.06)
		label.modulate = ArcaneStyle.zone_color(z).lightened(0.35)
		var back := -1.0 if info.center.z <= 0.0 else 1.0
		if z == "black_rose":
			label.position = info.center + Vector3(0, 3.6, 0)
			label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		else:
			label.position = info.center + Vector3(0, 1.4 if back < 0 else 0.9, back * (rows * SPACING * 0.5 + 0.6))
			label.rotation.x = -0.5 if back < 0 else -1.2
		root.add_child(label)


# =================================================================== pistes

func _build_tracks() -> void:
	for f in TRACKS:
		var t: Dictionary = TRACKS[f]
		var col := ArcaneStyle.zone_color(f)
		for step in 7:
			var p := influence_pos(f, step, -1)
			var big := step == 2 or step == 4
			_cyl(root, 0.34 if big else 0.26, 0.38 if big else 0.3, 0.12, p - Vector3(0, 0.06, 0),
				ArcaneStyle.toon(col.darkened(0.5) if not big else col.darkened(0.2), {"emission": col,
					"emission_energy": 0.4 if big else 0.08}), 12)
			var n := Label3D.new()
			n.text = str(step)
			n.font_size = 40
			n.pixel_size = 0.006
			n.outline_size = 10
			n.outline_modulate = Color(0, 0, 0)
			n.rotation.x = -PI / 2.0
			n.position = p + Vector3(0, 0.02, 0.0) + (Vector3(0, 0, 0.5) if t.dir.x != 0.0 else Vector3(0.5, 0, 0))
			root.add_child(n)
		_cyl(root, 0.5, 0.5, 0.1, alliance_home(f) - Vector3(0, 0.05, 0), ArcaneStyle.toon(ArcaneStyle.GOLD_DARK), 6)


## Position d'un disque d'Influence. player = -1 : centre de la case.
func influence_pos(f: String, step: int, player: int) -> Vector3:
	var t: Dictionary = TRACKS.get(f, {"start": Vector3.ZERO, "dir": Vector3.RIGHT})
	var p: Vector3 = t.start + t.dir * step + Vector3(0, 0.12, 0)
	if player >= 0:
		var side: Vector3 = Vector3(0, 0, 1) if t.dir.x != 0.0 else Vector3(1, 0, 0)
		p += side * ((player % 2) * 0.2 - 0.1) + t.dir * (floorf(player / 2.0) * 0.2 - 0.1) + Vector3(0, 0.04, 0)
	return p


func alliance_home(f: String) -> Vector3:
	var t: Dictionary = TRACKS.get(f, {"start": Vector3.ZERO, "dir": Vector3.RIGHT})
	return t.start + t.dir * 7.3 + Vector3(0, 0.12, 0)


func _build_vp_track() -> void:
	for n in 13:
		var p := vp_pos(n, -1)
		_cyl(root, 0.3, 0.34, 0.1, p - Vector3(0, 0.05, 0),
			ArcaneStyle.toon(ArcaneStyle.GOLD if n == 10 else ArcaneStyle.IVORY_DARK, {"spec": 0.6}), 12)
		var l := Label3D.new()
		l.text = str(n)
		l.font_size = 44
		l.pixel_size = 0.006
		l.outline_size = 10
		l.outline_modulate = Color(0, 0, 0)
		l.rotation.x = -PI / 2.0
		l.position = p + Vector3(-0.6, 0.02, 0)
		root.add_child(l)
	var title := Label3D.new()
	title.text = "POINTS DE VICTOIRE"
	title.font_size = 64
	title.pixel_size = 0.009
	title.outline_size = 18
	title.outline_modulate = Color(0.05, 0.03, 0.06)
	title.modulate = ArcaneStyle.GOLD.lightened(0.3)
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	title.position = Vector3(18.6, MID_Y + 3.4, 0)
	root.add_child(title)


func vp_pos(n: int, player: int) -> Vector3:
	var p := VP_START + VP_STEP * clampi(n, 0, 12) + Vector3(0, 0.08, 0)
	if player >= 0:
		p += Vector3(player * 0.22 - 0.33, 0.04, 0)
	return p


# =================================================================== postes de garde

## Un poste de garde par joueur, autour de l'arène : troupes, Agents en attente, Alliances.
func build_seats(players: Array[PlayerState]) -> void:
	for s in seats:
		s.queue_free()
	seats.clear()
	for p in players:
		var seat := Node3D.new()
		seat.name = "Poste_%d" % p.index
		seat.position = Vector3(SEAT_X[p.index], MID_Y, 0.0)
		root.add_child(seat)
		var stone := ArcaneStyle.toon(Color("#5d5160"), {"dark": Color("#231c26"), "brush": 0.6})
		_cyl(seat, 1.35, 0.6, 2.4, Vector3(0, -1.2, 0), stone, 8)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.3
		tm.outer_radius = 1.42
		tm.rings = 32
		ring.mesh = tm
		ring.position.y = 0.02
		ring.material_override = ArcaneStyle.glow(p.color, 2.0)
		seat.add_child(ring)
		var l := Label3D.new()
		l.text = "%s\n%s" % [p.display_name, p.champion.get("name", "")]
		l.font_size = 58
		l.pixel_size = 0.0065
		l.outline_size = 12
		l.outline_modulate = Color(0.04, 0.02, 0.05)
		l.modulate = p.color.lightened(0.35)
		l.rotation.x = -PI / 2.0
		l.position = Vector3(0, 0.03, 1.75)
		seat.add_child(l)
		seats.append(seat)


func seat_troop_pos(player: int, k: int) -> Vector3:
	var s := seats[player]
	return s.global_position + Vector3((k % 4 - 1.5) * 0.3, 0.13, floorf(k / 4.0) * 0.3 - 0.1)


func seat_agent_pos(player: int, k: int) -> Vector3:
	var s := seats[player]
	return s.global_position + Vector3((k - 1) * 0.45, 0.0, -0.75)


func seat_token_pos(player: int, k: int) -> Vector3:
	var s := seats[player]
	return s.global_position + Vector3(-1.0, 0.06, -0.4 + k * 0.42)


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
