class_name Pieces
extends RefCounted
## Fabrique des pièces de jeu : Agents, troupes, disques d'Influence, marqueurs de PV,
## jetons d'Alliance et le Mercenaire. Formes simples et peintes, faciles à remplacer
## par des modèles plus tard (une fonction par pièce).


static func agent(color: Color) -> Node3D:
	var n := Node3D.new()
	var mat := ArcaneStyle.pawn(color)
	var gold := ArcaneStyle.toon(ArcaneStyle.GOLD, {"dark": ArcaneStyle.GOLD_DARK, "spec": 1.0, "rim_strength": 1.5})
	_cyl(n, 0.2, 0.24, 0.08, Vector3(0, 0.04, 0), gold, 12)
	_cyl(n, 0.09, 0.19, 0.42, Vector3(0, 0.29, 0), mat, 12)
	_cyl(n, 0.13, 0.1, 0.06, Vector3(0, 0.5, 0), gold, 12)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	head.mesh = sm
	head.position = Vector3(0, 0.62, 0)
	head.material_override = mat
	n.add_child(head)
	return n


static func troop(color: Color) -> Node3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.2, 0.2)
	m.mesh = bm
	m.material_override = ArcaneStyle.pawn(color)
	return m


static func disc(color: Color) -> Node3D:
	var n := Node3D.new()
	_cyl(n, 0.12, 0.13, 0.07, Vector3(0, 0.035, 0), ArcaneStyle.pawn(color), 14)
	return n


static func vp_marker(color: Color) -> Node3D:
	var n := Node3D.new()
	_cyl(n, 0.0, 0.12, 0.3, Vector3(0, 0.15, 0), ArcaneStyle.pawn(color), 8)
	return n


static func alliance_token(faction_color: Color) -> Node3D:
	var n := Node3D.new()
	var gold := ArcaneStyle.toon(ArcaneStyle.GOLD, {"dark": ArcaneStyle.GOLD_DARK, "spec": 1.0, "rim_strength": 1.6})
	_cyl(n, 0.34, 0.34, 0.08, Vector3(0, 0.04, 0), gold, 6)
	_cyl(n, 0.22, 0.22, 0.1, Vector3(0, 0.07, 0), ArcaneStyle.glow(faction_color, 2.2), 6)
	return n


static func mercenary() -> Node3D:
	var n := Node3D.new()
	var cloak := ArcaneStyle.toon(Color("#3b3f4a"), {"dark": Color("#15171c"), "rim": Color("#9fe8ff"), "rim_strength": 1.6})
	_cyl(n, 0.05, 0.26, 0.62, Vector3(0, 0.31, 0), cloak, 10)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	head.mesh = sm
	head.position = Vector3(0, 0.72, 0)
	head.material_override = cloak
	n.add_child(head)
	var eye := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.025, 0.02)
	eye.mesh = bm
	eye.position = Vector3(0, 0.73, 0.11)
	eye.material_override = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 4.0)
	n.add_child(eye)
	return n


static func _cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3, mat: Material, segs: int) -> void:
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
