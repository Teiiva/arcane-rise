class_name ModelLibrary
extends RefCounted
## Modèles 3D sculptés hors de Godot (Blender, script tools/blender/build_models.py) et
## exportés en .glb dans assets/models/. Les .glb ne portent que des NOMS de matériaux et
## une « carte de peinture » cuite (R pinceau, G creux, B arêtes) : ici, chaque surface reçoit
## le matériau ArcaneStyle de son nom, nourri de la carte de peinture du modèle, pour que les
## modèles gardent le rendu peint du plateau.
##
## Noms communs : marble, gold, window, blue_roof, bronze, copper, iron, rust_wall, cup_inner,
## hex_glow, neon. Les autres (cup_body, shield_field, robe, roof_tin, chem_glass) dépendent du
## contexte (couleur de zone, de joueur...) et sont passés dans `overrides`.

const DIR := "res://assets/models/"

static var _scenes: Dictionary = {}
static var _shared: Dictionary = {}


## Vrai si le modèle existe (permet de garder les formes procédurales en secours).
static func has(model: String) -> bool:
	return ResourceLoader.exists(DIR + model + ".glb")


## Instancie un modèle et remplace ses matériaux par nom.
## `overrides` : nom de matériau -> Material, prioritaire sur les matériaux communs. Un
## ShaderMaterial passé ici reçoit la carte de peinture du modèle.
static func instance(model: String, overrides: Dictionary = {}) -> Node3D:
	if not _scenes.has(model):
		_scenes[model] = load(DIR + model + ".glb")
	var ps: PackedScene = _scenes[model]
	var n: Node3D = ps.instantiate()
	_apply(n, model, overrides)
	return n


static func _apply(node: Node, model: String, overrides: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			var key: String = src.resource_name if src else ""
			var paint: Texture2D = null
			if src is BaseMaterial3D:
				paint = (src as BaseMaterial3D).albedo_texture
			var mat: Material = overrides.get(key, null)
			if mat is ShaderMaterial and paint:
				_feed(mat as ShaderMaterial, paint)
			if mat == null:
				mat = _common(model, key, paint)
			if mat:
				mi.set_surface_override_material(i, mat)
	for c in node.get_children():
		_apply(c, model, overrides)


static func _feed(m: ShaderMaterial, paint: Texture2D) -> void:
	if m.shader != ArcaneStyle.TOON:
		return
	m.set_shader_parameter("paint_map", paint)
	m.set_shader_parameter("paint_map_amount", 1.0)
	# La carte de peinture remplace le pinceau procédural, plus fin et plus bruité.
	m.set_shader_parameter("brush_strength", 0.3)


## Matériaux partagés entre toutes les instances d'un même modèle (créés une fois).
static func _common(model: String, key: String, paint: Texture2D) -> Material:
	var ck := model + "/" + key
	if _shared.has(ck):
		return _shared[ck]
	var m: Material = null
	match key:
		"marble":
			m = ArcaneStyle.toon(ArcaneStyle.MARBLE, {"dark": ArcaneStyle.IVORY_DARK, "shade": ArcaneStyle.SHADE_WARM,
				"brush": 0.14, "brush_scale": 0.8})
		"gold":
			m = ArcaneStyle.gold_metal()
		"window":
			m = ArcaneStyle.glow(Color("#ffd58a"), 1.6)
		"blue_roof":
			m = ArcaneStyle.toon(ArcaneStyle.PILT_BLUE, {"dark": ArcaneStyle.PILT_BLUE.darkened(0.5), "spec": 0.7})
		"bronze":
			m = ArcaneStyle.bronze()
		"copper":
			m = ArcaneStyle.bronze(ArcaneStyle.COPPER)
		"iron":
			m = ArcaneStyle.toon(ArcaneStyle.IRON, {"dark": Color("#141a19"), "spec": 0.6, "shade": ArcaneStyle.SHADE_COOL})
		"rust_wall":
			m = ArcaneStyle.toon(Color("#6a5a4c"), {"dark": Color("#2a2018"), "shade": ArcaneStyle.SHADE_COOL})
		"roof_tin":
			m = ArcaneStyle.toon(Color("#3c8a80"), {"dark": Color("#163a36"), "spec": 0.5})
		"cup_inner":
			m = ArcaneStyle.toon(Color("#1a1418"), {"brush": 0.2})
		"hex_glow":
			m = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 2.2)
		"neon":
			m = ArcaneStyle.glow(ArcaneStyle.CHEM_GREEN.darkened(0.1), 1.8)
		"chem_glass":
			m = ArcaneStyle.glow(ArcaneStyle.CHEM_GREEN.darkened(0.2), 1.4)
	if m is ShaderMaterial and paint:
		_feed(m as ShaderMaterial, paint)
	_shared[ck] = m
	return m
