class_name ModelLibrary
extends RefCounted
## Modèles 3D sculptés hors de Godot (Blender, script tools/blender/build_models.py) et
## exportés en .glb dans assets/models/. Les .glb ne portent que des NOMS de matériaux :
## ici, chaque surface reçoit le matériau ArcaneStyle correspondant, pour que les modèles
## gardent le rendu peint du plateau (toon, contours encrés).
##
## Noms reconnus : marble, gold, window, blue_roof, bronze, cup_body, shield_field,
## cup_inner, robe. Les trois derniers groupes dépendent du contexte (couleur de zone,
## couleur du joueur) et sont passés dans `overrides`.

const DIR := "res://assets/models/"

static var _scenes: Dictionary = {}
static var _shared: Dictionary = {}


## Vrai si le modèle existe (permet de garder les formes procédurales en secours).
static func has(model: String) -> bool:
	return ResourceLoader.exists(DIR + model + ".glb")


## Instancie un modèle et remplace ses matériaux par nom.
## `overrides` : nom de matériau -> Material, prioritaire sur les matériaux communs.
static func instance(model: String, overrides: Dictionary = {}) -> Node3D:
	if not _scenes.has(model):
		_scenes[model] = load(DIR + model + ".glb")
	var ps: PackedScene = _scenes[model]
	var n: Node3D = ps.instantiate()
	_apply(n, overrides)
	return n


static func _apply(node: Node, overrides: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			var key: String = src.resource_name if src else ""
			var mat: Material = overrides.get(key, null)
			if mat == null:
				mat = _common(key)
			if mat:
				mi.set_surface_override_material(i, mat)
	for c in node.get_children():
		_apply(c, overrides)


## Matériaux partagés entre toutes les instances (créés une fois).
static func _common(key: String) -> Material:
	if _shared.has(key):
		return _shared[key]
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
		"cup_inner":
			m = ArcaneStyle.toon(Color("#1a1418"), {"brush": 0.2})
	_shared[key] = m
	return m
